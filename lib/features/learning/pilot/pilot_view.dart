import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'pilot_repository.dart';

const pilotEnabled = kDebugMode && bool.fromEnvironment('PHASE4_OFFLINE');
const pilotPayload = pilotEnabled ? String.fromEnvironment('PHASE4_PACK') : '';
const pilotTitle = 'Học thử Phase 4 · offline';
const _skills = {
  'foundation': 'Kiến thức nền',
  'listening': 'Nghe',
  'reading': 'Đọc',
  'speaking': 'Nói',
  'writing': 'Viết',
};
const _units = {
  'unit.a1.first-meeting': 'Lần đầu gặp mặt',
  'unit.if.campus-registration': 'Đăng ký ở trường',
};

class PilotEntry extends StatelessWidget {
  const PilotEntry({super.key});

  @override
  Widget build(BuildContext context) => ListTile(
        leading: const Icon(Icons.menu_book_outlined),
        title: const Text(pilotTitle),
        subtitle: const Text('Bản nháp · Không chấm band/AI hoặc lưu tiến độ'),
        onTap: () {
          try {
            final pack = PilotRepository.decode(pilotPayload);
            Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => _UnitList(pack)),
            );
          } on FormatException catch (error) {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(error.message)));
          }
        },
      );
}

class _UnitList extends StatelessWidget {
  const _UnitList(this.pack);
  final PilotRepository pack;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text(pilotTitle)),
        body: ListView(
          children: [
            for (final unit in pack.units.entries)
              ExpansionTile(
                title: Text(_units[unit.key]!),
                children: [
                  for (final lesson in unit.value.entries)
                    ListTile(
                      key: ValueKey(lesson.key),
                      title: Text(_skills[lesson.key.split('.').last]!),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => _LessonView(
                            skill: lesson.key.split('.').last,
                            paragraphs: lesson.value,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      );
}

class _LessonView extends StatelessWidget {
  const _LessonView({required this.skill, required this.paragraphs});
  final String skill;
  final List<String> paragraphs;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(_skills[skill]!)),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('Phase 4 · Bản nháp offline'),
            if (skill == 'listening') const Text('Chưa có audio.'),
            for (final paragraph in paragraphs)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: SelectableText(paragraph),
              ),
          ],
        ),
      );
}
