import { spawnSync } from "node:child_process";
import { mkdirSync, writeFileSync, existsSync } from "node:fs";

const FF = "C:/Users/Rukky/AppData/Local/Temp/gt3-video-tools/ffmpeg-master-latest-win64-gpl/bin/ffmpeg.exe";
const FP = "C:/Users/Rukky/AppData/Local/Temp/gt3-video-tools/ffmpeg-master-latest-win64-gpl/bin/ffprobe.exe";
const VID = "C:/Users/Rukky/Videos/Captures/BeamNG.drive - 0.40.6.0.312033 - RELEASE - Direct3D11 2026-12-18 18-07-12.mp4";
const WORK = "C:/Users/Rukky/AppData/Local/Temp/gt3-video-tools/build";
const OUTDIR = "C:/Users/Rukky/Videos/Captures";
const OUT = `${OUTDIR}/Scintilla_GT3_WIP_Showcase.mp4`;
const THUMB = `${OUTDIR}/Scintilla_GT3_WIP_Thumbnail.jpg`;

const FONT_BOLD = "ui/modules/apps/GT3Shared/fonts/Archivo-SemiExpanded-Bold.ttf";
const FONT_BLACK = "ui/modules/apps/GT3Shared/fonts/Archivo-SemiExpanded-Black.ttf";
const FONT_MED = "ui/modules/apps/GT3Shared/fonts/Archivo-SemiExpanded-Medium.ttf";

const WHITE = "0xf4f6f8";
const DIM = "0xc3ccd4";
const ORANGE = "0xff753e";
const PANEL = "0x08121c";

const T = 0.35;
const FPS = 30;

const clips = [
  { name: "intro", start: 0.0, dur: 6.5, vol: 1, tab: null },
  { name: "garage_setup", start: 19.0, dur: 9.5, vol: 8, tab: "GARAGE & RACE SETUP" },
  { name: "race_weekend", start: 31.8, dur: 4.0, vol: 8, tab: "RACE WEEKEND · WEATHER · CAREER" },
  { name: "pit_strategy", start: 41.4, dur: 5.2, vol: 8, tab: "PIT STRATEGY · TYRES · FUEL · REPAIR" },
  { name: "rolling_start", start: 58.2, dur: 13.5, vol: 1, tab: "ROLLING START · 4-CAR GRID" },
  { name: "cockpit_open", start: 80.0, dur: 8.5, vol: 2, tab: "COCKPIT RACING · LIVE HUD" },
  { name: "cockpit_battle", start: 253.0, dur: 9.5, vol: 2, tab: "AI RACECRAFT · WHEEL TO WHEEL" },
  { name: "cockpit_forest", start: 322.5, dur: 9.5, vol: 2, tab: "NÜRBURGRING NORDSCHLEIFE" },
  { name: "cockpit_close", start: 423.0, dur: 9.5, vol: 2, tab: "CLOSE-RANGE AI BATTLE" },
  { name: "pit_entry", start: 699.0, dur: 15.5, vol: 1, tab: "PIT ENTRY · 50 KM/H LIMITER" },
  { name: "pit_crew", start: 750.5, dur: 27.5, vol: 3, tab: "PIT CREW & SERVICE" },
  { name: "pit_release", start: 778.8, dur: 10.5, vol: 3, tab: "RELEASE · CLEAR TO LEAVE" },
  { name: "pit_merge", start: 812.5, dur: 4.8, vol: 3, tab: "PIT EXIT · MERGE LEFT" },
  { name: "outro", start: null, dur: 7.5, vol: 0, tab: null },
];

mkdirSync(WORK, { recursive: true });
mkdirSync(OUTDIR, { recursive: true });

function run(args, label) {
  const r = spawnSync(FF, args, { encoding: "utf8", maxBuffer: 64 * 1024 * 1024 });
  if (r.status !== 0) {
    console.error(`FAILED: ${label}\n${r.stderr}`);
    process.exit(1);
  }
  console.log(`OK: ${label}`);
}

function probeDuration(file) {
  const r = spawnSync(FP, ["-v", "error", "-show_entries", "format=duration", "-of", "default=noprint_wrappers=1:nokey=1", file], { encoding: "utf8" });
  return Number.parseFloat(r.stdout.trim());
}

function outTextFilter(text, font, size, color, x, y, extra = "") {
  return `drawtext=fontfile=${font}:text='${text}':fontsize=${size}:fontcolor=${color}:x=${x}:y=${y}${extra}`;
}

