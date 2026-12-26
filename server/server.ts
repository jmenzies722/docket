import { createServer, type IncomingMessage, type Server, type ServerResponse } from 'node:http';
import { createServer as createSealed } from 'node:https';
import { readFile } from 'node:fs/promises';
import { extname, join, normalize } from 'node:path';
import { CONFIG } from './lib/config.ts';
import { Docket, Oops } from './lib/docket.ts';
import { linkSessions, linkTodo, sessionsLinked, todoLinked } from './lib/hookup.ts';
import { identity, Phones, wifiName } from './lib/phone.ts';
import { Store } from './lib/store.ts';

const TYPES: Record<string, string> = { '.html': 'text/html; charset=utf-8', '.css': 'text/css', '.js': 'text/javascript', '.woff2': 'font/woff2', '.svg': 'image/svg+xml', '.png': 'image/png', '.webmanifest': 'application/manifest+json' };
const HEAD = { 'X-Content-Type-Options': 'nosniff', 'Referrer-Policy': 'no-referrer', 'Content-Security-Policy': "default-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; frame-ancestors 'none'; base-uri 'none'; form-action 'none'" };
const json = (r: ServerResponse, code: number, v: unknown) => { r.writeHead(code, { ...HEAD, 'Content-Type': 'application/json', 'Cache-Control': 'no-store' }); r.end(JSON.stringify(v)); };
async function body(q: IncomingMessage): Promise<any> { let s = ''; for await (const c of q) { s += c; if (s.length > 64_000) throw new Oops('That is too long.'); } try { return JSON.parse(s || '{}') ?? {}; } catch { throw new Oops("That didn't come through. Try again."); } }

