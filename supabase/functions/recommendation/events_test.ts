import { validateClientLearningEvent } from "../_shared/backend-contracts.ts";
const base = {
  schema_version: "learning-event.v1",
  event_id: "11111111-1111-4111-8111-111111111111",
  session_id: "22222222-2222-4222-8222-222222222222",
  event_type: "lesson_started",
  timestamp: "2026-12-15T12:00:00Z",
  content_id: "synthetic.unit.1",
  duration_seconds: null,
};
function reject(change: object) {
  let denied = false;
  try {
    validateClientLearningEvent({ ...base, ...change });
  } catch {
    denied = true;
  }
  if (!denied) throw new Error("Invalid client event accepted");
}
Deno.test("event retains exact ID for retry; does not manufacture Ack", () => {
  const parsed = validateClientLearningEvent(base);
  if (
    JSON.stringify(parsed) !== JSON.stringify(base) || "status" in parsed ||
    "user_id" in parsed
  ) throw new Error("Unexpected mutation");
});
for (
  const [name, change] of Object.entries({
    owner: { user_id: "forged" },
    correctness: { result: { correct: true } },
    provenance: { result_source: "server_assessment" },
    negative: { duration_seconds: -1 },
    infinite: { duration_seconds: Infinity },
    missing_id: { event_id: null },
    timestamp: { timestamp: "2026-12-15T12:00:00" },
    type: { event_type: "fabricated_score" },
    missing_content: { content_id: null },
    exposure: { event_type: "recommendation_clicked" },
    position: {
      event_type: "recommendation_impression",
      recommendation_id: base.event_id,
      algorithm_version: "rec-offline-v1.0.0/hybrid",
      position: 0,
    },
  })
) Deno.test("reject client event " + name, () => reject(change));
Deno.test("session completion may omit content and unmeasured duration", () => {
  validateClientLearningEvent({
    ...base,
    event_type: "learning_session_completed",
    content_id: null,
  });
});
