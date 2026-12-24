// The phone reads dates with the very same code as the Mac. Run `node words.mjs` after changing server/lib/when.ts or areas.ts.
import { readFileSync, writeFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
const plain = (f) => stripTypeScriptTypes(readFileSync(new URL(`../server/lib/${f}.ts`, import.meta.url), 'utf8'), { mode: 'strip' }).replace(/^export /gm, '').replace(/[ \t]+$/gm, '').replace(/\n{2,}/g, '\n');
writeFileSync(new URL('App/words.js', import.meta.url), `// Made by words.mjs from server/lib. Don't edit.\nvar Words = (() => {\n${plain('when')}\n${plain('areas')}\nreturn { read: (t, now) => JSON.stringify({ ...when(t, now), area: areaOf(when(t, now).text) }), next };\n})();\n`);
