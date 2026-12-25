import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, readFileSync, realpathSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, test } from 'node:test';

const T = realpathSync(mkdtempSync(join(tmpdir(), 'ahead-'))), bin = join(T, 'bin'); for (const d of [bin, join(T, 'code'), join(T, 'login'), join(T, 'desk')]) mkdirSync(d, { recursive: true });
Object.assign(process.env, { DOCKET_VAULT: 'memory', DOCKET_LINEAR_URL: 'http://127.0.0.1:9/graphql', DOCKET_DATA: join(T, 'data'), DOCKET_LOGINS: join(T, 'login'), DOCKET_ROOTS: join(T, 'code'), DOCKET_DESKTOP: join(T, 'desk'), DOCKET_GITHUB: 'off', PATH: bin + ':' + process.env.PATH });
writeFileSync(join(T, 'calls'), ''); writeFileSync(join(bin, 'claude'), `#!${process.execPath}
const fs = require('fs'), a = process.argv.slice(2); if (a[0] === 'agents') { console.log('[]'); process.exit(); } const say = fs.readFileSync(0, 'utf8');
fs.appendFileSync(${JSON.stringify(join(T, 'calls'))}, JSON.stringify({ a, say }) + '\\n'); console.log(${JSON.stringify(JSON.stringify({ type: 'result', is_error: false, structured_output: { small: 'Send this reply', minutes: 5, finishes: false, cards: [], text: 'Hi, Saturday works.' } }))});
`, { mode: 0o755 });
const { Docket } = await import('../lib/docket.ts'), { Store } = await import('../lib/store.ts'), { ahead } = await import('../lib/ahead.ts');
const M = 60_000, H = 60 * M, DAY = 24 * H, all: any[] = [], fresh = () => { const d: any = new Docket(new Store(mkdtempSync(join(T, 'd-'))), async () => {}); all.push(d); return d; };
/** Ten in the morning, two days from now, so nothing here depends on when the tests run. */
const now = (() => { const d = new Date(Date.now() + 2 * DAY); d.setHours(10, 0, 0, 0); return d.getTime(); })(), at = (h: number, days = 0, m = 0) => { const d = new Date(now); d.setDate(d.getDate() + days); d.setHours(h, m, 0, 0); return d.getTime(); };
const task = (d: any, text: string, due?: number, more = {}) => Object.assign(d.store.add(text, '', now), { due, ...more }), mail = (id = 'mail01') => ({ id, from: 'Dana', subject: 'Venue', url: 'https://mail.google.com/x', at: now - H, want: 'A yes or no about Saturday' });
const cal = (title: string, from: number, to: number, more = {}) => ({ id: title, title, from, to, allDay: false, busy: true, calendar: 'Home', color: '#5266eb', ...more }), see = (d: any, events: any = [], t = now) => ahead(d.store, events, t), names = (day: any) => day.items.map((i: any) => `${i.kind}: ${i.title}`);
const settled = async (t: any) => { for (let n = 0; n < 300 && t.prep?.state === 'thinking'; n++) await new Promise((r) => setTimeout(r, 20)); return t.prep; }, calls = () => readFileSync(join(T, 'calls'), 'utf8').trim().split('\n').filter(Boolean).map((l) => JSON.parse(l));
after(() => { for (const d of all) { d.crew.close(); d.goals.close(); d.days.close(); d.loop.close(); d.mails.close(); } });

