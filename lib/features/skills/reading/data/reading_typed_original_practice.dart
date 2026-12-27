/// Original StudyDeck reading passage and varied practice. No Cambridge/IELTS
/// exam material or scoring calibration is represented by these items.
enum ReadingTypedKind { heading, gapFill, multipleChoice }

class ReadingTypedOption {
  const ReadingTypedOption(this.id, this.label);
  final String id, label;
}

class ReadingTypedQuestion {
  const ReadingTypedQuestion({
    required this.id,
    required this.kind,
    required this.paragraph,
    required this.prompt,
    required this.answer,
    required this.explanation,
    required this.evidence,
    this.options = const [],
  });

  final String id, paragraph, prompt, answer, explanation, evidence;
  final ReadingTypedKind kind;
  final List<ReadingTypedOption> options;

  static String normalize(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  bool supports(String raw) {
    if (raw.isEmpty || raw != raw.trim() || raw.length > 80 ||
        raw.contains(RegExp(r'[\x00-\x1f\x7f]'))) {
      return false;
    }
    return kind == ReadingTypedKind.gapFill || options.any((o) => o.id == raw);
  }

  bool isCorrect(String raw) => supports(raw) &&
      (kind == ReadingTypedKind.gapFill
          ? normalize(raw) == normalize(answer)
          : raw == answer);

  String displayAnswer(String raw) {
    if (kind == ReadingTypedKind.gapFill) return raw;
    return options.firstWhere((option) => option.id == raw).label;
  }
}

abstract final class ReadingTypedOriginalPractice {
  static const id = 'studydeck-reading-typed-v1';
  static const title = 'The community seed library';
  static const label = 'Luyện đọc StudyDeck · 15 câu';
  static const paragraphs = <String, String>{
    'A': "In spring, Bellford's community centre turned an unused corner of its lobby into a seed library. The old annual seed swap often became overcrowded, so the new shelves stay open on Wednesdays and Saturdays. A local carpentry group built the shelves from leftover wood. Visitors can take seeds without paying.",
    'B': 'Before a packet reaches the shelf, volunteers divide seeds into labelled paper envelopes. Each label gives the crop name, the collection date and a short growing note. Packets without a crop name or collection date are returned to the donor. Volunteers do not try to identify anonymous seeds by sight.',
    'C': 'Visitors show a free centre membership card and choose up to three envelopes per visit. They are encouraged to return seeds after harvesting, but this is not a condition of borrowing. A visitor whose plants fail in a drought owes nothing and can take seeds again the following season.',
    'D': 'Two nearby schools borrow seed boxes for science lessons. One class compares seedlings grown in sun and shade, while another records changes in plant height. Pupils enter dates and leaf counts in shared notebooks. Teachers use these observations to discuss plant growth rather than rank the classes.',
    'E': 'In the first year, the shelves distributed 210 envelopes, but fewer growers returned seeds than the volunteers had expected. A short questionnaire showed that many growers were unsure which seeds needed drying before packaging. The volunteers created an illustrated handout and added a practical workshop. They will consider expanding only after checking return rates next season.',
  };

  // Shared seven-heading bank. The same stable option IDs appear for all five
  // headings; each question is independently graded against its own paragraph.
  static const headings = [
    ReadingTypedOption('h1', 'A permanent place to share seeds'),
    ReadingTypedOption('h2', 'School projects based on growing plants'),
    ReadingTypedOption('h3', 'Commercial sales at the centre'),
    ReadingTypedOption('h4', 'Preparing and labelling seed packets'),
    ReadingTypedOption('h5', 'What the first year taught organisers'),
    ReadingTypedOption('h6', 'A contest to find the best gardeners'),
    ReadingTypedOption('h7', 'How visitors use the library'),
  ];

