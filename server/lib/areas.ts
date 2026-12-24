/** The parts of your life a task can belong to. Sorted by its words, on this Mac; you can always move one. */
export const AREAS = ['Code', 'Business', 'Money', 'Health', 'Home', 'People', 'Learning'] as const;
export type Area = typeof AREAS[number];
const WORDS: [Area, RegExp][] = [
  ['Health', /\b(gym|work ?out|exercis\w*|run \d|running|jog\w*|walk\b|swim\w*|yoga|stretch\w*|sleep\w*|doctor|dentist|therap\w+|vitamins?|medic\w+|prescription|weight|protein|meals?|diet|water intake|check-?up|marathon|5k|10k|physio\w*|meditat\w*|pounds|lbs)\b/i],
  ['Money', /\b(tax(es)?|budget\w*|bank|bills?|rent\b|mortgage|insurance|refund|credit card|invest\w*|savings?|save \$|loan|debt|payroll|401k|subscription|expenses?|receipts?|invoices? (me|due)|pay (the|my|off)|cancel my)\b/i],
  ['Business', /\b(client|customers?|sponsor\w*|invoice\w*|pitch\w*|investor\w*|launch\w*|marketing|sales|revenue|pricing|proposal|contract|partner\w*|leads?|outreach|newsletter|fundrais\w*|grants?|competitor\w*|users? interview\w*|press|landing page copy|brand|hire|hiring|vendor|trademark|llc|startup|business|mrr|social post\w*|linkedin)\b/i],
  ['People', /\b(mom|dad|mum|brother|sister|wife|husband|partner's|girlfriend|boyfriend|friends?|birthday|anniversary|gift|wedding|family|kids?|grandma|grandpa|text back|catch up with|dinner with|lunch with|coffee with|thank[- ]you note)\b/i],
  ['Home', /\b(laundry|dishes|clean the|vacuum\w*|grocer\w*|groceries|trash|plumber|landlord|furniture|fridge|kitchen|bathroom|garage|car (wash|service)|oil change|passport|packages?|return the|mow|garden|pets?|dog|cat|vet|move out|packing|milk|haircut)\b/i],
  ['Learning', /\b(learn\w*|study\w*|course|lesson|read (the )?(book|chapter)|book club|practice|certificat\w+|exam|cka|flashcards?|tutorial|class\b|homework|spanish|french|piano|guitar)\b/i],
  ['Code', /\b(bug|fix(es)?|crash\w*|refactor\w*|deploy\w*|tests?|api|endpoint|pull request|pr\b|merge|branch|commit|repo|database|migration|login page|button|css|build fail\w*|lint\w*|typescript|swift|server|backend|frontend|component|page|script|release notes|app icon|feature|ui\b)\b/i],
];
export const isArea = (s: string): s is Area => (AREAS as readonly string[]).includes(s);
export function areaOf(text: string, project = ''): Area | '' {
  const hits = WORDS.map(([a, r]) => [a, (text.match(new RegExp(r.source, 'gi')) ?? []).length] as const).filter(([, n]) => n); if (project) { const other = hits.filter(([a]) => a !== 'Code').sort((a, b) => b[1] - a[1])[0], code = hits.find(([a]) => a === 'Code'); return other && !code ? other[0] : 'Code'; }
  return hits.sort((a, b) => b[1] - a[1])[0]?.[0] ?? '';
}
