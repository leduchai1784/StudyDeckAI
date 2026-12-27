/// Explicit learner comparison for one private recording, not an AI/acoustic
/// assessment. A replacement recording must start with a new checklist.
class ShadowingSelfReview {
  ShadowingSelfReview(this.recordingPath);

  final String recordingPath;
  static const criteria = [
    'Đọc đủ từ trong câu mẫu',
    'Giữ nhịp và ngắt nghỉ theo câu mẫu',
    'Đọc rõ các từ cần nhấn',
  ];
  final _choices = <int, bool>{};

  bool? choice(int index) => _choices[index];
  int get answered => _choices.length;
  int? get score => answered == criteria.length
      ? _choices.values.where((choice) => choice).length
      : null;

  void select(int index, bool achieved) {
    RangeError.checkValidIndex(index, criteria);
    _choices[index] = achieved;
  }
}