  static const questions = <ReadingTypedQuestion>[
    ReadingTypedQuestion(id: 'head-a', kind: ReadingTypedKind.heading,
      paragraph: 'A', prompt: 'Chọn tiêu đề phù hợp nhất cho đoạn A.',
      options: headings, answer: 'h1',
      evidence: 'the new shelves stay open on Wednesdays and Saturdays',
      explanation: 'Đoạn A mô tả cách buổi đổi hạt giống hằng năm chuyển thành một thư viện có nơi hoạt động cố định.'),
    ReadingTypedQuestion(id: 'head-b', kind: ReadingTypedKind.heading,
      paragraph: 'B', prompt: 'Chọn tiêu đề phù hợp nhất cho đoạn B.',
      options: headings, answer: 'h4',
      evidence: 'Each label gives the crop name, the collection date and a short growing note.',
      explanation: 'Đoạn B tập trung vào việc chia hạt, ghi nhãn và kiểm tra thông tin trên gói hạt.'),
    ReadingTypedQuestion(id: 'head-c', kind: ReadingTypedKind.heading,
      paragraph: 'C', prompt: 'Chọn tiêu đề phù hợp nhất cho đoạn C.',
      options: headings, answer: 'h7',
      evidence: 'Visitors show a free centre membership card and choose up to three envelopes per visit.',
      explanation: 'Đoạn C giải thích cách khách sử dụng thư viện, số gói có thể lấy và việc gửi hạt lại sau thu hoạch.'),
    ReadingTypedQuestion(id: 'head-d', kind: ReadingTypedKind.heading,
      paragraph: 'D', prompt: 'Chọn tiêu đề phù hợp nhất cho đoạn D.',
      options: headings, answer: 'h2',
      evidence: 'Two nearby schools borrow seed boxes for science lessons.',
      explanation: 'Đoạn D mô tả các hoạt động quan sát cây trồng trong giờ khoa học của học sinh.'),
    ReadingTypedQuestion(id: 'head-e', kind: ReadingTypedKind.heading,
      paragraph: 'E', prompt: 'Chọn tiêu đề phù hợp nhất cho đoạn E.',
      options: headings, answer: 'h5',
      evidence: 'fewer growers returned seeds than the volunteers had expected',
      explanation: 'Đoạn E nêu kết quả năm đầu, khó khăn khi gửi hạt lại và cách tình nguyện viên cải tiến.'),
    ReadingTypedQuestion(id: 'gap-days', kind: ReadingTypedKind.gapFill,
      paragraph: 'A', prompt: 'The seed library is open on Wednesdays and ____.',
      answer: 'Saturdays', evidence: 'open on Wednesdays and Saturdays',
      explanation: 'Đoạn A cho biết thư viện mở vào thứ Tư và thứ Bảy.'),
    ReadingTypedQuestion(id: 'gap-package', kind: ReadingTypedKind.gapFill,
      paragraph: 'B', prompt: 'Seeds are divided into labelled ____.',
      answer: 'paper envelopes', evidence: 'labelled paper envelopes',
      explanation: 'Đoạn B nói tình nguyện viên chia hạt vào phong bì giấy có dán nhãn.'),
    ReadingTypedQuestion(id: 'gap-card', kind: ReadingTypedKind.gapFill,
      paragraph: 'C', prompt: 'Visitors show a free centre ____ before choosing seeds.',
      answer: 'membership card', evidence: 'a free centre membership card',
      explanation: 'Đoạn C nói khách xuất trình thẻ thành viên miễn phí của trung tâm.'),
    ReadingTypedQuestion(id: 'gap-light', kind: ReadingTypedKind.gapFill,
      paragraph: 'D', prompt: 'One class compares seedlings grown in sun and ____.',
      answer: 'shade', evidence: 'seedlings grown in sun and shade',
      explanation: 'Đoạn D nêu việc so sánh cây con trồng dưới nắng và trong bóng râm.'),
    ReadingTypedQuestion(id: 'gap-help', kind: ReadingTypedKind.gapFill,
      paragraph: 'E', prompt: 'The volunteers created an illustrated ____.',
      answer: 'handout', evidence: 'created an illustrated handout',
      explanation: 'Đoạn E nói các tình nguyện viên làm tài liệu phát tay có hình minh họa.'),
    ReadingTypedQuestion(id: 'mc-shelves', kind: ReadingTypedKind.multipleChoice,
      paragraph: 'A', prompt: 'Who made the shelves for the seed library?',
      options: [
        ReadingTypedOption('a', 'A group of school pupils'),
        ReadingTypedOption('b', 'The local council'),
        ReadingTypedOption('c', 'A local carpentry group'),
        ReadingTypedOption('d', 'A garden centre'),
      ],
      answer: 'c', evidence: 'A local carpentry group built the shelves from leftover wood.',
      explanation: 'Đoạn A xác định nhóm thợ mộc địa phương làm kệ từ gỗ còn thừa.'),
    ReadingTypedQuestion(id: 'mc-packets', kind: ReadingTypedKind.multipleChoice,
      paragraph: 'B', prompt: 'Which packets are returned to donors?',
      options: [
        ReadingTypedOption('a', 'Packets that have a short growing note'),
        ReadingTypedOption('b', 'Packets missing the crop name or collection date'),
        ReadingTypedOption('c', 'Packets containing common crops'),
        ReadingTypedOption('d', 'Packets collected during spring'),
      ],
      answer: 'b', evidence: 'Packets without a crop name or collection date are returned to the donor.',
      explanation: 'Thiếu tên loại cây hoặc ngày thu hạt là lý do trả lại gói.'),
    ReadingTypedQuestion(id: 'mc-drought', kind: ReadingTypedKind.multipleChoice,
      paragraph: 'C', prompt: 'What happens if a visitor loses plants in a drought?',
      options: [
        ReadingTypedOption('a', 'They are free to take seeds next season'),
        ReadingTypedOption('b', 'They must pay a fee to replace the seeds'),
        ReadingTypedOption('c', 'They cannot use the library again'),
        ReadingTypedOption('d', 'They must repay the seeds immediately'),
      ],
      answer: 'a', evidence: 'owes nothing and can take seeds again the following season',
      explanation: 'Người trồng bị hạn hán không phải bồi thường và vẫn có thể lấy hạt vào mùa sau.'),
    ReadingTypedQuestion(id: 'mc-notes', kind: ReadingTypedKind.multipleChoice,
      paragraph: 'D', prompt: 'How do pupils record their observations?',
      options: [
        ReadingTypedOption('a', 'By ranking each class on a wall chart'),
        ReadingTypedOption('b', 'By sending photos to the council'),
        ReadingTypedOption('c', 'By counting the number of seed packets'),
        ReadingTypedOption('d', 'By entering dates and leaf counts in shared notebooks'),
      ],
      answer: 'd', evidence: 'Pupils enter dates and leaf counts in shared notebooks.',
      explanation: 'Học sinh ghi ngày quan sát và số lá vào vở ghi chung.'),
    ReadingTypedQuestion(id: 'mc-questionnaire', kind: ReadingTypedKind.multipleChoice,
      paragraph: 'E', prompt: 'What difficulty did the questionnaire identify?',
      options: [
        ReadingTypedOption('a', 'Growers could not find the community centre'),
        ReadingTypedOption('b', 'Growers were unsure which seeds to dry before packaging'),
        ReadingTypedOption('c', 'Volunteers could not grow any seedlings'),
        ReadingTypedOption('d', 'Visitors wanted to pay for the seeds'),
      ],
      answer: 'b', evidence: 'many growers were unsure which seeds needed drying before packaging',
      explanation: 'Bảng hỏi cho thấy nhiều người chưa biết loại hạt nào cần làm khô trước khi đóng gói.'),
  ];
}
