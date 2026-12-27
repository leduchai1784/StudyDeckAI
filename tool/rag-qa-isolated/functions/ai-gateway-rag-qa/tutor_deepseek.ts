import { type Note, tutorExtract } from './tutor_rag.ts';

const endpoint = 'https://api.deepseek.com/chat/completions';
const model = 'deepseek-flash';

// Only fixed, StudyDeck-authored questions reach the provider. A single
// keyword hit on arbitrary input may show a related excerpt, but must
// not send learner text or claim to answer the unseen portions of a query.
type CanonicalQuestion = readonly [alias: string, question: string, expected: readonly number[]];
// New original notes are retrieval-only until separately reviewed canonical
// questions and section labels are approved. No dynamic learner text is sent.
const canonical: Partial<Record<Note['id'], readonly CanonicalQuestion[]>> = {
  'sd-grammar-tense-01': [
    ['Phân biệt Present Perfect và Past Simple.', 'Compare Present Perfect and Past Simple.', [1, 2]],
    ['So sánh hiện tại hoàn thành với quá khứ đơn.', 'Compare Present Perfect and Past Simple.', [1, 2]],
    ['Khi nào dùng Past Simple?', 'When do I use Past Simple?', [1]],
    ['Khi nào dùng Present Perfect?', 'When do I use Present Perfect?', [2]],
  ],
  'sd-grammar-articles-01': [
    ['Khi nào dùng mạo từ a và an?', 'When do I use a and an?', [1]],
    ['Khi nào dùng mạo từ the?', 'When do I use the?', [2]],
  ],
  'sd-vocab-contrast-01': [
    ['Phân biệt borrow và lend.', 'Compare borrow and lend.', [1, 2]],
    ['Khi nào dùng borrow?', 'When do I use borrow?', [1]],
    ['Khi nào dùng lend?', 'When do I use lend?', [2]],
  ],
} as const;

type Args = {
  key?: string;
  question: string;
  note: Note;
  fetcher: typeof fetch;
  signal: AbortSignal;
  json: (body: ReadableStream<Uint8Array> | null, limit: number, signal: AbortSignal) => Promise<unknown>;
};
const record = (v: unknown): v is Record<string, unknown> =>
  !!v && typeof v === 'object' && !Array.isArray(v);

const canonicalize = (text: string) => text.normalize('NFC')
  .trim().toLowerCase().replace(/[.?]$/, '').trim().replace(/\s+/g, ' ');

export async function deepSeekExtract({ key, question, note, fetcher, signal, json }: Args) {
  const matched = canonical[note.id]?.find(([alias]) =>
    canonicalize(alias) === canonicalize(question),
  );
  if (!key || !matched || signal.aborted) return undefined;
  const [, canonicalQuestion, expected] = matched;

  // Bound provider latency separately so a provider outage still returns the
  // deterministic excerpt within the gateway's overall deadline.
  const providerSignal = AbortSignal.any([signal, AbortSignal.timeout(4500)]);
  try {
    const provider = await fetcher(endpoint, {
      method: 'POST',
      redirect: 'error',
      signal: providerSignal,
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${key}` },
      body: JSON.stringify({
        model,
        thinking: { type: 'disabled' },
        response_format: { type: 'json_object' },
        max_tokens: 128,
        stream: false,
        messages: [
          {
            role: 'system',
            content: 'Select the fixed source sections relevant to the question. For a comparison, select both if relevant. Return JSON only, for example {"source_id":"the_given_source_id","sections":[1,2]}. Use 1-based indexes, only once each. If evidence is insufficient, return an empty sections array. Never return any prose.',
          },
          {
            role: 'user',
            content: JSON.stringify({
              question: canonicalQuestion,
              source_id: note.id,
              sections: note.sections.map((text, index) => ({ id: index + 1, text })),
            }),
          },
        ],
      }),
    });
    if (!provider.ok) { await provider.body?.cancel(); return undefined; }
    const result = await json(provider.body, 16384, providerSignal);
    if (!record(result) || !Array.isArray(result.choices) || result.choices.length !== 1) return undefined;
    const choice = result.choices[0];
    if (!record(choice) || choice.finish_reason !== 'stop' ||
      !record(choice.message) || typeof choice.message.content !== 'string' ||
      choice.message.content.length > 512) return undefined;
    const selection: unknown = JSON.parse(choice.message.content);
    if (!record(selection) || Object.keys(selection).length !== 2 ||
      selection.source_id !== note.id || !Array.isArray(selection.sections)) return undefined;
    const indexes: unknown[] = selection.sections;
    if (indexes.length < 1 || indexes.length > note.sections.length ||
      new Set(indexes).size !== indexes.length ||
      !indexes.every((n): n is number => typeof n === 'number' && Number.isInteger(n) &&
        n >= 1 && n <= note.sections.length)) return undefined;

    // Validate actual coverage for these fixed questions; a valid citation
    // alone does not establish that the selected sections answer the question.
    const ordered = indexes.sort((a, b) => a - b);
    if (ordered.length !== expected.length || ordered.some((n, i) => n !== expected[i])) return undefined;

    // The expandable source must show exactly the released extract, not
    // unrelated sections in the same note.
    const excerpt = ordered.map(n => note.sections[n - 1]).join('\n\n');
    const source = tutorExtract(note);
    return {
      ...source,
      citations: [{ ...source.citations[0], excerpt }],
      text: 'Trích nguyên văn từ học liệu StudyDeck:\n\n' + excerpt,
    };
  } catch {
    // Never relay upstream errors, credentials, or generated prose to Flutter.
    return undefined;
  }
}
