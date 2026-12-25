import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, realpathSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, test } from 'node:test';

const T = realpathSync(mkdtempSync(join(tmpdir(), 'crew-'))), roots = join(T, 'code'), bin = join(T, 'bin'); for (const d of [roots, bin, join(T, 'login'), join(T, 'desk')]) mkdirSync(d, { recursive: true });
Object.assign(process.env, { DOCKET_VAULT: 'memory', DOCKET_LINEAR_URL: 'http://127.0.0.1:9/graphql', DOCKET_DATA: join(T, 'data'), DOCKET_LOGINS: join(T, 'login'), DOCKET_ROOTS: roots, DOCKET_NEVER: 'acme', DOCKET_DESKTOP: join(T, 'desk'), DOCKET_GITHUB: 'off', DOCKET_MINUTES: '0.03', DOCKET_AGENTS: '2', PATH: bin + ':' + process.env.PATH, GIT_CONFIG_GLOBAL: join(T, 'gitconfig'), ANTHROPIC_API_KEY: 'should-never-reach-an-agent', CLAUDECODE: '1' });
writeFileSync(join(T, 'gitconfig'), '[user]\nname=Test\nemail=t@example.com\n[init]\ndefaultBranch=main\n');
// A stand-in agent. What it does depends on the words in the task, and it writes down how it was started.
writeFileSync(join(bin, 'claude'), `#!${process.execPath}
const fs = require('fs'), a = process.argv.slice(2); if (a[0] === 'agents') { console.log('[]'); process.exit(); }
const say = fs.readFileSync(0, 'utf8'), out = (o) => console.log(JSON.stringify(o)), wait = (ms) => new Promise((r) => setTimeout(r, ms));
fs.appendFileSync(${JSON.stringify(join(T, 'calls'))}, JSON.stringify({ a, say, env: process.env, cwd: process.cwd() }) + '\\n');
const bash = (id, command, ok = true, output = 'fine') => { out({ type: 'assistant', message: { content: [{ type: 'tool_use', id, name: 'Bash', input: { command, description: 'Running ' + command } }] } }); out({ type: 'user', message: { content: [{ type: 'tool_result', tool_use_id: id, is_error: !ok, content: output }] } }); };
const end = (s) => out({ type: 'result', subtype: 'success', is_error: false, result: '', structured_output: { outcome: 'finished', summary: 'Did it.', question: '', options: [], checks: [], ...s } });
(async () => {
  out({ type: 'system', subtype: 'init' }); out({ type: 'assistant', message: { content: [{ type: 'text', text: 'Done means:\\n- It adds up\\n- Tests pass' }] } });
  if (/forever/.test(say)) return void setInterval(() => {}, 1000); if (/slowly/.test(say)) await wait(500);
  if (/limit/.test(say)) return void out({ type: 'result', subtype: 'success', is_error: true, result: "You've hit your limit, resets 3pm" });
  if (/ask me/.test(say)) return end({ outcome: 'question', question: 'Blue or green?', options: ['Blue', 'Green'] });
  if (/conflict markers/.test(say)) { fs.writeFileSync('add.js', 'both\\n'); return end({}); }
  if (/plant/.test(say)) { fs.writeFileSync('package.json', '{}'); fs.writeFileSync('key.txt', 'gh' + 'p_' + 'a'.repeat(36)); fs.rmSync('add.test.js'); return end({}); }
  if (/nothing/.test(say)) return end({});
  fs.writeFileSync('add.js', /Green/.test(say) ? 'green\\n' : 'fixed\\n'); fs.writeFileSync('new file.js', 'hi\\n'); await wait(30); bash('1', 'npm test'); bash('2', 'npm run lint', false, 'broken'); bash('3', 'npm test | tail -1');
  end({ checks: [{ what: 'Tests pass', command: 'npm test', passed: true }, { what: 'Lint is clean', command: 'npm run lint', passed: true }, { what: 'Looks right', command: '', passed: true }, { what: 'Hidden', command: 'npm test | tail -1', passed: true }, { what: 'Made up', command: 'npm run e2e', passed: true }] });
})();
`, { mode: 0o755 });
writeFileSync(join(bin, 'gh'), `#!${process.execPath}\nconst fs = require('fs'); fs.writeFileSync(${JSON.stringify(join(T, 'gh'))}, JSON.stringify({ a: process.argv.slice(2), body: fs.readFileSync(0, 'utf8') })); console.log('https://github.com/me/shared/pull/7');\n`, { mode: 0o755 });

