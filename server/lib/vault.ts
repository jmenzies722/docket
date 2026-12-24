import { execFileSync } from 'node:child_process';
/** Keys live in the Mac's keychain, never in Docket's own file. */
export type Vault = { read(): string; write(v: string): void; clear(): void };
const WHERE = ['-a', 'linear', '-s', 'Docket: Linear'];
export const keychain: Vault = {
  read() { try { return execFileSync('/usr/bin/security', ['find-generic-password', ...WHERE, '-w'], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], timeout: 8000 }).trim(); } catch { return ''; } },
  // The key goes in over stdin, so it never shows up in the list of running programs.
  write(v) { execFileSync('/usr/bin/security', ['-i'], { input: `add-generic-password -U -a linear -s "Docket: Linear" -w ${v}\n`, stdio: ['pipe', 'ignore', 'ignore'], timeout: 8000 }); if (this.read() !== v) throw new Error('keychain'); },
  clear() { try { execFileSync('/usr/bin/security', ['delete-generic-password', ...WHERE], { stdio: 'ignore', timeout: 8000 }); } catch { /* there was none */ } },
};
export const memory = (v = ''): Vault => ({ read: () => v, write: (x) => { v = x; }, clear: () => { v = ''; } });
