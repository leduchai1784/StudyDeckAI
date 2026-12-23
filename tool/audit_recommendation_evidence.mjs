// Read-only diagnostic over the existing historical metadata snapshot.
// No API, no learner records, no approval/access manifest, no runtime activation.
import { readFileSync, writeFileSync } from "node:fs";
import { createHash } from "node:crypto";
import { prepareRecommendationCandidates } from "../supabase/functions/_shared/recommendation_evidence.ts";

const read = (name) => {
  const bytes = readFileSync(new URL(name, import.meta.url));
  return { data: JSON.parse(bytes), sha256: createHash("sha256").update(bytes).digest("hex") };
};
const catalog = read("../offline_recommendation/fixtures/catalog.real.json");
const inventory = read("../offline_recommendation/fixtures/inventory.json");
const result = prepareRecommendationCandidates(catalog.data, inventory.data.items);
const report = {
  format: "rec-evidence-readiness-audit-v1",
  observation: "Historical repository snapshot only; no live DB or learner access checked.",
  catalog_sha256: catalog.sha256,
  inventory_sha256: inventory.sha256,
  source_snapshot_sha256: inventory.data.snapshot_sha256,
  gate_source_sha256: createHash("sha256").update(readFileSync(new URL(
    "../supabase/functions/_shared/recommendation_evidence.ts", import.meta.url,
  ))).digest("hex"),
  evaluated_items: catalog.data.length,
  admitted: result.admitted.length,
  blocked: result.blocked.length,
  reason_counts: result.reasonCounts,
  by_source: result.bySource,
  requirements: [
    "Existing content UUID/type and revision-bound source payload SHA256.",
    "Current release ready and no pending/rejected/draft source status.",
    "Separate verified review approval, rights, usability, app route and expert approval references.",
    "Verified CEFR, positive duration and explicit prerequisite list (empty only if verified).",
    "Trusted authenticated current-request access proof for the same revision.",
    "Then apply existing Ranker profile, budget, prerequisite and review rules.",
  ],
  limitations: [
    "A raw ready release or word owner approval is not the complete recommendation contract.",
    "Positive evidence fixtures in tests are not real approval records.",
    "Evidence references are validated structurally, not cryptographically or via RLS.",
    "No runtime activation; existing app's rule fallback is untouched.",
  ],
};
const value = JSON.stringify(report, null, 2) + "\n";
if (process.argv[2]) writeFileSync(process.argv[2], value, "utf8");
else process.stdout.write(value);
