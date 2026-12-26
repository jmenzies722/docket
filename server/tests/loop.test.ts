import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, readFileSync, realpathSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, test } from 'node:test';

const T = realpathSync(mkdtempSync(join(tmpdir(), 'loop-'))), bin = join(T, 'bin'); for (const d of [bin, join(T, 'code'), join(T, 'login'), join(T, 'desk')]) mkdirSync(d, { recursive: true });
Object.assign(process.env, { DOCKET_VAULT: 'memory', DOCKET_LINEAR_URL: 'http://127.0.0.1:9/graphql', DOCKET_DATA: join(T, 'data'), DOCKET_LOGINS: join(T, 'login'), DOCKET_ROOTS: join(T, 'code'), DOCKET_DESKTOP: join(T, 'desk'), DOCKET_GITHUB: 'off', PATH: bin + ':' + process.env.PATH });
writeFileSync(join(T, 'calls'), ''); writeFileSync(join(bin, 'claude'), `#!${process.execPath}
const fs = require('fs'), a = process.argv.slice(2); if (a[0] === 'agents') { console.log('[]'); process.exit(); } const say = fs.readFileSync(0, 'utf8');
fs.appendFileSync(${JSON.stringify(join(T, 'calls'))}, JSON.stringify({ a, say }) + '\\n'); console.log(fs.readFileSync(${JSON.stringify(join(T, 'answer'))}, 'utf8'));
`, { mode: 0o755 });
const { Docket } = await import('../lib/docket.ts'), { Store } = await import('../lib/store.ts'), { start } = await import('../server.ts'), { size } = await import('../lib/loop.ts');
const H = 3_600_000, DAY = 24 * H, all: any[] = [], open = (dir: string) => { const d = new Docket(new Store(dir), async () => {}); d.loop.ready = true; all.push(d); return d; }, fresh = () => open(mkdtempSync(join(T, 'd-')));
const nine = (() => { const d = new Date(); d.setHours(9, 0, 0, 0); return d.getTime(); })(), at = (h: number, days = 0) => { const d = new Date(nine); d.setDate(d.getDate() + days); d.setHours(h, 0, 0, 0); return d.getTime(); };
const goal = (d: any, id = 'g1', title = 'Run a 5k', more = {}) => { d.store.data.goals.push({ id, title, text: title, area: 'Health', state: 'on', created: nine - DAY, note: '', draft: [], log: [], said: [], ...more }); return id; };
const step = (d: any, text: string, g: string | undefined, due?: number, more = {}) => { const was = d.loop.ready; d.loop.ready = false; const t = Object.assign(d.add(text), { goal: g, due, ...more }); d.loop.ready = was; return t; }, job = (state: string) => ({ state, session: 's', begun: true, desk: true, lands: 'local', branch: 'main', url: '', repo: T, base: 'x', login: '', queued: nine, turns: [], say: '', plan: [], steps: [], ran: [], summary: '', ask: '', options: [], why: '', checks: [], files: [], careful: [], tree: '', unsaved: 0 });
const tick = (d: any, now = nine) => { d.loop.tick(d.state(now).items, () => true, now); return see(d, now); }, see = (d: any, now = nine) => d.loop.view(d.state(now).items, now), act = (d: any, a: string, v = '', now = nine) => d.loop.act(a, v, d.state(now).items, now), names = (v: any) => v.picks.map((p: any) => `${p.slot}: ${p.title}`), states = (v: any) => v.picks.map((p: any) => p.state);
const answer = (o: any) => writeFileSync(join(T, 'answer'), JSON.stringify({ type: 'result', is_error: false, structured_output: { small: 'Answer these two questions', minutes: 10, finishes: false, cards: [{ front: 'What is a pod?', back: 'The smallest unit' }, { front: '', back: 'x' }], text: '', ...o } })), calls = () => readFileSync(join(T, 'calls'), 'utf8').trim().split('\n').filter(Boolean).map((l) => JSON.parse(l));
const settled = async (t: any) => { for (let n = 0; n < 300 && t.prep?.state === 'thinking'; n++) await new Promise((r) => setTimeout(r, 20)); return t.prep; };
after(() => { for (const d of all) { d.crew.close(); d.goals.close(); d.days.close(); d.loop.close(); } });

