import { retrieveTutorNote, tutorCorpusSnapshot, tutorExtract } from './tutor_rag.ts';
import { deepSeekExtract } from './tutor_deepseek.ts';

type Source = 'sd-grammar-tense-01' | 'sd-grammar-articles-01' | 'sd-vocab-contrast-01';
type Row = readonly [string, string, Source | null];
const authoredCases: readonly Row[] = [
  ["canonical","Phân biệt Present Perfect và Past Simple.","sd-grammar-tense-01"],
  ["canonical","So sánh hiện tại hoàn thành với quá khứ đơn.","sd-grammar-tense-01"],
  ["canonical","Khi nào dùng Past Simple?","sd-grammar-tense-01"],
  ["canonical","Khi nào dùng Present Perfect?","sd-grammar-tense-01"],
  ["canonical","Khi nào dùng mạo từ a và an?","sd-grammar-articles-01"],
  ["canonical","Khi nào dùng mạo từ the?","sd-grammar-articles-01"],
  ["canonical","Phân biệt borrow và lend.","sd-vocab-contrast-01"],
  ["canonical","Khi nào dùng borrow?","sd-vocab-contrast-01"],
  ["canonical","Khi nào dùng lend?","sd-vocab-contrast-01"],
  ["paraphrase","Giải thích cấu trúc have/has + V3.","sd-grammar-tense-01"],
  ["paraphrase","Khi nào dùng have/has + past participle?","sd-grammar-tense-01"],
  ["paraphrase","Có dùng cấu trúc have has phân từ hai với yesterday không?","sd-grammar-tense-01"],
  ["paraphrase","Dùng thì nào với thời gian đã kết thúc?","sd-grammar-tense-01"],
  ["paraphrase","What tense describes a completed past event?","sd-grammar-tense-01"],
  ["paraphrase","Diễn tả trải nghiệm không nêu thời điểm như thế nào?","sd-grammar-tense-01"],
  ["paraphrase","Vì sao I visited my aunt yesterday đúng?","sd-grammar-tense-01"],
  ["paraphrase","Can I say I have visited that museum twice?","sd-grammar-tense-01"],
  ["paraphrase","Why use a finished time in this sentence?","sd-grammar-tense-01"],
  ["paraphrase","Em nên chọn a hay an trước university?","sd-grammar-articles-01"],
  ["paraphrase","Why is a university correct?","sd-grammar-articles-01"],
  ["paraphrase","Tại sao lại nói an hour?","sd-grammar-articles-01"],
  ["paraphrase","Should I use a or an here?","sd-grammar-articles-01"],
  ["paraphrase","Dùng the khi nào nếu người nghe đã biết vật nào?","sd-grammar-articles-01"],
  ["paraphrase","Which article before vowel sound?","sd-grammar-articles-01"],
  ["paraphrase","Giải thích danh từ đếm được số ít không xác định và cách dùng.","sd-grammar-articles-01"],
  ["paraphrase","Is an university correct?","sd-grammar-articles-01"],
  ["paraphrase","Why does the key was under my chair have the?","sd-grammar-articles-01"],
  ["paraphrase","Cách nói khi cho ai mượn một cuốn sách?","sd-vocab-contrast-01"],
  ["paraphrase","Nói mượn sách từ một người bằng tiếng Anh thế nào?","sd-vocab-contrast-01"],
  ["paraphrase","What does lent me a book mean?","sd-vocab-contrast-01"],
  ["paraphrase","Giải thích I borrowed a book from Minh.","sd-vocab-contrast-01"],
  ["paraphrase","Cách diễn đạt mượn một vật từ ai?","sd-vocab-contrast-01"],
  ["paraphrase","How do I say that she lent her book to me?","sd-vocab-contrast-01"],
  ["paraphrase","Phân biệt nhận đồ vật tạm thời và cho mượn.","sd-vocab-contrast-01"],
  ["paraphrase","What does borrowed from someone mean?","sd-vocab-contrast-01"],
  ["ambiguous","Past Simple và borrow?",null],
  ["ambiguous","have/has + V3 và chọn a hay an?",null],
  ["ambiguous","Giải thích lent me cùng với Present Perfect.",null],
  ["ambiguous","What is a university in grammar and how to use borrowed from someone?",null],
  ["ambiguous","Dùng the và cách nói cho ai mượn một cuốn sách?",null],
  ["ambiguous","When to use a finished time and the definite article?",null],
  ["ambiguous","Mạo từ, Present Perfect, borrow và lend.",null],
  ["ambiguous","Why use an hour and visited my aunt yesterday?",null],
  ["negative","Giải thích câu điều kiện loại ba.",null],
  ["negative","What is the difference between affect and effect?",null],
  ["negative","Đề thi IELTS Writing có bao nhiêu từ?",null],
  ["negative","Present Continuous khác Past Continuous thế nào?",null],
  ["negative","Tôi muốn tìm university admissions.",null],
  ["negative","Book an hour of parking near the train station.",null],
  ["negative","A university campus in Hanoi.",null],
  ["negative","Cho biết địa chỉ ngân hàng gần đây.",null],
  ["negative","What is a borrower?",null],
  ["negative","Blended learning là gì?",null],
  ["negative","She sent me a letter.",null],
  ["negative","Lendify software information.",null],
  ["negative","She has lived in London.",null],
  ["negative","Past participle of go.",null],
  ["negative","An article about football.",null],
  ["negative","Translate an English paragraph about pets.",null],
  ["negative","The book on my desk is green.",null],
  ["negative","",null],
];

