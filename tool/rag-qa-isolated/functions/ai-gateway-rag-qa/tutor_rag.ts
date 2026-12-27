// Original StudyDeck examples authored for this feature. No imported textbooks,
// assessment keys, learner records, uploads, or draft curriculum are indexed.
const notes = [
  {
    id: 'sd-grammar-tense-01',
    title: 'Present Perfect và Past Simple',
    revision: 1,
    aliases: ['present perfect', 'past simple', 'simple past',
      'hiện tại hoàn thành', 'quá khứ đơn'],
    sections: ["Past Simple describes a completed past event; use it with a finished time such as yesterday. “I visited my aunt yesterday.”","Present Perfect (have/has + past participle) connects a past event with the present or describes experience without naming a finished time. “I have visited that museum twice.” Do not use Present Perfect with yesterday for the same event."],
  },
  {
    id: 'sd-grammar-articles-01',
    title: 'Mạo từ a, an và the',
    revision: 1,
    aliases: ['mạo từ', 'english articles', 'indefinite article',
      'definite article', 'a an the'],
    sections: ["Use a/an for one non-specific singular countable noun. Choose a or an based on the sound, not the initial letter: “a university”, “an hour”.","Use the when the listener can identify which person or thing you mean. “I found a key. The key was under my chair.”"],
  },
  {
    id: 'sd-vocab-contrast-01',
    title: 'Phân biệt borrow và lend',
    revision: 1,
    aliases: ['borrow', 'lend', 'mượn và cho mượn'],
    sections: ["Borrow means receive something temporarily: borrow something from someone. “I borrowed a book from Minh.”","Lend means give something temporarily: lend something to someone or lend someone something. “Minh lent his book to me.” “Minh lent me his book.”"],
  },
] as const;

export type Note = (typeof notes)[number];

// Evaluation identities must include every local note, not just notes a fixed
// query fixture happens to retrieve. Return a detached snapshot so an offline
// evaluator cannot mutate runtime retrieval data.
export function tutorCorpusSnapshot() {
  return notes.map(note => ({
    id: note.id, title: note.title, revision: note.revision,
    aliases: [...note.aliases], sections: [...note.sections],
  }));
}


export function normalize(text: string): string {
  return ' ' + text.toLowerCase().normalize('NFD')
    .replace(/\p{M}/gu, '').replace(/đ/g, 'd')
    .replace(/[^a-z0-9]+/g, ' ').trim() + ' ';
}

// V2 lexical retrieval uses authored source concepts and example phrases.
// The corpus and its revision identities stay unchanged. Do not infer a
// topic merely from a single general word (e.g. hour, article, yesterday).
// Example phrases also need a language-learning intent; a parking or campus
// question is not automatically a learner's grammar question.
const concepts: Record<Note['id'], { strong: readonly string[]; examples: readonly string[] }> = {
  'sd-grammar-tense-01': {
    strong: [
      'have has v3', 'have has past participle', 'have has phân từ hai',
      'thời gian đã kết thúc', 'completed past event',
      'trải nghiệm không nêu thời điểm', 'experience without naming a finished time',
    ],
    examples: ['finished time', 'visited my aunt yesterday', 'visited that museum twice'],
  },
  'sd-grammar-articles-01': {
    strong: [
      'chọn a hay an', 'dùng a hay an', 'a or an', 'dùng the',
      'article before vowel sound', 'article before consonant sound',
      'danh từ đếm được số ít không xác định', 'non specific singular countable noun',
    ],
    examples: ['a university', 'an university', 'an hour', 'a hour', 'the key was under my chair'],
  },
  'sd-vocab-contrast-01': {
    strong: [
      'cho mượn', 'cho ai mượn', 'mượn sách từ', 'mượn một vật từ ai',
      'borrowed from someone', 'borrowed a book from',
      'give something temporarily', 'receive something temporarily',
    ],
    examples: ['lent me', 'lent his book', 'lent her book'],
  },
};
const learningIntent = [
  'vì sao', 'tại sao', 'đúng', 'sai', 'giải thích', 'dùng', 'nghĩa',
  'why', 'which', 'grammar', 'correct', 'use', 'can i say',
  'what does', 'how do i say', 'example',
];
function includesPhrase(query: string, phrases: readonly string[]) {
  return phrases.some(phrase => query.includes(normalize(phrase)));
}

// Exact aliases and concept anchors are peers for conflict detection, not
// scores to be averaged. No winner is selected if two topics have evidence.
// Only the existing canonical provider allowlist can produce a selected quote;
// a paraphrase returns the related original note with an explicit limitation.
export function retrieveTutorNote(question: string): Note | undefined {
  const query = normalize(question);
  const intent = includesPhrase(query, learningIntent);
  const matching = notes.filter(({ id, aliases }) =>
    includesPhrase(query, aliases) ||
    includesPhrase(query, concepts[id].strong) ||
    (intent && includesPhrase(query, concepts[id].examples)));
  return matching.length === 1 ? matching[0] : undefined;
}

export function missingTutorEvidence() {
  return {
    text: 'Mình chưa tìm thấy học liệu StudyDeck đủ để trả lời câu này. Bản thử nghiệm có ba chủ đề: Present Perfect và Past Simple, mạo từ a/an/the, và borrow/lend.',
    grounding: 'insufficient_evidence',
    citations: [],
  };
}

export function tutorExtract(note: Note) {
  const citation = { id: note.id, title: note.title, revision: note.revision, excerpt: note.sections.join(' ') };
  return {
    text: 'Đây là đoạn học liệu liên quan. Đoạn này không xác nhận toàn bộ câu hỏi; bấm nguồn bên dưới để đọc nguyên văn.',
    // Wire value retained for Flutter's expandable citation. No AI answer is generated.
    grounding: 'reference_used',
    citations: [citation],
  };
}
