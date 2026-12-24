import { execFile } from 'node:child_process';
import { existsSync, readFileSync, readdirSync, statSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { CONFIG } from './config.ts';
import { closing, readTail, stamps, stretches, tailLines, type Tail } from './transcript.ts';
import type { Item, Run } from './types.ts';

const DAY = 86_400_000;
export type Live = { sessionId?: string; cwd?: string; name?: string; status?: string; state?: string; waitingFor?: string; kind?: string; startedAt?: number };
export type Saved = { id: string; cli: string; cwd: string; title: string; archived: boolean; active: number; edge: number; seen: number; open: boolean; created: number };
type File = { path: string; at: number };

export const live = (login: string): Promise<Live[] | null> => new Promise((done) => {
  if (!existsSync(login)) return done([]);
  const env = { ...process.env, CLAUDE_CONFIG_DIR: login }; if (login === join(homedir(), '.claude')) delete (env as any).CLAUDE_CONFIG_DIR;
  execFile('claude', ['agents', '--json'], { env, timeout: 8000, maxBuffer: 4e6 }, (e, out) => { if (e) return done(null); try { done(JSON.parse(out)); } catch { done(null); } });
});

const jsons = new Map<string, { m: number; v: any }>();
const readJson = (p: string) => { try { const m = statSync(p).mtimeMs, h = jsons.get(p); if (h?.m === m) return h.v; const v = JSON.parse(readFileSync(p, 'utf8')); jsons.set(p, { m, v }); return v; } catch { return null; } };
const dirs = (p: string) => { try { return readdirSync(p, { withFileTypes: true }).filter((d) => d.isDirectory()).map((d) => join(p, d.name)); } catch { return []; } };
/** Sessions the Claude app keeps: titles, folders, what's archived, and when you last looked. */
export function saved(root = CONFIG.desktop): Saved[] {
  return dirs(root).flatMap(dirs).flatMap((org) => {
    let names: string[] = []; try { names = readdirSync(org).filter((n) => /^local_.*\.json$/.test(n)); } catch { return []; }
    const all = names.map((n) => readJson(join(org, n))).filter((d) => d?.sessionId && d.cliSessionId);
    if (all.some((d) => CONFIG.never.test(`${d.cwd} ${d.originCwd} ${d.title}`))) return [];
    return all.map((d) => ({ id: d.sessionId, cli: d.cliSessionId, cwd: d.originCwd ?? d.cwd ?? '', title: d.title ?? '', archived: !!d.isArchived, active: d.lastActivityAt ?? 0, edge: d.lastTurnEdgeAt ?? d.lastActivityAt ?? 0, seen: d.lastFocusedAt ?? 0, open: !!d.turnOpenAt, created: d.createdAt ?? 0 }));
  });
}
/** Ids of sessions that belong to a login or folder we never read, so they can't come back in through another door. */
export function banned(root = CONFIG.desktop): Set<string> {
  const ok = new Set(saved(root).map((s) => s.cli)), out = new Set<string>();
  for (const org of dirs(root).flatMap(dirs)) { let n: string[] = []; try { n = readdirSync(org); } catch { continue; } for (const f of n) if (/^local_.*\.json$/.test(f)) { const d = readJson(join(org, f)); if (d?.cliSessionId && !ok.has(d.cliSessionId)) out.add(d.cliSessionId); } }
  return out;
}
function transcripts(since: number): Map<string, File> {
  const out = new Map<string, File>();
  for (const l of CONFIG.logins) for (const d of dirs(join(l, 'projects'))) {
    if (CONFIG.never.test(d.slice(l.length))) continue; let names: string[] = []; try { names = readdirSync(d); } catch { continue; }
    for (const n of names) if (n.endsWith('.jsonl')) { const p = join(d, n); try { const at = statSync(p).mtimeMs; if (at >= since) { const id = n.slice(0, -6), had = out.get(id); if (!had || had.at < at) out.set(id, { path: p, at }); } } catch { /* it moved */ } }
  }
  return out;
}
const tails = new Map<string, { at: number; t: Tail; lines: number; runs: number[] }>();
function tail(f: File, dayStart: number) {
  const h = tails.get(f.path); if (h && h.at === f.at && h.lines === dayStart) return h;
  // The first look goes back further, so today's bar is whole; after that only the end is new.
  const fresh = !h || h.lines !== dayStart, lines = tailLines(f.path, fresh && f.at >= dayStart ? 40_000_000 : 1_500_000), t = readTail(lines.slice(-900));
  const seen = stamps(lines, dayStart), runs = fresh ? seen : [...new Set([...h!.runs, ...seen])], v = { at: f.at, t: { ...t, title: t.title || h?.t.title || '', last: t.last || h?.t.last || '', prompt: t.prompt || h?.t.prompt || '' }, lines: dayStart, runs };
  tails.set(f.path, v); return v;
}
const plain = (s: string) => s.replace(/<[^>]+>/g, ' ').replace(/\s+/g, ' ').trim();
export const short = (s: string, n = 90) => { const p = plain(s); return p.length > n ? p.slice(0, p.lastIndexOf(' ', n) > 40 ? p.lastIndexOf(' ', n) : n) + '…' : p; };

export type Judged = Pick<Item, 'group' | 'why' | 'ask'> | null;
/** Does this session need you? The one decision the whole list rests on, so it is a plain function with its own tests. */
export function judge(s: { busy: boolean; waiting: string; ask: string; last: string; ended: number; seen: number; broken: boolean; now: number }): Judged {
  if (s.now - s.ended > 14 * DAY && !s.busy) return null;
  if (s.waiting) return { group: 'need', why: 'Waiting for your OK', ask: s.ask };
  if (s.ask) return { group: 'need', why: 'Has a question', ask: s.ask };
  if (s.busy) return { group: 'work', why: '' };
  const q = closing(s.last); if (s.broken && s.now - s.ended < 3 * DAY) return { group: 'need', why: 'Stopped halfway', ask: q };
  if (s.ended > s.seen + 2000) return { group: 'need', why: q ? 'Finished, with a question' : 'Finished, not opened yet', ask: q };
  return q && s.now - s.ended < 5 * DAY ? { group: 'need', why: 'Waiting for your answer', ask: q } : null;
}

export type Found = { items: Item[]; runs: Run[]; ok: boolean; prompts: Map<string, { prompt: string; created: number }> };
export async function sessions(now: number, dayStart: number, projectOf: (cwd: string) => string, cleared: (key: string) => number): Promise<Found> {
  const lists = await Promise.all(CONFIG.logins.map(live)), on = new Map(lists.flatMap((l) => l ?? []).filter((l) => l.sessionId && !CONFIG.never.test(`${l.cwd} ${l.name}`)).map((l) => [l.sessionId!, l]));
  const files = transcripts(now - 15 * DAY), app = new Map(saved().map((s) => [s.cli, s])), no = banned(), items: Item[] = [], runs: Run[] = [], prompts: Found['prompts'] = new Map();
  for (const id of new Set([...on.keys(), ...app.keys(), ...files.keys()])) {
    const l = on.get(id), s = app.get(id), f = files.get(id); if (no.has(id) || s?.archived || (!l && !f)) continue;
    if (!l && !s && f!.at < now - 3 * DAY) continue; const h = f && tail(f, dayStart), t = h?.t;
    // Sessions the app doesn't list are scripts and helpers; keep only ones typed in a terminal or sent to the background.
    if (!s && t?.entry !== 'cli' && l?.kind !== 'background') continue;
    const cwd = s?.cwd || l?.cwd || t?.cwd || ''; if (CONFIG.never.test(`${cwd} ${t?.title ?? ''} ${s?.title ?? ''}`)) continue;
    const key = 'claude:' + id, busy = l?.status === 'busy' || l?.state === 'working' || l?.state === 'running', waiting = l?.status === 'waiting' || l?.state === 'blocked' ? l.waitingFor || 'yes' : '';
    const ended = Math.max(s?.edge ?? 0, t?.end ?? 0, l && !f ? l.startedAt ?? 0 : 0), title = s?.title || t?.title || l?.name || short(t?.prompt ?? '') || 'Untitled session';
    let j = judge({ busy, waiting, ask: t?.ask ?? '', last: t?.last ?? '', ended, seen: s ? s.seen : 0, broken: !l && !!s?.open, now });
    if (j?.group === 'need' && cleared(key) >= ended) j = null;
    if (t) prompts.set(key, { prompt: t.prompt, created: s?.created ?? 0 });
    if (j) items.push({ key, kind: 'session', title, project: projectOf(cwd), at: ended, quote: t?.last.slice(0, 6000), branch: t?.branch && t.branch !== 'HEAD' ? t.branch : undefined, links: t?.pr ? [{ label: 'Pull request', note: t.pr.split('/').slice(3, 5).join('/'), url: t.pr }] : undefined, note: short(t?.prompt ?? '', 240), session: s?.id ?? '', ...j });
    const st = h ? stretches([...h.runs]) : []; st.forEach(([from, to], i) => { const end = i === st.length - 1; runs.push({ key, from, to: end && busy ? now : to, title, state: end && busy ? 'live' : end && j?.group === 'need' ? 'need' : 'quiet' }); });
  }
  return { items, runs, ok: lists.some((l) => l !== null), prompts };
}
