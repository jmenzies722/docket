import { execFile } from 'node:child_process';
import { existsSync, lstatSync, mkdirSync, readFileSync, readlinkSync, symlinkSync, unlinkSync } from 'node:fs';
import { homedir } from 'node:os';
import { delimiter, join } from 'node:path';
import { CONFIG } from './config.ts';
import { Oops } from './crew.ts';

const HERE = join(import.meta.dirname, '..', 'bin'), MCP = join(HERE, 'mcp'), TODO = join(HERE, 'todo'), main = (login: string) => login === join(homedir(), '.claude');
const file = (login: string) => main(login) ? join(homedir(), '.claude.json') : join(login, '.claude.json');
/** The node on your PATH, not the version folder behind it, so a node update doesn't break the link. */
const node = () => (process.env.PATH ?? '').split(delimiter).map((d) => join(d, 'node')).find((p) => p.startsWith('/') && existsSync(p)) ?? process.execPath;
const claude = (login: string, ...a: string[]) => new Promise<boolean>((ok) => { const env: Record<string, string | undefined> = { ...process.env, CLAUDE_CONFIG_DIR: login }; if (main(login)) delete env.CLAUDE_CONFIG_DIR; execFile('claude', a, { env: env as any, timeout: 20_000, cwd: homedir() }, (e) => ok(!e)); });

/** Whether your Claude Code sessions can reach the list. "old" means they point at a Docket that has moved. */
export function sessionsLinked(): 'on' | 'old' | 'off' {
  const at = CONFIG.logins.filter((l) => existsSync(l)).map((l) => { try { return JSON.parse(readFileSync(file(l), 'utf8')).mcpServers?.docket?.args?.[0] as string | undefined; } catch { return undefined; } });
  return at.length && at.every((p) => p === MCP) ? 'on' : at.some(Boolean) ? 'old' : 'off';
}
export async function linkSessions(on: boolean) {
  const all = CONFIG.logins.filter((l) => existsSync(l)); let ok = true;
  for (const l of all) { await claude(l, 'mcp', 'remove', '--scope', 'user', 'docket'); if (on) ok = await claude(l, 'mcp', 'add', '--scope', 'user', 'docket', '--', node(), MCP) && ok; }
  if (!ok) throw new Oops("Claude Code didn't take it. Open it once, then try again.");
}
const link = () => join(CONFIG.bin, 'todo');
export function todoLinked(): 'on' | 'old' | 'off' { try { return lstatSync(link()).isSymbolicLink() ? readlinkSync(link()) === TODO ? 'on' : 'old' : 'old'; } catch { return 'off'; } }
export function linkTodo(on: boolean) {
  const is = todoLinked(), ours = is !== 'off' && lstatSync(link()).isSymbolicLink() && /\/(docket|server)\/bin\/todo$/.test(readlinkSync(link()));
  // Never take over a todo command that isn't Docket's.
  if (is !== 'off' && !ours) throw new Oops(`You already have a todo command at ${link()}, so Docket left it alone.`); if (is !== 'off') unlinkSync(link()); if (on) { mkdirSync(CONFIG.bin, { recursive: true }); symlinkSync(TODO, link()); }
}
