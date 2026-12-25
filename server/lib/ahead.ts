import { dayStart, gaps, iso } from './day.ts';
import { size } from './loop.ts';
import type { Store, Task } from './store.ts';
import type { AheadItem, AheadView, Block, Cal } from './types.ts';

const M = 60_000, H = 60 * M, DAY = 24 * H, first = (s: string) => s.split('\n')[0].slice(0, 200);
const on = (at: number, h: number) => { const d = new Date(at); d.setHours(h, 0, 0, 0); return d.getTime(); };
export const kindOf = (t: Task): AheadItem['kind'] => t.mail ? 'mail' : t.job || t.who === 'claude' ? 'agent' : t.goal ? 'goal' : 'todo';
/** How long to set aside for it, in minutes. */
export const minutes = (t: Task) => t.mail ? 10 : t.prep?.state === 'ready' ? Math.max(5, Math.ceil(t.prep.minutes / 5) * 5) : size(t.slips);

/** The next seven days as one line. Everything with a time sits where it happens. What only has a day gets a free moment suggested, and nothing is moved until you say so. */
export function ahead(store: Store, events: Cal[] | null, now = Date.now(), held = false): AheadView {
  const d = store.data, today = dayStart(now), days = Array.from({ length: 7 }, (_, n) => dayStart(today + n * DAY + 6 * H)), end = dayStart(days[6] + 30 * H), dayOf = (n: number) => dayStart(n), soon = Math.ceil(now / (15 * M)) * 15 * M;
  const open = d.tasks.filter((t) => !t.done && !t.ask), blocks = d.blocks.filter((b) => b.state !== 'drop' && b.to > now), picks = new Set((d.loop?.day === iso(today) && !d.loop.closed ? d.loop.picks : []).filter((p) => p.slot !== 'claude' && !p.some && !p.moved).map((p) => p.key)), cals = (events ?? []).filter((e) => !e.mine && e.to > now);
  const one = (t: Task, from: number): AheadItem => ({ key: 'task:' + t.id, kind: kindOf(t), title: first(t.text), from, minutes: minutes(t) }), helps = new Map(open.filter((t) => t.cal && cals.some((e) => e.id === t.cal!.id && e.from === t.cal!.from)).map((t) => [t.cal!.id + t.cal!.from, t]));
  const items = new Map<number, AheadItem[]>(days.map((x) => [x, []])), later: AheadItem[] = [], loose = new Map<number, [Task, AheadItem][]>(days.map((x) => [x, []]));
  for (const t of open) {
    if (t.job || [...helps.values()].includes(t)) continue; const at = t.slot ?? t.due, mine = picks.has('task:' + t.id); if (!mine && (!at || at <= now)) continue;
    const day = mine && (!at || at <= now) ? today : dayOf(at!), i = one(t, mine && (!at || at <= now) ? 0 : at!); if (day >= end) { later.push(i); continue; }
    // Nine in the morning is what a day without a time means here, so it can move to where there's room.
    if (!t.slot && t.who !== 'claude' && (i.from === 0 || i.from === on(day, 9))) { i.loose = true; loose.get(day)!.push([t, i]); } items.get(day)!.push(i);
  }
  for (const e of cals) {
    const day = dayOf(e.allDay ? Math.max(e.from + 6 * H, now) : Math.max(e.from, now)); if (day >= end) continue; const help = helps.get(e.id + e.from), over = e.busy && !e.allDay ? cals.find((x) => x !== e && x.busy && !x.allDay && x.from < e.to && x.to > e.from) : undefined;
    items.get(day)?.push({ key: 'cal:' + e.id + '@' + e.from, kind: 'event', title: e.title, from: e.from, to: e.to, minutes: Math.round((e.to - e.from) / M), color: e.color, ...(e.allDay ? { allDay: true } : {}), ...(over ? { over: over.title } : {}), ...(help ? { help: 'task:' + help.id } : {}) });
  }
  const p = d.plan?.state === 'review' || d.plan?.state === 'thinking' ? d.plan.day : '';
  if (events) for (const day of days) {
    if (iso(day) === p) continue; const all = items.get(day)!, busy = [...cals.filter((e) => e.busy && !e.allDay).map((e): [number, number] => [e.from, e.to]), ...blocks.map((b: Block): [number, number] => [b.from, b.to]), ...all.filter((i) => i.kind !== 'event' && i.kind !== 'agent' && !i.loose).map((i): [number, number] => [i.from, i.from + i.minutes * M])];
    const rank = (i: AheadItem) => (picks.has(i.key) ? 0 : i.kind === 'mail' ? 1 : i.kind === 'goal' ? 2 : 3); let n = 0;
    for (const [, i] of loose.get(day)!.sort((a, b) => rank(a[1]) - rank(b[1]))) { if (n >= 3) break; const len = i.minutes * M, room = gaps(Math.max(on(day, 9), soon), on(day, 21), busy, len).map(([a, b]) => [Math.ceil(a / (15 * M)) * 15 * M, b]).find(([a, b]) => a + len <= b); if (!room) break; i.fit = room[0]; busy.push([room[0], room[0] + len + 5 * M]); n++; }
  }
  const at = (i: AheadItem) => i.allDay ? 0 : i.fit ?? (i.from || Infinity);
  return { days: days.map((x) => ({ day: iso(x), at: x, busy: Math.round(gaps(on(x, 8), on(x, 22), [], 0).reduce((s, [a, b]) => s + b - a, 0) / M - gaps(on(x, 8), on(x, 22), cals.filter((e) => e.busy && !e.allDay).map((e) => [e.from, e.to] as [number, number]), 0).reduce((s, [a, b]) => s + b - a, 0) / M), items: items.get(x)!.sort((a, b) => at(a) - at(b)) })),
    later: later.sort((a, b) => a.from - b.from), owed: open.filter((t) => t.mail && !t.job && !picks.has('task:' + t.id) && !((t.slot ?? t.due ?? 0) > now)).sort((a, b) => b.mail!.at - a.mail!.at).map((t) => one(t, t.slot ?? t.due ?? 0)), mail: d.mail.on ? { at: d.mail.at } : undefined, held };
}
