import 'reading_sample_words.dart';
import '../models/reading_test_model.dart';

// Nội dung nhóm biên soạn với AI hỗ trợ; chờ người có chuyên môn duyệt.
class ReadingSampleCluster {
  static const grammarId = 'sample_a2_comparatives';

  static final words = ReadingSampleWords.words;

  static const assessment = ReadingTest(
    id: 'sample_library_assessment_v1',
    title: 'Thư viện cộng đồng — bài đọc',
    bookSeries: 'StudyDeck',
    bandTarget: 'A2–B1',
    totalQuestions: 3,
    durationMinutes: 8,
    passages: [
      ReadingPassage(
        partNumber: 1,
        title: 'A community library',
        subtitle: 'Bài đọc nền tảng',
        content:
            'A small community library opened in West Park last year. Visitors can borrow books for two weeks. The library opens from Tuesday to Saturday and is closed on Mondays.\n\nOn Saturdays, a volunteer reads stories to children. The library is quieter on Tuesday mornings than on Saturdays.',
        questionGroups: [
          ReadingQuestionGroup(
            instructions:
                'Chọn TRUE, FALSE hoặc NOT GIVEN theo thông tin trong bài.',
            type: ReadingQuestionType.trueFalseNotGiven,
            questions: [
              ReadingQuestion(
                  number: 1,
                  type: ReadingQuestionType.trueFalseNotGiven,
                  prompt: 'Visitors can borrow books for two weeks.',
                  correctAnswer: 'TRUE',
                  explanation: AnswerExplanation(
                      questionKeyword: 'borrow / two weeks',
                      passageLocation:
                          'Đoạn 1: Visitors can borrow books for two weeks.',
                      paraphraseExplanation:
                          'Bài đọc nói rõ thời hạn mượn là hai tuần.')),
              ReadingQuestion(
                  number: 2,
                  type: ReadingQuestionType.trueFalseNotGiven,
                  prompt: 'The library is open on Mondays.',
                  correctAnswer: 'FALSE',
                  explanation: AnswerExplanation(
                      questionKeyword: 'open / Mondays',
                      passageLocation:
                          'Đoạn 1: The library opens from Tuesday to Saturday and is closed on Mondays.',
                      paraphraseExplanation:
                          'Bài nói rõ thư viện đóng cửa vào thứ Hai, trái với nhận định.')),
              ReadingQuestion(
                  number: 3,
                  type: ReadingQuestionType.trueFalseNotGiven,
                  prompt: 'Exactly three volunteers work at the library.',
                  correctAnswer: 'NOT GIVEN',
                  explanation: AnswerExplanation(
                      questionKeyword: 'three volunteers',
                      passageLocation:
                          'Đoạn 2: a volunteer reads stories to children.',
                      paraphraseExplanation:
                          'Bài có nhắc một tình nguyện viên đọc truyện nhưng không cho biết tổng số tình nguyện viên.')),
            ],
          )
        ],
      )
    ],
  );

  static const practice = ReadingTest(
    id: 'sample_park_followup_v1',
    title: 'Công viên khu phố — luyện đọc tiếp',
    bookSeries: 'StudyDeck',
    bandTarget: 'A2–B1',
    totalQuestions: 3,
    durationMinutes: 8,
    passages: [
      ReadingPassage(
        partNumber: 1,
        title: 'A neighbourhood park',
        subtitle: 'Luyện tìm thông tin và nhận diện paraphrase',
        content:
            'East Park has a small garden and a walking path. It is open every day from 7 a.m. to 8 p.m. On Sundays, local volunteers collect rubbish in the park.\n\nThe path is longer than the path in Hill Park.',
        questionGroups: [
          ReadingQuestionGroup(
            instructions:
                'Chọn TRUE, FALSE hoặc NOT GIVEN theo thông tin trong bài.',
            type: ReadingQuestionType.trueFalseNotGiven,
            questions: [
              ReadingQuestion(
                  number: 1,
                  type: ReadingQuestionType.trueFalseNotGiven,
                  prompt: 'East Park is open every day.',
                  correctAnswer: 'TRUE',
                  explanation: AnswerExplanation(
                      questionKeyword: 'open every day',
                      passageLocation:
                          'Đoạn 1: It is open every day from 7 a.m. to 8 p.m.',
                      paraphraseExplanation:
                          'Bài nêu công viên mở cửa mỗi ngày.')),
              ReadingQuestion(
                  number: 2,
                  type: ReadingQuestionType.trueFalseNotGiven,
                  prompt:
                      'The path in East Park is shorter than the path in Hill Park.',
                  correctAnswer: 'FALSE',
                  explanation: AnswerExplanation(
                      questionKeyword: 'shorter / path',
                      passageLocation:
                          'Đoạn 2: The path is longer than the path in Hill Park.',
                      paraphraseExplanation:
                          'Bài nói đường ở East Park dài hơn, không phải ngắn hơn.')),
              ReadingQuestion(
                  number: 3,
                  type: ReadingQuestionType.trueFalseNotGiven,
                  prompt: 'More than 100 people visit East Park each day.',
                  correctAnswer: 'NOT GIVEN',
                  explanation: AnswerExplanation(
                      questionKeyword: '100 / visitors',
                      passageLocation:
                          'Đoạn 1–2 nói về công viên, giờ mở cửa và hoạt động tình nguyện.',
                      paraphraseExplanation:
                          'Không có số liệu về lượng khách mỗi ngày, nên không thể xác định nhận định.')),
            ],
          )
        ],
      )
    ],
  );
}
