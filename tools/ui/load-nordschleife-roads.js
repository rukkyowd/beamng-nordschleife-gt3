'use strict';

const fs = require('node:fs');
const path = require('node:path');

module.exports = function loadNordschleifeRoads() {
  const mounts = path.resolve(__dirname, '../../..');
  const roots = process.env.GT3_NORDSCHLEIFE_MAP
    ? [path.resolve(process.env.GT3_NORDSCHLEIFE_MAP)]
    : fs.readdirSync(mounts, { withFileTypes: true })
      .filter(entry => entry.isDirectory() && /^gheo_nordschleife_2026/i.test(entry.name))
      .map(entry => path.join(mounts, entry.name));
  const directories = ['OBJs', 'obj'];
  for (const root of roots) {
    for (const directory of directories) {
      const file = path.join(root, 'levels/Gheo_Nordschleife_2026/main/MissionGroup', directory, 'Nav/Nords/items.level.json');
      if (!fs.existsSync(file)) continue;
      const text = fs.readFileSync(file, 'utf8').trim();
      if (text.startsWith('[')) return JSON.parse(text);
      return text.split(/\r?\n/).filter(Boolean).map(line => JSON.parse(line));
    }
  }
  throw new Error('Nordschleife road data is unavailable. Set GT3_NORDSCHLEIFE_MAP to the unpacked map folder.');
};
