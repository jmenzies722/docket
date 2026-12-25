import type { Every } from './when.ts';

export type Group = 'need' | 'work' | 'next' | 'done';
export type Link = { label: string; note: string; url: string; bad?: boolean };
/** Where approved work goes: a branch on this Mac, or a new pull request. */
export type Lands = 'local' | 'pr';
/** ran: Docket saw this command pass after the last change. said: only the agent's word. */
/** ran: Docket saw it pass. stale: it passed, then files changed. seen: Docket saw it run, but the exit code can't say if it passed. failed: Docket saw it fail, or it ran and the agent says it failed. open: the agent says it isn't done, or couldn't be checked. said: only the agent's word. */
export type Check = { what: string; command: string; proof: 'ran' | 'stale' | 'seen' | 'failed' | 'open' | 'said'; output?: string };
export type Change = { path: string; add: number; del: number; how: 'new' | 'gone' | 'changed' };
/** One thing an agent did, in plain words. `ok` is set on a check once it ends. `you` is something you told it. */
export type Did = { at: number; text: string; kind: 'look' | 'make' | 'check' | 'you'; ok?: boolean };
/** Where the work is. `yours`: it's waiting for you, whatever the reason. */
export type Stage = 'line' | 'look' | 'make' | 'check' | 'yours';
/** What Docket itself can say about finished work, apart from what the agent says. */
export type Verdict = { tone: 'good' | 'read' | 'look' | 'bad'; text: string };
export type JobView = {
  stage: Stage; log: Did[]; /** Time it worked in goes that have ended, in ms. */ worked: number; /** Its place in line, from 1. */ place?: number; /** The longest one go can last, in minutes. */ limit: number; verdict?: Verdict;
  state: 'waiting' | 'working' | 'question' | 'review' | 'stuck' | 'kept'; lands: Lands; branch: string; since: number; plan: string[]; steps: string[];
  summary: string; options: string[]; checks: Check[]; files: Change[]; careful: string[]; tree: string; unsaved: number; url?: string; resume?: string; /** Research and writing in Docket's own folder, not in a code project. */ desk?: boolean;
};
/** One row in the list. `key` says where it came from: task:, claude:, prs:, safe:, linear: */
export type Item = {
  key: string; kind: 'task' | 'session' | 'pr' | 'backup' | 'issue' | 'goal' | 'day'; group: Group; title: string; project: string; why: string; at: number;
  quote?: string; ask?: string; branch?: string; links?: Link[]; note?: string; canStart?: boolean; started?: boolean; session?: string; job?: JobView; issue?: { id: string; name: string; url: string };
  /** When it comes back to you, how often it repeats, and which part of your life it's in. */ due?: number; every?: string; area?: string;
  /** The goal it's a step of, who it suits, what proves it's done, and the proof once it is. */ goal?: { id: string; title: string }; who?: 'you' | 'claude'; check?: string; proof?: string; /** This one wants a number back. */ number?: string; /** The email it came from. */ mail?: { from: string; subject: string; url: string; want: string }; /** What Claude got ready for it today. */ prep?: Prep; /** The thing on your calendar it gets you ready for. */ cal?: { id: string; title: string; from: number };
};
/** One step made small enough to start: what's left for you, how long that takes, and whether it finishes the step. `none`: it was small enough already. */
export type Prep = { day: string; state: 'thinking' | 'ready' | 'none' | 'stuck'; small: string; minutes: number; finishes: boolean; cards: { front: string; back: string }[]; text: string; why: string };
/** The three places in a day: a step of a goal, one piece of work, and something of Claude's. */
export type Slot = 'goal' | 'work' | 'claude';
/** `was` is how the task stood when it was picked, so an answer can be taken back. `left`: it isn't on GitHub or Linear any more. */
export type Pick = { slot: Slot; key: string; title: string; at: number; some?: boolean; moved?: boolean; left?: boolean; was?: { due?: number; every?: Every; anchor?: number; slot?: number; slips?: number } };
export type PickView = { slot: Slot; key: string; title: string; state: 'open' | 'done' | 'some' | 'moved' };
/** `hour` is when the evening check-in opens, 0 for never. `week` is the last seven days, today last. `next` is what tomorrow starts with. */
export type LoopView = { day: string; picks: PickView[]; hour: number; at: number; open: boolean; closed: boolean; number?: { goal: string; title: string; what: string; now: number; target: number }; week: { day: string; on: boolean }[]; next?: { title: string; minutes: number }; results: Result[] };
/** What today did for one goal, in plain words that are the same everywhere. `before` and `after` are how far along it was this morning and is now, 0 to 1. `now` is where it stands, `today` what changed, `left` what's still to go. */
export type Result = { goal: string; title: string; before: number; after: number; now: string; today: string; moved: boolean; left: string; /** Part of today: one of your three, or something changed. */ on: boolean };
/** One thing in the week ahead. `key` is task:… or cal:<id>@<start>. `loose`: it has a day but no time. `fit` is a free moment for it. `over` is what it overlaps. `help` is the task that gets you ready for it. */
export type AheadItem = { key: string; kind: 'event' | 'mail' | 'goal' | 'todo' | 'agent'; title: string; from: number; to?: number; minutes: number; color?: string; allDay?: boolean; loose?: boolean; fit?: number; over?: string; help?: string };
/** Seven days, today first. `busy` is minutes of meetings. `owed`: emails with nobody's answer yet. `mail` is when Gmail was last read. `held`: Claude has stopped starting things until you've read what it finished. */
export type AheadView = { days: { day: string; at: number; busy: number; items: AheadItem[] }[]; later: AheadItem[]; owed: AheadItem[]; mail?: { at: number }; held: boolean };
/** The conversation. `did` is written by Docket after it happened. `undo`: all of it can be taken back at once. `wait`: what it will do once you say yes. `show`: a page or a thing to open. */
export type TalkView = { busy: boolean; said: { id: string; who: 'you' | 'docket'; text: string; at: number; did?: { text: string; key?: string; bad?: boolean }[]; undone?: boolean; undo?: boolean; wait?: string[]; show?: string; to?: { text: string; key: string }[]; bad?: boolean }[] };
export type Step = { text: string; who: 'you' | 'claude'; due: number; done: string; every?: string; project: string; /** The task it became, when you started it before approving the rest. */ task?: string };
/** `trail` is the line behind you: from where it started to where it is now, in your number or in finished steps. */
export type GoalView = {
  trail: { from: number; start: number; target: number; log: { at: number; n: number }[] };
  id: string; title: string; text: string; area: string; by: number; state: 'planning' | 'review' | 'on' | 'stuck' | 'done'; why: string; note: string; draft: Step[]; at: number;
  measure?: { what: string; start: number; target: number; now: number; log: { at: number; n: number }[] };
  /** 0 to 1. The goal's own number when it has one, otherwise finished steps. */ progress: number; steps: number; finished: number; proved: number; late: number; next: string; keys: string[];
};
/** One thing on your calendar. `mine` is the block Docket put there. */
export type Cal = { id: string; title: string; from: number; to: number; allDay: boolean; busy: boolean; calendar: string; color: string; mine?: string };
/** Time set aside for a task. here: only in Docket. add and drop: the Mac app still has to do that. on: on your calendar. `fine` is when you said an overlap is all right. */
export type Block = { id: string; task: string; title: string; from: number; to: number; why: string; state: 'here' | 'add' | 'on' | 'drop'; wrong?: string; fine?: boolean };
export type Idea = { text: string; who: 'you' | 'claude'; due: number; why: string; area: string; /** The task it became, when you started it early. */ task?: string };
export type Plan = { day: string; state: 'thinking' | 'review' | 'on' | 'stuck'; at: number; note: string; why: string; blocks: Block[]; ideas: Idea[]; said: string[]; auto?: boolean };
export type DayView = { calendar: boolean; events: Cal[]; plan?: Plan; blocks: Block[]; /** For the Mac app to add to or take off the calendar. */ jobs: Block[]; mornings: boolean; hours: string; clash?: { what: string; at: number; event: string } };
export type Run = { key: string; from: number; to: number; state: 'live' | 'need' | 'quiet'; title: string };
/** `give` is set when an agent can work here on its own. */
export type Project = { name: string; path: string | null; color: string; give?: { lands: Lands; branch: string; main: string; github: boolean; unsaved: number } };
export type Source = { ok: boolean; note: string };
/** Something you deleted. It can come back for 30 days. */
export type GoneView = { key: string; title: string; at: number; goal: boolean; steps: number };
/** The last seven days: what agents finished that you kept, and how long they worked. */
export type Week = { kept: number; worked: number };
export type State = { week: Week; gone: GoneView[]; now: number; items: Item[]; runs: Run[]; projects: Project[]; sources: Record<string, Source>; goals: GoalView[]; areas: string[]; auto: boolean; day: DayView; loop: LoopView; ahead: AheadView; talk: TalkView };