export function start(opts: { port?: number; docket?: Docket; phonePort?: number } = {}) {
  const docket = opts.docket ?? new Docket(new Store(CONFIG.data)), phones = new Phones(docket.store), port = opts.port ?? CONFIG.port, phonePort = opts.phonePort ?? port + 1, watching = new Set<ServerResponse>(), quiet = new Set<ServerResponse>(); let phone: Server | null = null;
  docket.on('change', (s) => { for (const r of [...watching, ...quiet]) r.write(`data: ${JSON.stringify(s)}\n\n`); });
  docket.here = docket.loop.here = () => watching.size > 0;
  // Look often while the list is on screen, now and then for the menu bar, and not at all when nobody is there.
  let beats = 0; const tick = setInterval(() => { beats++; if (watching.size || (quiet.size && beats % 5 === 0)) void docket.refresh().catch(() => {}); }, 4000); tick.unref();
  const beat = setInterval(() => { for (const r of [...watching, ...quiet]) r.write(': hi\n\n'); }, 25_000); beat.unref();

  const listenPhone = () => new Promise<boolean>((ok) => { if (phone) return ok(true); let id; try { id = identity(docket.store.dir); } catch { return ok(false); } const s = createSealed(id, (q, r) => void guard(r, () => api(q, r, true))); s.once('error', () => ok(false)); s.listen(phonePort, process.env.DOCKET_PHONE_HOST, () => { phone = s; ok(true); }); });
  const phoneInfo = () => ({ on: !!phone, address: `${wifiName()}:${phonePort}`, phones: docket.store.data.phone.keys.map((k) => ({ name: k.name, at: k.at })) });
  const guard = async (r: ServerResponse, f: () => Promise<void>) => { try { await f(); } catch (e) { if (r.headersSent) return void r.end(); e instanceof Oops ? json(r, 400, { error: e.message }) : (console.error(e), json(r, 500, { error: "Something broke in Docket. Try again." })); } };

  async function api(q: IncomingMessage, r: ServerResponse, remote: boolean): Promise<void> {
    const path = new URL(q.url ?? '/', 'http://x').pathname, post = q.method === 'POST';
    if (post && !/^application\/json\b/.test(q.headers['content-type'] ?? '')) return json(r, 415, { error: 'Send JSON.' });
    if (remote) {
      if (post && path === '/api/pair') { const b = await body(q), key = phones.trade(String(b.code ?? ''), String(b.name ?? '')); return key ? json(r, 200, { key }) : json(r, 403, { error: "That code didn't work. Get a new one on your Mac." }); }
      if (!phones.ok(/^Bearer (.+)$/.exec(q.headers.authorization ?? '')?.[1])) return json(r, 401, { error: 'Connect this iPhone from your Mac first.' });
    }
    if (path === '/api/state' && !post) { await docket.refresh(); return json(r, 200, docket.state()); }
    if (path === '/api/events' && !post) { r.writeHead(200, { ...HEAD, 'Content-Type': 'text/event-stream', 'Cache-Control': 'no-store' }); const set = new URL(q.url!, 'http://x').searchParams.has('quiet') ? quiet : watching; set.add(r); q.on('close', () => set.delete(r)); r.write(`data: ${JSON.stringify(docket.state())}\n\n`); void docket.refresh().catch(() => {}); return; }
    if (path === '/api/tasks' && post) { const b = await body(q); await docket.ready(); const t = docket.add(String(b.text ?? ''), b.project ? String(b.project) : undefined, !remote && b.from === 'session' ? String(b.cwd ?? '/') : undefined, String(b.when ?? ''), String(b.area ?? ''), { id: b.id ? String(b.id) : undefined, typed: Number(b.typed) || undefined, goal: b.goal ? String(b.goal) : undefined }); if (b.who === 'claude') await docket.act('task:' + t.id, 'who', 'claude'); let note = ''; if (b.give) await docket.act('task:' + t.id, 'give').catch((e) => { if (!(e instanceof Oops)) throw e; note = e.message; }); return json(r, 200, { task: t, note, state: docket.state() }); }
    if (path === '/api/goals' && post) { const b = await body(q); await docket.ready(); const g = docket.goals.add(String(b.text ?? '')); return json(r, 200, { goal: g.id, state: docket.state() }); }
    if (path === '/api/guess' && !post) return json(r, 200, docket.guess((new URL(q.url!, 'http://x').searchParams.get('text') ?? '').slice(0, 4000)));
    if (path === '/api/act' && post) { const b = await body(q), said = await docket.act(String(b.key ?? ''), String(b.action ?? ''), String(b.value ?? ''), Number(b.seen) || 0); return json(r, 200, { said, state: docket.state() }); }
    if (path === '/api/diff' && !post) return json(r, 200, { files: await docket.diff(new URL(q.url!, 'http://x').searchParams.get('key') ?? '') });
    if (path === '/api/refresh' && post) { await docket.refresh(true); return json(r, 200, { state: docket.state() }); }
    if (!remote && path === '/api/calendar' && post) { docket.days.take(await body(q)); return json(r, 200, {}); }
    if (!remote && path === '/api/setup') {
      if (post) { const b = await body(q), on = b.on !== false; if (b.what === 'sessions') await linkSessions(on); else if (b.what === 'todo') linkTodo(on); else if (b.what === 'auto') docket.auto(on); else if (b.what === 'mornings') { docket.store.data.mornings = on; docket.store.save(); docket.told(); docket.days.morning(); } else if (b.what === 'hours') { docket.store.data.hours = String(b.text ?? '').trim().slice(0, 300); docket.store.save(); docket.told(); } else if (b.what === 'evening') { const h = Number(b.text); if (!(h === 0 || (h >= 17 && h <= 23 && Number.isInteger(h)))) throw new Oops('Pick a time in the evening.'); docket.store.data.evening = h; docket.store.save(); docket.told(); } else if (b.what === 'mail') docket.mails.turn(on); else if (b.what === 'mailnow') void docket.mails.check(); else if (b.what === 'linear') { if (on) await docket.linear.connect(String(b.key ?? '')); else docket.linear.leave(); docket.told(); } else throw new Oops("That isn't something to set up."); }
      return json(r, 200, { app: 'docket', auto: docket.store.data.auto, mornings: docket.store.data.mornings, evening: docket.store.data.evening, hours: docket.store.data.hours, mail: docket.mails.view(), sessions: sessionsLinked(), todo: todoLinked(), linear: { on: docket.linear.on, org: docket.linear.org, trouble: docket.linear.trouble }, phone: { on: !!phone, count: docket.store.data.phone.keys.length } });
    }
    if (!remote && path === '/api/phone') {
      if (post) { const b = await body(q), p = docket.store.data.phone;
        if (b.action === 'off') { p.on = false; phone?.closeAllConnections(); phone?.close(); phone = null; docket.store.save(); }
        else if (b.action === 'forget') { p.keys = []; docket.store.save(); }
        else { if (!await listenPhone()) throw new Oops("Couldn't open the phone connection. Something else is using it."); p.on = true; docket.store.save(); return json(r, 200, { ...phoneInfo(), ...phones.code() }); } }
      return json(r, 200, phoneInfo());
    }
    json(r, 404, { error: 'Not here.' });
  }
  const server = createServer((q, r) => void guard(r, async () => {
    // Only this Mac, and only Docket's own page: a website you visit can't reach in, even by pointing its name here.
    const real = (server.address() as any)?.port, mine = [`localhost:${real}`, `127.0.0.1:${real}`], o = q.headers.origin;
    if (!mine.includes(q.headers.host ?? '') || (o && !mine.some((h) => o === `http://${h}`))) return json(r, 403, { error: 'Not allowed.' });
    const path = decodeURIComponent(new URL(q.url ?? '/', 'http://x').pathname); if (path.startsWith('/api/')) return api(q, r, false);
    const file = normalize(path === '/' ? '/index.html' : path); if (file.includes('..') || !TYPES[extname(file)]) return json(r, 404, { error: 'Not here.' });
    try { const b = await readFile(join(import.meta.dirname, 'public', file)); r.writeHead(200, { ...HEAD, 'Content-Type': TYPES[extname(file)], 'Cache-Control': extname(file) === '.woff2' ? 'max-age=604800' : 'no-cache' }); r.end(b); } catch { json(r, 404, { error: 'Not here.' }); }
  }));
  docket.crew.wake(); void docket.ready().then(() => docket.goals.wake()).then(() => docket.days.wake()); server.listen(port, '127.0.0.1'); if (docket.store.data.phone.on) void listenPhone();
  return { server, docket, phones, close: () => { docket.crew.close(); docket.goals.close(); docket.days.close(); docket.loop.close(); docket.mails.close(); docket.talk.close(); clearInterval(tick); clearInterval(beat); for (const r of [...watching, ...quiet]) r.end(); phone?.closeAllConnections(); phone?.close(); server.closeAllConnections(); server.close(); } };
}
if (import.meta.main) { const s = start(); if (process.env.DOCKET_APP) { process.stdin.resume(); process.stdin.on('end', () => { s.close(); process.exit(0); }); } // The Mac app started this, so it ends when the app does.
  for (const sig of ['SIGINT', 'SIGTERM', 'SIGHUP'] as const) process.on(sig, () => { s.close(); process.exit(0); }); s.server.on('error', (e: any) => { console.error(e.code === 'EADDRINUSE' ? `Docket is already running at http://localhost:${CONFIG.port}` : e.message); process.exit(1); }); s.server.on('listening', () => console.log(`Docket is at http://localhost:${CONFIG.port}`)); }
