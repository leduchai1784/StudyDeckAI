import { retrieveTutorNote, tutorCorpusSnapshot, tutorExtract, missingTutorEvidence } from './tutor_rag.ts';
import { deepSeekExtract } from './tutor_deepseek.ts';

type Row = readonly [kind: string, question: string, expected: string | null];
// Source-development questions; these are authored fixtures, not live learners.
const development: readonly Row[] = [
  ["legacy","Phân biệt Present Perfect và Past Simple.","sd-grammar-tense-01"],
  ["legacy","So sánh hiện tại hoàn thành với quá khứ đơn.","sd-grammar-tense-01"],
  ["legacy","Khi nào dùng Past Simple?","sd-grammar-tense-01"],
  ["legacy","Khi nào dùng Present Perfect?","sd-grammar-tense-01"],
  ["legacy","Khi nào dùng mạo từ a và an?","sd-grammar-articles-01"],
  ["legacy","Khi nào dùng mạo từ the?","sd-grammar-articles-01"],
  ["legacy","Phân biệt borrow và lend.","sd-vocab-contrast-01"],
  ["legacy","Khi nào dùng borrow?","sd-vocab-contrast-01"],
  ["legacy","Khi nào dùng lend?","sd-vocab-contrast-01"],
  ["new","Phân biệt danh từ đếm được và danh từ không đếm được.","sd-grammar-countable-01"],
  ["new","How do I use a countable noun?","sd-grammar-countable-01"],
  ["new","Can I say an advice?","sd-grammar-countable-01"],
  ["new","Why is some equipment correct?","sd-grammar-countable-01"],
  ["new","Much or many when talking about amounts?","sd-grammar-countable-01"],
  ["new","A few or a little, which should I use?","sd-grammar-countable-01"],
  ["new","Why use pieces of advice?","sd-grammar-countable-01"],
  ["new","Giải thích sự hòa hợp chủ ngữ và động từ.","sd-grammar-agreement-01"],
  ["new","How does subject–verb agreement work?","sd-grammar-agreement-01"],
  ["new","Chia động từ ngôi thứ ba số ít.","sd-grammar-agreement-01"],
  ["new","Which is correct, he go or he goes?","sd-grammar-agreement-01"],
  ["new","Why does Linh check the schedule rather than checks?","sd-grammar-agreement-01"],
  ["new","Is the box of pencils is on the shelf correct?","sd-grammar-agreement-01"],
  ["new","Does goes or does go, which is correct?","sd-grammar-agreement-01"],
  ["new","Phân biệt make và do.","sd-vocab-make-do-01"],
  ["new","Make vs do collocations.","sd-vocab-make-do-01"],
  ["new","Do homework or make homework?","sd-vocab-make-do-01"],
  ["new","Why use make progress?","sd-vocab-make-do-01"],
  ["new","Which is right: do a decision or make a decision?","sd-vocab-make-do-01"],
  ["new","Giải thích cụm từ make a plan.","sd-vocab-make-do-01"],
  ["new","Can I say do the dishes?","sd-vocab-make-do-01"],
  ["new","Giải thích câu điều kiện loại ba.","sd-grammar-third-conditional-01"],
  ["new","When should I use the third conditional?","sd-grammar-third-conditional-01"],
  ["new","Câu điều kiện loại 3 dùng if had V3 như thế nào?","sd-grammar-third-conditional-01"],
  ["new","Diễn tả giả định trái với quá khứ.","sd-grammar-third-conditional-01"],
  ["new","What does if + had + past participle mean?","sd-grammar-third-conditional-01"],
  ["new","What is the unreal past condition?","sd-grammar-third-conditional-01"],
  ["new","Is 'If I had studied, I would have passed' correct?","sd-grammar-third-conditional-01"],
  ["ambiguous","Past Simple và borrow?",null],
  ["ambiguous","Mạo từ cho danh từ không đếm được?",null],
  ["ambiguous","Sự hòa hợp chủ ngữ động từ và câu điều kiện loại ba?",null],
  ["ambiguous","How to use make and do and borrow?",null],
  ["ambiguous","Which is correct: an advice and a university?",null],
  ["ambiguous","Third conditional and Present Perfect.",null],
  ["ambiguous","Why use he goes and make a decision?",null],
  ["ambiguous","Explain have/has + V3 and would have + past participle.",null],
  ["negative","Giải thích câu bị động.",null],
  ["negative","How to report direct speech?",null],
  ["negative","Help me make a plan for my weekend.",null],
  ["negative","Please do the dishes.",null],
  ["negative","I can make do with a small budget.",null],
  ["negative","A few chairs are available at the cafe.",null],
  ["negative","He goes to the station every morning.",null],
  ["negative","If I had time, I would travel.",null],
  ["negative","An English article about football.",null],
  ["negative","Tell me about university admissions.",null],
  ["negative","Please give me some information about bus fares.",null],
  ["negative","Translate a paragraph about cats.",null],
];
// Additional wording variants written after the retrieval rules were fixed.
const variants: readonly Row[] = [
  ["new","Is informations correct?","sd-grammar-countable-01"],
  ["new","Can I say much chairs?","sd-grammar-countable-01"],
  ["new","How to count a piece of advice?","sd-grammar-countable-01"],
  ["new","Why she go to school?","sd-grammar-agreement-01"],
  ["new","Does her friend watches TV? Is it correct?","sd-grammar-agreement-01"],
  ["new","Chia động từ theo chủ ngữ số nhiều ra sao?","sd-grammar-agreement-01"],
  ["new","Do homework có đúng không?","sd-vocab-make-do-01"],
  ["new","Should I say do exercises?","sd-vocab-make-do-01"],
  ["new","Vì sao nói make a decision?","sd-vocab-make-do-01"],
  ["new","If he had left early, he would have arrived; is this correct?","sd-grammar-third-conditional-01"],
  ["new","Điều kiện không có thật trong quá khứ viết thế nào?","sd-grammar-third-conditional-01"],
  ["new","Conditional type 3 with could have.","sd-grammar-third-conditional-01"],
  ["negative","He goes to work daily.",null],
  ["negative","What is the third condition in my contract?",null],
  ["negative","I did homework yesterday.",null],
  ["negative","Advice for my trip?",null],
  ["negative","Use make do strategy in finance.",null],
  ["ambiguous","Countable noun and subject verb agreement?",null],
  ["ambiguous","Which is correct: make a plan and an advice?",null],
  ["ambiguous","Past Simple and if had V3?",null],
];
// Five supported-intent variants were intentionally retained as safe misses.
const safeMisses = new Set([
  "Can I say much chairs?",
  "How to count a piece of advice?",
  "Does her friend watches TV? Is it correct?",
  "Should I say do exercises?",
  "Điều kiện không có thật trong quá khứ viết thế nào?",
]);

