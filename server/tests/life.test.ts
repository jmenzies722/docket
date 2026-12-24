import assert from 'node:assert/strict';
import { execFile } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, realpathSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, test } from 'node:test';

const T = realpathSync(mkdtempSync(join(tmpdir(), 'life-'))), bin = join(T, 'bin'), roots = join(T, 'code'); for (const d of [bin, roots, join(T, 'login'), join(T, 'desk')]) mkdirSync(d, { recursive: true });
Object.assign(process.env, { DOCKET_VAULT: 'memory', DOCKET_LINEAR_URL: 'http://127.0.0.1:9/graphql', DOCKET_DATA: join(T, 'data'), DOCKET_LOGINS: join(T, 'login'), DOCKET_ROOTS: roots, DOCKET_NEVER: 'acme', DOCKET_DESKTOP: join(T, 'desk'), DOCKET_GITHUB: 'off', PATH: bin + ':' + process.env.PATH, ANTHROPIC_API_KEY: 'should-never-reach-an-agent' });
// A stand-in for Claude: it plans goals, and does desk work by writing one file.
writeFileSync(join(bin, 'claude'), `#!${process.execPath}
const fs = require('fs'), a = process.argv.slice(2); if (a[0] === 'agents') { console.log('[]'); process.exit(); }
const say = fs.readFileSync(0, 'utf8'), out = (o) => console.log(JSON.stringify(o)); fs.appendFileSync(${JSON.stringify(join(T, 'calls'))}, JSON.stringify({ a, say, key: process.env.ANTHROPIC_API_KEY, cwd: process.cwd() }) + '\\n');
const day = (n) => { const d = new Date(Date.now() + n * 864e5); return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0'); };
if (a.includes('--no-session-persistence')) { if (/fail me/.test(say)) return out({ type: 'result', is_error: true, result: "You've hit your limit, resets 3pm" });
  return out({ type: 'result', is_error: false, structured_output: { title: 'Get 10 paying customers', area: 'Business', by: day(30), measure: /no number/.test(say) ? null : { what: 'paying customers', start: 2, target: 10 }, note: 'This assumes a price is set.', steps: [
    { text: /shorter/.test(say) ? 'List three leads' : 'List 20 shops to contact', who: 'claude', due: day(0), done: 'A list with links', every: '', project: 'not-a-project' }, { text: 'Send the first five emails', who: 'you', due: day(2), done: 'Five emails sent', every: '', project: '' }, { text: 'Talk to one customer', who: 'you', due: day(3), done: 'Notes from a call', every: 'week', project: '' }] } }); }
out({ type: 'system', subtype: 'init' }); fs.writeFileSync('leads.md', '# Leads\\n'); out({ type: 'result', is_error: false, structured_output: { outcome: 'finished', summary: 'Found them.', question: '', options: [], checks: [] } });
`, { mode: 0o755 });
const { Docket } = await import('../lib/docket.ts'), { Store } = await import('../lib/store.ts'), { next, when } = await import('../lib/when.ts'), { areaOf } = await import('../lib/areas.ts'), { start } = await import('../server.ts'), { CONFIG } = await import('../lib/config.ts');
const all: any[] = [], opened: string[] = [], fresh = () => { const d = new Docket(new Store(mkdtempSync(join(T, 'd-'))), async (u: string) => { opened.push(u); }); all.push(d); return d; }, HOUR = 3_600_000, DAY = 24 * HOUR;
const until = async (f: () => unknown, ms = 8000) => { for (const s = Date.now(); Date.now() - s < ms;) { if (f()) return; await new Promise((r) => setTimeout(r, 15)); } throw new Error('It never happened'); };
const row = (d: any, t: any) => d.state().items.find((i: any) => i.key === 'task:' + (t.id ?? t)), planned = async (d: any, text: string) => { const g = d.goals.add(text); await until(() => g.state !== 'planning'); return g; };
after(() => { for (const d of all) { d.crew.close(); d.goals.close(); } });

