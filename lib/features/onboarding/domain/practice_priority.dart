enum PracticePriority {
  vocabulary('vocabulary', 'Từ vựng'),
  grammar('grammar', 'Ngữ pháp'),
  listening('listening', 'Nghe'),
  speaking('speaking', 'Nói'),
  reading('reading', 'Đọc'),
  writing('writing', 'Viết'),
  noPreference('no_preference', 'Chưa biết, gợi ý cho mình');

  const PracticePriority(this.code, this.label);
  final String code, label;
  static PracticePriority? fromCode(Object? value) {
    for (final priority in values) {
      if (priority.code == value) return priority;
    }
    return null;
  }
}