test('a day is three things: a step of a goal, one piece of work and something of Claude’s', () => {
  const d = fresh(), g = goal(d); step(d, 'Pick a race', g, at(9, 2)); step(d, 'Run 20 minutes', g, at(18)); step(d, 'Pay the bill', undefined, at(17)); step(d, 'Someday thing', undefined); step(d, 'Compare shoes', g, undefined, { who: 'claude', job: job('review') }); step(d, 'Find routes', g, undefined, { who: 'claude' });
  assert.deepEqual(names(tick(d)), ['goal: Run 20 minutes', 'work: Pay the bill', 'claude: Compare shoes']);
  // It stays put, whatever turns up later in the day.
  step(d, 'Stretch now', g, at(8)); step(d, 'Call the bank', undefined, at(8)); assert.deepEqual(names(tick(d, at(12))), ['goal: Run 20 minutes', 'work: Pay the bill', 'claude: Compare shoes']);
});
test('it waits for the first full look, and shows fewer when there is less', () => {
  const d = fresh(); d.loop.ready = false; step(d, 'Only this', undefined); assert.equal(tick(d).picks.length, 0); d.loop.ready = true; assert.deepEqual(names(tick(d)), ['work: Only this']); assert.equal(fresh().state(nine).loop.open, false);
});
test('with no other work, a second goal takes the place, never the same goal twice', () => {
  const d = fresh(), a = goal(d), b = goal(d, 'g2', 'Learn Spanish'); step(d, 'Run', a, at(9)); step(d, 'Stretch', a, at(10)); assert.deepEqual(names(tick(d)), ['goal: Run']); step(d, 'Read about pods', b, at(9, 1)); assert.deepEqual(names(tick(d)), ['goal: Run', 'work: Read about pods']);
});
test('tomorrow’s round of a habit, a number to enter and far-off steps are not today’s', () => {
  const d = fresh(), g = goal(d, 'g1', 'Save', { measure: { what: 'dollars', start: 0, target: 9 } }); step(d, 'Stretch', g, at(7, 1), { every: 'day' }); step(d, 'How many dollars now?', g, at(8), { ask: true, every: 'week' }); step(d, 'Later', g, at(9, 20)); assert.deepEqual(names(tick(d)), []);
});
test('Claude’s place moves on to what’s ready for you, but yours doesn’t', async () => {
  const d = fresh(), g = goal(d), a = step(d, 'Find routes', g, undefined, { who: 'claude' }), b = step(d, 'Compare shoes', g, undefined, { who: 'claude' }); tick(d); assert.equal(see(d).picks[0].key, 'task:' + a.id); b.job = job('review'); assert.deepEqual(names(tick(d)), ['claude: Compare shoes']);
});
test('swap goes round the others and comes back', () => {
  const d = fresh(), g = goal(d); for (const [n, x] of ['One', 'Two', 'Three'].entries()) step(d, x, g, at(9 + n)); const seen = [names(tick(d))[0]]; for (let n = 0; n < 3; n++) { act(d, 'swap', 'goal'); seen.push(names(see(d))[0]); } assert.deepEqual(seen, ['goal: One', 'goal: Two', 'goal: Three', 'goal: One']);
  const e = fresh(); step(e, 'Alone', goal(e), at(9)); tick(e); assert.throws(() => act(e, 'swap', 'goal'), /nothing else/); assert.deepEqual(names(see(e)), ['goal: Alone']);
});
test('evening: yes, part of it, or not today, and any answer can be taken back after a restart', async () => {
  const d = fresh(), g = goal(d), a = step(d, 'Study pods', g, at(18)), b = step(d, 'Pay the bill', undefined, at(17)); tick(d); assert.equal(see(d, at(19)).open, false); assert.equal(see(d, at(20)).open, true); assert.equal(d.state(at(20)).items.find((i: any) => i.key === 'day:close').group, 'need');
  await d.act('task:' + b.id, 'done'); assert.match(act(d, 'some', 'task:' + a.id), /That counts/); assert.deepEqual(states(see(d)), ['some', 'done']); assert.equal(a.due, at(9, 1)); assert.equal(a.parts, 1); assert.equal(a.slips, undefined);
  const e = open(d.store.dir), t = e.store.task(a.id)!; act(e, 'back', 'task:' + a.id); assert.equal(t.due, at(18)); assert.equal(t.parts, 0); assert.equal(see(e).picks[0].state, 'open');
  // No due date before means none after, even though the file can't write down "nothing".
  const f = fresh(), u = step(f, 'Someday', goal(f)); tick(f); act(f, 'some', 'task:' + u.id); const h = open(f.store.dir), v = h.store.task(u.id)!; assert.ok(v.due); act(h, 'back', 'task:' + u.id); assert.equal(v.due, undefined);
});
test('closing the day moves what’s left to tomorrow, smaller, and says what comes first', () => {
  const d = fresh(), g = goal(d), a = step(d, 'Study pods', g, at(18)); tick(d); assert.equal(act(d, 'close', '', at(21)), 'That’s today done.'); const v = see(d, at(21)); assert.equal(v.closed, true); assert.equal(v.open, false); assert.equal(a.slips, 1); assert.equal(a.due, at(9, 1)); assert.deepEqual(v.next, { title: 'Study pods', minutes: 10 }); assert.equal(v.week.at(-1).on, true);
  tick(d, at(22)); assert.equal(see(d, at(22)).picks.length, 1, 'nothing new appears once the day is closed'); act(d, 'open', '', at(22)); assert.equal(see(d, at(22)).open, true);
});
test('a missed day costs nothing but size: no streak, and the step comes back smaller', () => {
  const d = fresh(), g = goal(d), a = step(d, 'Study pods', g, at(18)), b = step(d, 'Pay the bill', undefined, at(17)); tick(d); d.act('task:' + b.id, 'done'); tick(d, at(9, 1)); assert.equal(a.slips, 1); assert.equal(b.slips, undefined); tick(d, at(9, 5)); assert.equal(a.slips, 2, 'days away count once, not once each'); assert.deepEqual([0, 1, 2, 9].map((n) => size(n)), [15, 10, 5, 5]); assert.equal(see(d, at(9, 5)).picks[0].state, 'open'); assert.ok(!('streak' in see(d)));
});
test('moving a step to another day counts as not today; bringing it back undoes that', async () => {
  const d = fresh(), a = step(d, 'Study pods', goal(d), at(18)); tick(d, Date.now()); a.due = Date.now() + 3 * DAY; d.loop.moved(a); assert.equal(d.state().loop.picks[0].state, 'moved'); assert.equal(a.slips, 1); a.due = Date.now() + 1000; d.loop.moved(a); assert.equal(d.state().loop.picks[0].state, 'open'); assert.equal(a.slips, undefined);
});
test('Claude gets a step ready: no tools, inside the limit, only what it was given', async () => {
  const d = fresh(), g = goal(d, 'g1', 'Pass the CKA'), a = step(d, 'Study pods', g, at(18), { check: 'I can explain a pod' }); tick(d); answer({ minutes: 90 }); act(d, 'prep', 'task:' + a.id); assert.equal(a.prep!.state, 'thinking'); const p = await settled(a);
  assert.deepEqual([p.state, p.small, p.minutes, p.finishes, p.cards.length], ['ready', 'Answer these two questions', 15, false, 1]); const { a: args, say } = calls().at(-1); assert.equal(args[args.indexOf('--tools') + 1], ''); assert.match(say, /at most 15 minutes/); assert.match(say, /Pass the CKA/); assert.match(say, /I can explain a pod/); assert.equal(d.state(nine).items.find((i: any) => i.key === 'task:' + a.id)!.prep!.small, p.small);
  act(d, 'smaller', 'task:' + a.id); assert.equal((await settled(a)).minutes, 10); assert.match(calls().at(-1).say, /slipped once/); assert.match(calls().at(-1).say, /Last time you gave them: Answer these two questions/); await d.act('task:' + a.id, 'edit', 'Study services'); assert.equal(a.prep, undefined);
});
test('nothing to prepare, a failure, and a restart half way are all said plainly', async () => {
  const d = fresh(), a = step(d, 'Pay the bill', goal(d), at(18)); tick(d); answer({ small: '' }); act(d, 'prep', 'task:' + a.id); assert.equal((await settled(a)).state, 'none'); writeFileSync(join(T, 'answer'), JSON.stringify({ type: 'result', is_error: true, result: "You've hit your limit" })); act(d, 'prep', 'task:' + a.id); assert.deepEqual([(await settled(a)).state, a.prep!.why], ['stuck', "You've hit your limit"]);
  a.prep!.state = 'thinking'; d.store.save(); assert.equal(open(d.store.dir).store.task(a.id)!.prep, undefined);
});
test('the first step is made ready by itself once a day, only with mornings on', async () => {
  answer({}); const d = fresh(), a = step(d, 'Study pods', goal(d), at(18)), n = calls().length; tick(d); assert.equal(a.prep, undefined); d.store.data.mornings = true; tick(d); assert.equal((await settled(a)).state, 'ready'); tick(d); tick(d, at(12)); assert.equal(calls().length, n + 1);
});
test('the evening asks for the number of today’s goal, once', async () => {
  const d = fresh(), g = goal(d, 'g1', 'Save', { measure: { what: 'dollars', start: 5, target: 100 } }); step(d, 'Move money', g, at(18)); d.loop.tick(d.state().items); assert.deepEqual(d.state().loop.number, { goal: g, title: 'Save', what: 'dollars', now: 5, target: 100 }); await d.act('goal:g1', 'number', '20'); assert.equal(d.state().loop.number, undefined);
});
test('a pull request counts as done when it is gone, but not while GitHub is still being read', () => {
  const d = fresh(), pr: any = { key: 'pr:1', kind: 'pr', group: 'need', title: 'Fix login', project: 'atlas', why: '', at: nine }; d.loop.tick([pr], () => true, nine); d.loop.tick([], () => false, nine); assert.deepEqual(states(d.loop.view([], nine)), ['open']); d.loop.tick([], () => true, nine); assert.deepEqual(states(d.loop.view([], nine)), ['done']);
});
test('a deleted step frees its place, and yesterday’s answers can’t be given today', async () => {
  const d = fresh(), g = goal(d), a = step(d, 'One', g, at(9)); step(d, 'Two', g, at(10)); tick(d); await d.act('task:' + a.id, 'delete'); assert.deepEqual(names(tick(d)), ['goal: Two']); assert.throws(() => act(d, 'close', '', at(12, 1)), /new day/); assert.throws(() => act(d, 'some', 'task:nope'), /already gone/);
});
test('the evening time can be moved or turned off, and other sites can’t touch it', async () => {
  const d = fresh(); step(d, 'One', goal(d), at(9)); const s = start({ port: 0, docket: d }); await new Promise((r) => s.server.once('listening', r)); const u = `http://127.0.0.1:${(s.server.address() as any).port}/api/setup`, post = (text: string, h = {}) => fetch(u, { method: 'POST', headers: { 'Content-Type': 'application/json', ...h }, body: JSON.stringify({ what: 'evening', text }) });
  assert.equal((await post('21')).status, 200); assert.equal(d.store.data.evening, 21); for (const bad of ['3', '20.5', 'late']) assert.notEqual((await post(bad)).status, 200); assert.equal((await post('22', { Origin: 'https://evil.example' })).status, 403); assert.equal((await post('0')).status, 200); d.loop.tick(d.state(nine).items, () => true, nine); assert.equal(see(d, at(23)).open, false); s.close();
});
test('a list from before this had none of it, and still opens', () => {
  const dir = mkdtempSync(join(T, 'd-')); writeFileSync(join(dir, 'docket.json'), JSON.stringify({ tasks: [{ id: 'a', text: 'Old one', project: '', created: 1 }], goals: [] })); const d = open(dir); assert.equal(d.store.data.evening, 20); assert.deepEqual(names(tick(d)), ['work: Old one']);
});
test('results are your real numbers: where it stood this morning, what changed today and what is left', async () => {
  const d = fresh(), g = goal(d, 'g1', 'Get customers', { by: Date.now() + 36 * DAY, measure: { what: 'paying customers', start: 2, target: 10 }, log: [{ at: Date.now() - 3 * DAY, n: 5 }] }), h = goal(d, 'g2', 'Run a 5k'), a = step(d, 'Email five leads', g, at(18)), b = step(d, 'Buy shoes', h, at(18)), c = step(d, 'Stretch', h, Date.now(), { every: 'day' }); step(d, 'Pick a race', h, at(9, 1)); goal(d, 'g3', 'Untouched');
  const res = () => d.state().loop.results.filter((r: any) => r.on); d.loop.tick(d.state().items); assert.deepEqual(res().map((r: any) => [r.goal, r.now, r.today, r.moved]), [['g1', '5 of 10 paying customers', 'No change yet today', false], ['g2', '0 of 2 steps', 'No change yet today', false]]);
  await d.act('goal:g1', 'number', '6'); await d.act('task:' + a.id, 'done'); assert.deepEqual(res()[0], { goal: 'g1', title: 'Get customers', before: 0.375, after: 0.5, now: '6 of 10 paying customers', today: 'Up 1, 1 step finished', moved: true, left: '4 to go in 5 weeks', on: true });
  await d.act('task:' + b.id, 'done'); await d.act('task:' + c.id, 'done'); assert.deepEqual([res()[1].before, res()[1].after, res()[1].today, res()[1].left], [0, 0.5, '1 step finished, 1 habit kept', '1 step to go']);
  await d.act('goal:g1', 'number', '10'); assert.equal(res().find((r: any) => r.goal === 'g1')!.left, 'You reached it');
});
test('time put in is said as that, and never moves the bar', () => {
  const d = fresh(), a = step(d, 'Study pods', goal(d), at(18)); d.loop.tick(d.state().items); d.loop.act('some', 'task:' + a.id, d.state().items); const r = d.state().loop.results[0]; assert.deepEqual([r.before, r.after, r.today], [0, 0, 'You put time in']);
});