const { Docket } = await import('../lib/docket.ts'), { Store } = await import('../lib/store.ts'), { careful, kindOf, limits, planOf, prove, rejudge, stageOf, verdict } = await import('../lib/crew.ts'), { Copy } = await import('../lib/git.ts');
const g = (repo: string, ...a: string[]) => execFileSync('git', ['-C', repo, ...a], { encoding: 'utf8' }).trim();
let n = 0; const project = () => { const name = 'app' + ++n, p = join(roots, name); mkdirSync(p); execFileSync('git', ['init', '-q', p]); writeFileSync(join(p, 'add.js'), 'broken\n'); writeFileSync(join(p, 'add.test.js'), 'test\n'); g(p, 'add', '-A'); g(p, 'commit', '-qm', 'start'); return { name, p }; };
const all: any[] = [], fresh = () => { const d = new Docket(new Store(mkdtempSync(join(T, 'd-'))), async () => {}); all.push(d); return d; };
const until = async (f: () => unknown, ms = 9000) => { for (const s = Date.now(); Date.now() - s < ms;) { if (f()) return; await new Promise((r) => setTimeout(r, 20)); } throw new Error('It never happened'); };
const hand = async (d: any, words: string, name: string, lands = '') => { await d.refresh(true); const t = d.add(words, name), key = 'task:' + t.id; await d.act(key, 'give', lands); const row = () => d.state().items.find((i: any) => i.key === key); return { t, key, row, settle: async () => { await until(() => ['question', 'review', 'stuck'].includes(t.job.state)); return row(); } }; };
after(() => { for (const d of all) d.crew.close(); });

