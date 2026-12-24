import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, readFileSync, realpathSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, test } from 'node:test';

const T = realpathSync(mkdtempSync(join(tmpdir(), 'day-'))), bin = join(T, 'bin'); for (const d of [bin, join(T, 'code'), join(T, 'login'), join(T, 'desk')]) mkdirSync(d, { recursive: true });
Object.assign(process.env, { DOCKET_VAULT: 'memory', DOCKET_LINEAR_URL: 'http://127.0.0.1:9/graphql', DOCKET_DATA: join(T, 'data'), DOCKET_LOGINS: join(T, 'login'), DOCKET_ROOTS: join(T, 'code'), DOCKET_NEVER: 'acme', DOCKET_DESKTOP: join(T, 'desk'), DOCKET_GITHUB: 'off', PATH: bin + ':' + process.env.PATH });
// A stand-in for Claude that answers with whatever the test wrote down.
writeFileSync(join(bin, 'claude'), `#!${process.execPath}
const fs = require('fs'), a = process.argv.slice(2); if (a[0] === 'agents') { console.log('[]'); process.exit(); } const say = fs.readFileSync(0, 'utf8');
fs.appendFileSync(${JSON.stringify(join(T, 'calls'))}, JSON.stringify({ a, say }) + '\\n'); console.log(fs.readFileSync(${JSON.stringify(join(T, 'answer'))}, 'utf8'));
`, { mode: 0o755 });
const { Docket } = await import('../lib/docket.ts'), { Store } = await import('../lib/store.ts'), { gaps, iso } = await import('../lib/day.ts'), { start } = await import('../server.ts');
const M = 60_000, H = 60 * M, all: any[] = [], fresh = () => { const d = new Docket(new Store(mkdtempSync(join(T, 'd-'))), async () => {}); all.push(d); return d; }, noon = (() => { const d = new Date(); d.setHours(9, 0, 0, 0); if (d.getTime() < Date.now()) d.setDate(d.getDate() + 1); return d.getTime(); })(), at = (h: number, m = 0) => { const d = new Date(noon); d.setHours(h, m, 0, 0); return d.getTime(); };
const answer = (o: any) => writeFileSync(join(T, 'answer'), JSON.stringify({ type: 'result', is_error: false, structured_output: { note: 'The call matters most.', blocks: [], ideas: [], ...o } })), last = () => JSON.parse(readFileSync(join(T, 'calls'), 'utf8').trim().split('\n').at(-1)!);
const event = (title: string, from: number, to: number, more = {}) => ({ id: title, title, from, to, calendar: 'Home', color: '#5266eb', busy: true, allDay: false, ...more }), row = (d: any, k: string, now?: number) => d.state(now).items.find((i: any) => i.key === k);
after(() => { for (const d of all) { d.crew.close(); d.goals.close(); d.days.close(); } });

