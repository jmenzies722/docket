import { execFile } from 'node:child_process';
import { CONFIG } from './config.ts';
import type { Item, Link } from './types.ts';

export type Pull = { repo: string; title: string; url: string; draft: boolean; conflict: boolean; failing: boolean; tested: boolean; pending: boolean; changes: boolean; at: number };
const Q = `{search(query:"is:pr is:open author:@me archived:false",type:ISSUE,first:60){nodes{...on PullRequest{title url isDraft updatedAt mergeable reviewDecision repository{nameWithOwner} commits(last:1){nodes{commit{statusCheckRollup{state}}}}}}}}`;
export const pulls = (): Promise<Pull[] | null> => new Promise((done) => {
  if (!CONFIG.github) return done(null);
  execFile('gh', ['api', 'graphql', '-f', 'query=' + Q], { timeout: 20_000, maxBuffer: 8e6 }, (e, out) => {
    if (e) return done(null);
    try {
      done(JSON.parse(out).data.search.nodes.filter((p: any) => p?.url && !CONFIG.never.test(p.repository.nameWithOwner)).map((p: any) => {
        const c = p.commits.nodes[0]?.commit.statusCheckRollup?.state;
        return { repo: p.repository.nameWithOwner.split('/')[1], title: p.title, url: p.url, draft: p.isDraft, conflict: p.mergeable === 'CONFLICTING', failing: c === 'FAILURE' || c === 'ERROR', tested: !!c, pending: c === 'PENDING' || c === 'EXPECTED', changes: p.reviewDecision === 'CHANGES_REQUESTED', at: Date.parse(p.updatedAt) };
      }));
    } catch { done(null); }
  });
});
export const verdict = (p: Pull) => p.conflict ? 'Conflicts with newer changes' : p.failing ? 'A check failed' : p.changes ? 'Changes requested' : p.draft ? 'Draft' : p.pending ? 'Checks running' : p.tested ? 'Checks passed' : 'No checks ran';
const n = (k: number, w: string) => `${k} ${w}${k === 1 ? '' : 's'}`;
/** Nineteen pull requests would bury the list, so each project gets one row, and the old ones share one. */
export function pullItems(all: Pull[], now: number, projectOf: (repo: string) => string, cleared: (key: string) => number): Item[] {
  const old = all.filter((p) => now - p.at > 30 * 86_400_000), by = Map.groupBy(all.filter((p) => !old.includes(p)), (p) => p.repo), out: Item[] = [];
  const link = (p: Pull): Link => ({ label: p.title, note: verdict(p), url: p.url, bad: p.conflict || p.failing || p.changes });
  for (const [repo, ps] of by) {
    ps.sort((a, b) => b.at - a.at); const bad = ps.filter((p) => link(p).bad).length, ready = ps.filter((p) => /^(Checks passed|No checks ran)$/.test(verdict(p))).length, at = ps[0].at, key = 'prs:' + repo;
    if (cleared(key) >= at) continue; const why = [ready && `${ready} ready to review`, bad && `${bad} need${bad === 1 ? 's' : ''} fixing`].filter(Boolean).join(', ');
    out.push({ key, kind: 'pr', group: ready || bad ? 'need' : 'next', title: ps.length === 1 ? ps[0].title : `${n(ps.length, 'open pull request')}`, project: projectOf(repo), why: ps.length > 1 ? why : ready ? (ps[0].tested ? 'Ready to review' : 'Ready to review, no checks ran') : verdict(ps[0]), at, links: ps.map(link) });
  }
  if (old.length) { old.sort((a, b) => a.at - b.at); const key = 'prs:old', at = Math.max(...old.map((p) => p.at));
    if (cleared(key) < at) out.push({ key, kind: 'pr', group: 'next', title: `Finish or close ${n(old.length, 'old pull request')}`, project: '', why: `Oldest from ${new Date(old[0].at).toLocaleDateString('en-US', { month: 'long', day: 'numeric' })}`, at: old[0].at, links: old.map((p) => ({ ...link(p), note: `${p.repo}, ${verdict(p).toLowerCase()}` })) }); }
  return out;
}
