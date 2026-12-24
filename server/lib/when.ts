/** Reads "call the bank tomorrow 9am" the way you'd say it. Dates count only at the start or end of what you typed, so "show today on the widget" stays a task. */
export type Every = 'day' | 'weekday' | 'week' | 'month';
export type When = { text: string; due?: number; every?: Every };
const DAYS = ['sunday', 'monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday'], MONTHS = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'], MIN = 60_000, HOUR = 60 * MIN;
const DAY = '(?:sun|mon|tues?|wed(?:nes)?|thu(?:rs)?|fri|sat(?:ur)?)(?:day)?', MONTH = '(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*', TIME = '(?:at\\s+)?(?:noon|midnight|\\d{1,2}(?::\\d{2})?\\s*(?:am|pm)|\\d{1,2}:\\d{2})|at\\s+\\d{1,2}', PART = '(?:in the\\s+)?(?:morning|afternoon|evening)';
const DATE = `every\\s*day|daily|every\\s+(?:weekday|week|month|morning|evening|night|${DAY})s?|weekly|monthly|(?:by\\s+|on\\s+|due\\s+)?(?:today|tonight|tomorrow|(?:next|this)\\s+(?:week|weekend|month|${DAY})|${DAY}|${MONTH}\\s+\\d{1,2}(?:st|nd|rd|th)?|\\d{1,2}/\\d{1,2}|the\\s+\\d{1,2}(?:st|nd|rd|th))|in\\s+(?:an?|\\d+|two|three)\\s+(?:min(?:ute)?|hour|hr|day|week|month)s?`;
const PIECE = `(?:${DATE}|${TIME}|${PART})`, RUN = `${PIECE}(?:[\\s,]+(?:and\\s+)?${PIECE})*`, START = new RegExp(`^(${RUN})(?=[\\s,:]|$)[\\s,:]*(?:to\\s+)?`, 'i'), END = new RegExp(`[\\s,(]+(${RUN})[.)!]?$`, 'i'), ASK = /^(?:please\s+)?remind me(?:\s+to|\s+about)?\s+/i;
const dayOf = (s: string) => DAYS.findIndex((d) => d.startsWith(s.toLowerCase().slice(0, 3)));

