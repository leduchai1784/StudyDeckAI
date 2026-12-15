import '../../../../models/edu_word.dart';

// Existing sample vocabulary; separated so vocabulary does not import exam keys.
class ReadingSampleWords {
  static final words = <EduWord>[
    EduWord(
        id: 2100000001,
        title: 'library',
        viword: 'thư viện',
        description: 'a place where people can borrow books',
        videscription: '',
        transcription: '',
        example: 'The library opens on Saturdays.',
        level: 'A2',
        partOfSpeech: 'noun',
        customDeckId: 'SAMPLE_LIBRARY'),
    EduWord(
        id: 2100000002,
        title: 'borrow',
        viword: 'mượn',
        description: 'to take something and return it later',
        videscription: '',
        transcription: '',
        example: 'Visitors can borrow books.',
        level: 'A2',
        partOfSpeech: 'verb',
        customDeckId: 'SAMPLE_LIBRARY'),
    EduWord(
        id: 2100000003,
        title: 'quiet',
        viword: 'yên tĩnh',
        description: 'making little noise',
        videscription: '',
        transcription: '',
        example: 'The library is quiet on Tuesday mornings.',
        level: 'A2',
        partOfSpeech: 'adjective',
        customDeckId: 'SAMPLE_LIBRARY'),
    EduWord(
        id: 2100000004,
        title: 'volunteer',
        viword: 'tình nguyện viên',
        description: 'a person who helps without being paid',
        videscription: '',
        transcription: '',
        example: 'A volunteer helps new visitors.',
        level: 'B1',
        partOfSpeech: 'noun',
        customDeckId: 'SAMPLE_LIBRARY'),
  ];
}
