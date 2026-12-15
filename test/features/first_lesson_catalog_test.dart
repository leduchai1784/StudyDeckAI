import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/features/onboarding/domain/practice_priority.dart';
import 'catalog_fixture.dart';

void main() {
  useCatalogFixture();
  test('production vocabulary adapter suggests an actual ready payload',
      () async {
    final result =
        await FirstLessonService().suggest(PracticePriority.vocabulary);
    expect(result, isNotNull);
    expect(result!.route, '/ielts-topic');
    final payload = result.extra as Map;
    expect(result.id, payload['id']);
    expect(payload['words'], isNotEmpty);
    expect(payload['catalog_preview'], isNot(true));
  });
  test('production grammar adapter passes real lesson ID to shared route',
      () async {
    final result = await FirstLessonService().suggest(PracticePriority.grammar);
    expect(result, isNotNull);
    expect(result!.route, '/grammar/lesson');
    expect((result.extra as Map)['lessonId'], result.id);
  });
}
