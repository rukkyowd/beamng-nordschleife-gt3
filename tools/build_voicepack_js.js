const fs = require('fs');
const path = require('path');

const packDir = path.join(__dirname, '..', 'ui', 'modules', 'apps', 'GT3CrewChief', 'audio', 'crewchief_en');
const manifest = JSON.parse(fs.readFileSync(path.join(packDir, 'manifest.json'), 'utf8'));

const clips = {};
for (const [id, meta] of Object.entries(manifest.clips)) {
  const filePath = path.join(packDir, meta.file);
  if (fs.existsSync(filePath)) {
    clips[id] = fs.readFileSync(filePath).toString('base64');
  }
}

const js = `/* GT3 Crew Chief - pre-bundled audio pack for offline / file:/// / CEF usage */
(function(root) {
  root.GT3VoicePacks = root.GT3VoicePacks || {};
  root.GT3VoicePacks['crewchief_en'] = {
    manifest: ${JSON.stringify(manifest)},
    clips: ${JSON.stringify(clips)}
  };
})(typeof window !== 'undefined' ? window : this);
`;

const outPath = path.join(packDir, 'voicepack.js');
fs.writeFileSync(outPath, js, 'utf8');
console.log(`Generated voicepack.js with ${Object.keys(clips).length} clips (${(js.length / 1024 / 1024).toFixed(2)} MB) at ${outPath}`);
