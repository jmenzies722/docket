import { execFile } from 'node:child_process';
import { existsSync, readdirSync, statSync } from 'node:fs';
import { basename, join } from 'node:path';
import { CONFIG } from './config.ts';
import type { Item } from './types.ts';

export type Repo = { name: string; path: string; remote: boolean; dirty: number; branch: string; main: string; github: string };
const git = (cwd: string, ...a: string[]) => new Promise<string>((ok) => execFile('git', ['--no-optional-locks', '-C', cwd, ...a], { timeout: 8000, maxBuffer: 4e6 }, (e, o) => ok(e ? '' : o)));
/** The branch you're on, the project's main branch, and its GitHub address if it has one. */
export async function where(path: string) {
  const [branch, head, url] = await Promise.all([git(path, 'branch', '--show-current'), git(path, 'symbolic-ref', '--short', 'refs/remotes/origin/HEAD'), git(path, 'config', '--get', 'remote.origin.url')]);
  return { branch: branch.trim(), main: head.trim().replace(/^origin\//, '') || 'main', github: /github\.com[:/]/.test(url) ? url.trim() : '' };
}
/** Main checkouts only: a worktree's .git is a file, and it belongs to its main repo. */
export async function repos(): Promise<Repo[]> {
  const found = CONFIG.roots.flatMap((r) => { try { return readdirSync(r).map((n) => join(r, n)); } catch { return []; } }).filter((p) => !CONFIG.never.test(p) && existsSync(join(p, '.git')) && statSync(join(p, '.git')).isDirectory());
  return Promise.all(found.map(async (path) => ({ path, name: basename(path), remote: !!(await git(path, 'remote')).trim(), dirty: (await git(path, 'status', '--porcelain')).split('\n').filter(Boolean).length, ...(await where(path)) })));
}
export function backupItems(all: Repo[], cleared: (key: string) => number, now: number): Item[] {
  const bad = all.filter((r) => !r.remote).sort((a, b) => b.dirty - a.dirty); if (!bad.length || cleared('safe:repos') > now - 7 * 86_400_000) return [];
  return [{ key: 'safe:repos', kind: 'backup', group: 'next', project: bad.length === 1 ? bad[0].name : '', at: 0, title: bad.length === 1 ? `Back up ${bad[0].name}` : `Back up ${bad.length} projects`, why: bad.length === 1 ? 'It exists only on this Mac' : 'They exist only on this Mac',
    links: bad.map((r) => ({ label: r.name, note: r.dirty ? `No copy anywhere else, ${r.dirty} unsaved change${r.dirty === 1 ? '' : 's'}` : 'No copy anywhere else', url: '', bad: r.dirty > 0 })) }];
}
