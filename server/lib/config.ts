import { readFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { basename, join, sep } from 'node:path';

type Folder = { folder: string; login?: string };
type Yours = { projects?: Folder[]; logins?: string[]; login?: string; never?: string[] };
const env = process.env, home = homedir(), full = (p: string) => (p === '~' || p.startsWith('~/') ? join(home, p.slice(1)) : p), list = (v?: string) => v?.split(':').filter(Boolean);
/** Outside Docket's own folder, so an update or a move never touches your list. */
const data = env.DOCKET_DATA ?? join(home, 'Library/Application Support/Docket');

/** Your folders, logins and what to leave out. A broken file stops Docket: guessing could read something you meant to keep out. */
function yours(): Yours {
  const at = join(data, 'config.json'); let text: string; try { text = readFileSync(at, 'utf8'); } catch (e: any) { if (e.code === 'ENOENT') return {}; throw e; }
  let c: any; try { c = JSON.parse(text); } catch { throw new Error(`${at} isn't valid JSON, so Docket didn't start.`); }
  const words = (v: any) => v === undefined || (Array.isArray(v) && v.every((x) => typeof x === 'string' && x.trim()));
  if (!c || typeof c !== 'object' || Array.isArray(c) || !words(c.never) || !words(c.logins) || (c.login !== undefined && typeof c.login !== 'string') || !(c.projects === undefined || (Array.isArray(c.projects) && c.projects.every((p: any) => typeof p?.folder === 'string' && (p.login === undefined || typeof p.login === 'string'))))) throw new Error(`Something in ${at} isn't what Docket expects, so it didn't start. See config.example.json.`);
  return c;
}
const mine = yours(), folders = (mine.projects ?? ['~/Code', '~/Projects', '~/Developer'].map((folder): Folder => ({ folder }))).map((p) => ({ at: full(p.folder).replace(/\/+$/, ''), login: p.login && full(p.login) }));
const logins = list(env.DOCKET_LOGINS) ?? (mine.logins ?? ['~/.claude']).map(full), skip = (list(env.DOCKET_NEVER) ?? mine.never ?? []).map((w) => w.trim());
const known = (l?: string) => (l && logins.includes(l) ? l : undefined), plain = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

export const CONFIG = {
  port: Number(env.DOCKET_PORT ?? 4400),
  data,
  /** Claude Code logins to watch. One that isn't listed is never read. */
  logins,
  desktop: env.DOCKET_DESKTOP ?? join(home, 'Library/Application Support/Claude/claude-code-sessions'),
  roots: list(env.DOCKET_ROOTS) ?? folders.map((f) => f.at),
  /** Anything whose folder or title has one of these words is never read into the list. A login that has ever held one is skipped whole. */
  skip,
  never: skip.length ? new RegExp(skip.map(plain).join('|'), 'i') : /(?!)/,
  github: env.DOCKET_GITHUB !== 'off',
  linear: env.DOCKET_LINEAR_URL ?? 'https://api.linear.app/graphql',
  /** Where the todo command goes when you turn it on. */
  bin: env.DOCKET_BIN ?? join(home, '.local/bin'),
  /** At most this many agents at once, and this long for each go. */
  agents: Number(env.DOCKET_AGENTS ?? 3),
  minutes: Number(env.DOCKET_MINUTES ?? 30),
  /** With "Let Claude start tasks" on: this many a day, and none while this many wait for your review. */
  starts: 6, waiting: 3,
  /** Work outside a project: the login of the folder it names, else the one you picked, else the first. */
  loginForWords: (text: string) => known(folders.find((f) => f.login && text.toLowerCase().includes(basename(f.at).toLowerCase()))?.login) ?? known(mine.login && full(mine.login)) ?? logins[0],
  loginFor: (path: string) => known(folders.find((f) => path.startsWith(f.at + sep))?.login) ?? logins[0],
};