test('free time is what is left between things', () => {
  assert.deepEqual(gaps(0, 100 * M, [[20 * M, 40 * M], [30 * M, 50 * M], [95 * M, 200 * M]]), [[0, 20 * M], [50 * M, 95 * M]]); assert.deepEqual(gaps(0, 100 * M, [[5 * M, 95 * M]]), []); assert.deepEqual(gaps(0, 60 * M, [[-9, 70 * M]]), []);
});
test('a plan never lands on a meeting, on itself, in the past or on something made up', async () => {
  const d = fresh(), a = d.add('Email the leads'), b = d.add('Pay the card bill'), c = d.add('Compare prices'); c.who = 'claude'; d.days.take({ events: [event('Team call', at(10), at(11)), event('Holiday', at(0), at(23), { allDay: true })] });
  answer({ blocks: [{ id: 'task:' + a.id, start: '10:15', minutes: 30, why: 'Before lunch' }, { id: 'task:' + b.id, start: '11:10', minutes: 60, why: '' }, { id: 'task:' + a.id, start: '15:00', minutes: 30, why: '' }, { id: 'task:nope', start: '16:00', minutes: 30, why: '' }, { id: 'task:' + c.id, start: '17:00', minutes: 30, why: '' }], ideas: [{ text: 'Write three questions for the team call', who: 'claude', due: `${iso(noon)} 09:50`, why: 'The call is at 10', area: 'Business' }] });
  await d.days.plan('', false, noon); const p = d.store.data.plan!; assert.equal(p.state, 'review'); assert.deepEqual(p.blocks.map((x) => [x.task, new Date(x.from).getHours() * 60 + new Date(x.from).getMinutes(), (x.to - x.from) / M]), [[a.id, 660, 30], [b.id, 690, 60]]);
  const { a: args, say } = last(); assert.equal(args[args.indexOf('--tools') + 1], '', 'the planner has no tools'); assert.ok(args.includes('--strict-mcp-config')); assert.match(say, /Team call/); assert.match(say, /11:00 to 23:00/); assert.equal(row(d, 'day:plan', noon).why, 'Ready for you to approve');
});
test('approving keeps the real due date, waits for the Mac to write it, and only what you kept', async () => {
  const d = fresh(), a = d.add('Send the deck'), b = d.add('Buy shoes'); a.due = at(17) + 3 * 24 * H; d.days.take({ events: [] });
  answer({ blocks: [{ id: 'task:' + a.id, start: '13:00', minutes: 45, why: '' }, { id: 'task:' + b.id, start: '15:00', minutes: 30, why: '' }], ideas: [{ text: 'Draft an agenda', who: 'claude', due: 'soon', why: '', area: 'Business' }] });
  await d.days.plan('', false, noon); await d.act('day:plan', 'accept', 'b0,i0'); assert.equal(a.slot, at(13)); assert.equal(a.due, at(17) + 3 * 24 * H); assert.equal(b.slot, undefined); assert.equal(row(d, 'task:' + a.id, noon).due, at(13)); assert.ok(d.store.data.tasks.some((t) => t.text === 'Draft an agenda' && t.who === 'claude'));
  const [k] = d.state(noon).day.jobs; assert.equal(k.state, 'add'); d.days.take({ events: [event('Send the deck', at(13), at(13, 45), { mine: k.id })], made: [{ id: k.id }], blocks: [{ id: k.id, from: at(13), to: at(13, 45) }] }, noon); assert.equal(d.store.data.blocks[0].state, 'on'); assert.equal(d.state(noon).day.jobs.length, 0);
  assert.equal(row(d, 'task:' + a.id, at(13, 5)).why, 'Planned for now'); assert.equal(row(d, 'task:' + a.id, at(13, 5)).group, 'need');
  // Moved in the calendar, then deleted there.
  d.days.take({ events: [], blocks: [{ id: k.id, from: at(16), to: at(17) }] }, noon); assert.equal(a.slot, at(16)); d.days.take({ events: [], blocks: [] }, noon); assert.equal(a.slot, undefined); assert.equal(d.store.data.blocks.length, 0);
});
test('a new meeting on top of the plan is said once, and can be left', async () => {
  const d = fresh(), a = d.add('Write the page'); d.days.take({ events: [] }); answer({ blocks: [{ id: 'task:' + a.id, start: '14:00', minutes: 60, why: '' }] }); await d.days.plan('', false, noon); d.days.act('accept', '', noon); assert.equal(row(d, 'day:plan', noon), undefined);
  d.days.take({ events: [event('Lunch, moved', at(14, 30), at(15)), event('Free', at(14), at(15), { busy: false })] }, noon); assert.equal(row(d, 'day:plan', noon).title, 'Lunch, moved landed on your plan'); d.days.act('fine', '', noon); assert.equal(row(d, 'day:plan', noon), undefined);
  d.days.act('clear', '', noon); assert.equal(a.slot, undefined); assert.deepEqual(d.state(noon).day.jobs.map((k: any) => k.state), ['drop']); d.days.take({ events: [], made: [{ id: d.store.data.blocks[0].id }], blocks: [] }, noon); assert.equal(d.store.data.blocks.length, 0);
});
test('deleting a task or a goal frees the time set aside for it, on the calendar too', async () => {
  const d = fresh(), a = d.add('Weigh in'), b = d.add('Call Sam'), c = d.add('Keep me'), g = { id: 'g1', title: 'Run a 5k', state: 'on', at: Date.now(), draft: [], log: [], said: [] } as any; d.store.data.goals.push(g); a.goal = 'g1'; d.days.take({ events: [] });
  answer({ blocks: [a, b, c].map((t, n) => ({ id: 'task:' + t.id, start: `${13 + n}:00`, minutes: 30, why: '' })) }); await d.days.plan('', false, noon); d.days.act('accept', '', noon); assert.equal(d.state(noon).day.blocks.length, 3);
  await d.act('goal:g1', 'delete'); await d.act('task:' + b.id, 'delete'); assert.deepEqual(d.state(noon).day.blocks.map((k: any) => k.title), ['Keep me']); assert.deepEqual(d.state(noon).day.jobs.map((k: any) => k.state), ['drop', 'drop', 'add']);
});
test('what you delete can come back for 30 days, after a restart too, and only once', async () => {
  const d = fresh(), a = d.add('Weigh in every Monday 9am'), b = d.add('Call Sam'), old = d.add('Bought shoes'), g = { id: 'g1', title: 'Run a 5k', text: 'Run a 5k', area: 'Health', state: 'on', created: Date.now(), note: '', draft: [], log: [], said: [] } as any; d.store.data.goals.push(g); a.goal = old.goal = 'g1'; old.done = Date.now();
  await d.act('goal:g1', 'delete'); await d.act('task:' + b.id, 'delete'); assert.equal(d.state().goals.length, 0); assert.deepEqual(d.state().gone.map((x: any) => [x.title, x.goal, x.steps]), [['Call Sam', false, 0], ['Run a 5k', true, 1]]);
  const e = new Docket(new Store(d.store.dir), async () => {}); all.push(e); assert.match(String(await e.act('goal:g1', 'restore')), /back/); const t = e.store.task(a.id)!; assert.equal(t.every, a.every); assert.equal(t.goal, 'g1'); assert.equal(e.state().goals[0].title, 'Run a 5k'); assert.equal(e.store.data.tasks.length, 2);
  await assert.rejects(e.act('goal:g1', 'restore'), /can't come back/); e.store.data.gone[0].at -= 31 * 24 * H; assert.equal(e.state().gone.length, 0);
});
test('a suggestion already on the list is not suggested again', async () => {
  const d = fresh(); d.add('Write three questions'); d.days.take({ events: [] }); const idea = (text: string) => ({ text, who: 'you', due: 'soon', why: '', area: 'Business' });
  answer({ ideas: [idea('write three questions'), idea('Draft an agenda'), idea('Draft an agenda')] }); await d.days.plan('', false, noon); assert.deepEqual(d.store.data.plan!.ideas.map((x) => x.text), ['Draft an agenda']);
});
test('finishing a planned repeating task finishes the round you were shown', async () => {
  const d = fresh(), t = d.add('stretch every day at 7am'); t.due = at(23); t.slot = at(9) - 24 * H; await d.act('task:' + t.id, 'done', '', t.slot); assert.equal(t.slot, undefined); assert.ok(t.due! > at(23)); await d.act('task:' + t.id, 'when', 'tomorrow 9am'); assert.equal(t.slot, undefined);
});
test('mornings: once a day, only with the switch on, and a failure says why', async () => {
  const d = fresh(), eight = new Date(); eight.setHours(8, 0, 0, 0); d.days.morning(eight.getTime()); assert.equal(d.store.data.plan, undefined); d.store.data.mornings = true; writeFileSync(join(T, 'answer'), JSON.stringify({ type: 'result', is_error: true, result: "You've hit your limit" }));
  d.days.morning(new Date(eight).setHours(15)); assert.equal(d.store.data.plan, undefined); d.days.morning(eight.getTime()); assert.equal(d.store.data.plan!.state, 'thinking'); for (let n = 0; n < 300 && d.store.data.plan!.state === 'thinking'; n++) await new Promise((r) => setTimeout(r, 20)); assert.equal(d.store.data.plan!.state, 'stuck'); assert.equal(d.store.data.plan!.why, "You've hit your limit"); const p = d.store.data.plan; d.days.morning(eight.getTime() + M); assert.equal(d.store.data.plan, p);
});
test('Acme never gets in, goals hear only how full days are, and nothing of the calendar is written down', async () => {
  const d = fresh(); d.days.take({ events: [event('Acme standup', at(10), at(11)), event('1:1', at(12), at(13), { calendar: 'Acme' }), event('Dentist', at(14), at(16))] }, noon); assert.deepEqual(d.state(noon).day.events.map((e: any) => e.title), ['Dentist']);
  assert.match(d.days.load(noon), /2 hours busy/); assert.doesNotMatch(d.days.load(noon), /Dentist/); d.store.save(); assert.doesNotMatch(readFileSync(join(d.store.dir, 'docket.json'), 'utf8'), /Dentist/); d.days.take({ off: true }); assert.equal(d.state(noon).day.calendar, false);
});
test('no website can hand over a calendar', async () => {
  const s = start({ port: 0, docket: fresh() }); await new Promise((r) => s.server.once('listening', r)); const u = `http://127.0.0.1:${(s.server.address() as any).port}`, post = (h = {}) => fetch(u + '/api/calendar', { method: 'POST', headers: { 'Content-Type': 'application/json', ...h }, body: JSON.stringify({ events: [event('Dentist', at(14), at(16))] }) });
  assert.equal((await post()).status, 200); assert.equal((await post({ Origin: 'https://evil.example' })).status, 403); assert.equal(s.docket.state().day.calendar, true); s.close();
});
test('an idea can start early, and approving the day never adds it again', async () => {
  const d = fresh(), a = d.add('Send the deck'); d.days.take({ events: [] }); answer({ blocks: [{ id: 'task:' + a.id, start: '13:00', minutes: 45, why: '' }], ideas: [{ text: 'Ring the venue', who: 'you', due: 'soon', why: '', area: 'Business' }] }); await d.days.plan('', false, noon);
  await d.act('day:plan', 'begin', '0 Ring the venue'); const p = d.store.data.plan!; assert.ok(p.ideas[0].task); assert.equal(p.state, 'review'); d.days.act('accept', 'b0,i0', noon); assert.equal(d.store.data.tasks.filter((t) => t.text === 'Ring the venue').length, 1);
});
