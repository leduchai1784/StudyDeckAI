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

// Keep V1 conservative: one topic only; no broad search across unrelated notes.
export function retrieveTutorNote(question: string): Note | undefined {
  const query = normalize(question);
  const matching = notes.filter(({ aliases }) =>
    aliases.some(alias => query.includes(normalize(alias))));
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