/** The next time a repeating task comes round, after `now`. A monthly one on the 31st lands on the last day of shorter months. */
export function next(due: number, every: Every, now: number): number {
  const first = new Date(due), d = new Date(due); let n = 0;
  do { n++; if (every === 'month') { d.setTime(due); d.setDate(1); d.setMonth(first.getMonth() + n); d.setDate(Math.min(first.getDate(), new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate())); } else { d.setDate(d.getDate() + (every === 'week' ? 7 : 1)); if (every === 'weekday') while ([0, 6].includes(d.getDay())) d.setDate(d.getDate() + 1); } } while (d.getTime() <= now && n < 5000);
  return d.getTime();
}
/** Just the date words. Returns nothing when there's no date in them. */
export function read(words: string, now = Date.now()): { due: number; every?: Every } | null {
  const s = ' ' + words.toLowerCase().trim() + ' ', has = (r: string) => new RegExp(`\\b(?:${r})\\b`).exec(s), d = new Date(now); d.setSeconds(0, 0); let every: Every | undefined, found = false, dated = false, hour = -1, min = 0, m: RegExpExecArray | null;
  if ((m = has('in\\s+(an?|\\d+|two|three)\\s+(min(?:ute)?|hour|hr|day|week|month)s?'))) {
    const n = /^an?$/.test(m[1]) ? 1 : m[1] === 'two' ? 2 : m[1] === 'three' ? 3 : Math.min(+m[1], 5000); if (/^min/.test(m[2])) return { due: d.getTime() + n * MIN }; if (/^h/.test(m[2])) return { due: d.getTime() + n * HOUR };
    if (m[2] === 'month') d.setMonth(d.getMonth() + n); else d.setDate(d.getDate() + n * (m[2] === 'week' ? 7 : 1)); found = dated = true;
  }
  const toDay = (n: number, skip = false) => { let k = (n - d.getDay() + 7) % 7; if (skip && !k) k = 7; d.setDate(d.getDate() + k); };
  if ((m = has('every\\s+weekdays?'))) { every = 'weekday'; if (d.getDay() === 0) toDay(1); if (d.getDay() === 6) toDay(1); }
  else if ((m = has(`every\\s+(${DAY})s?`))) { every = 'week'; toDay(dayOf(m[1])); }
  else if (has('every\\s*day|daily|every\\s+(?:morning|evening|night)s?')) every = 'day'; else if (has('every\\s+week|weekly')) every = 'week'; else if (has('every\\s+month|monthly')) every = 'month';
  // "every month on the 1st" and "every week from jan 4" say where to start.
  if (!every || ['month', 'week', 'day'].includes(every)) if (!found && !(every === 'week' && has(`every\\s+(${DAY})s?`))) {
    if (has('tomorrow')) { d.setDate(d.getDate() + 1); dated = true; } else if (has('today|tonight')) dated = true;
    else if (has('next\\s+week')) { toDay(1, true); dated = true; } else if (has('(?:next|this)\\s+weekend')) { toDay(6); dated = true; } else if (has('next\\s+month')) { d.setDate(1); d.setMonth(d.getMonth() + 1); dated = true; }
    else if ((m = has(`(${MONTH})\\s+(\\d{1,2})(?:st|nd|rd|th)?`)) || (m = has('(\\d{1,2})/(\\d{1,2})'))) { const mo = /\d/.test(m[1]) ? +m[1] - 1 : MONTHS.indexOf(m[1].slice(0, 3)), day = +m[2]; if (mo < 0 || mo > 11 || day < 1 || day > 31) return null; const y = d.getFullYear(); d.setMonth(mo, day); if (d.getDate() !== day) return null; if (d.getTime() < now - 12 * HOUR) d.setFullYear(y + 1); dated = true; }
    else if ((m = has('the\\s+(\\d{1,2})(?:st|nd|rd|th)'))) { const day = +m[1]; if (day < 1 || day > 31) return null; for (let k = 0; k < 12; k++) { const t = new Date(d.getFullYear(), d.getMonth() + k, day, 23, 59); if (t.getDate() === day && t.getTime() > now) { d.setFullYear(t.getFullYear(), t.getMonth(), day); break; } } dated = true; }
    else if ((m = has(`(?:(next|this)\\s+)?(${DAY})`))) { toDay(dayOf(m[2]), m[1] === 'next' || true); dated = true; }
  }
  if (every) found = true; if (dated) found = true;
  if (has('noon')) hour = 12; else if (has('midnight')) { hour = 0; if (!every) d.setDate(d.getDate() + 1); dated = true; }
  else if ((m = /\b(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b/.exec(s))) { if (+m[1] > 12 || !+m[1]) return null; hour = +m[1] % 12 + (m[3] === 'pm' ? 12 : 0); min = +(m[2] ?? 0); }
  else if ((m = /\b(\d{1,2}):(\d{2})\b/.exec(s))) { hour = +m[1]; min = +m[2]; } else if ((m = /\bat\s+(\d{1,2})\b/.exec(s))) { hour = +m[1]; if (hour < 8 && hour > 0) hour += 12; }
  if (hour > 23 || min > 59) return null; const timed = hour >= 0;
  if (!timed) { if (has('tonight|(?:every\\s+)?(?:evening|night)s?')) hour = 19; else if (has('afternoon')) hour = 14; else if (has('mornings?')) hour = 9; }
  if (!found && hour < 0) return null;
  if (hour < 0) { hour = 9; if (has('today')) { d.setHours(17, 0); if (d.getTime() < now + 30 * MIN) { d.setTime(now + HOUR); d.setSeconds(0, 0); } return { due: d.getTime() }; } }
  d.setHours(hour, min); if (d.getTime() <= now) { if (every) return { due: next(d.getTime(), every, now), every }; d.setDate(d.getDate() + 1); } return { due: d.getTime(), ...(every ? { every } : {}) };
}
export function when(input: string, now = Date.now()): When {
  const asked = ASK.test(input), t = input.replace(ASK, '').trim(); if (/\n/.test(t)) { const [head, ...rest] = t.split('\n'), w = when(head, now); return { ...w, text: [w.text, ...rest].join('\n') }; }
  for (const r of [END, START]) { const m = r.exec(t); if (!m) continue; const w = read(m[1], now), text = (r === END ? t.slice(0, m.index) : t.slice(m[0].length)).replace(/[\s,]+$/, '').replace(/^to\s+/i, '').trim(); if (w && text) return { text, ...w }; }
  return { text: asked && t ? t[0].toUpperCase() + t.slice(1) : t };
}
