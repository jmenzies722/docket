import { execFile } from 'node:child_process';
import { join } from 'node:path';

/** Never run a hook, watcher or helper that a project, or an agent's change to it, could have planted. */
const SAFE = ['-c', 'core.hooksPath=/dev/null', '-c', 'core.fsmonitor=false', '-c', 'commit.gpgsign=false', '-c', 'submodule.recurse=false', '-c', 'diff.ignoreSubmodules=all', '-c', 'protocol.ext.allow=never', '-c', 'core.quotePath=false', '-c', 'advice.detachedHead=false'];
export type Out = { ok: boolean; out: string; err: string };
export const run = (cmd: string, args: string[], o: { cwd?: string; env?: Record<string, string>; input?: string; ms?: number } = {}) => new Promise<Out>((done) => {
  const p = execFile(cmd, args, { cwd: o.cwd, env: { ...process.env, GIT_TERMINAL_PROMPT: '0', GIT_LFS_SKIP_SMUDGE: '1', LC_ALL: 'C', ...o.env }, timeout: o.ms ?? 60_000, maxBuffer: 64e6 }, (e, out, err) => done({ ok: !e, out, err: err || (e ? e.message : '') }));
  p.stdin?.on('error', () => {}); p.stdin?.end(o.input ?? '');
});
const must = async (r: Promise<Out>) => { const v = await r; if (!v.ok) throw new Error(v.err.trim().slice(0, 500)); return v.out.trim(); };
/** git inside one of your own projects. */
export const git = (repo: string, ...a: string[]) => run('git', [...SAFE, '-C', repo, ...a]);
export const gitMust = (repo: string, ...a: string[]) => must(git(repo, ...a));

/**
 * An agent's own copy of a project. Its files are in work/, and git's own data is in git/, out of the agent's reach:
 * nothing it writes can change what git does when Docket looks at the result.
 */
export class Copy {
  dir: string; work: string; #git: string;
  constructor(dir: string) { this.dir = dir; this.work = join(dir, 'work'); this.#git = join(dir, 'git'); }
  get gitDir() { return this.#git; }
  #run = (a: string[], o: Parameters<typeof run>[2] = {}) => run('git', [...SAFE, `--git-dir=${this.#git}`, `--work-tree=${this.work}`, ...a], { cwd: this.dir, ...o });
  git = (...a: string[]) => must(this.#run(a));
  /** The copy starts from what's committed, never from unsaved changes. */
  async make(repo: string, from: { ref: string } | { url: string; branch: string }): Promise<string> {
    await must(run('git', [...SAFE, 'clone', '-q', '--no-hardlinks', '--no-checkout', '--no-tags', `--separate-git-dir=${this.#git}`, repo, this.work], { ms: 180_000 })); await this.git('remote', 'remove', 'origin');
    if ('url' in from) await must(this.#run(['fetch', '-q', '--no-tags', from.url, from.branch], { ms: 180_000 })); const base = await this.git('rev-parse', '--verify', ('url' in from ? 'FETCH_HEAD' : from.ref) + '^{commit}');
    await this.git('checkout', '-q', '--detach', base); return base;
  }
  /** Everything in the copy right now, as one fingerprint. */
  async tree(): Promise<string> {
    await this.git('add', '-A'); const inner = (await this.git('diff', '--cached', '--ignore-submodules=none', '--raw', '--no-renames', '-z', 'HEAD')).split('\0');
    for (let i = 0; i + 1 < inner.length; i += 2) if (/^:\d+ 160000 /.test(inner[i])) await this.git('rm', '-q', '--cached', '-f', '--', inner[i + 1]);
    return this.git('write-tree');
  }
  diff = (base: string, tree: string, ...a: string[]) => must(this.#run(['diff', '--no-color', '--no-ext-diff', '--no-textconv', '--no-renames', ...a, base, tree]));
  async commit(tree: string, base: string, message: string, who: { name: string; email: string }): Promise<string> {
    const env = { GIT_AUTHOR_NAME: who.name, GIT_AUTHOR_EMAIL: who.email, GIT_COMMITTER_NAME: who.name, GIT_COMMITTER_EMAIL: who.email }; return must(this.#run(['commit-tree', tree, '-p', base, '-F', '-'], { env, input: message }));
  }
  push = (url: string, sha: string, branch: string) => this.#run(['push', '-q', url, `${sha}:refs/heads/${branch}`], { ms: 180_000 });
  /** Bring in what changed in your project since the copy was made. Returns the files where both sides changed the same lines. */
  async catchUp(repo: string, branch: string, base: string, who: { name: string; email: string }): Promise<{ base: string; clash: string[] }> {
    const now = await gitMust(repo, 'rev-parse', '--verify', `refs/heads/${branch}^{commit}`); if (now === base) return { base, clash: [] };
    const mine = await this.commit(await this.tree(), base, 'Work so far', who); await this.git('fetch', '-q', '--no-tags', repo, `refs/heads/${branch}`); await this.git('update-ref', '--no-deref', 'HEAD', mine);
    await this.#run(['-c', `user.name=${who.name}`, '-c', `user.email=${who.email}`, 'merge', '--no-ff', '--no-commit', '-q', now]);
    const clash = (await this.git('diff', '--name-only', '--diff-filter=U', '-z')).split('\0').filter(Boolean); await this.git('add', '-A'); await this.git('update-ref', '--no-deref', 'HEAD', now);
    await this.#run(['update-ref', '-d', 'MERGE_HEAD']); return { base: now, clash };
  }
}
