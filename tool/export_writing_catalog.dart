import 'dart:convert';
import 'dart:io';
import 'package:studydeck_ai/features/skills/writing/data/writing_mock_data.dart';

// Owner confirmed these existing prompts are their study content. No generation.
void main() {
  final output = File('scratch/writing-cloud/prompts.json');
  output.parent.createSync(recursive: true);
  output.writeAsStringSync(jsonEncode([
    for (final prompt in WritingMockData.prompts) prompt.toJson(),
  ]));
  stdout.writeln(
      'Exported ${WritingMockData.prompts.length} owner prompts; omitted fixture view counts.');
}
