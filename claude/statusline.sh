#!/usr/bin/env node

'use strict';

if (process.platform === 'win32') {
  process.stdout.setDefaultEncoding('utf8');
}

const fs = require('fs');
const { execSync } = require('child_process');

// ── ANSI helpers ─────────────────────────────────────────────────────────────
const C = {
  reset:    '\x1b[0m',
  dim:      '\x1b[2m',
  underline:'\x1b[4m',
  red:      '\x1b[31m',
  green:    '\x1b[32m',
  yellow:   '\x1b[33m',
  magenta:  '\x1b[35m',
  cyan:     '\x1b[36m',
  orange:   '\x1b[38;5;208m',
  gray:     '\x1b[90m',
};

function c(color, text) {
  return `${C[color]}${text}${C.reset}`;
}

function underline(color, text) {
  return `${C[color]}${C.underline}${text}${C.reset}`;
}

// ── Progress bar ──────────────────────────────────────────────────────────────
// Kimchi default style: █ filled, ░ empty, cyan colored, width 16
const BAR_WIDTH = 16;

// Blank lines between line 1 and the progress bar. Each carries a non-breaking space so the
// renderer doesn't collapse it the way it would an empty line.
const LINE_GAP = 2;

function progressBar(pct) {
  pct    = Math.max(0, Math.min(100, Math.round(pct || 0)));
  const filled = pct > 0 ? Math.max(1, Math.round((pct / 100) * BAR_WIDTH)) : 0;
  const empty  = BAR_WIDTH - filled;
  return `${C.cyan}${'█'.repeat(filled)}${C.gray}${'░'.repeat(empty)}${C.reset}`;
}

// ── Transcript token parsing ──────────────────────────────────────────────────
function parseTranscript(transcriptPath) {
  try {
    if (!transcriptPath || !fs.existsSync(transcriptPath)) return null;
    const lines = fs.readFileSync(transcriptPath, 'utf8').trim().split('\n');

    let inputTokens = 0, outputTokens = 0, cacheRead = 0, cacheWrite = 0;

    for (const line of lines) {
      let entry;
      try { entry = JSON.parse(line); } catch { continue; }
      const usage = entry?.message?.usage || entry?.usage;
      if (!usage) continue;
      inputTokens  += usage.input_tokens                ?? 0;
      outputTokens += usage.output_tokens               ?? 0;
      cacheRead    += usage.cache_read_input_tokens      ?? 0;
      cacheWrite   += usage.cache_creation_input_tokens  ?? 0;
    }

    return { inputTokens, outputTokens, cacheRead, cacheWrite };
  } catch {
    return null;
  }
}

// ── Git helpers ───────────────────────────────────────────────────────────────
function exec(cmd, cwd) {
  try {
    return execSync(cmd, {
      cwd,
      stdio:   ['ignore', 'pipe', 'ignore'],
      timeout: 3000,
      env:     { ...process.env, GIT_OPTIONAL_LOCKS: '0' },
    }).toString().trim();
  } catch {
    return '';
  }
}

function gitInfo(cwd) {
  if (!exec('git rev-parse --git-dir', cwd)) return null;

  const branch = exec('git branch --show-current', cwd)
              || exec('git rev-parse --short HEAD', cwd);
  const status = exec('git status --porcelain', cwd);

  let added = 0, modified = 0, deleted = 0;
  if (status) {
    for (const line of status.split('\n')) {
      if (!line) continue;
      const xy = line.slice(0, 2);
      const x  = xy[0];
      const y  = xy[1];
      // untracked
      if (xy === '??') { added++; continue; }
      // index changes
      if (x === 'A' || x === 'C') added++;
      if (x === 'M' || x === 'R') modified++;
      if (x === 'D') deleted++;
      // worktree changes (skip if index already counted same type)
      if (y === 'M' && x !== 'M') modified++;
      if (y === 'D' && x !== 'D') deleted++;
    }
  }

  // upstream ahead/behind
  let ahead = 0, behind = 0;
  const counts = exec('git rev-list --left-right --count @{u}...HEAD', cwd);
  if (counts) {
    const parts = counts.split(/\s+/);
    behind = parseInt(parts[0]) || 0;
    ahead  = parseInt(parts[1]) || 0;
  }

  return { branch, added, modified, deleted, ahead, behind };
}

// ── Short cwd ─────────────────────────────────────────────────────────────────
function shortCwd(dir) {
  const home = process.env.HOME || '/';
  if (dir === home) return '~';
  const rel = dir.startsWith(home + '/') ? '~/' + dir.slice(home.length + 1) : dir;
  const parts = rel.split('/');
  // keep last 2 components
  return parts.length > 2 ? parts.slice(-2).join('/') : rel;
}

// ── Format token counts ───────────────────────────────────────────────────────
function fmtK(n) {
  return n >= 1000 ? `${(n / 1000).toFixed(1)}k` : String(n);
}

