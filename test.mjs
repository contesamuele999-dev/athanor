// node test.mjs — verifica la logica pura estratta da public/index.html
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
const src = readFileSync(new URL("public/index.html", import.meta.url), "utf8").match(/\/\*<pure>\*\/([\s\S]*?)\/\*<\/pure>\*\//)[1];
const { ymd, streak, tally, daysLeft, words } = new Function(src + "return {ymd,streak,tally,daysLeft,words}")();

const now = new Date(2026, 2, 30, 0, 30); // 00:30 locale, subito dopo il cambio dell'ora legale
assert.equal(ymd(now), "2026-03-30");
assert.equal(daysLeft("2026-03-30", now), 0);
assert.equal(daysLeft("2026-03-29", now), -1);
assert.equal(daysLeft("2026-04-02", now), 3);
assert.equal(daysLeft(null), null);
assert.equal(streak(new Set(["2026-03-30", "2026-03-29", "2026-03-28", "2026-03-26"]), now), 3);
assert.equal(streak(new Set(["2026-03-29", "2026-03-28"]), now), 2); // oggi vuoto: serie ancora viva
assert.equal(streak(new Set(["2026-03-28"]), now), 0);
const e = (outcome, created_at) => ({ outcome, created_at });
assert.deepEqual(tally([e("caduto", "2026-03-01"), e("superato", "2026-03-20"), e(null, "2026-03-20")], new Date("2026-03-10")),
  { caduto: 0, visto: 0, superato: 1, tot: 1 });
assert.deepEqual(words(["Perché la verità? Verità!", "la verità"])[0], ["verità", 2]);
console.log("ok");