const manifests = [
  {"scope":"v1","count":3,"sha":"c7b3b50bd9910f7cf6cfe649d991822b67097dba00cd0726d6d29effe8858951","notes":[{"id":"sd-grammar-articles-01","revision":1,"excerptSize":256,"sha":"f8b1829416f7be78bbd4002f6f039baf8f49a200c0588c632ed3f9fe28138d8b"},{"id":"sd-grammar-tense-01","revision":1,"excerptSize":361,"sha":"9b3a79768a0e60714ebd0eb565edc012e2760cb09d399550cf3037cf11a748ce"},{"id":"sd-vocab-contrast-01","revision":1,"excerptSize":250,"sha":"a18333a051d735faf8f8fb84ac25247110f27c19427bf4695e61d7f9df1dac7c"}]},
  {"scope":"v2","count":7,"sha":"814ae97ae7ff9dc30c3c170e780f5b181ac6e08890f3ace7ced928afd585b052","notes":[{"id":"sd-grammar-agreement-01","revision":1,"excerptSize":546,"sha":"8431ce164adc84c9d42f34dae483de80fdffc4470f868e30fb5b585f47f85633"},{"id":"sd-grammar-articles-01","revision":1,"excerptSize":256,"sha":"f8b1829416f7be78bbd4002f6f039baf8f49a200c0588c632ed3f9fe28138d8b"},{"id":"sd-grammar-countable-01","revision":1,"excerptSize":655,"sha":"891aea9c26c7ed686a5e003e7ee0dc4a37669ca6e7083f5848086f9d9550e740"},{"id":"sd-grammar-tense-01","revision":1,"excerptSize":361,"sha":"9b3a79768a0e60714ebd0eb565edc012e2760cb09d399550cf3037cf11a748ce"},{"id":"sd-grammar-third-conditional-01","revision":1,"excerptSize":563,"sha":"5736164ae8cdf5e0c9c200f7aa3a9a3397bd21a0a577da4713f90e467c1ec98f"},{"id":"sd-vocab-contrast-01","revision":1,"excerptSize":250,"sha":"a18333a051d735faf8f8fb84ac25247110f27c19427bf4695e61d7f9df1dac7c"},{"id":"sd-vocab-make-do-01","revision":1,"excerptSize":476,"sha":"cb4469ef7a051f4db97bdf3949a1d81938d5318bb1ab4495eb7404d68239efbc"}]},
] as const;
function assert(value: unknown, message: string): asserts value {
  if (!value) throw new Error(message);
}
async function digest(value: unknown) {
  const bytes = new TextEncoder().encode(JSON.stringify(value));
  return [...new Uint8Array(await crypto.subtle.digest('SHA-256', bytes))]
    .map(v => v.toString(16).padStart(2, '0')).join('');
}