// Additional independently authored wording variants after the initial
// rule-development set. Four desired hits still abstain; preserve the
// measured limitation rather than relaxing conflict/no-hit gates.
const variantCases: readonly Row[] = [
  ["paraphrase","Will have/has + V3 be correct in this example?","sd-grammar-tense-01"],
  ["paraphrase","How do completed past events affect the choice of tense?","sd-grammar-tense-01"],
  ["paraphrase","Có dùng have hoặc has với V3?","sd-grammar-tense-01"],
  ["paraphrase","Khi nói về thời gian đã kết thúc, dùng thì nào?","sd-grammar-tense-01"],
  ["paraphrase","What tense for experience without naming a finished time?","sd-grammar-tense-01"],
  ["paraphrase","Có phải a university chứ không nói an university? Vì sao?","sd-grammar-articles-01"],
  ["paraphrase","Mình phải dùng a/an theo âm hay theo chữ cái?","sd-grammar-articles-01"],
  ["paraphrase","Which article before consonant sound?","sd-grammar-articles-01"],
  ["paraphrase","What does he lent me his pen mean?","sd-vocab-contrast-01"],
  ["paraphrase","Why say I lent his book rather than borrow?","sd-vocab-contrast-01"],
  ["paraphrase","Nói mượn một quyển sách từ Hoa bằng tiếng Anh?","sd-vocab-contrast-01"],
  ["paraphrase","What does lent her book mean?","sd-vocab-contrast-01"],
  ["negative","The bus leaves in an hour.",null],
  ["negative","How to reach a university campus?",null],
  ["negative","Which university is closest?",null],
  ["negative","What is finished time in a running race?",null],
  ["negative","Should I use yesterday in my timetable?",null],
  ["ambiguous","Dùng the hay have/has + past participle?",null],
  ["ambiguous","Why use an hour and lent me?",null],
  ["ambiguous","How can I say cho ai mượn, have has V3?",null],
];
const safeMisses = new Set([
  "How do completed past events affect the choice of tense?",
  "Có dùng have hoặc has với V3?",
  "Mình phải dùng a/an theo âm hay theo chữ cái?",
  "Nói mượn một quyển sách từ Hoa bằng tiếng Anh?",
]);

function assert(value: unknown, message: string): asserts value {
  if (!value) throw new Error(message);
}

function source(question: string) {
  return retrieveTutorNote(question, 'v1')?.id ?? null;
}

Deno.test('authored lexical retrieval cases match exact source or abstain', () => {
  assert(authoredCases.length === 61, 'development fixture count');
  const corpus = tutorCorpusSnapshot('v1');
  for (const [kind, question, expected] of authoredCases) {
    const note = retrieveTutorNote(question, 'v1');
    assert((note?.id ?? null) === expected, `${kind}: ${question}`);
    if (!note) continue;
    const original = corpus.find(value => value.id === expected);
    const related = tutorExtract(note);
    assert(original, 'source exists in reviewed corpus');
    assert(related.citations.length === 1, 'exactly one source');
    assert(related.citations[0].id === expected, 'source id');
    assert(related.citations[0].revision === original.revision, 'source revision');
    assert(related.citations[0].excerpt === original.sections.join(' '), 'original unmodified excerpt');
    assert(related.text.includes('không xác nhận toàn bộ câu hỏi'), 'related is not a complete answer');
  }
});

Deno.test('held wording variants retain four explicit safe misses and deny all ambiguous/negative cases', () => {
  assert(variantCases.length === 20, 'variant fixture count');
  let found = 0;
  let correctAbstain = 0;
  let missed = 0;
  for (const [kind, question, desired] of variantCases) {
    const actual = source(question);
    if (safeMisses.has(question)) {
      assert(kind === 'paraphrase' && desired !== null && actual === null, 'indicated miss changed');
      missed++;
    } else {
      assert(actual === desired, `${kind}: ${question}`);
      if (desired) found++;
      else correctAbstain++;
    }
  }
  assert(found === 8 && correctAbstain === 8 && missed === 4, 'variant measured counts');
});

Deno.test('lexical paraphrases never send learner text or expand canonical provider calls', async () => {
  let actualFetches = 0;
  let resolved = 0;
  for (const [kind, question] of [...authoredCases, ...variantCases]) {
    if (kind !== 'paraphrase') continue;
    const note = retrieveTutorNote(question, 'v1');
    if (!note) continue;
    resolved++;
    const result = await deepSeekExtract({
      key: 'synthetic-fixture',
      question, note,
      signal: new AbortController().signal,
      fetcher: async () => {
        actualFetches++;
        throw new Error('Unexpected provider call');
      },
      json: async () => { throw new Error('Unexpected provider parsing'); },
    });
    assert(result === undefined, 'noncanonical provider selection must stay unavailable');
  }
  assert(resolved === 34 && actualFetches === 0, 'paraphrase retrieval only');
});
