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
  rightsScope: "shared_learning_extract_v1" | "shared_learning_single_field_v1" | "shared_learning_public_examples_v2";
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

/** Exact English example separately reviewed; no claim about parent or other fields. */
export type CurrentSingleField = VocabularyIdentity & {
  chunkId:string;
  term:string;
  locator:"example";
  excerpt:string;
  fieldReviewStatus:"approved";
  releaseState:"ready";
  active:true;
  withdrawn:false;
  checkedForRequest:true;
  accessAllowed:true;
};
const SINGLE_SOURCE="word_atlas_cc_by_4";
const SINGLE_REVISION="c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5";
const SINGLE_RELEASE="4800220c8f0d293bab804ebc02eca3f77ac40c5c288226298c813950690dc7fb";
const SINGLE_EXCERPT="0f7ce1f1633fcc16410814a78ea13e9e00455e0f3fe89b7404a59818ece2c1ad";
export type SharedCatalogReader = (
  bindings: readonly ChunkBinding[],
) => Promise<unknown>;

export type SharedCatalogOptions = {
  /** Must resolve the current server-owned, rights-reviewed allowlist. */
  loadApproved?: () => Promise<unknown>;
  /** Must enforce exact identity, current authenticated caller RLS and scope. */
  readExact?: SharedCatalogReader;
  /** Trusted server mode only, never supplied by HTTP callers. */
  publicExamples?: boolean;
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

const EMPTY_MANIFEST = Object.freeze([] as ApprovedSharedChunk[]);
const MISSING = "Chưa tìm thấy học liệu được phép truy xuất đủ liên quan đến câu hỏi.";
const RELATED = "Đây là trích đoạn học liệu liên quan, không phải lời giải đầy đủ.";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const SHA256 = /^[0-9a-f]{64}$/;
const IDENTIFIER = /^[A-Za-z0-9._:-]{1,80}$/;
const IDENTITY_KEYS = [
  "namespace", "courseId", "lessonId", "vocabularyId", "sourceId",
  "sourceRevision", "releaseSha256",
] as const;
const BINDING_KEYS = [
  ...IDENTITY_KEYS, "chunkId", "locator", "payloadSha256", "excerptSha256",
] as const;
const APPROVED_KEYS = [
  ...BINDING_KEYS, "reviewStatus", "rightsStatus", "rightsScope",
  "active", "withdrawn", "sourceUrl", "licenseId", "licenseUrl",
  "attribution", "rightsReference", "reviewReference",
] as const;
const CURRENT_KEYS = [
  ...IDENTITY_KEYS, "term", "meaning", "example", "pronunciation",
  "partOfSpeech", "chunkId", "courseReviewStatus", "lessonReviewStatus",
  "vocabularyReviewStatus", "releaseState", "active", "withdrawn",
  "checkedForRequest", "accessAllowed",
] as const;
const SINGLE_KEYS = [
  ...IDENTITY_KEYS,"chunkId","term","locator","excerpt","fieldReviewStatus","releaseState",
  "active","withdrawn","checkedForRequest","accessAllowed",
] as const;
const REFERENCE_KEYS = [
  "chunkId", "sourceId", "sourceRevision", "payloadSha256", "excerptSha256",
] as const;

const record = (value: unknown): value is Record<string, unknown> =>
  value !== null && typeof value === "object" && !Array.isArray(value);
function exactKeys(value: Record<string, unknown>, keys: readonly string[]) {
  return Object.keys(value).length === keys.length &&
    keys.every((key) => Object.hasOwn(value, key));
}
const matches = (value: unknown, pattern: RegExp): value is string =>
  typeof value === "string" && pattern.test(value);
const boundedText = (value: unknown, max: number): value is string =>
  typeof value === "string" && value.length <= max && value.trim().length > 0;
const nullableText = (value: unknown, max: number) =>
  value === null || boundedText(value, max);
function httpsUrl(value: unknown): URL | undefined {
  if (!boundedText(value, 512)) return undefined;
  try {
    const url = new URL(value);
    return url.protocol === "https:" && !url.username && !url.password
      ? url : undefined;
  } catch {
    return undefined;
  }
}

/** The known excluded source is never admitted even if a malformed manifest
 * tries to label it allowed. Other sources still need explicit rights proof. */
function permittedSourceUrl(value: unknown): boolean {
  const url = httpsUrl(value);
  if (!url) return false;
  const host = url.hostname.toLowerCase().replace(/\.$/, "");
  return host !== "theieltsdictionary.com" &&
    !host.endsWith(".theieltsdictionary.com");
}

function identity(value: Record<string, unknown>): boolean {
  return NAMESPACES.includes(value.namespace as SharedVocabularyNamespace) &&
    matches(value.courseId, UUID) && matches(value.lessonId, UUID) &&
    matches(value.vocabularyId, UUID) && matches(value.sourceId, IDENTIFIER) &&
    matches(value.sourceRevision, IDENTIFIER) &&
    matches(value.releaseSha256, SHA256);
}

function isApproved(value: unknown, publicExamples: boolean): value is ApprovedSharedChunk {
  if (!record(value) || !exactKeys(value, APPROVED_KEYS)) return false;
  return identity(value) && matches(value.chunkId, UUID) &&
    LOCATORS.includes(value.locator as SharedVocabularyLocator) &&
    matches(value.payloadSha256, SHA256) && matches(value.excerptSha256, SHA256) &&
    value.reviewStatus === "approved" && value.rightsStatus === "allowed" &&
    (publicExamples ? value.rightsScope === "shared_learning_public_examples_v2" && exactSingleSource(value) &&
      value.locator==="example" && value.sourceUrl==="https://github.com/designfuchen/word-atlas" &&
      value.licenseId==="CC-BY-4.0" && value.licenseUrl==="https://creativecommons.org/licenses/by/4.0/" &&
      value.attribution==="Word Atlas contributors — CC BY 4.0; English example unchanged." :
      value.rightsScope === "shared_learning_extract_v1" ||
      value.rightsScope === "shared_learning_single_field_v1" && exactSingleSource(value) &&
      value.locator==="example" && value.excerptSha256===SINGLE_EXCERPT &&
      value.sourceUrl==="https://github.com/designfuchen/word-atlas" &&
      value.licenseId==="CC-BY-4.0" && value.licenseUrl==="https://creativecommons.org/licenses/by/4.0/" &&
      value.attribution==="Word Atlas contributors — CC BY 4.0; English example unchanged, selected ex[0].") &&
    value.active === true && value.withdrawn === false &&
    permittedSourceUrl(value.sourceUrl) && httpsUrl(value.licenseUrl) !== undefined &&
    boundedText(value.licenseId, 80) && boundedText(value.attribution, 300) &&
    boundedText(value.rightsReference, 300) && boundedText(value.reviewReference, 300);
}

function isCurrent(value: unknown): value is CurrentSharedChunk {
  if (!record(value) || !exactKeys(value, CURRENT_KEYS)) return false;
  return identity(value) && matches(value.chunkId, UUID) &&
    boundedText(value.term, 120) && boundedText(value.meaning, MAX_EXCERPT_LENGTH) &&
    nullableText(value.example, MAX_EXCERPT_LENGTH) &&
    nullableText(value.pronunciation, 200) && nullableText(value.partOfSpeech, 100) &&
    value.courseReviewStatus === "approved" &&
    value.lessonReviewStatus === "approved" &&
    value.vocabularyReviewStatus === "approved" &&
    value.releaseState === "ready" && value.active === true &&
    value.withdrawn === false && value.checkedForRequest === true &&
    value.accessAllowed === true;
}

function exactSingleSource(value:Record<string,unknown>):boolean {
  return value.namespace==="studydeck.catalog.v1.ielts_open" &&
    value.sourceId===SINGLE_SOURCE && value.sourceRevision===SINGLE_REVISION &&
    value.releaseSha256===SINGLE_RELEASE;
}
function isSingleCurrent(value:unknown, publicExamples=false):value is CurrentSingleField {
  return record(value) && exactKeys(value,SINGLE_KEYS) && identity(value) &&
    exactSingleSource(value) && matches(value.chunkId,UUID) &&
    (publicExamples ? boundedText(value.term,120) : value.term==="multiply") &&
    value.locator==="example" && boundedText(value.excerpt,MAX_EXCERPT_LENGTH) &&
    value.fieldReviewStatus==="approved" && value.releaseState==="ready" &&
    value.active===true && value.withdrawn===false && value.checkedForRequest===true &&
    value.accessAllowed===true;
}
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

export async function singleFieldSha256(row:CurrentSingleField):Promise<string> {
  return await sha256Utf8(JSON.stringify(["studydeck.shared.vocabulary.extract.v1",
    row.namespace,row.courseId,row.lessonId,row.vocabularyId,row.sourceId,
    row.sourceRevision,row.releaseSha256,row.term,row.locator,row.excerpt]));
}

function binding(entry: ApprovedSharedChunk): ChunkBinding {
  return {
    namespace: entry.namespace, courseId: entry.courseId,
    lessonId: entry.lessonId, vocabularyId: entry.vocabularyId,
    sourceId: entry.sourceId, sourceRevision: entry.sourceRevision,
    releaseSha256: entry.releaseSha256, chunkId: entry.chunkId,
    locator: entry.locator, payloadSha256: entry.payloadSha256,
    excerptSha256: entry.excerptSha256,
  };
}

function normalize(text: string): string {
  // Query matching is bilingual accent-insensitive; the quote remains exact.
  return text.toLowerCase().normalize("NFD")
    .replace(/\p{M}/gu, "").replace(/đ/g, "d")
    .replace(/[^a-z0-9]+/g, " ").trim().replace(/\s+/g, " ");
}

const LEARNING_INTENT = [
  "nghia", "phat am", "vi du", "tu vung", "dich tu", "giai thich tu",
  "mean", "meaning", "definition", "pronunciation", "pronounce",
  "example", "vocabulary",
];

function hasPhrase(query: string, phrase: string): boolean {
  return phrase.length > 0 && (" " + query + " ").includes(" " + phrase + " ");
}

function queryTerms(query: unknown): string | undefined {
  if (!boundedText(query, MAX_QUERY_LENGTH)) return undefined;
  const normalized = normalize(query);
  if (!normalized || normalized.split(" ").length > MAX_QUERY_TOKENS) return undefined;
  return normalized;
}

function missing(): SharedCatalogReply {
  return { grounding: "insufficient_evidence", text: MISSING, citations: [] };
}

function compareStrings(a: string, b: string): number {
  return a < b ? -1 : a > b ? 1 : 0;
}

async function currentManifest(
  load: NonNullable<SharedCatalogOptions["loadApproved"]>, publicExamples: boolean,
): Promise<ApprovedSharedChunk[] | undefined> {
  const raw = await load();
  // Refuse partial search or an unbounded candidate universe.
  if (!Array.isArray(raw) || raw.length > MAX_SHARED_APPROVED_CHUNKS) return undefined;
  if (!raw.every(entry=>isApproved(entry,publicExamples))) return undefined;
  const entries = raw.map((entry) => ({ ...entry }));
  if(entries.filter(entry=>entry.rightsScope==="shared_learning_single_field_v1").length>1)return undefined;
  const chunkIds = new Set<string>(), fields = new Set<string>();
  for (const entry of entries) {
    const key = entry.vocabularyId + ":" + entry.locator;
    if (chunkIds.has(entry.chunkId) || fields.has(key)) return undefined;
    chunkIds.add(entry.chunkId);
    fields.add(key);
  }
  return entries.sort((a, b) => compareStrings(a.chunkId, b.chunkId));
}

function sameManifest(a: ApprovedSharedChunk[], b: ApprovedSharedChunk[]): boolean {
  return a.length === b.length && a.every((entry, i) =>
    APPROVED_KEYS.every((key) => entry[key] === b[i][key]));
}

type MatchedChunk = { entry: ApprovedSharedChunk; current: CurrentSharedChunk | CurrentSingleField; quote: string };

async function readCurrent(
  entries: ApprovedSharedChunk[],
  readExact: SharedCatalogReader, publicExamples: boolean,
): Promise<MatchedChunk[] | undefined> {
  const raw = await readExact(entries.map(binding));
  // An incomplete or changed current catalog is not an eligible subset.
  if (!Array.isArray(raw) || raw.length !== entries.length ||
    !raw.every((row)=>publicExamples ? isSingleCurrent(row,true) : isCurrent(row)||isSingleCurrent(row))) return undefined;
  const byChunk = new Map<string, CurrentSharedChunk | CurrentSingleField>();
  for (const row of raw) {
    if (byChunk.has(row.chunkId)) return undefined;
    // All DTO values are primitives; snapshot the validated response before
    // awaiting either digest so mutable adapter objects cannot change it.
    byChunk.set(row.chunkId, { ...row });
  }
  const result: MatchedChunk[] = [];
  for (const entry of entries) {
    const current = byChunk.get(entry.chunkId);
    if (!current || !(IDENTITY_KEYS.every((key) => entry[key] === current[key]))) {
      return undefined;
    }
    let quote:unknown;
    let digest:string;
    if(entry.rightsScope==="shared_learning_single_field_v1"||entry.rightsScope==="shared_learning_public_examples_v2"){
      if(!isSingleCurrent(current,publicExamples)||current.locator!==entry.locator)return undefined;
      quote=current.excerpt;
      digest=await singleFieldSha256(current);
    }else{
      if(!isCurrent(current))return undefined;
      quote=current[entry.locator];
      digest=await vocabularyPayloadSha256(current);
    }
    if (!boundedText(quote, MAX_EXCERPT_LENGTH) ||
      digest !== entry.payloadSha256 ||
      await sha256Utf8(quote) !== entry.excerptSha256) {
      return undefined;
    }
    result.push({ entry, current, quote });
  }
  return result;
}

function toCitation({ entry, current, quote }: MatchedChunk): SharedCatalogCitation {
  return {
    chunkId: entry.chunkId, sourceId: entry.sourceId,
    sourceRevision: entry.sourceRevision, payloadSha256: entry.payloadSha256,
    excerptSha256: entry.excerptSha256, namespace: entry.namespace,
    vocabularyId: entry.vocabularyId, lessonId: entry.lessonId,
    courseId: entry.courseId, locator: entry.locator,
    title: current.term, excerpt: quote, sourceUrl: entry.sourceUrl,
    licenseId: entry.licenseId, licenseUrl: entry.licenseUrl,
    attribution: entry.attribution,
  };
}

function isReference(value: unknown): value is SharedCatalogCitationRef {
  return record(value) && exactKeys(value, REFERENCE_KEYS) &&
    matches(value.chunkId, UUID) && matches(value.sourceId, IDENTIFIER) &&
    matches(value.sourceRevision, IDENTIFIER) &&
    matches(value.payloadSha256, SHA256) && matches(value.excerptSha256, SHA256);
}

export function createSharedCatalogRetriever({
  loadApproved = async () => EMPTY_MANIFEST,
  readExact = async () => [], publicExamples = false,
}: SharedCatalogOptions = {}) {
  return {
    async isAvailable(): Promise<boolean> {
      try {
        const manifest = await currentManifest(loadApproved, publicExamples);
        if (!manifest?.length || !await readCurrent(manifest, readExact, publicExamples)) return false;
        const fresh = await currentManifest(loadApproved, publicExamples);
        return fresh !== undefined && sameManifest(manifest, fresh);
      } catch {
        return false;
      }
    },

    async retrieve(query: unknown): Promise<SharedCatalogReply> {
      try {
        const normalized = queryTerms(query);
        if (!normalized) return missing();
        const manifest = await currentManifest(loadApproved, publicExamples);
        if (!manifest?.length) return missing();
        const current = await readCurrent(manifest, readExact, publicExamples);
        if (!current) return missing();
        const intent = LEARNING_INTENT.some((term) => hasPhrase(normalized, term));
        const matches = current.filter(({ current: item,entry }) => {
          const term = normalize(item.term);
          if(entry.rightsScope==="shared_learning_single_field_v1"||entry.rightsScope==="shared_learning_public_examples_v2"){
            const exampleIntent=["vi du","example"].some(v=>hasPhrase(normalized,v));
            const otherIntent=["nghia","mean","meaning","definition","dich","phat am","pronunciation","pronounce",
              "collocation","synonym","antonym","compare","so sanh"].some(v=>hasPhrase(normalized,v));
            return normalized===term || exampleIntent&&!otherIntent&&hasPhrase(normalized,term);
          }
          return normalized === term || (intent && hasPhrase(normalized, term));
        });
        // A comparison or ambiguous homograph needs a fuller evidence model.
        // This initial lexical lookup never picks an arbitrary sense/source.
        if (new Set(matches.map((m) => m.entry.vocabularyId)).size !== 1) return missing();
        const selected = matches.sort((a, b) =>
          LOCATORS.indexOf(a.entry.locator) - LOCATORS.indexOf(b.entry.locator) ||
          compareStrings(a.entry.chunkId, b.entry.chunkId)).slice(0, MAX_CITATIONS);
        // Fail closed if permission/version set changes during retrieval.
        const fresh = await currentManifest(loadApproved, publicExamples);
        if (!fresh || !sameManifest(manifest, fresh)) return missing();
        const checked = await readCurrent(selected.map((m) => m.entry), readExact, publicExamples);
        if (!checked) return missing();
        const last = await currentManifest(loadApproved, publicExamples);
        if (!last || !sameManifest(fresh, last)) return missing();
        return { grounding: "reference_used", text: RELATED, citations: checked.map(toCitation) };
      } catch {
        // No source text or backend errors from an incomplete lookup.
        return missing();
      }
    },

    async openCitation(reference: unknown): Promise<SharedCatalogCitation | null> {
      try {
        if (!isReference(reference)) return null;
        const manifest = await currentManifest(loadApproved, publicExamples);
        const entry = manifest?.find((item) => REFERENCE_KEYS.every((key) =>
          item[key] === reference[key]));
        if (!manifest || !entry) return null;
        const checked = await readCurrent([entry], readExact, publicExamples);
        if (!checked || checked.length !== 1) return null;
        const fresh = await currentManifest(loadApproved, publicExamples);
        if (!fresh || !sameManifest(manifest, fresh)) return null;
        return toCitation(checked[0]);
      } catch {
        return null;
      }
    },
  };
}
