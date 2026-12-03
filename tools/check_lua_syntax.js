/* Lightweight structural check for Lua source.
 *
 * There is no Lua toolchain on the build machine, but a mismatch in
 * function/if/for/while/end is the failure mode that actually breaks a mod on
 * load, and it is cheap to catch statically. This is deliberately NOT a full
 * parser: it tokenizes away comments and strings, then checks block keyword
 * balance and bracket balance. Anything it flags is a real problem; passing is
 * not a proof of correctness.
 *
 * Usage: node tools/check_lua_syntax.js [file ...]
 *
 * Known limitation: `goto`/label control flow and unusual long-bracket nesting
 * can produce a false positive. Treat a FAIL as "inspect this", not "this is
 * definitely broken".
 */
'use strict';

var fs = require('fs');
var path = require('path');

function stripCommentsAndStrings(src) {
  var out = '';
  var i = 0;
  var n = src.length;
  var line = 1;

  function keep(s) { out += s; }

  while (i < n) {
    var c = src[i];
    var c2 = src[i + 1];

    // long comment: --[[ ... ]] or --[==[ ... ]==]
    if (c === '-' && c2 === '-') {
      var m = /^--\[(=*)\[/.exec(src.slice(i, i + 12));
      if (m) {
        var close = ']' + m[1] + ']';
        var endIdx = src.indexOf(close, i + m[0].length);
        if (endIdx === -1) {
          throw new Error('unterminated long comment at line ' + line);
        }
        line += src.slice(i, endIdx).split('\n').length - 1;
        i = endIdx + close.length;
        continue;
      }
      var nl = src.indexOf('\n', i);
      if (nl === -1) break;
      line++;
      i = nl + 1;
      continue;
    }

    // long string: [[ ... ]]
    if (c === '[') {
      var lm = /^\[(=*)\[/.exec(src.slice(i, i + 12));
      if (lm) {
        var lclose = ']' + lm[1] + ']';
        var lend = src.indexOf(lclose, i + lm[0].length);
        if (lend === -1) throw new Error('unterminated long string at line ' + line);
        line += src.slice(i, lend).split('\n').length - 1;
        i = lend + lclose.length;
        keep('""');
        continue;
      }
    }

    // quoted string
    if (c === '"' || c === "'") {
      var quote = c;
      i++;
      while (i < n) {
        var ch = src[i];
        if (ch === '\\') { i += 2; continue; }
        if (ch === quote) { i++; break; }
        if (ch === '\n') { line++; }
        i++;
      }
      keep('""');
      continue;
    }

    if (c === '\n') line++;
    keep(c);
    i++;
  }
  out = out.replace(/^\s*$/gm, '');
  return out;
}

function analyse(file) {
  var src = fs.readFileSync(file, 'utf8');
  var clean = stripCommentsAndStrings(src);

  var words = clean.match(/[A-Za-z_][A-Za-z0-9_]*/g) || [];
  var stack = [];
  var report = [];

  for (var k = 0; k < words.length; k++) {
    var w = words[k];
    if (w === 'function' || w === 'if' || w === 'repeat') {
      stack.push(w);
      continue;
    }
    if (w === 'for' || w === 'while') {
      // The loop's own `do` belongs to this block, not a new one.
      stack.push('loop:await-do');
      continue;
    }
    if (w === 'do') {
      if (stack.length && stack[stack.length - 1] === 'loop:await-do') {
        stack[stack.length - 1] = 'loop';
      } else {
        stack.push('do');
      }
      continue;
    }
    if (w === 'end' || w === 'until') {
      if (!stack.length) {
        report.push('unbalanced "' + w + '" with nothing open (word #' + k + ')');
      } else {
        var block = stack.pop();
        if ((w === 'until') !== (block === 'repeat')) {
          report.push('unexpected "' + w + '" for ' + block + ' (word #' + k + ')');
        }
      }
      continue;
    }
  }
  if (stack.length) {
    report.push('block depth ends at ' + stack.length + ' (unclosed: ' + stack.join(', ') + ')');
  }

  // bracket balance on the cleaned source
  var pairs = { '(': ')', '[': ']', '{': '}' };
  var stack = [];
  for (var j = 0; j < clean.length; j++) {
    var ch = clean[j];
    if (pairs[ch]) stack.push(ch);
    else if (ch === ')' || ch === ']' || ch === '}') {
      var top = stack.pop();
      if (pairs[top] !== ch) {
        report.push('bracket mismatch: found "' + ch + '" closing "' + top + '"');
        break;
      }
    }
  }
  if (stack.length) report.push('unclosed brackets: ' + stack.join(''));

  return report;
}

var files = process.argv.slice(2);
if (!files.length) {
  console.log('usage: node tools/check_lua_syntax.js <file.lua> [...]');
  process.exit(2);
}

var bad = 0;
files.forEach(function (f) {
  try {
    var problems = analyse(f);
    if (problems.length) {
      bad++;
      console.log('FAIL ' + f);
      problems.forEach(function (p) { console.log('     ' + p); });
    } else {
      console.log('ok   ' + f);
    }
  } catch (e) {
    bad++;
    console.log('FAIL ' + f + ': ' + e.message);
  }
});
process.exit(bad ? 1 : 0);
