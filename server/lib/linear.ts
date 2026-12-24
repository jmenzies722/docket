import { CONFIG } from './config.ts';
import { Oops } from './crew.ts';
import type { Item } from './types.ts';
import { keychain, memory, type Vault } from './vault.ts';

export type Issue = { id: string; name: string; title: string; about: string; url: string; at: number; started: boolean; state: string; stateId: string; rank: number; places: string[] };
const WANT = `query($after:String){organization{name urlKey} viewer{assignedIssues(first:50,after:$after,filter:{state:{type:{in:["unstarted","started"]}}}){pageInfo{hasNextPage endCursor} nodes{id identifier title description url updatedAt priority state{id name type} team{name key} project{name}}}}}`;
const SHOWN = 12, flat = (s: string) => s.toLowerCase().replace(/[^a-z0-9]/g, '');

/** Issues assigned to you. Docket only reads them, until you press the button that marks one done. */
export class Linear {
  vault: Vault; issues: Issue[] = []; org = ''; trouble = ''; #key: string | null = null;
  constructor(vault: Vault = process.env.DOCKET_VAULT === 'memory' ? memory() : keychain) { this.vault = vault; }
  get key() { return this.#key ??= this.vault.read(); }
  get on() { return !!this.key; }

  async #ask(query: string, variables: Record<string, unknown> = {}, key = this.key): Promise<any> {
    let r: Response; try { r = await fetch(CONFIG.linear, { method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: key }, body: JSON.stringify({ query, variables }), signal: AbortSignal.timeout(15_000) }); } catch { throw new Oops("Couldn't reach Linear. Docket will try again."); }
    const b: any = await r.json().catch(() => null), code = b?.errors?.[0]?.extensions?.code ?? '';
    if (r.status === 401 || code === 'AUTHENTICATION_ERROR') throw new Oops("Linear didn't accept the key. Make a new one and add it again.");
    if (code === 'FORBIDDEN' || r.status === 403) throw new Oops('Your Linear key can only read. To mark issues done from here, make one that can write too.');
    if (code === 'RATELIMITED') throw new Oops('Linear asked Docket to slow down. It will try again.');
    if (!r.ok || b?.errors || !b?.data) throw new Oops("Linear sent back an error. Docket will try again."); return b.data;
  }
  async #read(key: string) {
    const all: Issue[] = []; let after: string | null = null, org = '';
    for (let page = 0; page < 5; page++) {
      const d: any = await this.#ask(WANT, { after }, key); org = d.organization.name; if (CONFIG.never.test(`${org} ${d.organization.urlKey}`)) throw new Oops("That Linear workspace isn't one Docket may read."); const a = d.viewer.assignedIssues;
      for (const n of a.nodes) { const places = [n.project?.name, n.team?.name, org].filter(Boolean); if (!CONFIG.never.test(`${n.title} ${places.join(' ')}`)) all.push({ id: n.id, name: n.identifier, title: n.title, about: n.description ?? '', url: n.url, at: Date.parse(n.updatedAt), started: n.state.type === 'started', state: n.state.name, stateId: n.state.id, rank: n.priority || 5, places }); }
      if (!a.pageInfo.hasNextPage) break; after = a.pageInfo.endCursor;
    }
    return { org, all: all.sort((a, b) => Number(b.started) - Number(a.started) || a.rank - b.rank || b.at - a.at) };
  }
  async look() { if (!this.on) return; try { const r = await this.#read(this.key); this.issues = r.all; this.org = r.org; this.trouble = ''; } catch (e) { if (!(e instanceof Oops)) throw e; this.trouble = e.message; } }
  /** Try the key before keeping it, so a wrong one never gets stored. */
  async connect(key: string) {
    key = key.trim(); if (!/^lin_api_[A-Za-z0-9]{20,}$/.test(key)) throw new Oops("That doesn't look like a Linear key. It starts with lin_api_.");
    const r = await this.#read(key); try { this.vault.write(key); } catch { throw new Oops("The Mac's keychain didn't take the key. Unlock it and try again."); } this.#key = key; this.issues = r.all; this.org = r.org; this.trouble = '';
  }
  leave() { this.vault.clear(); this.#key = ''; this.issues = []; this.org = this.trouble = ''; }
  /** The only two things that change Linear, and only from your click. */
  async finish(id: string): Promise<{ id: string; stateId: string }> {
    const d = await this.#ask('query($id:String!){issue(id:$id){state{id} team{states(filter:{type:{eq:"completed"}}){nodes{id position}}}}}', { id }), to = d.issue?.team.states.nodes.sort((a: any, b: any) => a.position - b.position)[0]; if (!to) throw new Oops("That team has no done state in Linear.");
    await this.set(id, to.id); return { id, stateId: d.issue.state.id };
  }
  async set(id: string, stateId: string) { const d = await this.#ask('mutation($id:String!,$s:String!){issueUpdate(id:$id,input:{stateId:$s}){success}}', { id, s: stateId }); if (!d.issueUpdate?.success) throw new Oops("Linear didn't save that."); this.issues = this.issues.filter((i) => i.id !== id); }
}
/** The code folder an issue is about: its Linear project first, then its team, then the workspace. */
export const folderFor = (i: Issue, names: string[]) => i.places.map((p) => names.find((n) => flat(n) === flat(p))).find(Boolean) ?? '';
export function issueItems(all: Issue[], projectOf: (i: Issue) => string, taken: Set<string>, cleared: (key: string) => number): Item[] {
  const open = all.filter((i) => !taken.has(i.id) && cleared('linear:' + i.id) < i.at), rest = open.slice(SHOWN);
  const out: Item[] = open.slice(0, SHOWN).map((i) => ({ key: 'linear:' + i.id, kind: 'issue', group: 'next', title: i.title, project: projectOf(i), why: `${i.name}, ${i.state.toLowerCase()}`, at: i.at, note: i.about.slice(0, 6000), issue: { id: i.id, name: i.name, url: i.url } }));
  if (rest.length) out.push({ key: 'linear:more', kind: 'issue', group: 'next', title: `${rest.length} more in Linear`, project: '', why: '', at: 0, links: rest.map((i) => ({ label: i.title, note: `${i.name}, ${i.state.toLowerCase()}`, url: i.url })) });
  return out;
}
