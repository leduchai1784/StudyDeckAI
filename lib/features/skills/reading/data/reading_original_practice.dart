/// Newly authored StudyDeck practice, not imported from IELTS or Cambridge.
/// These keys are public practice content, never read from the cloud catalog.
abstract final class ReadingOriginalPractice {
  static const title = 'A library for bicycles';
  static const paragraphs = [
    'Last spring, Brookside Library started lending bicycles as well as books. '
        'A local repair club checked twelve donated bicycles before the launch. '
        'Residents aged sixteen and over can borrow a bicycle for up to three '
        'days. They need a library card, but they do not have to pay a deposit.',
    'Borrowers collect bicycles from a shed behind the library between 10 a.m. '
        'and 4 p.m. on Fridays or Saturdays. If the library is closed when a '
        'bicycle is due, borrowers can lock it to the blue rail beside the shed. '
        'They then put the key in a small box marked “Returns”.',
    'The repair club runs a free workshop on the first Saturday of each month. '
        'The workshop used to be held outside, but it moved to the library hall '
        'because rain often interrupted the sessions. People can attend the '
        'workshop even if they have never borrowed a bicycle.',
  ];

  static const questions = <ReadingOriginalQuestion>[
    ReadingOriginalQuestion(
      text: 'How many bicycles did the repair club check before the launch?',
      options: ['Three', 'Twelve', 'Sixteen'],
      correct: 1,
      explanation: 'Đoạn 1: “checked twelve donated bicycles”. Đáp án là 12.',
    ),
    ReadingOriginalQuestion(
      text: 'What do borrowers put in the “Returns” box?',
      options: ['Their library card', 'A deposit', 'The bicycle key'],
      correct: 2,
      explanation: 'Đoạn 2: Người mượn bỏ chìa khóa vào hộp “Returns”.',
    ),
    ReadingOriginalQuestion(
      text: 'Why did the workshop move to the library hall?',
      options: [
        'Rain interrupted outdoor sessions.',
        'The repair club needed more bicycles.',
        'The library shed closed on Saturdays.',
      ],
      correct: 0,
      explanation: 'Đoạn 3: Mưa thường làm gián đoạn các buổi ngoài trời.',
    ),
    ReadingOriginalQuestion(
      text: 'Borrowers must pay a deposit before taking a bicycle.',
      options: ReadingOriginalQuestion.factOptions,
      correct: 1,
      explanation: 'Đoạn 1: “they do not have to pay a deposit” trái với câu hỏi.',
    ),
    ReadingOriginalQuestion(
      text: 'People who have never borrowed a bicycle may attend the workshop.',
      options: ReadingOriginalQuestion.factOptions,
      correct: 0,
      explanation: 'Đoạn 3 nói rõ người chưa từng mượn xe vẫn có thể tham gia.',
    ),
    ReadingOriginalQuestion(
      text: 'The workshop teaches people how to repair bicycle brakes.',
      options: ReadingOriginalQuestion.factOptions,
      correct: 2,
      explanation: 'Đoạn 3 nói về lịch, địa điểm và người có thể tham gia, '
          'nhưng không nói buổi học có hướng dẫn sửa phanh hay không.',
    ),
  ];
}

class ReadingOriginalQuestion {
  const ReadingOriginalQuestion({
    required this.text,
    required this.options,
    required this.correct,
    required this.explanation,
  });

  static const factOptions = ['Đúng', 'Sai', 'Không có thông tin'];

  final String text;
  final List<String> options;
  final int correct;
  final String explanation;
}
