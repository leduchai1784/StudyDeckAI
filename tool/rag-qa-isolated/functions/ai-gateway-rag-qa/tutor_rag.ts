// Original StudyDeck examples authored for this feature. No imported textbooks,
// assessment keys, learner records, uploads, or draft curriculum are indexed.
const v1Notes = [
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

// Corpus V2: new StudyDeck-authored explanations and examples, not revisions
// of the original three V1 notes and not imported exercise/answer material.
const additionsV2 = [
  {
    id: 'sd-grammar-countable-01',
    title: 'Danh từ đếm được và không đếm được',
    revision: 1,
    aliases: ['countable and uncountable', 'countable noun', 'countable nouns',
      'uncountable noun', 'uncountable nouns', 'danh từ đếm được', 'danh từ không đếm được'],
    sections: [
      "A countable noun can refer to separate units and has singular and plural forms. “An assistant placed two chairs near the door.” An uncountable noun is treated as a mass or an idea in that use: “We need some advice before the trip.” Do not add a/an or a plural ending to advice, information, or equipment in these ordinary meanings.",
      "Use many or a few with plural countable nouns: “a few chairs”. Use much or a little with uncountable nouns: “a little water”. To count units of an uncountable noun, use a measure or container, such as “two bottles of water” or “three pieces of advice”. Some nouns can be countable in one meaning and uncountable in another.",
    ],
  },
  {
    id: 'sd-grammar-agreement-01',
    title: 'Sự hòa hợp chủ ngữ và động từ',
    revision: 1,
    aliases: ['subject verb agreement', 'subject and verb agreement',
      'sự hòa hợp chủ ngữ động từ', 'sự hòa hợp chủ ngữ và động từ',
      'chia động từ theo chủ ngữ'],
    sections: [
      "In the affirmative present simple, use the base verb with I, you, we, and they; use the third-person singular form with he, she, it, or a singular subject. “Linh checks the schedule each morning.” “Her cousins check the schedule each morning.” Be has the separate forms am, is, and are.",
      "In present-simple questions and negatives with do/does, keep the main verb in its base form: “Does Linh check the schedule?” “Linh does not check it on Sundays.” The subject, not an intervening noun, determines agreement: “The box of pencils is on the shelf.”",
    ],
  },
  {
    id: 'sd-vocab-make-do-01',
    title: 'Phân biệt make và do',
    revision: 1,
    aliases: ['make and do', 'do and make', 'make vs do', 'do vs make', 'make or do',
      'phân biệt make và do', 'phân biệt make do'],
    sections: [
      "Make often points to creating a thing, result, or choice. Common collocations include make a plan, make a decision, and make progress. “We made a plan for Saturday.” “Nhi made progress with her pronunciation.”",
      "Do often points to performing a task or activity. Common collocations include do homework, do an exercise, and do the dishes. “I did an exercise before breakfast.” These are common word combinations rather than a rule that predicts every use; learn the whole phrase.",
    ],
  },
  {
    id: 'sd-grammar-third-conditional-01',
    title: 'Câu điều kiện loại ba',
    revision: 1,
    aliases: ['third conditional', 'conditional type 3', 'type 3 conditional',
      'câu điều kiện loại ba', 'câu điều kiện loại 3',
      'điều kiện loại ba', 'điều kiện loại 3'],
    sections: [
      "Use the third conditional to imagine a different past condition and its unreal past result: if + had + past participle, would have + past participle. “If Mai had set an alarm, she would have caught the early bus.” The sentence imagines a different outcome for a finished past situation.",
      "The clauses can change order without changing the relationship: “I would have joined the walk if I had finished my work earlier.” Could have can express a possible result instead of would have. The normal third-conditional pattern does not put would have inside the if-clause.",
    ],
  },
] as const;

const notes = [...v1Notes, ...additionsV2] as const;
export type Note = (typeof notes)[number];
type CorpusScope = 'v1' | 'v2';

// Runtime V2 tracks all seven original notes. The historical paired V1
// experiment explicitly requests the frozen original three-note scope;
// its identity must not be silently redefined by later corpus releases.
// Both scopes return detached snapshots of their COMPLETE local corpus.
export function tutorCorpusSnapshot(scope: CorpusScope = 'v2') {
  return (scope === 'v1' ? v1Notes : notes).map(note => ({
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
// The three V1 source revisions stay unchanged in the expanded corpus. Do not infer a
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
  'sd-grammar-countable-01': {
    strong: [
      'many or much', 'much or many', 'much hay many với danh từ',
      'a few and a little', 'a few or a little', 'a little hay a few',
      'count units of an uncountable noun', 'lượng từ much many',
    ],
    examples: ['pieces of advice', 'piece of advice', 'bottles of water',
      'some information', 'some advice', 'some equipment', 'a few chairs',
      'an advice', 'advices', 'an information', 'informations', 'equipments', 'many advice'],
  },
  'sd-grammar-agreement-01': {
    strong: [
      'third person singular form', 'ngôi thứ ba số ít',
      'present simple affirmative verb form', 'does followed by base verb',
      'chia động từ theo chủ ngữ số ít', 'động từ theo chủ ngữ số nhiều',
    ],
    examples: ['does linh check', 'linh checks the schedule',
      'her cousins check the schedule', 'the box of pencils is',
      'does not check', 'does goes', 'he go', 'she go', 'he goes', 'she goes'],
  },
  'sd-vocab-make-do-01': {
    strong: ['collocations with make and do', 'cụm từ make và do',
      'do homework or make homework', 'make a decision or do a decision'],
    examples: ['make a plan', 'make a decision', 'make progress', 'do homework',
      'do an exercise', 'do the dishes', 'do a decision', 'make homework'],
  },
  'sd-grammar-third-conditional-01': {
    strong: ['if had past participle', 'would have past participle',
      'if had v3', 'would have v3', 'giả định trái với quá khứ',
      'unreal past condition'],
    examples: ['if mai had set an alarm', 'would have caught the early bus',
      'if i had finished my work earlier'],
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
export function retrieveTutorNote(question: string, scope: CorpusScope = 'v2'): Note | undefined {
  const query = normalize(question);
  const intent = includesPhrase(query, learningIntent);
  const matching = (scope === 'v1' ? v1Notes : notes).filter(({ id, aliases }) =>
    includesPhrase(query, aliases) ||
    includesPhrase(query, concepts[id].strong) ||
    (intent && (includesPhrase(query, concepts[id].examples) ||
      // An explicit language question about the full conditional structure
      // can retrieve the note even when its custom example wording differs.
      (id === 'sd-grammar-third-conditional-01' &&
        ['if', 'had', 'would have'].every(phrase => query.includes(normalize(phrase)))))));

  return matching.length === 1 ? matching[0] : undefined;
}

export function missingTutorEvidence(scope: CorpusScope = 'v2') {
  return {
    text: scope === 'v1'
      ? 'Mình chưa tìm thấy học liệu StudyDeck đủ để trả lời câu này. Bản thử nghiệm có ba chủ đề: Present Perfect và Past Simple, mạo từ a/an/the, và borrow/lend.'
      : 'Mình chưa tìm thấy học liệu StudyDeck đủ để trả lời câu này. Học liệu hiện có bảy chủ đề: Present Perfect/Past Simple, mạo từ, borrow/lend, danh từ đếm được/không đếm được, hòa hợp chủ ngữ–động từ, make/do và câu điều kiện loại ba.',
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

/** Read-only local lookup contract; runtime retrieval behavior is unchanged. */
export function tutorLocalLookupSnapshot() {
  return {
    schemaVersion: 'studydeck-tutor-local-v2',
    notes: tutorCorpusSnapshot(),
    rules: notes.map(note => ({
      id: note.id,
      aliases: note.aliases.map(normalize),
      strong: concepts[note.id].strong.map(normalize),
      examples: concepts[note.id].examples.map(normalize),
    })),
    learningIntent: learningIntent.map(normalize),
    conditional: {
      id: 'sd-grammar-third-conditional-01',
      required: ['if', 'had', 'would have'].map(normalize),
    },
  };
}
