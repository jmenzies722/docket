import { execFile } from 'node:child_process';
import { EventEmitter } from 'node:events';
import { existsSync } from 'node:fs';
import { areaOf, AREAS, isArea } from './areas.ts';
import { CONFIG } from './config.ts';
import { brief, Crew, Oops, stageOf, verdict } from './crew.ts';
import { Days, dayStart, iso } from './day.ts';
import { pullItems, pulls, type Pull } from './github.ts';
import { Goals } from './goals.ts';
import { Loop } from './loop.ts';
import { folderFor, issueItems, Linear, type Issue } from './linear.ts';
import { Mails } from './mail.ts';
import { ahead, minutes } from './ahead.ts';
import { paint, projectAt, split } from './projects.ts';
import { backupItems, repos, type Repo } from './repos.ts';
import { sessions, short, type Found } from './sessions.ts';
import { Store, type Task } from './store.ts';
import { Talk } from './talk.ts';
import { next, read, when, type Every } from './when.ts';
import type { Idea, Item, JobView, Lands, Project, State, Step } from './types.ts';

const DAY = 86_400_000, plain = (s: string) => s.replace(/\s+/g, ' ').trim();
export { dayStart, Oops };

/** An exact time from the phone: "@1798207200000", or with how it repeats after it: "@1798207200000 week", "@1798207200000 once". */
function moment(s: string): { due: number; every?: Every } | null { const m = /^@(\d{12,14})(?: (day|weekday|week|month|once))?$/.exec(s.trim()); return m && { due: +m[1], ...(m[2] ? { every: m[2] === 'once' ? undefined : m[2] as Every } : {}) }; }

