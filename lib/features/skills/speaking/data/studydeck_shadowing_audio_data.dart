import '../models/speaking_shadowing_model.dart';

/// Independently authored StudyDeck practice, separate from the legacy
/// Shadowing corpus. The bundled clips are fixed machine-read US English,
/// not human/native-speaker recordings or IELTS scoring references.
class StudyDeckShadowingAudioData {
  static const assetDirectory = 'audio';
  // Exact Flite US rendered assets; populated from the reviewed manifest.
  static const audioSha256 = <String, String>{
    'shd_sd_campus_1': '71a8cc0225e10105e943924d3dce58e2bd867f43efb3003bc487b6bceb5ff0bf',
    'shd_sd_campus_2': '75bbbe8fbcb47283a854c175a7c38bfa9ef6e23ef45c611449605bc7eb56812f',
    'shd_sd_campus_3': 'ee544345d525dd38a0170190136be64a888e59fe28d96908c4276e952e6a3586',
    'shd_sd_garden_1': '78157743489483186702988bf491856ebaf502491c38e02c1fc03b296ef38620',
    'shd_sd_garden_2': 'f38137645f7d65ff0ea77e03070837d23c9ec3c3f107394c54b6e7608aa5d2a7',
    'shd_sd_garden_3': 'e4a986f2665799e6c17a38979f14dcf6eaab55a10079cedf570a991e4d911ec4',
  };
  static const exercises = <ShadowingExercise>[
    ShadowingExercise(
      id: 'shd_sd_campus',
      title: 'Campus study routine',
      topic: 'StudyDeck Campus',
      category: 'studydeck',
      bandTarget: 'Thực hành',
      description: 'Nghe giọng máy US cố định và đọc theo câu ngắn.',
      sentences: [
        ShadowingSentence(
          id: 'shd_sd_campus_1',
          englishText: 'The library opens at eight on weekdays.',
          vietnameseTranslation: 'Thư viện mở cửa lúc tám giờ các ngày trong tuần.',
          phonetic: '',
          audioUrl: '$assetDirectory/shd_sd_campus_1.mp3',
        ),
        ShadowingSentence(
          id: 'shd_sd_campus_2',
          englishText: 'I booked a quiet room to study with my classmate.',
          vietnameseTranslation: 'Tôi đặt một phòng yên tĩnh để học cùng bạn cùng lớp.',
          phonetic: '',
          audioUrl: '$assetDirectory/shd_sd_campus_2.mp3',
        ),
        ShadowingSentence(
          id: 'shd_sd_campus_3',
          englishText: 'We will review our notes before the afternoon lecture.',
          vietnameseTranslation: 'Chúng tôi sẽ ôn lại ghi chú trước buổi giảng chiều.',
          phonetic: '',
          audioUrl: '$assetDirectory/shd_sd_campus_3.mp3',
        ),
      ],
    ),
    ShadowingExercise(
      id: 'shd_sd_garden',
      title: 'Community garden',
      topic: 'StudyDeck Garden',
      category: 'studydeck',
      bandTarget: 'Thực hành',
      description: 'Nghe giọng máy US cố định và đọc theo câu ngắn.',
      sentences: [
        ShadowingSentence(
          id: 'shd_sd_garden_1',
          englishText: 'Our neighbors grow vegetables in a small community garden.',
          vietnameseTranslation: 'Hàng xóm của chúng tôi trồng rau trong một khu vườn cộng đồng nhỏ.',
          phonetic: '',
          audioUrl: '$assetDirectory/shd_sd_garden_1.mp3',
        ),
        ShadowingSentence(
          id: 'shd_sd_garden_2',
          englishText: 'Please water the plants before the weather gets hot.',
          vietnameseTranslation: 'Hãy tưới cây trước khi trời nóng lên.',
          phonetic: '',
          audioUrl: '$assetDirectory/shd_sd_garden_2.mp3',
        ),
        ShadowingSentence(
          id: 'shd_sd_garden_3',
          englishText: 'We share the fresh tomatoes with families nearby.',
          vietnameseTranslation: 'Chúng tôi chia sẻ cà chua tươi với các gia đình gần đây.',
          phonetic: '',
          audioUrl: '$assetDirectory/shd_sd_garden_3.mp3',
        ),
      ],
    ),
  ];

  /// Exact identity and text association, never generic URL/path playback.
  static String? assetFor(ShadowingExercise exercise, ShadowingSentence sentence) {
    for (final knownExercise in exercises) {
      if (knownExercise.id != exercise.id) continue;
      for (final known in knownExercise.sentences) {
        if (known.id != sentence.id) continue;
        if (known.englishText == sentence.englishText &&
            known.audioUrl == sentence.audioUrl &&
            known.audioUrl == '$assetDirectory/${known.id}.mp3') {
          return known.audioUrl;
        }
        return null;
      }
    }
    return null;
  }

  static bool isBundledExercise(String id) =>
      exercises.any((exercise) => exercise.id == id);
}