test('a step you add on a goal’s page joins that goal, after the ones with a day', () => {
  const d = fresh(); goal(d); const dated = d.store.add('Run on Monday', ''); Object.assign(dated, { goal: 'g1', who: 'you', due: Date.now() + DAY });
  const t = d.add('Buy new shoes', undefined, undefined, '', '', { goal: 'g1' }); assert.equal(t.goal, 'g1'); assert.equal(t.area, 'Health'); assert.equal(t.who, 'you'); assert.deepEqual(d.state().goals[0].keys, ['task:' + dated.id, 'task:' + t.id]); assert.equal(d.state().goals[0].steps, 2);
  assert.equal(d.add('Not in any goal', undefined, undefined, '', '', { goal: 'nope' }).goal, undefined); d.store.data.goals[0].done = Date.now(); assert.equal(d.add('Too late for that one', undefined, undefined, '', '', { goal: 'g1' }).goal, undefined);
});
test('a finished step can be deleted and put back as finished', async () => {
  const d = fresh(); goal(d); const t = d.add('Buy new shoes', undefined, undefined, '', '', { goal: 'g1' }), k = 'task:' + t.id; await d.act(k, 'done'); await d.act(k, 'delete'); assert.equal(d.state().goals[0].steps, 0);
  await d.act(k, 'restore'); assert.equal(d.state().goals[0].finished, 1); assert.ok(d.store.task(t.id).done);
});
