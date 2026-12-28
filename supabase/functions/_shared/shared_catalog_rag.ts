/**
 * Shared learning-material retrieval contract — no runtime route or corpus.
 *
 * Only a trusted server composition may inject the current curator allowlist
 * and a request-bound Supabase reader. Never construct either from HTTP JSON.
 * The default is an empty corpus; no provider, network, local notes, learner
 * data, raw lesson payload, or database operation is imported here.
 *
 * The reader contract is deliberately exact: a future adapter must use the
 * caller JWT/RLS and parameterized equality on these enumerated identities,
 * never arbitrary table names, filters, SQL, or the learner's query. This
 * module validates evidence but does not establish actual RLS or rights.
 */

const NAMESPACES = [
  "studydeck.catalog.v1.cefr",
  "studydeck.catalog.v1.ielts_open",
  "studydeck.catalog.v1.ielts_legacy",
  "studydeck.catalog.v1.expanded_cefr",
  "studydeck.catalog.v1.expanded_topic",
] as const;
export type SharedVocabularyNamespace = typeof NAMESPACES[number];
const LOCATORS = ["meaning", "example", "pronunciation", "partOfSpeech"] as const;
export type SharedVocabularyLocator = typeof LOCATORS[number];
export const MAX_SHARED_APPROVED_CHUNKS = 32;
const MAX_QUERY_LENGTH = 300;
const MAX_QUERY_TOKENS = 32;
const MAX_EXCERPT_LENGTH = 1000;
const MAX_CITATIONS = 3;

export type VocabularyIdentity = {
  namespace: SharedVocabularyNamespace;
  courseId: string;
  lessonId: string;
  vocabularyId: string;
  sourceId: string;
  sourceRevision: string;
  releaseSha256: string;
};

export type VocabularyPayload = VocabularyIdentity & {
  term: string;
  meaning: string;
  example: string | null;
  pronunciation: string | null;
  partOfSpeech: string | null;
};

export type ChunkBinding = VocabularyIdentity & {
  chunkId: string;
  locator: SharedVocabularyLocator;
  payloadSha256: string;
  excerptSha256: string;
};

/** Curator's version-bound permission to expose this exact field as a quote. */
export type ApprovedSharedChunk = ChunkBinding & {
  reviewStatus: "approved";
  rightsStatus: "allowed";
  rightsScope: "shared_learning_extract_v1";
  active: true;
  withdrawn: false;
  sourceUrl: string;
  licenseId: string;
  licenseUrl: string;
  attribution: string;
  rightsReference: string;
  reviewReference: string;
};

/** Safe, explicit-column DTO only: learner/scorer/lesson JSON not permitted. */
export type CurrentSharedChunk = VocabularyPayload & {
  chunkId: string;
  courseReviewStatus: "approved";
  lessonReviewStatus: "approved";
  vocabularyReviewStatus: "approved";
  releaseState: "ready";
  active: true;
  withdrawn: false;
  checkedForRequest: true;
  accessAllowed: true;
};

export type SharedCatalogReader = (
  bindings: readonly ChunkBinding[],
) => Promise<unknown>;

export type SharedCatalogOptions = {
  /** Must resolve the current server-owned, rights-reviewed allowlist. */
  loadApproved?: () => Promise<unknown>;
  /** Must enforce exact identity, current authenticated caller RLS and scope. */
  readExact?: SharedCatalogReader;
};

export type SharedCatalogCitationRef = Pick<
  ChunkBinding,
  "chunkId" | "sourceId" | "sourceRevision" | "payloadSha256" | "excerptSha256"
>;
export type SharedCatalogCitation = SharedCatalogCitationRef & {
  namespace: SharedVocabularyNamespace;
  vocabularyId: string;
  lessonId: string;
  courseId: string;
  locator: SharedVocabularyLocator;
  title: string;
  excerpt: string;
  sourceUrl: string;
  licenseId: string;
  licenseUrl: string;
  attribution: string;
};

export type SharedCatalogReply =
  | { grounding: "reference_used"; text: string; citations: SharedCatalogCitation[] }
  | { grounding: "insufficient_evidence"; text: string; citations: [] };

/** Stable byte-level hash (no normalization of source text). */
export async function sha256Utf8(value: string): Promise<string> {
  const bytes = new TextEncoder().encode(value);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return [...new Uint8Array(digest)].map((byte) =>
    byte.toString(16).padStart(2, "0")).join("");
}

/** Versioned array ordering avoids object-key serialization ambiguity. */
export function canonicalVocabularyPayload(row: VocabularyPayload): string {
  return JSON.stringify([
    "studydeck.shared.vocabulary.v1",
    row.namespace, row.courseId, row.lessonId, row.vocabularyId,
    row.sourceId, row.sourceRevision, row.releaseSha256,
    row.term, row.meaning, row.example, row.pronunciation, row.partOfSpeech,
  ]);
}

export async function vocabularyPayloadSha256(row: VocabularyPayload): Promise<string> {
  return await sha256Utf8(canonicalVocabularyPayload(row));
}


// RED baseline: the wire contract and exact hash helper exist, but no retrieval.
export function createSharedCatalogRetriever(_options: SharedCatalogOptions = {}) {
  return {
    async retrieve(_query: unknown): Promise<SharedCatalogReply> {
      return {
        grounding: "insufficient_evidence",
        text: "Chưa tìm thấy học liệu được phép truy xuất đủ liên quan đến câu hỏi.",
        citations: [],
      };
    },
    async openCitation(_reference: unknown): Promise<SharedCatalogCitation | null> {
      return null;
    },
  };
}