test('calendar, mail, goal steps, to-dos and Claude’s work make one line in the order they happen', () => {
  const d = fresh(); task(d, 'Answer Dana', at(15, 1), { mail: mail() }); task(d, 'Run 20 minutes', at(18, 1), { goal: 'g1' }); task(d, 'Pay the bill', at(12, 1)); task(d, 'Compare shoes', at(16, 1), { who: 'claude' });
  const v = see(d, [cal('Standup', at(10, 1), at(11, 1))]); assert.equal(v.days.length, 7); assert.deepEqual(names(v.days[1]), ['event: Standup', 'todo: Pay the bill', 'mail: Answer Dana', 'agent: Compare shoes', 'goal: Run 20 minutes']); assert.equal(v.days[1].busy, 60); assert.equal(v.days[2].busy, 0);
});
test('what is past, finished or already with an agent stays out, and far-off things wait in later', () => {
  const d = fresh(); task(d, 'Late', at(8)); task(d, 'Done', at(12, 1), { done: now }); task(d, 'Next month', at(9, 30)); task(d, 'No date'); const v = see(d, [cal('Over', at(8), at(9)), cal('On now', at(9), at(11))]);
  assert.deepEqual(v.days.flatMap(names), ['event: On now']); assert.deepEqual(v.later.map((i: any) => i.title), ['Next month']);
});
test('something with only a day gets a free moment, never on top of a meeting or another suggestion', () => {
  const d = fresh(); const a = task(d, 'Step', at(9, 1), { goal: 'g1' }), b = task(d, 'Chore', at(9, 1)); const v = see(d, [cal('Workshop', at(9, 1), at(11, 1))]), of = (t: any) => v.days[1].items.find((i: any) => i.key === 'task:' + t.id);
  assert.equal(of(a).loose, true); assert.equal(of(a).fit, at(11, 1)); assert.ok(of(b).fit >= of(a).fit + of(a).minutes * M); assert.equal(a.slot, undefined, 'nothing moves until you say so');
  // Without a calendar Docket can't know what's free, so it doesn't pretend to.
  assert.equal(ahead(d.store, null, now).days[1].items.every((i: any) => i.fit === undefined), true);
});
test('no more than three moments a day, and none on a day that is full', () => {
  const d = fresh(); for (let n = 0; n < 5; n++) task(d, 'Thing ' + n, at(9, 1)); assert.equal(see(d).days[1].items.filter((i: any) => i.fit).length, 3);
  assert.equal(see(d, [cal('All of it', at(8, 1), at(23, 1))]).days[1].items.filter((i: any) => i.fit).length, 0);
});
test('two meetings at once say so, and an all-day thing blocks nothing', () => {
  const d = fresh(); task(d, 'Chore', at(9, 1)); const v = see(d, [cal('One', at(13, 1), at(14, 1)), cal('Two', at(13, 1, 30), at(15, 1)), cal('Holiday', at(0, 1), at(0, 2), { allDay: true })]).days[1];
  assert.equal(v.items.find((i: any) => i.title === 'One').over, 'Two'); assert.equal(v.items.find((i: any) => i.title === 'Two').over, 'One'); assert.equal(v.items[0].title, 'Holiday'); assert.equal(v.items.find((i: any) => i.title === 'Chore').fit, at(9, 1));
});
test('mail nobody has answered is owed, until it has a time of its own', () => {
  const d = fresh(), t = task(d, 'Answer Dana', undefined, { mail: mail() }); assert.deepEqual(see(d).owed.map((i: any) => i.key), ['task:' + t.id]); t.due = at(15, 1); assert.equal(see(d).owed.length, 0); assert.deepEqual(names(see(d).days[1]), ['mail: Answer Dana']);
});
test('setting a time puts it there, one press gives it back, and the past is refused', async () => {
  const d = fresh(), t = task(d, 'Step', undefined, { goal: 'g1' }), soon = Date.now() + 26 * H; d.days.take({ events: [], blocks: [] });
  assert.equal(await d.act('day:ahead', 'fit', `task:${t.id}@${soon}`), 'Set.'); assert.equal(t.slot, soon); assert.deepEqual(d.store.data.blocks.map((b: any) => [b.task, b.from, b.state]), [[t.id, soon, 'add']]);
  // Choosing another time moves it. It never ends up on the calendar twice.
  await d.act('day:ahead', 'fit', `task:${t.id}@${soon + H}`); assert.equal(t.slot, soon + H); assert.equal(d.store.data.blocks.filter((b: any) => b.state !== 'drop').length, 1);
  await d.act('day:ahead', 'free', `task:${t.id}`); assert.equal(t.slot, undefined); assert.equal(d.store.data.blocks.filter((b: any) => b.state !== 'drop').length, 0);
  await assert.rejects(d.act('day:ahead', 'fit', `task:${t.id}@${Date.now() - H}`), /passed/); await assert.rejects(d.act('day:ahead', 'fit', 'nonsense'), /passed/); await assert.rejects(d.act('day:ahead', 'burn', ''), /can't be done/);
});
test('Claude gets you ready for something on your calendar, once', async () => {
  const d = fresh(), from = Date.now() + 26 * H, e = cal('Coffee with Sam', from, from + H), key = `cal:${e.id}@${from}`; d.days.take({ events: [e], blocks: [] }); assert.equal(await d.act('day:ahead', 'ready', key), 'Claude is getting you ready.');
  const t = d.store.data.tasks[0]; assert.equal(t.text, 'Get ready for Coffee with Sam'); assert.ok(t.due < from); assert.equal((await settled(t)).text, 'Hi, Saturday works.'); assert.match(calls().at(-1).say, /<event>\nCoffee with Sam/);
  await d.act('day:ahead', 'ready', key); assert.equal(d.store.data.tasks.length, 1); const it = d.state().ahead.days.flatMap((x: any) => x.items); assert.equal(it.find((i: any) => i.key === key).help, 'task:' + t.id); assert.equal(it.filter((i: any) => i.key === 'task:' + t.id).length, 0, 'it sits on the event, not beside it');
  await assert.rejects(d.act('day:ahead', 'ready', 'cal:gone@1'), /isn't on your calendar/);
});
test('with the morning switch on, a reply is written before you ask, one at a time and only once', async () => {
  const d = fresh(); d.loop.ready = true; const a = task(d, 'Answer Dana', undefined, { mail: mail() }), b = task(d, 'Answer Lee', undefined, { mail: mail('mail02') }), tick = () => d.loop.tick(d.state(now).items, () => true, now);
  d.store.data.mornings = false; d.store.data.loop = undefined; tick(); assert.equal([a, b].some((t: any) => t.prep), false, 'off means off');
  d.store.data.mornings = true; tick(); assert.equal([a, b].filter((t: any) => t.prep).length, 1); await settled([a, b].find((t: any) => t.prep)); tick(); await settled(a); await settled(b); assert.equal([a, b].every((t: any) => t.prep?.state === 'ready'), true);
  const n = calls().length; tick(); assert.equal(calls().length, n); assert.match(calls().map((c) => c.say).join(), /What they want: A yes or no about Saturday/); assert.equal(calls().at(-1).a.at(-1), '', 'and it still has no tools');
  d.store.data.loop.early = 8; const c = task(d, 'Answer Kim', undefined, { mail: mail('mail03') }); tick(); assert.equal(c.prep, undefined, 'eight a day is the most');
});
