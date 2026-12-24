import 'package:flutter/material.dart';
import '../../../app/theme.dart';
import '../models/chat_message_model.dart';

/// Inspect the retained excerpt, not a new source lookup. Both Tutor and
/// history use this presentation; callers pass only validated quotations.
class TutorCitationTile extends StatelessWidget {
  const TutorCitationTile({super.key, required this.citation});

  final TutorCitation citation;

  @override
  Widget build(BuildContext context) => ExpansionTile(
        leading: const Icon(Icons.library_books_outlined),
        title: Text(citation.title),
        subtitle: Text('Học liệu StudyDeck · Bản ${citation.revision}'),
        childrenPadding: const EdgeInsets.all(AppSpace.s12),
        children: [SelectableText(citation.excerpt)],
      );
}
