import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, readFileSync, realpathSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, test } from 'node:test';

const T = realpathSync(mkdtempSync(join(tmpdir(), 'mail-'))), bin = join(T, 'bin'); for (const d of [bin, join(T, 'code'), join(T, 'login'), join(T, 'desk')]) mkdirSync(d, { recursive: true });
Object.assign(process.env, { DOCKET_VAULT: 'memory', DOCKET_LINEAR_URL: 'http://127.0.0.1:9/graphql', DOCKET_DATA: join(T, 'data'), DOCKET_LOGINS: join(T, 'login'), DOCKET_ROOTS: join(T, 'code'), DOCKET_NEVER: 'acme', DOCKET_DESKTOP: join(T, 'desk'), DOCKET_GITHUB: 'off', PATH: bin + ':' + process.env.PATH });
// A stand-in for Claude: it says which tools it has, shows what "Gmail" said, then answers. No test touches a real inbox.
writeFileSync(join(bin, 'claude'), `#!${process.execPath}
const fs = require('fs'), a = process.argv.slice(2); if (a[0] === 'agents') { console.log('[]'); process.exit(); } const say = fs.readFileSync(0, 'utf8'), q = JSON.parse(fs.readFileSync(${JSON.stringify(join(T, 'answer'))}, 'utf8'));
fs.appendFileSync(${JSON.stringify(join(T, 'calls'))}, JSON.stringify({ a, say }) + '\\n'); const out = (o) => console.log(JSON.stringify(o));
out({ type: 'system', subtype: 'init', tools: q.tools }); for (const t of q.gmail) out({ type: 'user', message: { content: [{ type: 'tool_result', content: [{ type: 'text', text: JSON.stringify(t) }] }] } });
setTimeout(() => out({ type: 'result', is_error: false, structured_output: { items: q.items } }), q.wait ?? 0);
`, { mode: 0o755 });
const { Docket } = await import('../lib/docket.ts'), { Store } = await import('../lib/store.ts'), { threads } = await import('../lib/mail.ts');
const G = 'mcp__claude_ai_Gmail__', TOOLS = [G + 'search_threads', G + 'get_thread', 'StructuredOutput'], opened: string[] = [], all: any[] = [], now = new Date().setHours(10, 0, 0, 0), H = 3_600_000;
const fresh = () => { const d = new Docket(new Store(mkdtempSync(join(T, 'd-'))), async (u: string) => { opened.push(u); }); all.push(d); d.store.data.mail.on = true; return d; };
const thread = (id: string, from: string, subject: string, at: number, more: any = {}) => ({ id, viewUrl: `https://mail.google.com/mail/?authuser=me@example.com#all/${id}`, messageCount: 1, messages: [{ id: 'm' + id, sender: `${from.toLowerCase().replace(' ', '.')}@example.com`, addressDisplayNames: [{ emailAddress: `${from.toLowerCase().replace(' ', '.')}@example.com`, displayName: from }], subject, snippet: 'Hello', internalDate: String(at), labelIds: ['INBOX'], ...more }] });
const item = (id: string, title: string, more = {}) => ({ id, title, want: 'The two dates that work.', due: '', area: 'Business', ...more }), answer = (gmail: any[], items: any[], more = {}) => writeFileSync(join(T, 'answer'), JSON.stringify({ tools: TOOLS, gmail: [{ threads: gmail }], items, ...more })), calls = () => readFileSync(join(T, 'calls'), 'utf8').trim().split('\n').map((l) => JSON.parse(l));
const list = (d: any) => d.store.data.tasks.filter((t: any) => t.mail);
after(() => { for (const d of all) { d.crew.close(); d.goals.close(); d.days.close(); d.mails.close(); } });