// 1. Cut and encode each source clip.
for (let i = 0; i < clips.length - 1; i++) {
  const c = clips[i];
  const seg = `${WORK}/seg_${String(i).padStart(2, "0")}.mkv`;
  if (existsSync(seg)) { console.log(`SKIP: cut ${c.name}`); continue; }
  const vf = `fps=${FPS},scale=1920:1080:flags=lanczos,setsar=1,eq=contrast=1.035:saturation=1.08:gamma=0.985`;
  const af = `volume=${c.vol}dB,afade=t=in:st=0:d=0.10,afade=t=out:st=${(c.dur - 0.10).toFixed(2)}:d=0.10`;
  run([
    "-y", "-hide_banner", "-loglevel", "error",
    "-ss", String(c.start), "-t", String(c.dur), "-i", VID,
    "-vf", vf, "-af", af,
    "-c:v", "libx264", "-preset", "veryfast", "-crf", "16", "-pix_fmt", "yuv420p",
    "-c:a", "pcm_s16le", "-ar", "48000", "-ac", "2", "-shortest", seg,
  ], `cut ${c.name}`);
}

// 2. End card.
{
  const i = clips.length - 1;
  const c = clips[i];
  const seg = `${WORK}/seg_${String(i).padStart(2, "0")}.mkv`;
  if (existsSync(seg)) { console.log("SKIP: end card"); } else {
  const leftItems = [
    "24h Nürburgring layout and rolling starts",
    "AI racecraft, overtakes and recovery",
    "Live timing, track map and relative",
    "Tyre wear, fuel and damage",
  ];
  const rightItems = [
    "Pit strategy, crew and car service",
    "Flags, penalties and weather",
    "Championship, career and standings",
    "Race replay and CSV export",
  ];
  const f = [];
  f.push(`drawbox=x=0:y=0:w=1920:h=10:color=${ORANGE}:t=fill`);
  f.push(`drawbox=x=0:y=0:w=16:h=1080:color=${ORANGE}@0.35:t=fill`);
  f.push(outTextFilter("SCINTILLA GT3  ·  NÜRBURGRING 24H", FONT_BOLD, 30, ORANGE, 120, 86));
  f.push(outTextFilter("WORK IN PROGRESS", FONT_BLACK, 96, WHITE, 114, 138));
  f.push(`drawbox=x=120:y=278:w=240:h=6:color=${ORANGE}:t=fill`);
  f.push(outTextFilter("ON TRACK", FONT_BOLD, 34, ORANGE, 120, 335));
  leftItems.forEach((t, k) => {
    f.push(`drawbox=x=120:y=${392 + k * 58}:w=8:h=28:color=${ORANGE}:t=fill`);
    f.push(outTextFilter(t, FONT_MED, 31, WHITE, 148, 386 + k * 58));
  });
  f.push(outTextFilter("RACE CONTROL & CAREER", FONT_BOLD, 34, ORANGE, 1000, 335));
  rightItems.forEach((t, k) => {
    f.push(`drawbox=x=1000:y=${392 + k * 58}:w=8:h=28:color=${ORANGE}:t=fill`);
    f.push(outTextFilter(t, FONT_MED, 31, WHITE, 1028, 386 + k * 58));
  });
  f.push(`drawbox=x=120:y=690:w=1680:h=1:color=0x2b455f:t=fill`);
  f.push(outTextFilter("Development build  ·  Some features still need in-game testing", FONT_MED, 27, DIM, 120, 722));
  f.push(outTextFilter("Feedback and bug reports are welcome.", FONT_BOLD, 32, ORANGE, 120, 772));

  run([
    "-y", "-hide_banner", "-loglevel", "error",
    "-f", "lavfi", "-i", `color=c=0x07121d:s=1920x1080:r=${FPS}:d=${c.dur}`,
    "-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo",
    "-vf", f.join(","), "-t", String(c.dur),
    "-c:v", "libx264", "-preset", "veryfast", "-crf", "16", "-pix_fmt", "yuv420p",
    "-c:a", "pcm_s16le", "-ar", "48000", "-ac", "2", "-shortest", seg,
  ], "end card");
  }
}

// 3. Read actual segment durations so transitions line up exactly.
for (const [i, c] of clips.entries()) {
  const seg = `${WORK}/seg_${String(i).padStart(2, "0")}.mkv`;
  c.actual = probeDuration(seg);
}
const starts = [0];
const offsets = [];
let running = clips[0].actual;
for (let i = 1; i < clips.length; i++) {
  const off = running - T;
  offsets.push(off);
  starts.push(off);
  running = running + clips[i].actual - T;
}
const total = running;
console.log("starts:", starts.map((x) => x.toFixed(2)).join(" "));
console.log("total:", total.toFixed(2));

