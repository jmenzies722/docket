import { closeSync, fstatSync, openSync, readSync } from 'node:fs';

export type Tail = { last: string; prompt: string; title: string; ask: string; branch: string; entry: string; cwd: string; end: number; pr: string };
/** The end of a file, starting at a whole line. Transcripts can pass 200 MB, so never read them whole. */
export function tailLines(path: string, max = 600_000): string[] {
  const fd = openSync(path, 'r');
  try {
    const size = fstatSync(fd).size, len = Math.min(size, max), buf = Buffer.alloc(len); readSync(fd, buf, 0, len, size - len);
    const lines = buf.toString('utf8').split('\n'); if (len < size) lines.shift(); return lines.filter(Boolean);
  } finally { closeSync(fd); }
}
const text = (c: unknown): string => typeof c === 'string' ? c : Array.isArray(c) ? c.filter((b) => b?.type === 'text').map((b) => b.text).join('\n').trim() : '';
/** What a session last said, and whether it is still waiting on a question it asked. Unknown lines are ignored: the format isn't a promise. */
export function readTail(lines: string[]): Tail {
  const t: Tail = { last: '', prompt: '', title: '', ask: '', branch: '', entry: '', cwd: '', end: 0, pr: '' }; let asking = '';
  for (const l of lines) {
    let d: any; try { d = JSON.parse(l); } catch { continue; }
    if (d.type === 'custom-title' && d.customTitle) t.title = d.customTitle;
    else if (d.type === 'last-prompt' && d.lastPrompt) t.prompt = String(d.lastPrompt);
    else if (d.type === 'pr-link' && d.prUrl) t.pr = String(d.prUrl);
    if (d.isSidechain || (d.type !== 'user' && d.type !== 'assistant')) continue;
    t.end = Date.parse(d.timestamp) || t.end; t.branch = d.gitBranch ?? t.branch; t.entry = d.entrypoint ?? t.entry; t.cwd = d.cwd ?? t.cwd;
    const c = d.message?.content;
    if (d.type === 'assistant') {
      const s = text(c); if (s) t.last = s;
      for (const b of Array.isArray(c) ? c : []) if (b?.type === 'tool_use' && b.name === 'AskUserQuestion') { asking = b.id; t.ask = String(b.input?.questions?.[0]?.question ?? 'It asked you a question.'); }
    } else {
      if (Array.isArray(c) && c.some((b) => b?.type === 'tool_result' && b.tool_use_id === asking)) { asking = ''; t.ask = ''; }
      if (text(c) && !d.isMeta) { asking = ''; t.ask = ''; }
    }
  }
  return t;
}
/** The closing question of a reply, if it ends on one. */
export function closing(s: string): string { const p = s.trim().split(/\n\s*\n/).pop()?.trim() ?? ''; return p.endsWith('?') && p.length < 400 ? p.replace(/\*\*|`/g, '') : ''; }

const STAMP = /"timestamp":"(\d{4}-\d\d-\d\dT[\d:.]+Z)"/;
/** Turn a day of timestamps into stretches of work. A gap longer than `gap` starts a new stretch. */
export function stretches(times: number[], gap = 6 * 60_000): [number, number][] {
  const out: [number, number][] = []; for (const t of times.sort((a, b) => a - b)) { const l = out.at(-1); if (l && t - l[1] <= gap) l[1] = t; else out.push([t, t]); } return out;
}
export const stamps = (lines: string[], since: number): number[] => lines.flatMap((l) => { if (!l.includes('"type":"assistant"') && !l.includes('"type":"user"')) return []; const m = STAMP.exec(l), t = m ? Date.parse(m[1]) : 0; return t >= since ? [t] : []; });
