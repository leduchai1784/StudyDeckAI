import '../models/dictation_model.dart';

/// Independent StudyDeck-authored scripts. Audio files use the same exact
/// versioned English sentences (fixed US Flite voice). Never construct an
/// asset path from a server-provided URL, approximate text or foreign ID.
class DictationOriginalPractice {
  const DictationOriginalPractice._();

  static const _prefix = 'studydeck-dictation-v1-';
  static const sourceVoice = 'Bản đọc máy có sẵn · Anh–Mỹ';
  static const themes = ['station', 'campus', 'market'];
  static const _labels = ['Nhà ga', 'Trường học', 'Đi chợ'];
  static const _english = ['At the station', 'On campus', 'At the market'];

  static const _sentences = <List<DictationSentence>>[
    [
      DictationSentence(sentenceNumber: 1,
        targetText: 'The next train leaves from platform three.',
        translationVi: 'Chuyến tàu tiếp theo khởi hành từ sân ga số ba.'),
      DictationSentence(sentenceNumber: 2,
        targetText: 'Please keep your ticket until you leave the station.',
        translationVi: 'Vui lòng giữ vé cho đến khi bạn rời nhà ga.'),
      DictationSentence(sentenceNumber: 3,
        targetText: 'The lift is beside the information desk.',
        translationVi: 'Thang máy ở cạnh quầy thông tin.'),
      DictationSentence(sentenceNumber: 4,
        targetText: 'Our train is ten minutes late today.',
        translationVi: 'Hôm nay tàu của chúng ta trễ mười phút.'),
      DictationSentence(sentenceNumber: 5,
        targetText: 'You can buy a return ticket at the machine.',
        translationVi: 'Bạn có thể mua vé khứ hồi tại máy bán vé.'),
    ],
    [
      DictationSentence(sentenceNumber: 1,
        targetText: 'The library opens at eight every morning.',
        translationVi: 'Thư viện mở cửa lúc tám giờ mỗi sáng.'),
      DictationSentence(sentenceNumber: 2,
        targetText: 'Please bring your notebook to the next class.',
        translationVi: 'Vui lòng mang vở đến buổi học tiếp theo.'),
      DictationSentence(sentenceNumber: 3,
        targetText: 'The science club meets after lunch on Fridays.',
        translationVi: 'Câu lạc bộ khoa học gặp nhau sau bữa trưa vào thứ Sáu.'),
      DictationSentence(sentenceNumber: 4,
        targetText: 'We can borrow two books for a week.',
        translationVi: 'Chúng ta có thể mượn hai cuốn sách trong một tuần.'),
      DictationSentence(sentenceNumber: 5,
        targetText: 'The study room is quiet and bright.',
        translationVi: 'Phòng học yên tĩnh và sáng sủa.'),
    ],
    [
      DictationSentence(sentenceNumber: 1,
        targetText: 'These apples are fresh and sweet.',
        translationVi: 'Những quả táo này tươi và ngọt.'),
      DictationSentence(sentenceNumber: 2,
        targetText: 'I need a small bag of rice.',
        translationVi: 'Tôi cần một túi gạo nhỏ.'),
      DictationSentence(sentenceNumber: 3,
        targetText: 'The bread costs three dollars today.',
        translationVi: 'Hôm nay bánh mì có giá ba đô la.'),
      DictationSentence(sentenceNumber: 4,
        targetText: 'Please put the eggs in a separate bag.',
        translationVi: 'Vui lòng cho trứng vào một túi riêng.'),
      DictationSentence(sentenceNumber: 5,
        targetText: 'We can pay by card at the counter.',
        translationVi: 'Chúng ta có thể thanh toán bằng thẻ tại quầy.'),
    ],
  ];

  static final List<DictationExercise> exercises = List.unmodifiable([
    for (var i = 0; i < themes.length; i++)
      DictationExercise(
        id: '$_prefix${themes[i]}',
        title: 'StudyDeck · ${_labels[i]}',
        bandLevel: 'Tự luyện, không chấm band IELTS',
        sourceTopic: _english[i],
        category: 'studydeck_original',
        durationMinutes: 0,
        declaredTotalSentences: _sentences[i].length,
        sentences: _sentences[i],
      ),
  ]);

  static DictationExercise? exerciseById(String id) {
    for (final exercise in exercises) {
      if (exercise.id == id) return exercise;
    }
    return null;
  }

  static String? labelFor(String id) => exerciseById(id)?.title;

  // Caller must explicitly be in the wrong-only child to allow its suffix.
  static String? assetFor(DictationExercise exercise, DictationSentence sentence,
      {bool wrongReview = false}) {
    final id = wrongReview && exercise.id.endsWith('_review')
        ? exercise.id.substring(0, exercise.id.length - '_review'.length)
        : exercise.id;
    final canonical = exerciseById(id);
    if (canonical == null || sentence.audioUrl?.isNotEmpty == true ||
        !exercise.sentences.contains(sentence)) {
      return null;
    }
    if (!wrongReview && (exercise.sentences.length != canonical.sentences.length ||
        exercise.declaredTotalSentences != canonical.declaredTotalSentences ||
        !List.generate(canonical.sentences.length, (i) =>
          exercise.sentences[i].sentenceNumber == canonical.sentences[i].sentenceNumber &&
          exercise.sentences[i].targetText == canonical.sentences[i].targetText &&
          exercise.sentences[i].audioUrl == null).every((matches) => matches))) {
      return null;
    }
    final n = sentence.sentenceNumber;
    if (n < 1 || n > canonical.sentences.length ||
        canonical.sentences[n - 1].targetText != sentence.targetText) {
      return null;
    }
    final theme = id.substring(_prefix.length);
    return 'audio/dictation_sd_v1_${theme}_${n.toString().padLeft(2, '0')}.mp3';
  }
}
