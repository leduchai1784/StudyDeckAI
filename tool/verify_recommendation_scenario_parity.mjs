// Local parity probe for the fixed synthetic scenario report. Node 24+
// strips TypeScript types natively. No server, network or learner records.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { rank } from "../supabase/functions/_shared/recommendation.ts";

const read = (name) => JSON.parse(readFileSync(new URL(name, import.meta.url), "utf8"));
const catalog = read("../offline_recommendation/fixtures/catalog.synthetic.json");
const fixture = read("../offline_recommendation/fixtures/ranking_scenarios.synthetic.json");
const report = read("../offline_recommendation/results/scenario_benchmark.synthetic.json");

assert.equal(fixture.label_source, "technical_scenario_oracle_not_human_reviewed");
assert.equal(report.human_reviewed, false);
assert.equal(report.real_learner_count, 0);
let checked = 0;
for (const method of ["knowledge", "content", "hybrid"]) {
  const expected = report.methods[method].scenarios;
  for (const scenario of fixture.cases) {
    const profile = scenario.profile;
    assert.equal(profile.synthetic, true);
    const actual = rank(catalog, profile, method, fixture.k, fixture.evaluation_as_of, true);
    const reverse = rank([...catalog].reverse(), profile, method, fixture.k, fixture.evaluation_as_of, true);
    const ids = actual.map((item) => item.content_id);
    const expectedRow = expected.find((row) => row.profile_id === profile.profile_id);
    assert.ok(expectedRow, profile.profile_id);
    assert.deepEqual(ids, expectedRow.ranked, `${method} ${profile.profile_id}`);
    assert.deepEqual(actual, reverse, "Rank must not depend on input order");
    assert.ok(ids.every((id) => Object.hasOwn(scenario.grades, id)), "Eligible IDs only");
    assert.deepEqual(rank(catalog, profile, method, fixture.k, fixture.evaluation_as_of, false), []);
    checked++;
  }
}
console.log(`PASS: ${checked} TypeScript/Python synthetic Top-K ranking scenarios; not live recommendations.`);
