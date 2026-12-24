import { execFileSync } from 'node:child_process';
import { createHash, randomBytes, randomInt, timingSafeEqual } from 'node:crypto';
import { chmodSync, existsSync, readFileSync, renameSync } from 'node:fs';
import { hostname } from 'node:os';
import { join } from 'node:path';
import type { Store } from './store.ts';
const hash = (s: string) => createHash('sha256').update(s).digest('hex');
/** The name this Mac answers to on the Wi-Fi. That's its Bonjour name, which can differ from the name the terminal shows. */
export function wifiName(ask = () => execFileSync('/usr/sbin/scutil', ['--get', 'LocalHostName'], { encoding: 'utf8', timeout: 3000 })): string { let n = ''; try { n = ask().trim(); } catch { /* the terminal's name is the next best */ } return `${n || hostname().replace(/\.local$/, '')}.local`; }
/** Pairing: the Mac shows six digits, the phone trades them once for a long key. Only the key's hash is kept. */
export class Phones {
  #code = ''; #until = 0; #tries = 0; store: Store;
  constructor(store: Store) { this.store = store; }
  code(now = Date.now()) { this.#code = String(randomInt(0, 1_000_000)).padStart(6, '0'); this.#until = now + 5 * 60_000; this.#tries = 0; return { code: this.#code, until: this.#until }; }
  trade(code: string, name: string, now = Date.now()): string | null {
    if (!this.#code || now > this.#until || ++this.#tries > 5) { this.#code = ''; return null; } if (code !== this.#code) return null;
    this.#code = ''; const key = randomBytes(32).toString('base64url'); this.store.data.phone.keys.push({ name: name.slice(0, 60) || 'iPhone', hash: hash(key), at: now }); this.store.save(); return key;
  }
  ok(key: string | undefined) { if (!key) return false; const h = Buffer.from(hash(key)); return this.store.data.phone.keys.some((k) => timingSafeEqual(Buffer.from(k.hash), h)); }
}

/** This Mac's own certificate, made once. The iPhone remembers it when you connect, and from then on talks to nothing else. */
export function identity(dir: string): { key: string; cert: string } {
  const key = join(dir, 'phone-key.pem'), cert = join(dir, 'phone-cert.pem');
  if (!existsSync(key) || !existsSync(cert)) { execFileSync('/usr/bin/openssl', ['req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-sha256', '-days', '3650', '-subj', '/CN=Docket', '-keyout', key + '.new', '-out', cert + '.new'], { stdio: 'ignore', timeout: 20_000 }); chmodSync(key + '.new', 0o600); renameSync(cert + '.new', cert); renameSync(key + '.new', key); }
  return { key: readFileSync(key, 'utf8'), cert: readFileSync(cert, 'utf8') };
}
