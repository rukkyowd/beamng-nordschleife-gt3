<#
  build_crewchief_voicepack.ps1
  --------------------------------------------------------------------------
  Renders a GT3CrewChief voice pack from audio/<pack>/lines.json using the
  Windows Speech API (System.Speech), then trims silence, peak-normalises and
  writes manifest.json.

  This is the "TTS now, real voice later" path: the JS side only ever speaks
  clip ids from lines.json/manifest.json, so dropping in a recorded pack means
  replacing the .wav files and re-running with -ManifestOnly, no code change.

  Usage:
    powershell -ExecutionPolicy Bypass -File tools/build_crewchief_voicepack.ps1
    ... -Pack crewchief_en -Voice "Microsoft Hazel Desktop" -Rate 2
    ... -Only phrase.green,num.1        (rebuild selected ids)
    ... -ManifestOnly                   (scan existing wavs, write manifest)

  Output: ui/modules/apps/GT3CrewChief/audio/<pack>/{*.wav,manifest.json}
#>
param(
  [string]$Pack = 'crewchief_en',
  [string]$Voice = 'Microsoft Hazel Desktop',
  [int]$Rate = 2,
  [int]$Volume = 100,
  [double]$TargetPeak = 0.70,
  [int]$FadeMs = 5,
  [string[]]$Only = @(),
  [switch]$ManifestOnly,
  [switch]$Quiet
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Speech

$modRoot = Split-Path -Parent $PSScriptRoot
$packDir = Join-Path $modRoot "ui/modules/apps/GT3CrewChief/audio/$Pack"
$linesPath = Join-Path $packDir 'lines.json'
if (-not (Test-Path $linesPath)) { throw "Missing lines.json: $linesPath" }

$lines = Get-Content $linesPath -Raw | ConvertFrom-Json
$ids = @($lines.PSObject.Properties | Where-Object { $_.Name -notlike '_*' } | ForEach-Object { $_.Name })

if ($Only.Count -gt 0) {
  $wanted = @{}
  foreach ($o in $Only) { foreach ($x in ($o -split ',')) { $wanted[$x.Trim()] = $true } }
  $ids = @($ids | Where-Object { $wanted.ContainsKey($_) })
  if ($ids.Count -eq 0) { throw "No matching ids for -Only" }
}

# ---------------------------------------------------------------------------
# WAV helper: read PCM16 mono, trim, normalise, fade, write PCM16 mono.
# Implemented in C# because per-sample PowerShell loops are too slow here.
# ---------------------------------------------------------------------------
if (-not ('GT3CrewChief.WavTools' -as [type])) {
Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Text;

namespace GT3CrewChief {
  public static class WavTools {
    static string Tag(byte[] b, int at) { return Encoding.ASCII.GetString(b, at, 4); }

    public static string Process(string inPath, string outPath, double targetPeak, int fadeMs, double threshold) {
      byte[] b = File.ReadAllBytes(inPath);
      if (b.Length < 44 || Tag(b, 0) != "RIFF" || Tag(b, 8) != "WAVE")
        throw new Exception("not a RIFF/WAVE file: " + inPath);

      int channels = 1, rate = 22050, bits = 16;
      int dataAt = -1, dataLen = 0;
      int pos = 12;
      while (pos + 8 <= b.Length) {
        string id = Tag(b, pos);
        int size = BitConverter.ToInt32(b, pos + 4);
        int body = pos + 8;
        if (id == "fmt ") {
          channels = BitConverter.ToInt16(b, body + 2);
          rate = BitConverter.ToInt32(b, body + 4);
          bits = BitConverter.ToInt16(b, body + 14);
        } else if (id == "data") {
          dataAt = body; dataLen = Math.Min(size, b.Length - body);
        }
        pos = body + size + (size % 2);
      }
      if (dataAt < 0) throw new Exception("no data chunk: " + inPath);
      if (bits != 16) throw new Exception("only PCM16 supported: " + inPath);

      int count = dataLen / 2;
      short[] src = new short[count];
      Buffer.BlockCopy(b, dataAt, src, 0, count * 2);

      int frame = channels > 0 ? channels : 1;
      int thresh = (int)(threshold * 32767.0);
      int first = -1, last = -1;
      for (int i = 0; i < count; i++) {
        if (Math.Abs((int)src[i]) > thresh) { first = i; break; }
      }
      for (int i = count - 1; i >= 0; i--) {
        if (Math.Abs((int)src[i]) > thresh) { last = i; break; }
      }
      if (first < 0 || last < first) throw new Exception("clip is silent: " + inPath);

      // Land on frame boundaries so the trimmed audio stays aligned.
      first -= first % frame;
      last += frame - (last % frame) - 1;
      if (last >= count) last = count - 1;

      int len = last - first + 1;
      short[] outS = new short[len];
      int peak = 0;
      for (int i = 0; i < len; i++) {
        int v = src[first + i];
        outS[i] = (short)v;
        int a = Math.Abs(v);
        if (a > peak) peak = a;
      }

      double gain = 1.0;
      if (peak > 0) gain = (targetPeak * 32767.0) / peak;
      if (gain > 8.0) gain = 8.0;

      int fade = (int)(rate * (fadeMs / 1000.0)) * frame;
      if (fade * 2 > len) fade = len / 2;
      for (int i = 0; i < len; i++) {
        double g = gain;
        if (i < fade) g *= (double)i / fade;
        if (i >= len - fade) g *= (double)(len - 1 - i) / fade;
        int v = (int)Math.Round(outS[i] * g);
        if (v > 32767) v = 32767;
        if (v < -32768) v = -32768;
        outS[i] = (short)v;
      }

      int bytes = len * 2;
      using (FileStream fs = new FileStream(outPath, FileMode.Create, FileAccess.Write)) {
        using (BinaryWriter w = new BinaryWriter(fs)) {
          w.Write(Encoding.ASCII.GetBytes("RIFF"));
          w.Write(36 + bytes);
          w.Write(Encoding.ASCII.GetBytes("WAVE"));
          w.Write(Encoding.ASCII.GetBytes("fmt "));
          w.Write(16);
          w.Write((short)1);          // PCM
          w.Write((short)channels);
          w.Write(rate);
          w.Write(rate * channels * 2);
          w.Write((short)(channels * 2));
          w.Write((short)16);
          w.Write(Encoding.ASCII.GetBytes("data"));
          w.Write(bytes);
          for (int i = 0; i < len; i++) w.Write(outS[i]);
        }
      }
      return "" + ((len / frame) * 1000.0 / rate);
    }
  }
}
'@
}

# ---------------------------------------------------------------------------
# Render / normalise
# ---------------------------------------------------------------------------
if (-not $ManifestOnly) {
  $synth = New-Object System.Speech.Synthesis.SpeechSynthesizer
  try {
    if ($Voice) {
      try { $synth.SelectVoice($Voice) }
      catch { Write-Warning "Voice '$Voice' unavailable, using default ($($synth.Voice.VoiceInfo.Name))" }
    }
    $synth.Rate = $Rate
    $synth.Volume = $Volume
    $fmt = New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo(
      22050,
      [System.Speech.AudioFormat.AudioBitsPerSample]::Sixteen,
      [System.Speech.AudioFormat.AudioChannel]::Mono)

    $i = 0
    foreach ($id in $ids) {
      $i++
      $text = [string]$lines.$id
      if ([string]::IsNullOrWhiteSpace($text)) { continue }
      $wav = Join-Path $packDir ($id + '.wav')
      $raw = Join-Path $packDir ($id + '.raw.wav')
      try {
        $synth.SetOutputToWaveFile($raw, $fmt)
        $synth.Speak($text)
        $synth.SetOutputToNull()
        $ms = [GT3CrewChief.WavTools]::Process($raw, $wav, $TargetPeak, $FadeMs, 0.012)
        if (-not $Quiet) { Write-Host ("[{0}/{1}] {2} -> {3} ({4:N0} ms)" -f $i, $ids.Count, $id, (Split-Path $wav -Leaf), [double]$ms) }
      } finally {
        if (Test-Path $raw) { Remove-Item $raw -Force }
      }
    }
  } finally {
    $synth.Dispose()
  }
}

# ---------------------------------------------------------------------------
# Manifest: scan what actually exists, so a partial pack is valid.
# ---------------------------------------------------------------------------
$manifest = [ordered]@{
  pack      = $Pack
  voice     = $Voice
  rate      = $Rate
  sampleRate = 22050
  generated = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
  clips     = [ordered]@{}
}

$missing = New-Object System.Collections.Generic.List[string]
foreach ($id in ($lines.PSObject.Properties | Where-Object { $_.Name -notlike '_*' } | ForEach-Object { $_.Name })) {
  $wav = Join-Path $packDir ($id + '.wav')
  if (Test-Path $wav) {
    $bytes = (Get-Item $wav).Length
    $ms = [math]::Round((($bytes - 44) / 2.0) / 22050.0 * 1000.0)
    $manifest.clips[$id] = [ordered]@{ file = ($id + '.wav'); ms = [int]$ms }
  } else {
    $missing.Add($id)
  }
}

$manifestPath = Join-Path $packDir 'manifest.json'
$json = $manifest | ConvertTo-Json -Depth 6
[System.IO.File]::WriteAllText($manifestPath, $json, (New-Object System.Text.UTF8Encoding($false)))

# Also generate voicepack.js for offline file:/// and robust CEF embedding
$builderJs = Join-Path $PSScriptRoot 'build_voicepack_js.js'
if (Test-Path $builderJs) {
  try {
    & node $builderJs
  } catch {
    Write-Warning "Could not build voicepack.js: $_"
  }
}

Write-Host ''
Write-Host ("Pack '{0}': {1} clips, {2} missing -> {3}" -f $Pack, $manifest.clips.Count, $missing.Count, $manifestPath)
if ($missing.Count -gt 0) {
  Write-Host ("Missing: " + ($missing -join ', '))
  exit 2
}