test('dates are read the way you say them, and only when you mean them', () => {
  const now = new Date(2026, 11, 24, 14, 20).getTime(), at = (s: string) => { const w = when(s, now), d = w.due && new Date(w.due); return [w.text, d ? `${d.getMonth() + 1}/${d.getDate()} ${d.getHours()}:${String(d.getMinutes()).padStart(2, '0')}` : '', w.every ?? '']; };
  for (const [s, ...want] of [['call the bank tomorrow 9am', 'call the bank', '12/25 9:00', ''], ['remind me to stretch every day at 7am', 'stretch', '12/25 7:00', 'day'], ['ping Ian in 2 hours', 'ping Ian', '12/24 16:20', ''], ['Friday send the deck', 'send the deck', '12/25 9:00', ''], ['ship it today', 'ship it', '12/24 17:00', ''], ['dentist jan 5 at 3pm', 'dentist', '1/5 15:00', ''], ['gym every monday 6pm', 'gym', '12/28 18:00', 'week'], ['pay rent every month on the 1st', 'pay rent', '1/1 9:00', 'month'], ['pay the bill every month on jan 3', 'pay the bill', '1/3 9:00', 'month'], ['back up every month', 'back up', '1/24 9:00', 'month'], ['send it on the 31st', 'send it', '12/31 9:00', ''], ['finish the 2nd draft', 'finish the 2nd draft', '', ''],
    ['show today on the widget', 'show today on the widget', '', ''], ['read chapter 4', 'read chapter 4', '', ''], ['plan the march', 'plan the march', '', ''], ['call at 25:00', 'call at 25:00', '', ''], ['pay Sam feb 30', 'pay Sam feb 30', '', ''], ['tomorrow', 'tomorrow', '', '']]) assert.deepEqual(at(s), want, s);
  const jan31 = new Date(2027, 0, 31, 9).getTime(), feb = new Date(next(jan31, 'month', jan31)); assert.deepEqual([feb.getMonth(), feb.getDate()], [1, 28]); const fri = new Date(2026, 11, 25, 9).getTime(); assert.equal(new Date(next(fri, 'weekday', fri)).getDay(), 1); assert.equal(new Date(next(fri, 'day', fri + 10 * DAY)).getDate(), 5);
});
test('things sort themselves, and you can move them', async () => {
  assert.deepEqual(['email the sponsor about pricing', 'book a dentist appointment', 'pay the credit card', 'buy a birthday gift for mom', 'study for the CKA exam', 'fix the login bug', 'hello there'].map((s) => areaOf(s)), ['Business', 'Health', 'Money', 'People', 'Learning', 'Code', '']); assert.equal(areaOf('polish it', 'sable'), 'Code');
  const d = fresh(), t = d.add('email the sponsor'); assert.equal(row(d, t).area, 'Business'); await d.act('task:' + t.id, 'area', 'Money'); assert.equal(row(d, t).area, 'Money'); await assert.rejects(() => d.act('task:' + t.id, 'area', 'Nope'), /areas/);
});
test('a reminder comes to you when it is due, and keeps asking until you answer', async () => {
  const d = fresh(), t = d.add('call the bank tomorrow 9am'), now = Date.now(); assert.equal(row(d, t).group, 'next'); t.due = now - HOUR / 2; let i = row(d, t); assert.deepEqual([i.group, i.why], ['need', 'Due now']); const at = i.at;
  t.due = now - 2 * DAY - HOUR; i = row(d, t); assert.match(i.why, /2 days ago\. Did you do it/); assert.ok(i.at > at - 2 * HOUR, 'a new day makes it news again'); await d.act('task:' + t.id, 'when', 'tomorrow'); assert.equal(row(d, t).group, 'next'); await assert.rejects(() => d.act('task:' + t.id, 'when', 'soonish'), /Try something like/); await d.act('task:' + t.id, 'when', ''); assert.equal(t.due, undefined);
});
test('a repeating one comes back, keeps its own day, and can be undone', async () => {
  const d = fresh(), t = d.add('review money every friday'), key = 'task:' + t.id, first = t.due!; t.due = Date.now() - HOUR; const due = t.due; await d.act(key, 'when', 'in 2 hours'); assert.equal(t.anchor, due); t.due = Date.now() - 1;
  assert.equal(await d.act(key, 'done', 'looked at it'), 'Done until next time.'); assert.equal(t.done, undefined); assert.equal(t.due, next(due, 'week', Date.now())); assert.ok(first); const done = d.state().items.filter((i: any) => i.group === 'done'); assert.equal(done.length, 1); assert.equal(done[0].proof, 'looked at it');
  await d.act(done[0].key, 'undo'); assert.equal(d.state().items.filter((i: any) => i.group === 'done').length, 0); assert.ok(t.due! <= Date.now()); assert.equal(d.store.data.tasks.length, 1);
});
test('a goal becomes a plan you approve, and progress is the real number', async () => {
  const d = fresh(), g = await planned(d, 'get 10 paying customers by the end of next month'), key = 'goal:' + g.id; assert.equal(g.state, 'review'); assert.equal(g.draft[0].project, ''); assert.equal(d.store.data.tasks.length, 0, 'nothing lands on the list before you say so'); assert.equal(d.state().items[0].key, key); assert.equal(d.state().items[0].group, 'need');
  const call = JSON.parse(readFileSync(join(T, 'calls'), 'utf8').trim().split('\n').at(-1)!); assert.equal(call.a[call.a.indexOf('--tools') + 1], ''); assert.equal(call.key, undefined); assert.match(call.say, /by the end of next month/);
  await d.act(key, 'tell', 'make it shorter'); await until(() => g.state === 'review'); assert.equal(g.draft[0].text, 'List three leads'); await d.act(key, 'accept', '0,1'); const v = () => d.state().goals[0]; assert.equal(v().steps, 2); assert.equal(v().progress, 0); assert.equal(v().next, 'List three leads');
  const [a, , ask] = d.store.data.tasks as any[]; assert.equal(ask.ask, true); assert.equal(row(d, ask).number, 'paying customers'); await d.act('task:' + a.id, 'done'); assert.equal(v().finished, 1); assert.equal(v().progress, 0, 'ticking a step is not the same as getting there'); assert.equal(v().proved, 0);
  await assert.rejects(() => d.act('task:' + ask.id, 'done', 'lots'), /Type a number/); await d.act('task:' + ask.id, 'done', '6'); assert.equal(v().progress, 0.5); assert.equal(v().measure.now, 6); await d.act('task:' + ask.id, 'undo'); assert.equal(v().measure.now, 2);
  await d.act(key, 'number', '10'); assert.equal(d.state().items.find((i: any) => i.key === key).why, 'You hit your number'); await d.act(key, 'done'); assert.equal(v().state, 'done'); await d.act(key, 'delete'); assert.equal(d.state().goals.length, 0); assert.deepEqual(d.store.data.tasks.map((t: any) => t.text), ['List three leads', ], 'what you finished stays');
});
test('without a number, progress is finished steps, and a failed plan says why', async () => {
  const d = fresh(), g = await planned(d, 'no number: tidy the garage'); await d.act('goal:' + g.id, 'accept'); const v = () => d.state().goals[0]; assert.equal(v().steps, 2, 'a habit never counts as a finished step'); await d.act(v().keys[0], 'done'); assert.equal(v().progress, 0.5);
  const b = await planned(d, 'fail me'); assert.equal(b.state, 'stuck'); assert.match(d.state().goals[1].why, /hit your limit/); await assert.rejects(() => d.act('goal:' + b.id, 'accept'), /no plan/);
});
test('Claude does business work in its own folder, and you keep it or not', async () => {
  const d = fresh(), g = await planned(d, 'get customers'); await d.act('goal:' + g.id, 'accept'); const t = d.store.data.tasks[0], key = 'task:' + t.id; await d.act(key, 'give'); await until(() => t.job?.state === 'review'); const i = row(d, t); assert.equal(i.why, 'Ready to read'); assert.equal(i.job.desk, true); assert.deepEqual(i.job.files.map((f: any) => f.path), ['leads.md']);
  const c = readFileSync(join(T, 'calls'), 'utf8').trim().split('\n').map((l) => JSON.parse(l)).find((x) => x.cwd.includes(t.id)); assert.match(c.say, /one step of a goal: Get 10 paying customers/); assert.match(c.say, /A list with links/); const s = JSON.parse(c.a[c.a.indexOf('--settings') + 1]); assert.deepEqual(s.permissions.allow, ['WebSearch', 'WebFetch']); assert.equal(s.sandbox.enabled && !s.sandbox.allowUnsandboxedCommands, true); assert.ok(c.a.includes('--strict-mcp-config'));
  const dir = join(d.store.dir, 'files', g.id); assert.ok(!existsSync(join(dir, 'leads.md'))); assert.equal(await d.act(key, 'approve', i.job.tree), 'Kept in your files.'); assert.ok(existsSync(join(dir, 'leads.md'))); assert.equal(d.state().goals[0].proved, 1); await d.act(key, 'files'); assert.equal(opened.at(-1), dir);
  await assert.rejects(() => d.act('task:' + d.add('fix the crash').id, 'give'), /Pick a project/);
});
test('Claude only starts things by itself after you turn that on, one at a time', async () => {
  const d = fresh(); for (const s of ['research sponsors', 'draft a newsletter', 'compare pricing pages', 'write a proposal']) { const t = d.add(s); await d.act('task:' + t.id, 'who', 'claude'); } const mine = d.add('call a client'); await d.refresh(true); const jobs = () => d.store.data.tasks.filter((t: any) => t.job); assert.equal(jobs().length, 0);
  d.auto(true); await until(() => jobs().length === 1 && jobs()[0].job!.state === 'review'); for (let n = 2; n <= CONFIG.waiting; n++) { await d.refresh(true); await until(() => jobs().length === n && jobs().every((t: any) => t.job.state === 'review')); }
  await d.refresh(true); await d.refresh(true); assert.equal(jobs().length, CONFIG.waiting, 'it waits for you to catch up'); assert.equal(mine.job, undefined); assert.equal(jobs()[0].job!.auto, true); d.auto(false);
});
test('a Claude session can take the next task and hand it back with proof', async () => {
  const d = fresh(), s = start({ port: 0, docket: d }); await new Promise((r) => s.server.once('listening', r)); const port = String((s.server.address() as any).port), t = d.add('research sponsors'); await d.act('task:' + t.id, 'who', 'claude'); d.add('call mom');
  const p = execFile(process.execPath, [join(import.meta.dirname, '../bin/mcp')], { env: { ...process.env, CLAUDE_PROJECT_DIR: T, DOCKET_PORT: port } }), wait = new Map<number, (v: any) => void>(); let n = 0, buf = ''; p.stdout!.on('data', (x) => { buf += x; let i; while ((i = buf.indexOf('\n')) >= 0) { const m = JSON.parse(buf.slice(0, i)); buf = buf.slice(i + 1); wait.get(m.id)?.(m); } });
  const tool = async (name: string, a = {}) => { const id = ++n, r: any = await new Promise((ok) => { wait.set(id, ok); p.stdin!.write(JSON.stringify({ jsonrpc: '2.0', id, method: 'tools/call', params: { name, arguments: a } }) + '\n'); }); return [!!r.result.isError, r.result.content[0].text]; };
  try {
    assert.match((await tool('start_task'))[1], new RegExp(`id ${t.id}.*\\n\\nresearch sponsors`)); assert.equal(row(d, t).why, 'A Claude session has it'); assert.match((await tool('start_task'))[1], /Nothing on the list is marked/); assert.equal((await tool('start_task', { id: t.id }))[0], true);
    assert.equal((await tool('finish_task', { id: t.id, proof: 'sponsors.md has 12' }))[0], false); assert.equal(row(d, t).proof, 'sponsors.md has 12'); const [, added] = await tool('add_task', { text: 'send the invoice', when: 'tomorrow 9am' }); assert.match(added, /Reminder: .*9:00/); const id = /id: (\w+)/.exec(added)![1];
    assert.match((await tool('set_reminder', { id, when: 'every monday' }))[1], /every week/); assert.equal((await tool('add_task', { text: 'x', when: 'whenever' }))[0], true); assert.match((await tool('add_goal', { goal: 'get customers' }))[1], /approve/); await until(() => d.store.data.goals[0]?.state === 'review'); assert.match((await tool('list_goals'))[1], /plan waiting for the user/);
  } finally { p.kill(); s.close(); }
});
test('what you do on a phone away from home lands once, meaning what it meant then', async () => {
  const d = fresh(), typed = Date.now() - 2 * 86_400_000, id = '0123456789', t = d.add('call the bank tomorrow 9am', undefined, undefined, '', '', { id, typed }), want = new Date(typed); want.setDate(want.getDate() + 1); want.setHours(9, 0, 0, 0);
  assert.equal(t.id, id); assert.equal(t.due, want.getTime()); assert.equal(row(d, t).group, 'need'); assert.equal(d.add('call the bank tomorrow 9am', undefined, undefined, '', '', { id, typed }), t); assert.equal(d.store.data.tasks.length, 1);
  const at = Date.now() + 5 * 86_400_000; await d.act('task:' + id, 'when', `@${at} week`); assert.deepEqual([t.due, t.every], [at, 'week']); await d.act('task:' + id, 'done', '', at); const then = t.due!; assert.ok(then > at); await d.act('task:' + id, 'done', '', at); assert.equal(t.due, then, 'the same round is not finished twice');
  await d.act('task:' + id, 'when', `@${at} once`); assert.deepEqual([t.due, t.every], [at, undefined]); assert.notEqual(d.add('x', undefined, undefined, '', '', { id: '../../etc' }).id, '../../etc');
});
test('the phone is given the name this Mac has on the Wi-Fi, not the one in the terminal', async () => { const { wifiName } = await import('../lib/phone.ts'); assert.equal(wifiName(() => 'Study-Mac\n'), 'Study-Mac.local'); assert.match(wifiName(() => { throw new Error('x'); }), /^[^.].*\.local$/); assert.doesNotMatch(wifiName(() => ''), /\.local\.local$/); });
test('one step of a plan can start right away, and the rest still waits for you', async () => {
  const d = fresh(), g = await planned(d, 'get customers'), key = 'goal:' + g.id, words = (n: number) => `${n} ${g.draft[n].text}`, n = g.draft.findIndex((s: any) => s.who === 'claude' && !s.every), m = g.draft.findIndex((s: any) => s.who === 'you'); assert.ok(n >= 0 && m >= 0);
  await assert.rejects(() => d.act(key, 'begin', `${n} Something else`), /plan changed/); await assert.rejects(() => d.act(key, 'begin', '99 x'), /plan changed/); assert.equal(d.store.data.tasks.length, 0);
  const two = await Promise.allSettled([d.act(key, 'begin', words(n)), d.act(key, 'begin', words(n))]); assert.deepEqual(two.map((x) => x.status), ['fulfilled', 'rejected'], 'pressing twice starts one agent'); assert.equal(d.store.data.tasks.length, 1); const t = d.store.data.tasks[0]; assert.equal(t.goal, g.id); assert.equal(g.state, 'review'); await until(() => t.job?.state === 'review');
  assert.equal(await d.act(key, 'begin', words(m)), 'It’s at the top of your list.'); assert.equal(row(d, g.draft[m].task).group, 'need'); const texts = g.draft.map((s: any) => s.text); if (g.state === 'review') await d.act(key, 'accept', ''); assert.equal(g.state, 'on'); assert.deepEqual(d.store.data.tasks.filter((x: any) => !x.ask).map((x: any) => x.text).sort(), texts.sort(), 'nothing is added twice');
});
test('a step that can not start leaves the plan as it was', async () => {
  const d = fresh(), g = await planned(d, 'get customers'), n = g.draft.findIndex((s: any) => s.who === 'claude' && !s.every); g.area = 'Code'; g.draft[n].project = ''; await assert.rejects(() => d.act('goal:' + g.id, 'begin', `${n} ${g.draft[n].text}`), /Pick a project/); assert.equal(d.store.data.tasks.length, 0); assert.equal(g.draft[n].task, undefined); assert.equal(g.state, 'review');
});