// 4. Build the final filter graph.
const inputs = [];
const fc = [];
for (let i = 0; i < clips.length; i++) inputs.push("-i", `${WORK}/seg_${String(i).padStart(2, "0")}.mkv`);

let vCur = "0:v";
let aCur = "0:a";
for (let i = 1; i < clips.length; i++) {
  const vNext = `v${i}`;
  const aNext = `a${i}`;
  fc.push(`[${vCur}][${i}:v]xfade=transition=fade:duration=${T}:offset=${offsets[i - 1].toFixed(3)}[${vNext}]`);
  fc.push(`[${aCur}][${i}:a]acrossfade=d=${T}:c1=tri:c2=tri[${aNext}]`);
  vCur = vNext;
  aCur = aNext;
}

const overlays = [];

// Intro title band.
const introEnd = 5.85;
overlays.push(`drawbox=x=0:y=310:w=1920:h=455:color=0x050b12@0.78:t=fill:enable='between(t,0.55,${introEnd})'`);
overlays.push(`drawbox=x=0:y=310:w=1920:h=5:color=${ORANGE}:t=fill:enable='between(t,0.55,${introEnd})'`);
overlays.push(`drawbox=x=0:y=760:w=1920:h=5:color=${ORANGE}:t=fill:enable='between(t,0.55,${introEnd})'`);
overlays.push(outTextFilter("NÜRBURGRING 24H  ·  DEVELOPMENT BUILD", FONT_BOLD, 31, ORANGE, "(w-text_w)/2", 365, `:enable='between(t,0.55,${introEnd})'`));
overlays.push(outTextFilter("SCINTILLA GT3", FONT_BLACK, 116, WHITE, "(w-text_w)/2", 410, `:enable='between(t,0.55,${introEnd})'`));
overlays.push(outTextFilter("WORK-IN-PROGRESS SHOWCASE", FONT_BOLD, 43, WHITE, "(w-text_w)/2", 565, `:enable='between(t,0.55,${introEnd})'`));
overlays.push(outTextFilter("Gameplay preview  ·  Some features still need in-game testing", FONT_MED, 26, DIM, "(w-text_w)/2", 640, `:enable='between(t,0.55,${introEnd})'`));

// Chapter tabs at top centre, clear of the main HUD panels.
for (let i = 1; i < clips.length - 1; i++) {
  const c = clips[i];
  if (!c.tab) continue;
  const a = starts[i] + 0.55;
  const b = Math.min(starts[i] + 5.6, starts[i] + c.actual - 0.35);
  const en = `:enable='between(t,${a.toFixed(2)},${b.toFixed(2)})'`;
  overlays.push(`drawbox=x=650:y=24:w=800:h=54:color=${PANEL}@0.88:t=fill${en}`);
  overlays.push(`drawbox=x=650:y=24:w=8:h=54:color=${ORANGE}:t=fill${en}`);
  overlays.push(outTextFilter(c.tab, FONT_BOLD, 27, WHITE, "(650+800-text_w)/2", 37, en));
}

const fadeStart = Math.max(0, total - 0.85);
overlays.push(`fade=t=in:st=0:d=0.6`);
overlays.push(`fade=t=out:st=${fadeStart.toFixed(3)}:d=0.8`);
overlays.push(`format=yuv420p`);

fc.push(`[${vCur}]${overlays.join(",")}[vout]`);
fc.push(`[${aCur}]loudnorm=I=-15:TP=-1.2:LRA=11,aresample=48000[aout]`);

const filterFile = `${WORK}/filter.txt`;
writeFileSync(filterFile, fc.join(";\n"), "utf8");

run([
  "-y", "-hide_banner", "-loglevel", "warning", "-stats",
  ...inputs,
  "-/filter_complex", filterFile,
  "-map", "[vout]", "-map", "[aout]",
  "-c:v", "libx264", "-preset", "medium", "-crf", "20", "-profile:v", "high", "-level", "4.2",
  "-pix_fmt", "yuv420p", "-r", String(FPS), "-g", "60",
  "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2",
  "-movflags", "+faststart", "-t", total.toFixed(3), OUT,
], "final render");

// 5. Thumbnail from the title moment.
run([
  "-y", "-hide_banner", "-loglevel", "error",
  "-ss", "3.6", "-i", OUT, "-frames:v", "1", "-q:v", "2", THUMB,
], "thumbnail");

console.log(JSON.stringify({ out: OUT, thumb: THUMB, totalSec: total, starts }, null, 2));
