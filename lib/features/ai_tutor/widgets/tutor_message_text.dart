import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../models/chat_message_model.dart';

/// The same inert Markdown-lite presentation used for ordinary AI chat and
/// history. The raw response is never edited and no links/actions are created.
class TutorFormattedText extends StatelessWidget {
  const TutorFormattedText(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final defaultStyle = style ?? Theme.of(context).textTheme.bodyLarge!;

    // Tách dòng để render danh sách và đoạn văn
    final lines = text.split('\n');
    final List<Widget> widgets = [];

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        widgets.add(const SizedBox(height: 6));
        continue;
      }

      // Loại bỏ hoàn toàn các dòng gạch nối ngang (--- hoặc *** hoặc ___)
      if (RegExp(r'^[-*_]{2,}$').hasMatch(trimmed)) {
        widgets.add(const SizedBox(height: 6));
        continue;
      }

      // Xử lý tiêu đề Markdown (### hoặc ##)
      if (line.startsWith('### ') ||
          line.startsWith('## ') ||
          line.startsWith('# ')) {
        final headingText = line.replaceAll(RegExp(r'^#+\s*'), '');
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Text(
              headingText,
              style: Theme.of(context).textTheme.titleMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).primary,
                  ),
            ),
          ),
        );
        continue;
      }

      // Xử lý gạch đầu dòng (- hoặc *)
      final isBullet =
          line.trimLeft().startsWith('- ') || line.trimLeft().startsWith('* ');
      final content = isBullet ? line.trimLeft().substring(2) : line;

      final spans = _parseMarkdownSpans(context, content);

      if (isBullet) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(left: 6, bottom: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '• ',
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).primary,
                      ),
                ),
                Expanded(
                    child: Text.rich(
                        TextSpan(children: spans, style: defaultStyle))),
              ],
            ),
          ),
        );
      } else {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Text.rich(TextSpan(children: spans, style: defaultStyle)),
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }

  List<TextSpan> _parseMarkdownSpans(BuildContext context, String text) {
    final List<TextSpan> spans = [];
    final pattern = RegExp(r'(\*\*.*?\*\*)|(\*.*?\*)|(`.*?`)');
    int lastIndex = 0;

    for (final match in pattern.allMatches(text)) {
      if (match.start > lastIndex) {
        spans.add(TextSpan(text: text.substring(lastIndex, match.start)));
      }

      final matchedText = match.group(0)!;
      if (matchedText.startsWith('**') &&
          matchedText.endsWith('**') &&
          matchedText.length >= 4) {
        spans.add(
          TextSpan(
            text: matchedText.substring(2, matchedText.length - 2),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        );
      } else if (matchedText.startsWith('*') &&
          matchedText.endsWith('*') &&
          matchedText.length >= 2) {
        spans.add(
          TextSpan(
            text: matchedText.substring(1, matchedText.length - 1),
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
        );
      } else if (matchedText.startsWith('`') &&
          matchedText.endsWith('`') &&
          matchedText.length >= 2) {
        spans.add(
          TextSpan(
            text: matchedText.substring(1, matchedText.length - 1),
            style: TextStyle(
              color: AppColors.of(context).onPrimaryContainer,
              backgroundColor: AppColors.of(context).primaryContainer,
              fontWeight: FontWeight.w500,
            ),
          ),
        );
      } else {
        spans.add(TextSpan(text: matchedText));
      }
      lastIndex = match.end;
    }

    if (lastIndex < text.length) {
      spans.add(TextSpan(text: text.substring(lastIndex)));
    }

    return spans;
  }
}

/// History keeps learner input and validated source quotes literal and
/// selectable. Only ordinary assistant messages use the chat formatter.
class TutorHistoryMessageText extends StatelessWidget {
  const TutorHistoryMessageText({
    super.key,
    required this.message,
    required this.style,
  });

  final ChatMessageModel message;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    if (message.modeTag == 'private_document') {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Tài liệu · ${message.documentName}',
            style: Theme.of(context).textTheme.labelSmall),
        const SizedBox(height: 4),
        SelectableText(message.text, style: style),
        if (!message.isUser && message.incomplete) ...[
          const SizedBox(height: 4),
          Text('Câu trả lời chưa đầy đủ do đạt giới hạn độ dài.',
              style: Theme.of(context).textTheme.labelSmall),
        ],
      ]);
    }
    if (message.isUser || message.modeTag == 'studydeck_materials') {
      return SelectableText(message.text, style: style);
    }
    return SelectionArea(child: TutorFormattedText(message.text, style: style));
  }
}