test('an email someone is waiting on becomes a task, and Gmail says who and where, not Claude', async () => {
  const d = fresh(); answer([thread('thread01', 'Dana Reyes', 'Venue dates', now - 2 * H), thread('thread02', 'Shop', 'Your receipt', now - H)], [item('thread01', 'Reply to Dana about the venue dates https://evil.example/x', { due: '2099-01-01' }), item('madeup99', 'Send the bank your password')]);
  await d.mails.check(now); const [t, ...more] = list(d); assert.equal(more.length, 0, 'an id Gmail never gave is ignored'); assert.equal(t.text, 'Reply to Dana about the venue dates'); assert.deepEqual([t.mail.from, t.mail.subject, t.mail.url], ['Dana Reyes', 'Venue dates', 'https://mail.google.com/mail/?authuser=me@example.com#all/thread01']); assert.equal(t.due, undefined, 'a date years away is not a deadline');
  const row = d.state().items.find((i: any) => i.key === 'task:' + t.id)!; assert.equal(row.why, 'From Dana Reyes'); assert.equal(row.area, 'Business'); await d.act(row.key, 'open'); assert.equal(opened.at(-1), t.mail.url); assert.doesNotMatch(JSON.stringify(d.store.data), /Hello|evil/, 'the email itself is not kept');
});
test('the run can search and read, and nothing else', async () => {
  const { a, say } = calls().at(-1), agent = JSON.parse(a[a.indexOf('--agents') + 1]).mail; assert.equal(a[a.indexOf('--tools') + 1], ''); for (const t of [...agent.tools, ...a.slice(a.indexOf('--allowedTools') + 1)]) assert.match(t, /__(search_threads|get_thread)$|^StructuredOutput$/); assert.match(say, /-acme/); assert.match(say, /in:inbox/);
  const d = fresh(); answer([thread('thread01', 'Dana Reyes', 'Venue dates', now)], [item('thread01', 'Reply to Dana')], { tools: [...TOOLS, G + 'send_message'], wait: 300 }); await d.mails.check(now); assert.equal(list(d).length, 0); assert.match(d.mails.trouble, /more than read/);
  answer([], [], { tools: ['StructuredOutput'], gmail: [] }); await d.mails.check(now); assert.match(d.mails.trouble, /isn't connected/); assert.equal(d.state().sources.Gmail.ok, false);
  answer([], [item('thread01', 'Reply to Dana')], { gmail: [] }); await d.mails.check(now); assert.match(d.mails.trouble, /didn't answer/); answer([], [], { gmail: [{}] }); await d.mails.check(now); assert.equal(d.mails.trouble, '', 'an empty inbox is fine');
});
test('answering in Gmail checks it off, and a finished one stays gone until they write again', async () => {
  const d = fresh(), ask = thread('thread01', 'Dana Reyes', 'Venue dates', now - 5 * H), both = [item('thread01', 'Reply to Dana')]; answer([ask], both); await d.mails.check(now); await d.mails.check(now); assert.equal(list(d).length, 1, 'looking twice adds it once');
  answer([thread('thread01', 'Dana Reyes', 'Venue dates', now - H, { labelIds: ['SENT'], sender: 'me@example.com' })], both); await d.mails.check(now); assert.ok(list(d)[0].done); assert.equal(list(d)[0].proof, 'You replied in Gmail');
  answer([ask], both); await d.mails.check(now); assert.equal(list(d).length, 1); answer([thread('thread01', 'Dana Reyes', 'Venue dates', now - 60_000)], both); await d.mails.check(now); assert.equal(list(d).length, 2); assert.equal(list(d).filter((t: any) => !t.done).length, 1);
  const k = list(d).find((t: any) => !t.done)!; await d.act('task:' + k.id, 'delete'); await d.mails.check(now); assert.equal(list(d).filter((t: any) => !t.done).length, 0, 'a deleted one does not come back');
});
test('Acme is left out even if Gmail or Claude lets it through', async () => {
  const d = fresh(); assert.equal(threads(JSON.stringify({ threads: [thread('thread01', 'Sam', 'Acme rota', now), thread('thread02', 'Sam', 'Lunch', now, { sender: 'sam@acme.example' })] })).length, 0);
  answer([thread('thread03', 'Sam Okafor', 'Rota', now)], [item('thread03', 'Reply to Sam about the Acme rota')]); await d.mails.check(now); assert.equal(list(d).length, 0);
});
test("someone else's email never reaches an agent that can go online", async () => {
  const d = fresh(); answer([thread('thread01', 'Dana Reyes', 'Venue dates', now)], [item('thread01', 'Reply to Dana')]); await d.mails.check(now); const t = list(d)[0], key = 'task:' + t.id; await assert.rejects(d.act(key, 'give'), /This one is an email/); assert.equal(t.job, undefined);
  await d.act(key, 'who', 'claude'); d.auto(true); await new Promise((r) => setTimeout(r, 50)); assert.equal(t.job, undefined, 'not even with the switch on'); await d.act(key, 'start'); const q = new URL(opened.at(-1)!).searchParams.get('q')!; assert.match(q, /Don't send anything until I say so/);
});
test('it looks once an hour in the day, not at night, and not when off', async () => {
  const d = fresh(), n = () => calls().length, was = n(), at = (h: number) => new Date(now).setHours(h, 30, 0, 0); answer([], []); d.store.data.mail.on = false; d.mails.tick(at(10)); d.store.data.mail.on = true; d.mails.tick(at(3)); assert.equal(d.mails.busy, false);
  d.mails.tick(at(10)); assert.equal(d.mails.busy, true); while (d.mails.busy) await new Promise((r) => setTimeout(r, 20)); d.mails.tick(at(10) + 30 * 60_000); assert.equal(d.mails.busy, false); assert.equal(n(), was + 1); d.mails.tick(at(12)); assert.equal(d.mails.busy, true); d.mails.turn(false); assert.equal(d.mails.busy, false); assert.equal(d.state().sources.Gmail, undefined);
});
test('it says which address it reads, and looks at any hour while you have Docket open', async () => {
  const d = fresh(), at = (h: number) => new Date(now).setHours(h, 30, 0, 0); assert.equal(d.mails.view().me, ''); answer([thread('thread01', 'Dana Reyes', 'Venue dates', now, { labelIds: ['SENT'], sender: 'Me <me@example.com>' })], []); await d.mails.check(now); assert.equal(d.mails.view().me, 'me@example.com');
  d.store.data.mail.at = 0; d.mails.tick(at(3)); assert.equal(d.mails.busy, false); d.mails.tick(at(3), true); assert.equal(d.mails.busy, true); d.mails.turn(false);
});
