import '../models/speaking_model.dart';

/// Independent, short StudyDeck practice questions; not a forecast or official
/// IELTS exam. Fixed machine-read US audio is paired with exact question text.
class StudyDeckSpeakingStarterData {
  static const topicId = 'speaking_sd_starter_v1';
  static const topic = SpeakingTopic(
    id: topicId,
    quarter: '',
    title: 'StudyDeck Speaking Starter',
    titleVi: 'Khởi động luyện nói',
    categoryTag: 'daily_life',
    bandTarget: 'Thực hành',
    tagLabel: 'STUDYDECK',
    partNumber: 1,
    viewsCount: 0,
    questions: [
      SpeakingQuestion(
        id: 'speaking_sd_starter_v1_q1',
        part: SpeakingPart.part1,
        questionText: 'What is one place near your home that you enjoy visiting?',
        ideaHints: ['Name the place.', 'Say why you like it.', 'Give a concrete example.'],
        usefulVocab: [],
        sampleAnswerBand8: 'I enjoy visiting the small park near my home. It is quiet in the morning, so I can walk there before class. Last Sunday, I met a friend and we talked while walking.',
        audioDurationSeconds: 30,
      ),
      SpeakingQuestion(
        id: 'speaking_sd_starter_v1_q2',
        part: SpeakingPart.part1,
        questionText: 'How do you organize your time when you have several things to do?',
        ideaHints: ['Describe your usual method.', 'Explain why it helps.', 'Give an example from a busy day.'],
        usefulVocab: [],
        sampleAnswerBand8: 'I write a short list and put the most urgent tasks first. This helps me focus on one thing at a time. Yesterday, I finished my assignment before going shopping.',
        audioDurationSeconds: 30,
      ),
      SpeakingQuestion(
        id: 'speaking_sd_starter_v1_q3',
        part: SpeakingPart.part1,
        questionText: 'What is a small habit that helps you learn English?',
        ideaHints: ['Name the habit.', 'Say when you do it.', 'Explain how it helps you learn.'],
        usefulVocab: [],
        sampleAnswerBand8: 'I read one short English article every evening. I choose two new words and use them in my own sentences. It helps me remember words in context.',
        audioDurationSeconds: 30,
      ),
    ],
  );

  static const audioSha256 = <String, String>{
    'speaking_sd_starter_v1_q1': '5119171bda75b51fcfcca117b4046739447b6c71a89386638fd385ec017882d8',
    'speaking_sd_starter_v1_q2': 'e1fc3154d3ed3b017e80750f66acc1708a5ab4e46e1278e7d5554e430b281519',
    'speaking_sd_starter_v1_q3': '247e1cbb704e8cdbe115c44a75add9ca85c38eda59a6f935812614d252669d96',
  };

  static String? assetFor(SpeakingTopic shownTopic, SpeakingQuestion shown) {
    if (shownTopic.id != topicId || shown.part != SpeakingPart.part1) return null;
    for (final known in topic.questions) {
      if (known.id == shown.id && known.questionText == shown.questionText &&
          !(shown.cueCardPrompts?.isNotEmpty ?? false) &&
          audioSha256.containsKey(shown.id)) {
        return 'audio/${known.id}.mp3';
      }
    }
    return null;
  }
}
