// PostToolUse hook: run `dart format` on any .dart file Claude just wrote or edited.
// Reads the hook payload (JSON) from stdin. Never blocks: always exits 0.
const { spawnSync } = require('child_process');
const fs = require('fs');
const path = require('path');

let raw = '';
process.stdin.on('data', (c) => (raw += c));
process.stdin.on('end', () => {
  try {
    // PowerShell pipes may prepend a UTF-8 BOM; strip it before parsing.
    const p = JSON.parse(raw.replace(/^﻿/, '').trim() || '{}');
    const file =
      (p.tool_response && p.tool_response.filePath) ||
      (p.tool_input && p.tool_input.file_path);
    if (!file || !file.endsWith('.dart') || !fs.existsSync(file)) return;

    // Prefer FLUTTER_ROOT, then the known install, then PATH.
    const candidates = [
      process.env.FLUTTER_ROOT &&
        path.join(process.env.FLUTTER_ROOT, 'bin', 'dart.bat'),
      'C:\\Users\\d7oom\\dev\\flutter\\bin\\dart.bat',
    ].filter((c) => c && fs.existsSync(c));
    const dart = candidates[0] || 'dart';

    // .bat files need cmd.exe on Windows; pass args separately (no string concatenation).
    if (process.platform === 'win32') {
      spawnSync(process.env.ComSpec || 'cmd.exe', ['/d', '/s', '/c', dart, 'format', file], {
        stdio: 'ignore',
        windowsHide: true,
      });
    } else {
      spawnSync(dart, ['format', file], { stdio: 'ignore' });
    }
  } catch (_) {
    // Formatting is best-effort; never fail the tool call.
  }
});
