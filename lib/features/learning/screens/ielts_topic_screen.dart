import '../../../shared/responsive/responsive_builder.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../models/edu_word.dart';
import '../../../models/user_deck_progress.dart';
import '../../../services/flashcard_progress_service.dart';
import '../widgets/content_sources_button.dart';

class IeltsTopicScreen extends StatefulWidget {
  const IeltsTopicScreen({super.key, required this.topic});

  final Map<String, dynamic> topic;
  @override
  State<IeltsTopicScreen> createState() => _IeltsTopicScreenState();
}

class _IeltsTopicScreenState extends State<IeltsTopicScreen> {
  bool _opening = false;
  Map<String, dynamic> get topic => widget.topic;

  Future<void> _study() async {
    if (_opening) return;
    _opening = true;
    try {
      final id = topic['id'] as String;
      final progress = await FlashcardProgressService().getDeckProgress(id);
      if (!mounted) return;
      await context.push('/flashcard-review', extra: {
        'level': id,
        'levelTitle': topic['title'],
        'mode': 'study',
        'customWords': (topic['words'] as List<dynamic>)
            .map((raw) => EduWord.fromJson(raw as Map<String, dynamic>))
            .toList(),
        'startIndex': progress?.status == DeckStatus.inProgress
            ? progress!.lastStudiedIndex
            : 0,
      });
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final words = topic['words'] as List<dynamic>;
    return Scaffold(
      appBar: AppBar(
          leading: const AppBackButton(),
          title: Text(topic['title'] as String)),
      body: ResponsiveContent(
          child: ListView(
        padding: EdgeInsets.all(
            AppSpace.pagePadding(MediaQuery.sizeOf(context).width)),
        children: [
          Text(topic['subtitle'] as String,
              style: Theme.of(context)
                  .textTheme
                  .titleLarge!
                  .copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: AppSpace.s8),
          Text('${words.length} mục · Anh–Việt'),
          ContentSourcesButton(
              wordAtlas: words
                  .any((word) => word['source_id'] == 'word_atlas_cc_by_4')),
          const SizedBox(height: AppSpace.s16),
          FilledButton.icon(
              onPressed: _study,
              icon: const Icon(Icons.play_arrow),
              label: const Text('Học bộ thẻ')),
          const SizedBox(height: AppSpace.s16),
          for (final raw in words)
            Builder(builder: (context) {
              final word = raw as Map<String, dynamic>;
              return ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                    '${word['title']}${word['part_of_speech'] == null ? '' : ' · ${word['part_of_speech']}'}'),
                subtitle: Text((word['viword'] as String?)?.isNotEmpty == true
                    ? word['viword'] as String
                    : word['description'] as String? ?? ''),
                childrenPadding: const EdgeInsets.only(bottom: 16),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (word['transcription'] is String)
                    Text(word['transcription'] as String),
                  if (word['description'] is String)
                    Text(word['description'] as String),
                  if ((word['videscription'] as String?)?.isNotEmpty == true)
                    Text(word['videscription'] as String),
                  const SizedBox(height: AppSpace.s8),
                  if (word['example'] is String)
                    Text(word['example'] as String),
                  if ((word['example_vi'] as String?)?.isNotEmpty == true)
                    Text(word['example_vi'] as String),
                  const SizedBox(height: AppSpace.s8),
                  if (word['collocations'] is List &&
                      (word['collocations'] as List).isNotEmpty)
                    Text(
                        'Collocations: ${(word['collocations'] as List<dynamic>).join(' · ')}'),
                  if (word['collocations_vi'] is List &&
                      (word['collocations_vi'] as List).isNotEmpty)
                    Text(
                        'Nghĩa cụm từ: ${(word['collocations_vi'] as List<dynamic>).join(' · ')}'),
                  if (word['synonyms'] is List &&
                      (word['synonyms'] as List).isNotEmpty)
                    Text(
                        'Từ gần nghĩa: ${(word['synonyms'] as List<dynamic>).join(' · ')}'),
                ],
              );
            }),
        ],
      )),
    );
  }
}
