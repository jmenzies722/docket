import { readFileSync, statSync } from 'node:fs';
import { basename, dirname, join, resolve, sep } from 'node:path';
import type { Project } from './types.ts';

const HUES = ['#8b99ff', '#f59ab5', '#6cc9a0', '#f2a666', '#c3a0f7', '#6fc3dc', '#d9c36a', '#e58f8f'];
const known = new Map<string, string>();
/** The project a folder belongs to. A worktree counts as the repo it came from; anything outside your code folders is no project. */
export function projectAt(cwd: string, roots: string[]): string {
  const root = roots.find((r) => cwd.startsWith(r + sep)); if (!root) return '';
  const hit = known.get(cwd); if (hit !== undefined) return hit;
  let p = cwd, name = cwd.slice(root.length + 1).split(sep)[0];
  while (p.length > root.length) {
    try { const g = join(p, '.git'); if (statSync(g).isFile()) { const m = /gitdir:\s*(.+)/.exec(readFileSync(g, 'utf8')); const main = m && resolve(p, m[1].trim()).split(`${sep}.git${sep}`)[0]; if (main) name = basename(main); } else name = basename(p); break; } catch { p = dirname(p); }
  }
  known.set(cwd, name); return name;
}
export const paint = (names: { name: string; path: string | null }[]): Project[] => [...names].sort((a, b) => a.name.localeCompare(b.name)).map((p, i) => ({ ...p, color: HUES[i % HUES.length] }));
const flat = (s: string) => s.toLowerCase().replace(/[^a-z0-9]/g, '');
/** "#ember fix the crash" names a project outright; "fix the ember crash" is a good guess. Longest name wins, so atlas-ops beats atlas. */
export function split(text: string, names: string[]): { text: string; project: string } {
  const by = [...names].sort((a, b) => b.length - a.length), tag = /(?:^|\s)#([\w.-]+)/.exec(text);
  if (tag) { const want = flat(tag[1]), p = by.find((n) => flat(n) === want) ?? by.filter((n) => flat(n).startsWith(want)).at(-1); if (p) return { text: text.replace(tag[0], ' ').replace(/\s+/g, ' ').trim(), project: p }; }
  return { text: text.trim(), project: by.find((n) => new RegExp(`(^|[^\\w-])${n.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}($|[^\\w-])`, 'i').test(text)) ?? '' };
}