export class Docket extends EventEmitter {
  store: Store; crew: Crew; linear: Linear; goals: Goals; days: Days; mails: Mails; loop: Loop; talk: Talk; #cant = new Set<string>(); #starting = false; #found: Found = { items: [], runs: [], ok: true, prompts: new Map() }; #pulls: Pull[] | null = null; #repos: Repo[] = [];
  #at = { sessions: 0, github: 0, repos: 0, linear: 0 }; #busy: Promise<void> | null = null; #last = ''; #opener: (url: string) => Promise<void>;
  /** Whether someone has Docket open right now. */ here = () => false;
  constructor(store: Store, opener = (url: string) => new Promise<void>((ok, no) => execFile('open', [url], { timeout: 8000 }, (e) => e ? no(new Oops("The Claude app didn't open. Is it installed?")) : ok())), linear = new Linear()) { super(); this.store = store; this.linear = linear; this.#opener = opener; this.mails = new Mails(store, () => this.#tell()); this.loop = new Loop(store, () => this.#tell()); this.talk = new Talk(store, () => this.#tell(), () => this.state(), (k, a, v) => this.act(k, a, v), { add: (d) => { const t = this.add(d.text, undefined, undefined, d.at ? `@${d.at}${d.repeat ? ' ' + d.repeat : ''}` : '', d.area); if (d.who) { t.who = d.who as 'you' | 'claude'; store.save(); } return 'task:' + t.id; }, goal: (text) => 'goal:' + this.goals.add(text).id, ready: (key, how) => { const t = store.task(key.slice(5)); if (!t || t.done || t.job || t.ask || t.who === 'claude') throw new Oops("There's nothing to get ready for this one."); void this.loop.prepare(t, Date.now(), how); } }); this.crew = new Crew(store, store.dir, () => this.#tell()); this.goals = new Goals(store, () => this.#tell(), () => this.projects().filter((p) => p.path).map((p) => p.name), () => this.days.load()); this.days = new Days(store, () => this.#tell(), () => this.state().items, () => store.data.goals.map((g) => this.goals.view(g))); }

  projects(): Project[] {
    const all = new Map<string, string | null>(this.#repos.map((r) => [r.name, r.path]));
    for (const n of [...this.#found.items.map((i) => i.project), ...(this.#pulls ?? []).map((p) => p.repo), ...this.store.data.tasks.map((t) => t.project)]) if (n && !all.has(n)) all.set(n, null);
    return paint([...all].map(([name, path]) => ({ name, path }))).map((p) => {
      const r = this.#repos.find((x) => x.path === p.path); if (!r || (!r.branch && !r.github)) return p;
      // Your last choice for the project wins. Until there is one: a pull request where you already work that way, your own branch everywhere else.
      const last = this.store.data.lands[p.name], lands: Lands = !r.github ? 'local' : !r.branch ? 'pr' : last ?? (this.#pulls?.some((x) => x.repo === p.name) ? 'pr' : 'local');
      return { ...p, give: { lands, branch: r.branch, main: r.main, github: !!r.github, unsaved: r.dirty } };
    });
  }
  #cleared = (key: string) => this.store.data.cleared[key]?.at ?? 0;
  /** Look again at whatever is old enough. Calls that overlap share one look. */
  refresh(force = false): Promise<void> {
    return this.#busy ??= (async () => {
      const now = Date.now(), jobs: Promise<unknown>[] = [];
      if (force || now - this.#at.repos > 60_000) { this.#at.repos = now; jobs.push(repos().then((r) => { this.#repos = r; })); }
      if (force || now - this.#at.github > 3 * 60_000) { this.#at.github = now; jobs.push(pulls().then((p) => { this.#pulls = p; })); }
      if (this.linear.on && (force || now - this.#at.linear > 3 * 60_000)) { this.#at.linear = now; jobs.push(this.linear.look()); }
      if (force || now - this.#at.sessions > 2500) { this.#at.sessions = now; jobs.push(sessions(now, dayStart(now), (c) => projectAt(c, CONFIG.roots), this.#cleared).then((f) => { this.#found = f; this.#match(); })); }
      await Promise.all(jobs); this.loop.ready = true; this.#tell(); this.days.morning(); this.mails.tick(Date.now(), this.here()); await this.#auto();
    })().finally(() => { this.#busy = null; });
  }
  /** Know the project names before the first task comes in. */
  async ready() { if (!this.#at.repos || !this.#repos.length) { this.#at.repos = Date.now(); this.#repos = await repos(); } }
  /** A task you started becomes that session once a new one opens with the same words. */
  #match() {
    let hit = false; for (const t of this.store.data.tasks) if (t.startedAt && !t.session) for (const [key, p] of this.#found.prompts) if (p.created >= t.startedAt - 5000 && plain(p.prompt).startsWith(plain(t.text).slice(0, 200))) { t.session = key; hit = true; break; }
    if (hit) this.store.save();
  }
  told() { this.#tell(); }
  /** Today's three settle first, so everyone hears about the same day. */
  #day() { this.loop.tick(this.state().items, (k) => k === 'pr' ? !!this.#pulls : !this.linear.on || !!this.#at.linear && !this.linear.trouble); }
  #tell() { this.#day(); const s = this.state(), k = JSON.stringify({ ...s, now: 0, runs: s.runs.map((r) => r.state === 'live' ? { ...r, to: 0 } : r) }); if (k !== this.#last) { this.#last = k; this.emit('change', s); } }

  state(now = Date.now()): State {
    const owned = new Map(this.store.data.tasks.filter((t) => t.session && !t.done && !t.job).map((t) => [t.session!, t])), items: Item[] = [], taken = new Set(this.store.data.tasks.flatMap((t) => t.issue ? [t.issue.id] : [])), mine = new Set(this.store.data.tasks.flatMap((t) => t.job ? ['claude:' + t.job.session] : []));
    // A task and the session working on it are one thing to you, so they are one row.
    for (const i of this.#found.items) { if (mine.has(i.key)) continue; const t = owned.get(i.key); items.push(t ? { ...i, title: t.text, project: t.project || i.project } : i); }
    for (const t of this.store.data.tasks) {
      if (t.done) { if (now - t.done < 7 * DAY) items.push(this.#row(t, 'done', '')); continue; }
      if (t.job) { items.push(this.#jobRow(t)); continue; }
      if (t.session && items.some((i) => i.key === t.session)) continue;
      items.push(this.#row(t, 'next', t.session ? 'An agent worked on this' : t.startedAt && now - t.startedAt < DAY ? 'Opened in Claude, not sent yet' : t.issue ? t.issue.name : t.mail ? `From ${t.mail.from}` : t.claimed && now - t.claimed < DAY ? 'A Claude session has it' : t.from ? 'From a Claude session' : '', now));
    }
    items.push(...pullItems(this.#pulls ?? [], now, (r) => r, this.#cleared), ...backupItems(this.#repos, this.#cleared, now), ...issueItems(this.linear.issues, this.#folder, taken, this.#cleared));
    for (const [key, c] of Object.entries(this.store.data.cleared)) if (now - c.at < 7 * DAY && !items.some((i) => i.key === key)) items.push({ key, kind: key.startsWith('claude:') ? 'session' : key.startsWith('safe:') ? 'backup' : key.startsWith('linear:') ? 'issue' : 'pr', group: 'done', title: c.title, project: c.project, why: '', at: c.at });
    const goals = this.store.data.goals.map((g) => this.goals.view(g, now));
    for (const g of goals) if (g.state === 'review' || g.state === 'stuck' || (g.state === 'on' && g.progress >= 1)) items.push({ key: 'goal:' + g.id, kind: 'goal', group: 'need', title: g.title, project: '', area: g.area, at: g.at, why: g.state === 'review' ? 'The plan is ready for you' : g.state === 'stuck' ? "Couldn't make the plan" : g.measure ? 'You hit your number' : 'Every step is done. Did you get there?' });
    const loop = this.loop.view(items, now); items.push(...this.days.row(now), ...this.loop.row(loop)); const tonight = dayStart(now) + DAY, soon = (i: Item) => !i.due ? 1 : i.due < tonight ? 0 : 2; const rank = { need: 0, work: 1, next: 2, done: 3 }; items.sort((a, b) => rank[a.group] - rank[b.group] || (a.group === 'next' ? Number(b.kind === 'task') - Number(a.kind === 'task') : 0) || (a.group === 'next' ? soon(a) - soon(b) || (a.due && b.due ? a.due - b.due : 0) : 0) || b.at - a.at);
    const runs = [...this.#found.runs.filter((r) => !mine.has(r.key)), ...this.store.data.tasks.flatMap((t) => (t.job?.turns ?? []).filter(([a, b]) => (b || now) >= dayStart(now)).map(([a, b], i, l) => ({ key: 'task:' + t.id, from: Math.max(a, dayStart(now)), to: b || now, title: t.text, state: !b ? 'live' as const : i === l.length - 1 && ['question', 'review', 'stuck'].includes(t.job!.state) ? 'need' as const : 'quiet' as const })))];
    // A go that's still running isn't counted yet, so this only changes when something ends.
    const since = now - 7 * DAY, week = { kept: this.store.data.tasks.filter((t) => t.job?.kept && (t.done ?? 0) > since).length, worked: this.store.data.tasks.flatMap((t) => t.job?.turns ?? []).reduce((n, [a, b]) => n + (b > since ? b - Math.max(a, since) : 0), 0) };
    return { week, gone: this.store.data.gone.filter((g) => now - g.at < 30 * DAY).map((g) => ({ key: g.key, title: g.title, at: g.at, goal: !!g.goal, steps: g.goal ? g.tasks.length : 0 })), now, items, runs, goals, areas: [...AREAS], auto: this.store.data.auto, day: this.days.view(now), loop, ahead: ahead(this.store, this.days.events, now, this.store.data.auto && this.#full()), talk: this.talk.view(), projects: this.projects(), sources: {
      'Claude Code': { ok: this.#found.ok, note: this.#found.ok ? '' : "Claude Code isn't answering. Open it once, then try again." },
      GitHub: { ok: !!this.#pulls, note: this.#pulls ? '' : "GitHub isn't connected. Run gh auth login in your terminal." }, ...(this.linear.on ? { Linear: { ok: !this.linear.trouble, note: this.linear.trouble } } : {}), ...(this.mails.on ? { Gmail: { ok: !this.mails.trouble, note: this.mails.trouble } } : {}) } };
  }
  #row(t: Task, group: 'next' | 'done', why: string, now = Date.now()): Item {
    // Once it's due it needs you, and it asks again each day until you say it's done or pick another time.
    const set = t.slot ?? t.due, late = group === 'next' && set && set <= now ? now - set : -1, days = Math.floor(late / DAY);
    return { key: 'task:' + t.id, kind: 'task', group: late >= 0 ? 'need' : group, title: t.text, project: t.project, why: late >= 0 ? late < 3_600_000 ? t.slot ? 'Planned for now' : 'Due now' : !days ? 'Due earlier today' : `Due ${days === 1 ? 'yesterday' : `${days} days ago`}. Did you do it?` : why || (t.job?.kept ? t.job.kept.how === 'pr' ? 'Pull request opened' : t.job.desk ? 'Kept in your files' : `Added to ${t.job.branch}` : ''), at: t.done ?? (late >= 0 ? set! + days * DAY : t.created), canStart: group === 'next', started: !!t.startedAt, job: this.#view(t), issue: this.#issue(t), ...this.#life(t) };
  }
  #life(t: Task): Partial<Item> { const g = t.goal ? this.store.data.goals.find((x) => x.id === t.goal) : undefined; return { due: t.slot ?? t.due, every: t.every, area: t.area, who: t.who, check: t.check, proof: t.proof, goal: g && { id: g.id, title: g.title }, prep: (t.mail || t.cal || t.prep?.day === iso(dayStart(Date.now()))) && !t.done && !t.job ? t.prep : undefined, cal: t.cal, number: t.ask ? g?.measure?.what : undefined, mail: t.mail && { from: t.mail.from, subject: t.mail.subject, url: t.mail.url, want: t.mail.want } }; }
  #issue = (t: Task) => t.issue && { id: t.issue.id, name: t.issue.name, url: t.issue.url };
  #folder = (i: Issue) => folderFor(i, this.#repos.map((r) => r.name));
  /** An issue becomes a task of yours the moment you do something with it. The two stay one row. */
  #take(i: Issue): Task { const t = this.store.add(i.title, this.#folder(i)); t.issue = { id: i.id, name: i.name, url: i.url, about: i.about.slice(0, 12_000) }; this.store.save(); return t; }
  #jobRow(t: Task): Item {
    const j = t.job!, bad = j.checks.filter((c) => c.proof === 'failed').length, seen = j.checks.filter((c) => c.proof === 'ran').length, open = j.checks.filter((c) => c.proof === 'open').length;
    const why = j.state === 'waiting' ? 'Waiting for a free agent' : j.state === 'working' ? j.steps.at(-1) ?? 'Getting started' : j.state === 'question' ? 'Has a question' : j.state === 'stuck' ? j.why || 'Got stuck'
      : bad ? `Finished, but ${bad === 1 ? 'a check' : `${bad} checks`} failed` : !j.files.length ? 'Finished, nothing changed' : open ? `Ready to ${j.desk ? 'read' : 'review'}, ${open === 1 ? 'one thing' : `${open} things`} still open` : j.desk ? 'Ready to read' : seen ? `Ready to review, ${seen === j.checks.length ? 'checks passed' : `${seen} of ${j.checks.length} checks passed`}` : 'Ready to review, not confirmed by a check';
    return { key: 'task:' + t.id, kind: 'task', group: j.state === 'working' ? 'work' : j.state === 'waiting' ? 'next' : 'need', title: t.text, project: t.project, why, at: j.turns.at(-1)?.[1] || j.turns.at(-1)?.[0] || j.queued, ask: j.ask || undefined, job: this.#view(t), issue: this.#issue(t), ...this.#life(t) };
  }
  #view(t: Task): JobView | undefined {
    const j = t.job; if (!j) return; return { state: j.state, lands: j.lands, branch: j.branch, since: j.turns.at(-1)?.[0] ?? j.queued, plan: j.plan, steps: j.steps, summary: j.summary, options: j.options, checks: j.checks, files: j.files.slice(0, 200), careful: j.careful, tree: j.tree, unsaved: j.unsaved, url: j.kept?.url, resume: this.crew.resume(t), desk: j.desk,
      stage: stageOf(j), log: (j.log ?? []).slice(-40), worked: j.turns.reduce((n, [a, b]) => n + (b ? b - a : 0), 0), limit: CONFIG.minutes, verdict: verdict(j), ...(j.state === 'waiting' ? { place: this.store.data.tasks.filter((x) => x.job?.state === 'waiting' && !x.done && x.job.queued <= j.queued).length } : {}) };
  }

  /** `cwd` is the folder a session was in when it added this. `phone` is for one written while the phone was away: when it was typed, so "tomorrow" means what it meant then, and its own name, so sending it twice adds it once. */
  add(input: string, project?: string, cwd?: string, at = '', area = '', phone: { id?: string; typed?: number; goal?: string } = {}): Task {
    const had = phone.id && /^[0-9a-f]{10}$/.test(phone.id) ? this.store.task(phone.id) : undefined; if (had) return had; const now = Date.now(), typed = phone.typed && phone.typed <= now && phone.typed > now - 60 * DAY ? phone.typed : now;
    const names = this.projects().map((p) => p.name), w = when(input, typed), set = at ? moment(at) ?? read(at, typed) : null, s = split(w.text, names); if (at && !set) throw new Oops(`"${at}" isn't a time Docket understands. Try "tomorrow 9am" or "every Monday".`); const here = cwd ? projectAt(cwd, CONFIG.roots) : ''; if (!s.text) throw new Oops('Type what needs doing first.'); if (s.text.length > 4000) throw new Oops('That is too long for one task. Keep it under 4,000 characters.');
    if (project && !names.includes(project)) throw new Oops("That project isn't in your code folders."); const t = this.store.add(s.text, project ?? (s.project || (names.includes(here) ? here : ''))), due = set ?? w; Object.assign(t, { area: isArea(area) ? area : areaOf(s.text, t.project) || undefined, due: due.due, every: due.every }); if (phone.id && /^[0-9a-f]{10}$/.test(phone.id)) t.id = phone.id; const g = phone.goal && this.store.data.goals.find((g) => g.id === phone.goal && g.state === 'on' && !g.done); if (g) { t.goal = g.id; t.who = 'you'; if (!isArea(area) && g.area) t.area = g.area; } this.store.save(); if (cwd) { t.from = 'session'; this.store.save(); } this.#tell(); return t;
  }
  /** Read the change behind a task. */
  async diff(key: string) { const t = this.store.task(key.replace(/^task:/, '')); if (!t) throw new Oops('That one is already gone.'); return this.crew.diff(t); }
  /** What Docket reads out of the words as you type them. */
  guess(input: string) { const w = when(input), s = split(w.text, this.projects().map((p) => p.name)); return { text: s.text, project: s.project, area: areaOf(s.text, s.project), due: w.due, every: w.every }; }
  /** The goal behind a step, so whoever does it knows what it's for. */
  about(t: Task): string {
    const g = t.goal ? this.store.data.goals.find((x) => x.id === t.goal) : undefined, bits = [t.check ? `It's finished when: ${t.check}` : '']; if (g) { const all = this.goals.steps(g).filter((x) => x !== t && !x.ask); bits.push(`This is one step of a goal: ${g.title}${g.by ? `, by ${new Date(g.by).toDateString()}` : ''}. In their words: ${g.text}`, all.length ? `The other steps, for background only, so don't do them:\n${all.map((x) => `- ${x.text}${x.done ? ` (done${x.proof ? `: ${x.proof}` : ''})` : ''}`).join('\n')}` : ''); }
    const s = bits.filter(Boolean).join('\n\n'); return s ? `\n\n${s}` : '';
  }
  async #give(t: Task, value = '', auto = false) {
    // An agent can go online, and this began as someone else's words. The two don't mix.
    if (t.mail) throw new Oops('This one is an email. Answer it in Gmail, or start it in Claude yourself.');
    if (!t.project) { if ((t.area ?? areaOf(t.text)) === 'Code') throw new Oops('Pick a project first, so the agent has something to work in.'); if (value === 'pr') throw new Oops("That isn't somewhere work can go."); await this.crew.give(t, await this.crew.desk(t), 'local', { desk: true, auto, about: this.about(t) }); }
    else { const p = this.projects().find((x) => x.name === t.project); if (!p?.path || !p.give) throw new Oops(`Docket can't make a copy of ${t.project}. Open it in Claude instead.`); await this.crew.give(t, p.path, (value || (auto ? 'local' : p.give.lands)) as Lands, { auto, about: this.about(t) }); }
    delete t.startedAt; delete t.session; delete t.done; this.store.save();
  }
  /** With the switch on, Claude starts the steps marked as its own: in order within a goal, two at a time so one place stays free for you, and never piling up more than you can read. */
  async #auto(now = Date.now()) {
    const d = this.store.data; if (!d.auto || this.#starting) return; d.started = d.started.filter((x) => x >= dayStart(now)); const open = d.tasks.filter((t) => !t.done), jobs = open.filter((t) => t.job);
    if (d.started.length >= CONFIG.starts || jobs.filter((t) => ['working', 'waiting'].includes(t.job!.state)).length >= 2 || jobs.filter((t) => t.job!.state !== 'kept').length >= CONFIG.waiting) return;
    const t = open.filter((t) => t.who === 'claude' && !t.job && !t.every && !t.startedAt && !(t.claimed && now - t.claimed < DAY) && !this.#cant.has(t.id) && (t.due ?? 0) <= dayStart(now) + 2 * DAY && !(t.goal && open.some((x) => x.goal === t.goal && x !== t && !x.every && !x.ask && (x.due ?? 0) < (t.due ?? 0)))).sort((a, b) => (a.due ?? 0) - (b.due ?? 0))[0]; if (!t) return;
    this.#starting = true; try { await this.#give(t, '', true); d.started.push(now); this.store.save(); } catch { this.#cant.add(t.id); } finally { this.#starting = false; }
  }
  auto(on: boolean) { this.store.data.auto = on; this.#cant.clear(); this.store.save(); this.#tell(); if (on) void this.#auto(); }
  /** Start one step of a plan right now, before the rest is approved. Claude's goes to an agent, and yours comes to you. `value` is which one and its words, so a plan that changed in the meantime can't start the wrong thing. */
  async #begin(all: (Step | Idea)[], value: string, more: Partial<Task>): Promise<string> {
    const [, n, words] = value.match(/^(\d+) ([\s\S]+)$/) ?? [], s = all[Number(n)] as (Step & Idea) | undefined; if (!s || s.text !== words) throw new Oops('The plan changed. Look at it again.'); if (s.task) throw new Oops('This one has already started.');
    const agent = s.who === 'claude' && !s.every, now = Date.now(), t = this.store.add(s.text, s.project ?? ''); s.task = t.id; Object.assign(t, { who: s.who, check: s.done || undefined, every: s.every, due: agent ? s.due : now, ...(s.every ? { anchor: s.due } : {}), ...(agent ? { startedAt: now } : {}), ...more });
    if (agent) try { await this.#give(t); } catch (e) { this.store.data.tasks = this.store.data.tasks.filter((x) => x !== t); delete s.task; this.store.save(); this.#tell(); throw e; }
    this.store.save(); this.#tell(); return agent ? 'An agent has it.' : 'It’s at the top of your list.';
  }
  async #goal(key: string, action: string, value: string): Promise<string | void> {
    const g = this.goals.find(key), left = this.goals.steps(g).filter((t) => !t.done);
    if (action === 'begin') { if (g.state !== 'review') throw new Oops("There's no plan to start from."); const said = await this.#begin(g.draft, value, { goal: g.id, area: g.area || undefined }); if (g.state === 'review' && g.draft.every((s) => s.task)) this.goals.accept(g, []); return said; }
    if (action === 'accept') { this.goals.accept(g, value ? value.split(',').map(Number) : null); return 'The plan is on your list.'; }
    if (action === 'tell') { if (!value.trim()) throw new Oops('Say what to change first.'); void this.goals.plan(g, value.trim()); return 'Changing the plan.'; }
    if (action === 'again') { void this.goals.plan(g); return; } if (action === 'number') { this.goals.number(g, value); return 'Saved.'; }
    if (action === 'done') { if (g.state !== 'on') throw new Oops("Approve the plan first."); g.done = Date.now(); this.store.save(); this.#tell(); return 'You did it.'; } if (action === 'undo') { delete g.done; this.store.save(); return this.#tell(); }
    if (action === 'delete') { if (left.some((t) => t.job && ['working', 'waiting'].includes(t.job.state))) throw new Oops('An agent is on one of its steps. Stop it first.'); for (const t of left) this.crew.forget(t); this.goals.drop(g.id); this.store.toss(key, g.title || g.text, left, g); this.days.free(); this.store.save(); this.#tell(); return 'Deleted.'; }
    throw new Oops("That can't be done to a goal.");
  }
  /** Finished work waits for you, so Claude won't start more by itself. */
  #full() { return this.store.data.tasks.filter((t) => t.job && !t.done && t.job.state !== 'kept').length >= CONFIG.waiting; }
  /** Something on your calendar gets a small task in front of it, and Claude fills it in. */
  #meet(value: string): string {
    const e = this.days.events?.find((e) => 'cal:' + e.id + '@' + e.from === value), now = Date.now(); if (!e) throw new Oops("That isn't on your calendar any more."); if (this.store.data.tasks.some((t) => !t.done && t.cal?.id === e.id && t.cal.from === e.from)) return 'Already on it.';
    const t = this.store.add(`Get ready for ${e.title}`, '', now), day = new Date(e.from); if (e.allDay) day.setHours(9, 0, 0, 0); Object.assign(t, { cal: { id: e.id, title: e.title, from: e.from }, area: areaOf(e.title) || undefined, due: Math.max(now + 5 * 60_000, day.getTime() - (e.allDay ? 0 : 30 * 60_000)) }); void this.loop.prepare(t, now); return 'Claude is getting you ready.';
  }
  /** One round of a repeating task is finished: keep a record of it and move the task to its next time. */
  #round(t: Task, now: number, proof: string) { const id = t.id + '-' + now.toString(36); this.store.data.tasks.push({ id, text: t.text, project: t.project, created: t.created, done: now, of: t.id, due: t.due, anchor: t.anchor, area: t.area, goal: t.goal, proof: proof || undefined }); t.due = next(t.anchor ?? t.due ?? now, t.every!, now); delete t.anchor; delete t.slot; delete t.claimed; delete t.slips; delete t.parts; delete t.prep; this.store.save(); }
  #unround(t: Task): boolean {
    const rounds = this.store.data.tasks.filter((x) => x.of === (t.of ?? t.id)), last = t.of ? t : rounds.sort((a, b) => b.done! - a.done!)[0], own = this.store.task(last?.of ?? ''); if (!last || !own) return false;
    const g = own.ask && this.store.data.goals.find((x) => x.id === own.goal); if (g) g.log = g.log.filter((l) => Math.abs(l.at - last.done!) > 2000); own.due = last.due; own.anchor = last.anchor; this.store.data.tasks = this.store.data.tasks.filter((x) => x !== last); this.store.save(); return true;
  }
  /** `seen` is the time a repeating task was due when you acted on it, so the same round can't be finished twice. */
  async act(key: string, action: string, value = '', seen = 0): Promise<string | void> {
    if (action === 'restore') { const g = this.store.back(key); if (!g) throw new Oops("That one can't come back any more."); this.#tell(); return g.work ? "It's back. The agent's work on it is gone." : "It's back."; }
    if (key.startsWith('goal:')) return this.#goal(key, action, value); if (key === 'day:plan') {
      const p = this.store.data.plan; if (action !== 'begin') return this.days.act(action, value); if (p?.state !== 'review') throw new Oops("There's no plan to start from.");
      const x = p.ideas[parseInt(value)], said = await this.#begin(p.ideas, value, { area: x?.area || undefined }); if (p.state === 'review' && !p.blocks.length && p.ideas.every((x) => x.task)) this.days.act('accept', 'none'); return said;
    }
    if (key === 'talk') return this.talk.press(action, value, Date.now());
    if (key === 'day:close') { const said = this.loop.act(action, value, this.state().items); this.#tell(); return said; }
    if (key === 'day:ahead') { const said = action === 'fit' ? this.days.fit(value, minutes) : action === 'free' ? (value.split(',').forEach((k) => this.days.lift1(k.slice(5))), this.store.save()) : action === 'ready' ? this.#meet(value) : action === 'mail' && this.mails.on ? (void this.mails.check(), 'Looking through your mail…') : undefined; if (said === undefined && action !== 'free') throw new Oops("That can't be done to your week."); this.#tell(); return said || undefined; }
    let t = key.startsWith('task:') ? this.store.task(key.slice(5)) : undefined; const item = this.state().items.find((i) => i.key === key), now = Date.now();
    if (!item && !t) throw new Oops('That one is already gone.'); let said: string | void; const issue = item?.kind === 'issue' ? this.linear.issues.find((x) => 'linear:' + x.id === key) : undefined;
    if (issue && ['give', 'start', 'take'].includes(action)) { t = this.#take(issue); this.#tell(); if (action === 'take') return; }
    if (action === 'give' && t) {
      if (value && value !== 'pr' && value !== 'local') throw new Oops("That isn't somewhere work can go."); await this.#give(t, value);
    } else if (action === 'when' && t) {
      const w = value.trim() ? moment(value) ?? read(value) : null; if (value.trim() && !w) throw new Oops('Try something like "tomorrow 9am", "Friday" or "every Monday".');
      this.days.lift1(t.id, now); delete t.slot; // Putting off one round of a repeating task doesn't move the ones after it.
      if (!w) { delete t.due; delete t.every; delete t.anchor; } else if ('every' in w) { t.due = w.due; t.every = w.every; delete t.anchor; } else { if (t.every) t.anchor ??= t.due; t.due = w.due; } this.loop.moved(t, now); this.store.save();
    } else if (action === 'area' && t) { if (value && !isArea(value)) throw new Oops("That isn't one of the areas."); t.area = value || undefined; this.store.save();
    } else if (action === 'who' && t) { t.who = value === 'claude' ? 'claude' : 'you'; this.#cant.delete(t.id); this.store.save();
    } else if (action === 'claim' && t) { if (t.done || t.job) throw new Oops('That one is already taken.'); t.claimed = now; this.store.save(); said = t.text + this.about(t);
    } else if (action === 'files' && t) { const path = await this.crew.desk(t); if (!existsSync(path)) throw new Oops('There are no files yet.'); await this.#opener(path);
    } else if (action === 'tell' && t) this.crew.tell(t, value);
    else if (action === 'stop' && t) this.crew.stop(t);
    else if (action === 'approve' && t) said = await this.crew.approve(t, value);
    else if (['done', 'edit', 'project', 'start'].includes(action) && t?.job && ['working', 'waiting'].includes(t.job.state)) throw new Oops('An agent has this one. Stop it first.');
    else if (action === 'linear') {
      const id = t?.issue?.id ?? issue?.id; if (!id) throw new Oops("That one isn't from Linear."); if (t?.job && ['working', 'waiting'].includes(t.job.state)) throw new Oops('An agent has this one. Stop it first.');
      const back = await this.linear.finish(id); if (t) { t.finished = { ...back, already: !!t.done }; t.done ??= now; this.store.save(); } else this.store.clear(key, { at: Math.max(now, item!.at), title: item!.title, project: item!.project, linear: back }); said = 'Marked done in Linear.';
    } else if (action === 'done') {
      if (t?.every && seen && (t.slot ?? t.due ?? 0) > seen) return;
      if (t?.ask) { const g = this.goals.find(t.goal ?? ''); this.goals.number(g, value); g.log.at(-1)!.at = now; }
      if (t?.every) { this.#round(t, now, t.ask ? '' : value.trim().slice(0, 500)); said = 'Done until next time.'; } else if (t) { t.done = now; if (value.trim() && !t.ask) t.proof = value.trim().slice(0, 500); this.store.save(); }
      else { const own = this.store.data.tasks.find((x) => x.session === key && !x.done); if (own) own.done = now; this.store.clear(key, { at: Math.max(now, item!.at), title: item!.title, project: item!.project }); }
    } else if (action === 'undo' && t && (t.of || (t.every && !t.done && !t.job)) && this.#unround(t)) { /* that put it back */
    } else if (action === 'undo') {
      const back = t?.finished ?? this.store.data.cleared[key]?.linear; if (back) { await this.linear.set(back.id, back.stateId); this.#at.linear = 0; if (t) { const only = t.finished?.already; delete t.finished; this.store.save(); if (only) { this.#tell(); return; } } }
      if (t) { await this.crew.undo(t); delete t.done; delete t.proof; if (t.session) delete this.store.data.cleared[t.session]; } else { delete this.store.data.cleared[key]; for (const x of this.store.data.tasks) if (x.session === key) delete x.done; } this.store.save();
    } else if (action === 'delete' && t) { this.crew.forget(t); this.store.toss(key, t.text.split('\n')[0], [t]); this.days.free(); this.store.save(); }
    else if (action === 'edit' && t) { if (!value.trim()) throw new Oops('A task needs some words.'); t.text = value.trim().slice(0, 4000); delete t.prep; this.store.save(); }
    else if (action === 'project' && t) { if (t.job) throw new Oops('An agent already worked on this one, so its project is set.'); if (value && !this.projects().some((p) => p.name === value)) throw new Oops("That project isn't in your code folders."); t.project = value; this.store.save(); }
    else if (action === 'start' && item && (item.kind === 'pr' || item.kind === 'backup')) await this.#opener(this.#link(this.#brief(item), item.project));
    else if (action === 'start' && t) { await this.#opener(this.newLink(t)); t.startedAt = now; delete t.session; this.store.save(); }
    else if (action === 'open' && t?.mail) await this.#opener(t.mail.url);
    else if (action === 'open' && item?.kind === 'session') { if (!item.session) throw new Oops('This one runs in your terminal. Copy its command instead.'); await this.#opener(`claude://code/continue?session=${item.session}`); }
    else throw new Oops("That can't be done to this one.");
    if (action === 'done' || action === 'undo') { this.#at.sessions = 0; this.#tell(); void this.refresh(); } else this.#tell(); return said;
  }
  /** Opens a new session with the task typed in. You press send, so nothing runs without you. */
  newLink(t: Task): string { return this.#link(brief(t) + this.about(t), t.project); }
  #link(q: string, project: string) { const p = new URLSearchParams({ q }), path = this.projects().find((x) => x.name === project)?.path; if (path) p.set('folder', path); return `claude://code/new?${p.toString().replace(/\+/g, '%20')}`; }
  #brief(i: Item): string {
    const l = i.links ?? [], bad = l.filter((x) => x.bad);
    if (i.kind === 'backup') return `These projects exist only on this Mac: ${l.map((x) => this.projects().find((p) => p.name === x.label)?.path ?? x.label).join(', ')}. Check what's in each one, then help me put it in a private GitHub repo. Ask me before you commit or push anything.`;
    return bad.length ? `Find out what's wrong with these pull requests and tell me the smallest fix for each. Don't push or merge anything until I say so.\n${bad.map((x) => `${x.url} (${x.note})`).join('\n')}` : `Review these pull requests and tell me which are safe to merge. Don't merge anything until I say so.\n${l.map((x) => x.url).join('\n')}`;
  }
  summary() { const s = this.state(), n = (g: string) => s.items.filter((i) => i.group === g).length; return { need: n('need'), work: n('work'), next: n('next') }; }
}
export { short };
