/** DTO preparation for Codex 2. Only existing RPCs listed in BACKEND_API_CONTRACT
 * are deployed. These types do not create endpoints, storage or acknowledgements.
 */
export type ContentRef = {
  content_type: "deck" | "lesson" | "subtopic";
  content_id: string; // Preserve original logical unit ID; not necessarily a UUID.
  lesson_id: string; // Cloud lesson UUID, resolved/authorized by server.
  source_id: string;
  content_version: string;
};
export type CatalogSummary = {
  ref: ContentRef;
  title: string;
  level: string | null;
  estimated_minutes: number | null;
  preview_only: boolean;
  production_eligible: boolean;
  eligibility_reasons: string[];
};
export type Page<T> = {
  items: T[];
  next_cursor: string | null;
  catalog_version: string;
};
export type LearningEventAck = {
  schema_version: "learning-event-ack.v1";
  event_id: string;
  status: "accepted" | "duplicate";
  received_at: string; // Stored server timestamp; same value on replay.
};
export const EVENT_TYPES = [
  "recommendation_impression",
  "recommendation_clicked",
  "lesson_started",
  "lesson_completed",
  "exercise_answered",
  "flashcard_reviewed",
  "learning_session_completed",
  "recommendation_feedback",
] as const;
export type LearningEventType = typeof EVENT_TYPES[number];
export type ClientLearningEvent = {
  schema_version: "learning-event.v1";
  event_id: string;
  session_id: string; // Learning session ID, never OAuth session token.
  event_type: LearningEventType;
  timestamp: string;
  content_id?: string | null;
  duration_seconds?: number | null;
  result?: null;
  result_source?: null;
  recommendation_id?: string | null;
  algorithm_version?: string | null;
  position?: number;
  feedback?: "helpful" | "not_helpful" | "dismissed";
};
const FIELDS = new Set([
  "schema_version",
  "event_id",
  "session_id",
  "event_type",
  "timestamp",
  "content_id",
  "duration_seconds",
  "result",
  "result_source",
  "recommendation_id",
  "algorithm_version",
  "position",
  "feedback",
]);
const uuid = (v: unknown): v is string =>
  typeof v === "string" &&
  /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(v);
export function validateClientLearningEvent(
  value: unknown,
): ClientLearningEvent {
  if (!value || typeof value !== "object" || Array.isArray(value)) {
    throw new Error("invalid_event");
  }
  const p = value as Record<string, unknown>;
  if (
    Object.keys(p).some((k) => !FIELDS.has(k)) ||
    p.schema_version !== "learning-event.v1" ||
    !uuid(p.event_id) || !uuid(p.session_id) ||
    !EVENT_TYPES.includes(p.event_type as LearningEventType)
  ) throw new Error("invalid_event");
  if (
    typeof p.timestamp !== "string" ||
    !/(?:Z|[+-]\d{2}:\d{2})$/.test(p.timestamp) ||
    !Number.isFinite(Date.parse(p.timestamp))
  ) throw new Error("invalid_timestamp");
  if (
    p.event_type !== "learning_session_completed" &&
    (typeof p.content_id !== "string" || !p.content_id.trim())
  ) throw new Error("content_required");
  if (
    p.content_id != null &&
    (typeof p.content_id !== "string" || p.content_id.length > 256)
  ) throw new Error("invalid_content");
  if (
    p.duration_seconds != null &&
    (typeof p.duration_seconds !== "number" ||
      !Number.isFinite(p.duration_seconds) || p.duration_seconds < 0)
  ) throw new Error("invalid_duration");
  // Client observation/self-rating cannot become trusted scorer output.
  if (p.result != null || p.result_source != null) {
    throw new Error("untrusted_result");
  }
  if (
    (p.event_type as string).startsWith("recommendation_") &&
    !uuid(p.recommendation_id)
  ) throw new Error("recommendation_required");
  if (
    p.recommendation_id != null &&
    (!uuid(p.recommendation_id) || typeof p.algorithm_version !== "string" ||
      !p.algorithm_version.trim())
  ) throw new Error("invalid_recommendation");
  if (
    p.event_type === "recommendation_impression" &&
    (!Number.isInteger(p.position) || (p.position as number) < 1)
  ) throw new Error("invalid_position");
  if (
    p.event_type === "recommendation_feedback" &&
    !["helpful", "not_helpful", "dismissed"].includes(String(p.feedback))
  ) throw new Error("invalid_feedback");
  return structuredClone(value) as ClientLearningEvent;
}
// This validator deliberately returns no owner, dedup state or Ack. Ingestion
// still needs verified Auth, consent, reference authorization, skew policy,
// append-only transaction and durable (owner,event_id) uniqueness before Ack.
