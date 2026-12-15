// Local pure-module tests only. No serving index, env, network or provider.
import {
  type Candidate,
  type Method,
  type Profile,
  rank,
} from "../_shared/recommendation.ts";
const fixture = JSON.parse(
  await Deno.readTextFile(
    new URL(
      "../../../docs/fixtures/recommendation-parity.synthetic.json",
      import.meta.url,
    ),
  ),
);
function equivalent(actual: unknown, expected: unknown, path = "") {
  if (typeof actual === "number" && typeof expected === "number") {
    if (Math.abs(actual - expected) > 1e-12) {
      throw new Error(`Number mismatch ${path}: ${actual}/${expected}`);
    }
  } else if (
    actual && expected && typeof actual === "object" &&
    typeof expected === "object"
  ) {
    if (
      JSON.stringify(Object.keys(actual).sort()) !==
        JSON.stringify(Object.keys(expected).sort())
    ) throw new Error("Key mismatch " + path);
    for (const key of Object.keys(expected)) {
      equivalent(
        (actual as Record<string, unknown>)[key],
        (expected as Record<string, unknown>)[key],
        path + "." + key,
      );
    }
  } else if (actual !== expected) {
    throw new Error(`Mismatch ${path}: ${actual}/${expected}`);
  }
}
for (const c of fixture.cases) {
  Deno.test("Python parity " + c.name, () => {
    equivalent(
      rank(
        c.catalog ?? fixture.catalog,
        c.profile,
        c.method,
        c.k,
        c.now,
        c.allow_synthetic,
      ),
      c.expected,
    );
  });
}
Deno.test("conflicting duplicate identity denied", () => {
  const c = fixture.cases[0];
  let rejected = false;
  try {
    rank(
      [fixture.catalog[0], { ...fixture.catalog[0], title: "Conflict" }],
      c.profile,
      "hybrid",
      5,
      c.now,
      true,
    );
  } catch {
    rejected = true;
  }
  if (!rejected) throw new Error("Conflicting catalog accepted");
});
Deno.test("invalid numeric inputs rejected", () => {
  const c = fixture.cases[0];
  for (
    const profile of [{ ...c.profile, max_minutes: NaN }, {
      ...c.profile,
      weaknesses: { reading: Infinity },
    }]
  ) {
    let rejected = false;
    try {
      rank(fixture.catalog, profile, "hybrid", 5, c.now, true);
    } catch {
      rejected = true;
    }
    if (!rejected) throw new Error("Invalid profile accepted");
  }
});
// HTTP contract parsing is intentionally absent until auth/consent/catalog adapters are accepted.
export type PreparedSnapshot = {
  catalog: Candidate[];
  profile: Profile;
  method: Method;
};