// ── Main ──────────────────────────────────────────────────────────────────────
let raw = '';
process.stdin.setEncoding('utf8');
process.stdin.on('data', d => { raw += d; });
process.stdin.on('end', () => {
  let input = {};
  try { input = JSON.parse(raw); } catch {}

  const cwd            = input?.workspace?.current_dir || input?.cwd || process.cwd();
  // Kimchi reports the linked worktree the session's commands actually run in, if any.
  const gitCwd         = input?.workspace?.anchor_dir || cwd;
  const modelName      = input?.model?.display_name || input?.model?.id || 'Claude';
  const phase          = input?.phase || 'idle';
  const transcriptPath = input?.transcript_path;

  // Context data — prefer stdin fields, fall back to transcript parsing
  let usedTokens = null;
  let ctxSize    = input?.context_window?.context_window_size || 200000;
  let usedPct    = input?.context_window?.used_percentage ?? null;

  let totalInput  = input?.context_window?.total_input_tokens  ?? null;
  let totalOutput = input?.context_window?.total_output_tokens ?? null;

  const currentUsage = input?.context_window?.current_usage;
  if (currentUsage) {
    usedTokens = (currentUsage.input_tokens                   || 0)
               + (currentUsage.cache_creation_input_tokens    || 0)
               + (currentUsage.cache_read_input_tokens        || 0);
  }

  if ((usedTokens === null || totalInput === null || totalOutput === null) && transcriptPath) {
    const parsed = parseTranscript(transcriptPath);
    if (parsed) {
      if (usedTokens === null)  usedTokens  = parsed.inputTokens + parsed.cacheRead + parsed.cacheWrite;
      if (totalInput  === null) totalInput  = parsed.inputTokens + parsed.cacheRead + parsed.cacheWrite;
      if (totalOutput === null) totalOutput = parsed.outputTokens;
    }
  }

  if (usedPct === null && usedTokens !== null) {
    usedPct = (usedTokens / ctxSize) * 100;
  }

  const git = gitInfo(gitCwd);

  // ── Line 1: model | cwd | git branch | git status ─────────────────────────
  {
    const sep = ` ${c('gray', '|')} `;
    const parts = [];

    // model  nf-dev-terminal nf-fa-terminal
    parts.push(`${c('gray', '⌘')} ${c('dim', modelName)}`);

    // cwd  nf-fa-folder
    parts.push(`${c('gray', '📁')} ${shortCwd(gitCwd)}`);

    if (git) {
      // branch
      let branchStr = `${c('cyan', '⎇')} ${c('cyan', git.branch)}`;
      const upParts = [];
      if (git.ahead  > 0) upParts.push(c('green', `↑${git.ahead}`));
      if (git.behind > 0) upParts.push(c('red',   `↓${git.behind}`));
      if (upParts.length > 0) branchStr += ' ' + upParts.join('');
      parts.push(branchStr);

      // status counts
      const statusParts = [];
      if (git.added    > 0) statusParts.push(c('green',  `+${git.added}`));
      if (git.modified > 0) statusParts.push(c('yellow', `~${git.modified}`));
      if (git.deleted  > 0) statusParts.push(c('red',    `-${git.deleted}`));
      if (statusParts.length > 0) parts.push(statusParts.join(' '));
    }

    // PR from kimchi payload, or fall back to gh directly
    let prInfo = input?.pr;
    let prSource = 'harness';
    if (!prInfo) {
      try {
        const ghOutput = execSync('gh pr view --json number,url', {
          cwd: gitCwd,
          stdio: ['ignore', 'pipe', 'ignore'],
          timeout: 3000,
          env: { ...process.env, GIT_OPTIONAL_LOCKS: '0' },
        }).toString().trim();
        prInfo = JSON.parse(ghOutput);
        prSource = 'script';
      } catch {
        prInfo = undefined;
      }
    }

    if (prInfo?.url) {
      const prNum = `#${prInfo.number}`;
      const linkOpen = `\x1b]8;;${prInfo.url}\x07`;
      const linkClose = '\x1b]8;;\x07';
      parts.push(`${linkOpen}${underline('cyan', prNum)}${linkClose}`);
    } else if (prInfo?.number) {
      parts.push(underline('cyan', `#${prInfo.number}`));
    }

    process.stdout.write(parts.join(sep) + '\n');
  }

  process.stdout.write(' \n'.repeat(LINE_GAP));

  // ── Line 2: progress bar | ctx ─────────────────────────────────────────────
  // Kimchi default style: ████████░░░░░░░ 75k / 200k (75%) ctx
  if (usedPct !== null) {
    const pct = Math.round(usedPct);
    const color = pct > 90 ? 'red' : pct > 70 ? 'yellow' : 'cyan';
    const bar = `${C[color]}${'█'.repeat(Math.max(1, Math.round((pct / 100) * BAR_WIDTH)))}${'░'.repeat(BAR_WIDTH - Math.max(1, Math.round((pct / 100) * BAR_WIDTH)))}${C.reset}`;
    const pctStr = `${C[color]}${pct}%${C.reset}`;
    const used  = usedTokens !== null ? fmtK(usedTokens) : '?';
    const total = fmtK(ctxSize);
    let ioStr = '';
    if (totalInput !== null || totalOutput !== null) {
      const inPart  = totalInput  !== null ? c('cyan',   `↑${fmtK(totalInput)}`)  : '';
      const outPart = totalOutput !== null ? c('yellow', `↓${fmtK(totalOutput)}`) : '';
      ioStr = '  ' + [inPart, outPart].filter(Boolean).join(c('gray', ' / '));
    }
    process.stdout.write(`${bar} ${c('dim', used + ' / ' + total)} ${pctStr} ${c('gray', 'ctx')}${ioStr}\n`);
  } else {
    process.stdout.write(`${c('gray', '░'.repeat(BAR_WIDTH) + '  ? / ' + fmtK(ctxSize) + '  0% ctx')}\n`);
  }
});
