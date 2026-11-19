#!/usr/bin/env node
/*
 * serve-harness.js - tiny static server for the HUD harness.
 *
 * BeamNG serves the mod's `ui/` tree at /ui/... at runtime. This server does the
 * same from the mod root so the harness can load the real app.html/app.js files
 * (templateUrl) instead of copies.
 *
 * Usage: node tools/ui/serve-harness.js [port]
 */
'use strict';
const http = require('http');
const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..', '..');
const PORT = Number(process.argv[2] || 8791);

const TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.ttf': 'font/ttf',
  '.woff2': 'font/woff2',
  '.svg': 'image/svg+xml'
};

const server = http.createServer((req, res) => {
  const urlPath = decodeURIComponent((req.url || '/').split('?')[0]);
  let file = path.join(ROOT, urlPath);
  if (urlPath.endsWith('/')) file = path.join(file, 'index.html');
  const rel = path.relative(ROOT, file);
  if (rel.startsWith('..') || path.isAbsolute(rel)) {
    res.writeHead(403); res.end('forbidden'); return;
  }
  fs.readFile(file, (err, data) => {
    if (err) { res.writeHead(404, {'content-type': 'text/plain'}); res.end('not found: ' + urlPath); return; }
    res.writeHead(200, {'content-type': TYPES[path.extname(file).toLowerCase()] || 'application/octet-stream', 'cache-control': 'no-store'});
    res.end(data);
  });
});

server.listen(PORT, '127.0.0.1', () => {
  console.log('HARNESS http://127.0.0.1:' + PORT + '/docs/mockups/apps_harness/index.html');
});
