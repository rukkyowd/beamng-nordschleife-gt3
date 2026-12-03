const fs = require('fs');
const path = require('path');

const packDir = path.join(__dirname, '..', 'ui', 'modules', 'apps', 'GT3CrewChief', 'audio', 'crewchief_en');
const manifest = JSON.parse(fs.readFileSync(path.join(packDir, 'manifest.json'), 'utf8'));

const files = Object.create(null);
const clipFiles = {};
for (const [id, meta] of Object.entries(manifest.clips)) {
  const filePath = path.join(packDir, meta.file);
  if (!Object.hasOwn(files, meta.file)) {
    const wav = fs.readFileSync(filePath);
    if (wav.length <= 44 || wav.toString('ascii', 0, 4) !== 'RIFF' ||
        wav.toString('ascii', 8, 12) !== 'WAVE') {
      throw new Error(`Invalid WAV for ${id}: ${meta.file}`);
    }
    files[meta.file] = wav.toString('base64');
  }
  clipFiles[id] = meta.file;
}

const js = `/* GT3 Crew Chief - pre-bundled audio pack for offline / file:/// / CEF usage */
(function(root) {
  root.GT3VoicePacks = root.GT3VoicePacks || {};
  var files = ${JSON.stringify(files)};
  var clipFiles = ${JSON.stringify(clipFiles)};
  var clips = {};
  Object.keys(clipFiles).forEach(function (id) { clips[id] = files[clipFiles[id]]; });
  root.GT3VoicePacks['crewchief_en'] = {
    manifest: ${JSON.stringify(manifest)},
    clips: clips
  };
})(typeof window !== 'undefined' ? window : this);
`;

const outPath = path.join(packDir, 'voicepack.js');
fs.writeFileSync(outPath, js, 'utf8');
console.log(`Generated voicepack.js with ${Object.keys(clipFiles).length} clips (${(js.length / 1024 / 1024).toFixed(2)} MB) at ${outPath}`);