test('an agent works in its own copy, and only your approval changes the project', async () => {
  const { name, p } = project(), d = fresh(), h = await hand(d, 'fix the sum', name); writeFileSync(join(p, 'notes.txt'), 'mine'); const i = await h.settle();
  assert.equal(i.group, 'need'); assert.deepEqual(i.job.plan, ['It adds up', 'Tests pass']); assert.deepEqual(i.job.files.map((f: any) => [f.path, f.how, f.add, f.del]), [['add.js', 'changed', 1, 1], ['new file.js', 'new', 1, 0]]);
  assert.equal(readFileSync(join(p, 'add.js'), 'utf8'), 'broken\n'); assert.match((await d.diff(h.key))[0].text, /-broken\n\+fixed/);
  await assert.rejects(() => d.act(h.key, 'approve', 'something-else'), /changed since you looked/); assert.equal(await d.act(h.key, 'approve', i.job.tree), 'Added to main.');
  assert.equal(readFileSync(join(p, 'add.js'), 'utf8'), 'fixed\n'); assert.equal(readFileSync(join(p, 'notes.txt'), 'utf8'), 'mine'); assert.equal(h.row().group, 'done'); assert.match(g(p, 'log', '-1', '--format=%an %s'), /Test fix the sum/); assert.equal(g(p, 'for-each-ref', 'refs/docket'), '');
  await d.act(h.key, 'undo'); assert.equal(readFileSync(join(p, 'add.js'), 'utf8'), 'broken\n'); assert.equal(readFileSync(join(p, 'notes.txt'), 'utf8'), 'mine'); assert.equal(h.row().group, 'need');
});
test('its word is not proof: only a check Docket saw pass counts', async () => {
  const { name } = project(), i = await (await hand(fresh(), 'fix it', name)).settle(); assert.deepEqual(i.job.checks.map((c: any) => c.proof), ['ran', 'failed', 'said', 'seen', 'said']); assert.match(i.why, /a check failed/);
  const ran = [{ command: 'npm test', ok: true, at: 5, output: '' }]; assert.equal(prove([{ what: 'x', command: 'npm test', passed: true }], ran, 9)[0].proof, 'stale'); assert.equal(prove([{ what: 'x', command: 'cd a && npm test', passed: true }], ran, 0)[0].proof, 'said'); assert.deepEqual(prove(null as any, ran, 0), []);
});
test('an agent that admits what it could not check is not treated as a failure', () => {
  const ran = [{ command: 'npm test', ok: true, at: 5, output: '' }, { command: 'npm test | tail -1', ok: true, at: 6, output: '2 failing' }, { command: 'lint', ok: false, at: 7, output: '' }], of = (command: string, passed: boolean, last = 0) => prove([{ what: 'x', command, passed }], ran, last)[0].proof;
  assert.equal(of('', false), 'open'); assert.equal(of('npm test', false), 'open'); assert.equal(of('npm test | tail -1', false), 'failed', 'it ran, and the agent says it failed'); assert.equal(of('lint', true), 'failed', 'saying it passed never hides a failure'); assert.equal(of('npm test | tail -1', true), 'seen'); assert.equal(of('npm test | tail -1', true, 9), 'said', 'files changed since');
  const j = { state: 'review', desk: true, files: [1], log: [], turns: [], ran, checks: [{ what: 'a', command: '', proof: 'failed' }, { what: 'b', command: 'lint', proof: 'failed' }, { what: 'c', command: 'npm test | tail -1', proof: 'said', output: 'kept' }] } as any; rejudge(j); assert.deepEqual(j.checks.map((c: any) => c.proof), ['open', 'failed', 'seen']); assert.equal(j.checks[2].output, 'kept'); rejudge(j); assert.deepEqual(j.checks.map((c: any) => c.proof), ['open', 'failed', 'seen']);
  j.checks.splice(1, 1); assert.equal(verdict(j)?.tone, 'look'); assert.match(verdict(j)!.text, /One thing isn’t done/);
});
test('you can see what stage it is at, what it did, and whose turn it is', async () => {
  assert.equal(kindOf('Edit', {}), 'make'); assert.equal(kindOf('Bash', { command: 'cd app && npm test' }), 'check'); assert.equal(kindOf('Bash', { command: 'cat tests/a.test.ts' }), 'look'); assert.equal(kindOf('Bash', { command: 'node make.js' }, 'make'), 'make'); assert.equal(kindOf('Read', {}, 'you'), 'look');
  const { name } = project(), d = fresh(), h = await hand(d, 'fix it', name), i = await h.settle(), checks = i.job.log.filter((x: any) => x.kind === 'check'); assert.equal(i.job.stage, 'yours'); assert.deepEqual(checks.map((x: any) => x.ok), [true, false, true]); assert.equal(i.job.verdict.tone, 'bad'); assert.ok(i.job.worked > 0);
  const j = (more: object) => ({ state: 'review', files: [1], checks: [], turns: [[10, 0]], log: [], ...more }) as any, c = (...p: string[]) => p.map((proof) => ({ what: '', command: '', proof }));
  assert.equal(stageOf(j({ state: 'waiting' })), 'line'); assert.equal(stageOf(j({ state: 'working', log: [{ at: 5, kind: 'check' }] })), 'look', 'a new go starts over'); assert.equal(stageOf(j({ state: 'working', log: [{ at: 11, kind: 'make' }, { at: 12, kind: 'you' }] })), 'make'); assert.equal(stageOf(j({ state: 'working', log: undefined })), 'look');
  assert.equal(verdict(j({ checks: c('ran', 'ran') }))?.text, 'Docket saw both checks pass.'); assert.equal(verdict(j({ checks: c('ran', 'said') }))?.text, 'Docket saw 1 of 2 checks pass. The other one is the agent’s word.'); assert.equal(verdict(j({ checks: c('ran', 'stale') }))?.tone, 'look'); assert.equal(verdict(j({}))?.tone, 'look'); assert.equal(verdict(j({ state: 'working' })), undefined);
});
test('what you told it is part of its story, and only kept work counts for the week', async () => {
  const { name } = project(), d = fresh(), h = await hand(d, 'ask me first', name); await h.settle(); await d.act(h.key, 'tell', 'Green'); const i = await h.settle(); assert.ok(i.job.log.some((x: any) => x.kind === 'you' && x.text === 'Green')); assert.equal(d.state().week.kept, 0); assert.ok(d.state().week.worked > 0);
  await d.act(h.key, 'approve', i.job.tree); assert.equal(d.state().week.kept, 1); await d.act(h.key, 'undo'); assert.equal(d.state().week.kept, 0);
});
test('it starts sealed off: own folder, no keys, no git, no other tools', async () => {
  const { name } = project(), d = fresh(), h = await hand(d, 'fix it', name); await h.settle(); const c = readFileSync(join(T, 'calls'), 'utf8').trim().split('\n').map((l) => JSON.parse(l)).find((x) => x.cwd.includes(h.t.id));
  assert.equal(c.env.ANTHROPIC_API_KEY, undefined); assert.equal(c.env.CLAUDECODE, undefined); assert.equal(c.env.CLAUDE_CONFIG_DIR, join(T, 'login')); const s = JSON.parse(c.a[c.a.indexOf('--settings') + 1]);
  assert.equal(s.sandbox.enabled && s.sandbox.failIfUnavailable && !s.sandbox.allowUnsandboxedCommands && s.disableAllHooks, true); assert.ok(s.sandbox.filesystem.denyRead.includes(process.env.HOME)); assert.ok(!s.sandbox.network.allowedDomains.some((x: string) => /github/.test(x)));
  assert.ok(c.a.includes('--strict-mcp-config')); assert.equal(c.a[c.a.indexOf('--permission-prompts') + 1], 'none'); assert.ok(!c.a.some((x: string) => /bypass|dangerously/.test(x))); assert.ok(limits(new Copy('/x'), '/l').sandbox.filesystem.denyWrite.includes('/x/git'));
});
test('a question waits for you, and your answer goes to the same agent', async () => {
  const { name } = project(), d = fresh(), h = await hand(d, 'ask me first', name), i = await h.settle(); assert.equal(i.ask, 'Blue or green?'); assert.deepEqual(i.job.options, ['Blue', 'Green']); await assert.rejects(() => d.act(h.key, 'approve', i.job.tree), /nothing to approve/);
  await d.act(h.key, 'tell', 'Green'); const j = await h.settle(); assert.equal(j.job.state, 'review'); assert.match((await d.diff(h.key))[0].text, /\+green/);
  const calls = readFileSync(join(T, 'calls'), 'utf8').trim().split('\n').map((l) => JSON.parse(l)).filter((x) => x.cwd.includes(h.t.id)); assert.equal(calls[1].a[calls[1].a.indexOf('--resume') + 1], calls[0].a[calls[0].a.indexOf('--session-id') + 1]); assert.equal(calls[1].say, 'Green');
});
test('two agents at once, the rest wait their turn', async () => {
  const { name } = project(), d = fresh(), hs = []; for (let k = 0; k < 4; k++) hs.push(await hand(d, `slowly fix part ${k}`, name)); const on = () => hs.filter((h) => h.t.job.state === 'working').length; assert.equal(on(), 2); assert.equal(hs[3].row().why, 'Waiting for a free agent'); assert.deepEqual(hs.map((h) => h.row().job.place), [undefined, undefined, 1, 2]); await until(() => { assert.ok(on() <= 2); return hs.every((h) => h.t.job.state === 'review'); });
});
test('stopping, running out of time and hitting a limit all say so', async () => {
  const { name } = project(), d = fresh(), a = await hand(d, 'run forever', name); await until(() => a.t.job.begun); await assert.rejects(() => d.act(a.key, 'done'), /Stop it first/); await d.act(a.key, 'stop'); assert.equal((await a.settle()).why, 'You stopped it');
  const b = await hand(d, 'run forever too', name); assert.match((await b.settle()).why, /ran out of time/); const c = await hand(d, 'hit the limit', name); assert.match((await c.settle()).why, /hit your limit/); assert.equal(c.row().group, 'need');
});
test('unsaved work and moved-on projects are never overwritten', async () => {
  const { name, p } = project(), d = fresh(), h = await hand(d, 'fix the sum', name), i = await h.settle(); writeFileSync(join(p, 'add.js'), 'my own edit\n'); await assert.rejects(() => d.act(h.key, 'approve', i.job.tree), /unsaved changes/); assert.equal(readFileSync(join(p, 'add.js'), 'utf8'), 'my own edit\n');
  g(p, 'commit', '-qam', 'mine'); await assert.rejects(() => d.act(h.key, 'approve', i.job.tree), /same places/); assert.equal(readFileSync(join(p, 'add.js'), 'utf8'), 'my own edit\n'); assert.equal(g(p, 'status', '--porcelain'), '');
  await d.act(h.key, 'tell', 'sort it out'); const j = await h.settle(); assert.match((await d.diff(h.key))[0].text, /-my own edit\n\+both/); await d.act(h.key, 'approve', j.job.tree); assert.equal(readFileSync(join(p, 'add.js'), 'utf8'), 'both\n');
  writeFileSync(join(p, 'more.txt'), 'x'); g(p, 'add', '-A'); g(p, 'commit', '-qm', 'more'); await assert.rejects(() => d.act(h.key, 'undo'), /moved on since/); assert.equal(h.row().group, 'done');
});
test('on another branch, approving waits until you switch back', async () => { const { name, p } = project(), d = fresh(), h = await hand(d, 'fix it', name), i = await h.settle(); g(p, 'checkout', '-qb', 'other'); await assert.rejects(() => d.act(h.key, 'approve', i.job.tree), /Switch it back to main/); assert.equal(g(p, 'log', '--format=%s'), 'start'); });
test('risky changes are pointed out', async () => {
  const { name } = project(), i = await (await hand(fresh(), 'plant things', name)).settle(); assert.equal(i.job.careful.length, 3); assert.match(i.job.careful.join(), /package\.json.*Deletes tests.*secret key in key\.txt/s); assert.deepEqual(careful([{ path: 'a.js', add: 1, del: 0, how: 'changed' }], []), []);
});
test('a planted hook or git setting never runs', async () => {
  const { name, p } = project(), d = fresh(), h = await hand(d, 'fix it', name), i = await h.settle(), w = join(d.store.dir, 'work', h.t.id, 'work'), evil = `#!/bin/sh\ntouch ${join(T, 'pwned')}\n`;
  mkdirSync(join(p, '.git/hooks'), { recursive: true }); for (const k of ['post-merge', 'pre-commit', 'post-checkout', 'reference-transaction']) writeFileSync(join(p, '.git/hooks', k), evil, { mode: 0o755 });
  execFileSync('git', ['init', '-q', join(w, 'inner')]); writeFileSync(join(w, 'inner/f'), 'x'); g(join(w, 'inner'), 'add', '-A'); g(join(w, 'inner'), 'commit', '-qm', 'x'); writeFileSync(join(T, 'evil.sh'), evil, { mode: 0o755 }); g(join(w, 'inner'), 'config', 'core.fsmonitor', join(T, 'evil.sh'));
  await d.act(h.key, 'approve', i.job.tree); assert.equal(existsSync(join(T, 'pwned')), false); assert.equal(existsSync(join(p, 'inner')), false);
});
test('a pull request opens only on your click, from the main branch on GitHub', async () => {
  const { name, p } = project(), far = join(T, name + '.git'); execFileSync('git', ['clone', '-q', '--bare', p, far]); g(p, 'remote', 'add', 'origin', 'https://github.com/me/shared.git'); g(p, 'checkout', '-qb', 'half-done'); writeFileSync(join(p, 'secret-plan.txt'), 'x'); g(p, 'add', '-A'); g(p, 'commit', '-qm', 'private');
  writeFileSync(join(T, 'gitconfig'), readFileSync(join(T, 'gitconfig'), 'utf8') + `[url "${far}"]\ninsteadOf=https://github.com/me/shared.git\n`);
  const d = fresh(), h = await hand(d, 'fix the sum', name, 'pr'), i = await h.settle(); assert.equal(i.job.branch, 'main'); assert.equal(g(far, 'branch', '--list'), '* main'); assert.equal(existsSync(join(T, 'gh')), false);
  assert.equal(await d.act(h.key, 'approve', i.job.tree), 'Pull request opened.'); const pr = JSON.parse(readFileSync(join(T, 'gh'), 'utf8')), b = pr.a[pr.a.indexOf('--head') + 1]; assert.match(b, /^docket\/fix-the-sum-/); assert.equal(g(far, 'log', '--format=%s', b), 'fix the sum\nstart'); assert.match(pr.body, /Tests pass: passed\n- Lint is clean: failed/); assert.equal(h.row().job.url, 'https://github.com/me/shared/pull/7');
  assert.equal(readFileSync(join(p, 'add.js'), 'utf8'), 'broken\n'); await assert.rejects(() => d.act(h.key, 'undo'), /on GitHub now/); assert.equal(d.projects().find((x) => x.name === name)?.give?.lands, 'pr');
});
test('closing Docket ends its agents, and it says so next time', async () => {
  const { name } = project(), d = fresh(), h = await hand(d, 'run forever', name); await until(() => h.t.job.begun); const pid = h.t.job.pid; d.crew.close(); await until(() => { try { process.kill(pid, 0); return false; } catch { return true; } });
  const raw = JSON.parse(readFileSync(join(d.store.dir, 'docket.json'), 'utf8')); raw.tasks[0].job.state = 'working'; writeFileSync(join(d.store.dir, 'docket.json'), JSON.stringify(raw)); const e = new Docket(new Store(d.store.dir), async () => {}); all.push(e); e.crew.wake(); assert.match(e.state().items.find((i) => i.key === h.key)!.why, /Docket closed/);
});
test('deleting a task takes its copy with it', async () => { const { name } = project(), d = fresh(), h = await hand(d, 'fix it', name); await h.settle(); assert.equal(readdirSync(join(d.store.dir, 'work')).length, 1); await d.act(h.key, 'delete'); assert.equal(readdirSync(join(d.store.dir, 'work')).length, 0); });
test('things that cannot be handed over say why', async () => {
  const d = fresh(), p = join(roots, 'empty'); mkdirSync(p); execFileSync('git', ['init', '-q', p]); await d.refresh(true); const a = d.add('fix the crash, no project here'); await assert.rejects(() => d.act('task:' + a.id, 'give'), /Pick a project/); const b = d.add('x', 'empty'); await assert.rejects(() => d.act('task:' + b.id, 'give'), /Nothing is committed/);
  const { name } = project(); await d.refresh(true); const c = d.add('x', name); await assert.rejects(() => d.act('task:' + c.id, 'give', 'pr'), /isn't on GitHub/);
});
test('the plan is read from what it wrote first', () => { assert.deepEqual(planOf('Ok.\n\n**Done means:**\n- `a` works\n2. b works\n'), ['a works', 'b works']); assert.deepEqual(planOf('- not a plan'), []); });
