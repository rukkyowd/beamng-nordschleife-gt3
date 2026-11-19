const fs = require('fs');

const htmlFiles = [
  'reports/nordschleife_race_map.html',
  'C:/Users/Paul/.gemini/antigravity/brain/53124ecb-027d-428e-8fee-db61ca9d5119/nordschleife_race_map.html'
];

htmlFiles.forEach(f => {
  if (!fs.existsSync(f)) return;
  let html = fs.readFileSync(f, 'utf8');
  html = html.replace(/"gear":\s*\d+,?/g, '');
  html = html.replace(/<span class="badge">Gear \d+<\/span>/g, '');
  html = html.replace(/Gear \$\{d\.gear\} \| /g, '');
  html = html.replace(/Gear: \$\{pt\.gear\} \| /g, '');
  html = html.replace(/\[G\d+\]/g, '');
  fs.writeFileSync(f, html, 'utf8');
  console.log('Cleaned gear references from:', f);
});