Deno.test('V1 and expanded V2 complete version manifests and original note receipts', async () => {
  for (const expected of manifests) {
    const scope = expected.scope;
    const actual = tutorCorpusSnapshot(scope).sort((a, b) => a.id.localeCompare(b.id));
    assert(actual.length === expected.count, 'complete scope source count');
    assert(new Set(actual.map(note => note.id)).size === actual.length, 'unique source IDs');
    assert(await digest(actual) === expected.sha, 'scope corpus digest');
    for (let i = 0; i < actual.length; i++) {
      const note = actual[i], manifest = expected.notes[i];
      assert(note.id === manifest.id && note.revision === manifest.revision, 'source revision');
      assert(note.sections.length === 2 && note.sections.every(section => section.trim()), 'complete original sections');
      assert(await digest(note) === manifest.sha, 'source digest');
      assert(note.sections.join(' ').length === manifest.excerptSize && manifest.excerptSize <= 1000,
        'Flutter citation excerpt length boundary');
    }
    actual[0].sections.pop();
    assert(await digest(tutorCorpusSnapshot(scope).sort((a, b) => a.id.localeCompare(b.id))) === expected.sha,
      'detached snapshot');
  }
  assert(tutorCorpusSnapshot().length === 7, 'default runtime V2');
});

Deno.test('V2 authored corpus evaluation verifies exact excerpt boundaries and preserves nine legacy prompts', () => {
  assert(development.length === 57, 'development case count');
  const corpus = tutorCorpusSnapshot();
  let legacy = 0, added = 0, abstain = 0;
  for (const [kind, question, expected] of development) {
    const note = retrieveTutorNote(question);
    assert((note?.id ?? null) === expected, `${kind}: ${question}`);
    if (!note) { abstain++; continue; }
    if (kind === 'legacy') legacy++;
    if (kind === 'new') added++;
    const original = corpus.find(source => source.id === expected);
    assert(original, 'source is reviewed corpus note');
    const extract = tutorExtract(note);
    assert(extract.text.includes('không xác nhận toàn bộ câu hỏi'), 'no generated answer');
    assert(extract.citations.length === 1 &&
      extract.citations[0].id === original.id &&
      extract.citations[0].title === original.title &&
      extract.citations[0].revision === original.revision &&
      extract.citations[0].excerpt === original.sections.join(' '), 'exact original note excerpt');
  }
  assert(legacy === 9 && added === 28 && abstain === 20, 'development coverage');
});

Deno.test('additional wording variants preserve five safe misses with no conflict/negative hit', () => {
  assert(variants.length === 20, 'held wording case count');
  let found = 0, abstained = 0, missed = 0;
  for (const [kind, question, expected] of variants) {
    const actual = retrieveTutorNote(question)?.id ?? null;
    if (safeMisses.has(question)) {
      assert(kind === 'new' && expected !== null && actual === null, 'explicit retained miss');
      missed++;
    } else {
      assert(actual === expected, `${kind}: ${question}`);
      if (expected) found++; else abstained++;
    }
  }
  assert(found === 7 && abstained === 8 && missed === 5, 'held measured counts');
});

Deno.test('V2 additions cannot expand the nine provider prompts or rewrite V1 abstention', async () => {
  let resolved = 0, fetches = 0;
  for (const [kind, question, expected] of [...development, ...variants]) {
    if (kind !== 'new' || !expected) continue;
    assert(!retrieveTutorNote(question, 'v1'), 'new note absent from frozen V1 scope');
    const note = retrieveTutorNote(question);
    if (!note) continue;
    resolved++;
    const result = await deepSeekExtract({
      key: 'synthetic-fixture', question, note, signal: new AbortController().signal,
      fetcher: async () => { fetches++; throw new Error('Unexpected provider call'); },
      json: async () => { throw new Error('Unexpected provider parsing'); },
    });
    assert(result === undefined, 'new original note is retrieval-only');
  }
  assert(resolved === 35 && fetches === 0, 'new note provider boundary');
  assert(!retrieveTutorNote('Giải thích câu điều kiện loại ba.', 'v1'), 'historical V1 abstains');
  assert(retrieveTutorNote('Giải thích câu điều kiện loại ba.')?.id === 'sd-grammar-third-conditional-01',
    'runtime V2 receives original note');
  assert(missingTutorEvidence('v1').text.includes('ba chủ đề') &&
    missingTutorEvidence().text.includes('bảy chủ đề'), 'scope-specific unavailable copy');
});

Deno.test('plural English lesson names resolve without relying on the singular word boundary', () => {
  for (const question of ['What are countable nouns?', 'What are uncountable nouns?']) {
    assert(retrieveTutorNote(question)?.id === 'sd-grammar-countable-01', 'plural lesson name');
  }
  assert(!retrieveTutorNote('Countable nouns and the definite article?'), 'mixed topics remain ambiguous');
});
