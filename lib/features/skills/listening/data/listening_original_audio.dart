import 'listening_original_practice.dart';

/// Only original StudyDeck scripts rendered to bundled machine speech may use
/// this asset map. Cambridge data/URLs never enter this source.
abstract final class ListeningOriginalAudio {
  static const voiceLabel = 'Giọng tổng hợp Mỹ (StudyDeck)';
  static const _directories = {
    ListeningOriginalPractice.id: 'v1',
    ListeningOriginalPractice.secondId: 'v2',
  };

  /// Relative to Flutter's assets/ prefix for audioplayers AssetSource.
  static String? assetFor(String sourceId, int partNumber) {
    final directory = _directories[sourceId];
    if (directory == null || partNumber < 1 || partNumber > 4) return null;
    return 'audio/listening_original/$directory/part_$partNumber.mp3';
  }
}
