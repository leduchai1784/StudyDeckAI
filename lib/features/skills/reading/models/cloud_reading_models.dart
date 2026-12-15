class ReadingCatalogItem {
  const ReadingCatalogItem(
      {required this.id,
      required this.title,
      required this.book,
      required this.number,
      required this.questionCount});
  final String id, title;
  final int book, number, questionCount;

  factory ReadingCatalogItem.fromJson(Map<String, dynamic> row) =>
      ReadingCatalogItem(
          id: row['id'] as String,
          title: row['title'] as String,
          book: row['book_series'] as int,
          number: row['test_number'] as int,
          questionCount: row['total_questions'] as int);
}

class ReadingCatalogPassage {
  const ReadingCatalogPassage(
      {required this.id,
      required this.title,
      required this.part,
      required this.html,
      required this.questions});
  final String id, title, html;
  final int part;
  final List<Map<String, dynamic>> questions;
}
