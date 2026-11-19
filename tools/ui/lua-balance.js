#!/usr/bin/env node
/*
 * lua-balance.js - crude structural check for the mod's Lua files.
 *
 * BeamNG is the only real Lua parser here, so this catches the failure mode that
 * matters most in hand edits: an unbalanced function/if/for/while/end block.
 * It strips comments and strings first, then counts block openers and closers.
 */
'use strict';
const fs = require('fs');
const path = require('path');

function strip(src) {
  let out = '';
  let i = 0;
  const n = src.length;
  while (i < n) {
    const c = src[i];
    // long bracket string or comment
    if (c === '-' && src[i + 1] === '-') {
      i += 2;
      const lvl = /^\[(=*)\[/.exec(src.slice(i));
      if (lvl) {
        const close = ']' + lvl[1] + ']';
        const end = src.indexOf(close, i + lvl[0].length);
        i = end < 0 ? n : end + close.length;
      } else {
        while (i < n && src[i] !== '\n') i++;
      }
      continue;
    }
    if (c === '[') {
      const lvl = /^\[(=*)\[/.exec(src.slice(i));
      if (lvl) {
        const close = ']' + lvl[1] + ']';
        const end = src.indexOf(close, i + lvl[0].length);
        i = end < 0 ? n : end + close.length;
        out += ' "" ';
        continue;
      }
    }
    if (c === '"' || c === "'") {
      const q = c;
      i++;
      while (i < n && src[i] !== q) {
        if (src[i] === '\\') i++;
        i++;
      }
      i++;
      out += ' "" ';
      continue;
    }
    out += c;
    i++;
  }
  return out;
}

function check(file) {
  const src = strip(fs.readFileSync(file, 'utf8'));
  const tokens = src.match(/[A-Za-z_][A-Za-z0-9_]*/g) || [];
  let depth = 0;
  let line = 1;
  const events = [];
  // walk approximate positions so errors can name a line
  let idx = 0;
  for (const tok of tokens) {
    // advance to the token
    const at = src.indexOf(tok, idx);
    if (at >= 0) {
      line += (src.slice(idx, at).match(/\n/g) || []).length;
      idx = at + tok.length;
    }
    switch (tok) {
      case 'function':
      case 'if':
      case 'for':
      case 'while':
      case 'repeat':
        depth++;
        break;
      case 'end':
      case 'until':
        depth--;
        if (depth < 0) events.push('extra ' + tok + ' near line ' + line);
        break;
      default:
        break;
    }
  }
  return { file, depth, events };
}

const targets = process.argv.slice(2);
let bad = 0;
for (const t of targets) {
  const files = [];
  const stat = fs.statSync(t);
  if (stat.isDirectory()) {
    for (const f of fs.readdirSync(t)) if (f.endsWith('.lua')) files.push(path.join(t, f));
  } else files.push(t);
  for (const f of files) {
    const r = check(f);
    const ok = r.depth === 0 && r.events.length === 0;
    if (!ok) bad++;
    console.log((ok ? 'OK   ' : 'FAIL ') + f + '  depth=' + r.depth + (r.events.length ? '  ' + r.events.join('; ') : ''));
  }
}
process.exit(bad ? 1 : 0);
