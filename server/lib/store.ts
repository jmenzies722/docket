import { mkdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs';
import { randomBytes } from 'node:crypto';
import { join } from 'node:path';

import type { Block, Change, Check, Did, JobView, Lands, Pick, Plan, Prep, Step } from './types.ts';
import type { Said } from './talk.ts';
import type { Every } from './when.ts';

/** One task an agent is doing. The copy of the project it works in is data/work/<task id>. */
export type Job = {
  state: JobView['state']; session: string; begun: boolean; lands: Lands; branch: string; url: string; repo: string; base: string; login: string; queued: number; turns: [number, number][]; pid?: number;
  /** What to tell the agent when its turn comes. */ say: string; plan: string[]; steps: string[]; /** Everything it did, oldest first. Work from before Docket kept this has none. */ log?: Did[]; ran: { command: string; ok: boolean; at: number; output: string }[];
  summary: string; ask: string; options: string[]; why: string; checks: Check[]; files: Change[]; careful: string[]; tree: string; unsaved: number;
  desk?: boolean; /** Docket started it by itself. */ auto?: boolean;
  kept?: { how: Lands; before: string; after: string; url?: string };
};
export type Task = { id: string; text: string; project: string; created: number; done?: number; startedAt?: number; session?: string; job?: Job; from?: 'session'; /** Set when you marked its Linear issue done: the state it was in before. */ finished?: { id: string; stateId: string; already: boolean }; /** The Linear issue it came from, and what that said. */ issue?: { id: string; name: string; url: string; about: string };
  due?: number; every?: Every; area?: string; goal?: string; who?: 'you' | 'claude'; check?: string; proof?: string; ask?: boolean; /** When you planned to do it. The date it's really due stays in `due`. */ slot?: number; /** One finished round of a repeating task, and when that round was due. */ of?: string; /** Where a repeating task really belongs, while it's put off. */ anchor?: number; /** A Claude session picked it up. */ claimed?: number; /** What Claude got ready, how often it slipped a day, and how many sittings you've put in without finishing it. */ prep?: Prep; slips?: number; parts?: number; /** The email it came from: a line about it, never the email itself. `at` is when they last wrote. */ mail?: { id: string; from: string; subject: string; url: string; at: number; want: string }; /** What it gets you ready for on your calendar. */ cal?: { id: string; title: string; from: number } };
export type Goal = { id: string; text: string; title: string; area: string; by?: number; created: number; done?: number; state: 'planning' | 'review' | 'on' | 'stuck'; why?: string; note: string; draft: Step[]; /** What you said about the plan. */ said: string[]; measure?: { what: string; start: number; target: number }; log: { at: number; n: number }[] };
/** Something you deleted, kept for 30 days so it can come back. An agent's work on it isn't kept. */
export type Gone = { key: string; title: string; at: number; work: boolean; goal?: Goal; tasks: Task[] };
/** `linear` remembers the state an issue was in, so undo can put it back. */
export type Cleared = { at: number; title: string; project: string; linear?: { id: string; stateId: string } };
export type Data = { /** The last of what you and Docket said. */ talk?: Said[]; gone: Gone[]; goals: Goal[]; /** Let Claude start its own tasks. Off until you turn it on. */ auto: boolean; started: number[]; /** Today's plan, and the time set aside. The calendar itself is never saved here. */ plan?: Plan; blocks: Block[]; mornings: boolean; hours: string; /** Today's three, and when the evening check-in opens (0 is never). `days` is how each of the last 90 went. */ loop?: { day: string; picks: Pick[]; seen: string[]; closed?: number; /** How many things Claude got ready today without being asked. */ early?: number }; days: Record<string, { did: number; of: number; closed: boolean }>; evening: number; tasks: Task[]; cleared: Record<string, Cleared>; lands: Record<string, Lands>; phone: { on: boolean; keys: { name: string; hash: string; at: number }[] }; /** `seen`: the newest message of each email that has been on the list, so a finished one doesn't come back. */ mail: { on: boolean; at: number; /** The address it reads, as Gmail gives it. */ me?: string; seen: Record<string, number> } };
/** One small file, written whole and swapped in, so a crash can never leave half a list. */
export class Store {
  data: Data; dir: string; #file: string;
  constructor(dir: string) {
    this.dir = dir; mkdirSync(dir, { recursive: true, mode: 0o700 }); this.#file = join(dir, 'docket.json');
    let raw: string | null = null; try { raw = readFileSync(this.#file, 'utf8'); } catch (e: any) { if (e.code !== 'ENOENT') throw e; }
    // A file that won't parse must stop the app, not be replaced by an empty list.
    this.data = { gone: [], goals: [], auto: false, started: [], blocks: [], mornings: false, hours: '', days: {}, evening: 20, tasks: [], cleared: {}, lands: {}, phone: { on: false, keys: [] }, mail: { on: false, at: 0, seen: {} }, ...(raw ? JSON.parse(raw) : {}) };
  }
  save() { const t = this.#file + '.new'; writeFileSync(t, JSON.stringify(this.data, null, 1), { mode: 0o600 }); renameSync(t, this.#file); }
  add(text: string, project: string, now = Date.now()): Task { const t = { id: randomBytes(5).toString('hex'), text, project, created: now }; this.data.tasks.push(t); this.save(); return t; }
  /** Take tasks off the list, and the goal they belong to when there is one, but keep them for 30 days. */
  toss(key: string, title: string, tasks: Task[], goal?: Goal, now = Date.now()) {
    const d = this.data; d.gone = [{ key, title, at: now, work: tasks.some((t) => t.job), goal, tasks: tasks.map(({ job, slot, claimed, ...t }) => t) }, ...d.gone.filter((g) => g.key !== key && now - g.at < 30 * 86_400_000)].slice(0, 200);
    d.tasks = d.tasks.filter((t) => !tasks.includes(t)); if (goal) d.goals = d.goals.filter((g) => g !== goal);
  }
  /** Put back something that was deleted, the way it was. */
  back(key: string): Gone | undefined {
    const d = this.data, g = d.gone.find((g) => g.key === key); if (!g) return; d.gone = d.gone.filter((x) => x !== g);
    if (g.goal && !d.goals.some((x) => x.id === g.goal!.id)) { if (g.goal.state === 'planning') Object.assign(g.goal, g.goal.draft.length ? { state: 'review' } : { state: 'stuck', why: 'It was deleted before the plan was ready' }); d.goals.push(g.goal); }
    for (const t of g.tasks) if (!this.task(t.id)) { if (t.goal && !d.goals.some((x) => x.id === t.goal)) delete t.goal; d.tasks.push(t); } this.save(); return g;
  }
  task(id: string) { return this.data.tasks.find((t) => t.id === id); }
  clear(key: string, c: Cleared) { this.data.cleared[key] = c; for (const [k, v] of Object.entries(this.data.cleared)) if (c.at - v.at > 60 * 86_400_000) delete this.data.cleared[k]; this.save(); }
}
