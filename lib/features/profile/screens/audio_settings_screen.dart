import 'package:flutter/material.dart';
import '../../../app/theme.dart';
import '../../../services/tts_service.dart';
import '../../../shared/widgets/learning_ui.dart';

class AudioSettingsScreen extends StatefulWidget {
  const AudioSettingsScreen({super.key});
  @override
  State<AudioSettingsScreen> createState() => _AudioSettingsScreenState();
}

class _AudioSettingsScreenState extends State<AudioSettingsScreen> {
  final _tts = TtsService();
  bool _loading = true, _saving = false, _loadFailed = false;
  String? _error;
  TtsVoice _voice = TtsVoice.us;
  bool _autoPlay = false;
  double _rate = .48;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _loadFailed = false;
    });
    try {
      await _tts.init();
      if (mounted) {
        setState(() {
          _voice = _tts.voice;
          _autoPlay = _tts.autoPlay;
          _rate = _tts.speechRate.clamp(.2, 1.0);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadFailed = true;
          _error = 'Chưa đọc được cài đặt âm thanh.';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save(Future<void> Function() action) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await action();
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Chưa lưu được cài đặt. Vui lòng thử lại.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _tts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      LearningPage(title: 'Âm thanh học tập', showBackButton: true, children: [
        const LearningPageHeader(
            title: 'Giọng đọc của bạn',
            description:
                'Dùng chung với giọng đọc từ vựng và AI Tutor. Tùy chọn được lưu trên thiết bị này.'),
        const SizedBox(height: AppSpace.s16),
        if (_loading)
          const LearningStatePanel(kind: LearningStateKind.loading)
        else if (_loadFailed)
          LearningStatePanel(
              kind: LearningStateKind.error, message: _error, onRetry: _load)
        else ...[
          if (_error != null)
            Semantics(
                liveRegion: true,
                child: Text(_error!,
                    style: Theme.of(context).textTheme.bodyMedium)),
          const LearningSection('Giọng tiếng Anh'),
          Wrap(spacing: AppSpace.s8, runSpacing: AppSpace.s8, children: [
            for (final voice in TtsVoice.values)
              ChoiceChip(
                  label: Text(voice.label),
                  selected: _voice == voice,
                  onSelected: _saving
                      ? null
                      : (_) => _save(() async {
                            await _tts.setVoice(voice);
                            if (mounted) setState(() => _voice = voice);
                          })),
          ]),
          const LearningSection('Tốc độ đọc'),
          Text('Tốc độ ${_rate.toStringAsFixed(2)}',
              style: Theme.of(context).textTheme.titleMedium),
          Slider(
              value: _rate,
              min: .2,
              max: 1.0,
              divisions: 40,
              label: _rate.toStringAsFixed(2),
              onChanged:
                  _saving ? null : (value) => setState(() => _rate = value),
              onChangeEnd: _saving
                  ? null
                  : (value) => _save(() => _tts.setSpeechRate(value))),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Tự động đọc thẻ'),
              subtitle: const Text(
                  'Áp dụng ở các chế độ flashcard có hỗ trợ tự động đọc.'),
              value: _autoPlay,
              onChanged: _saving
                  ? null
                  : (value) => _save(() async {
                        await _tts.setAutoPlay(value);
                        if (mounted) setState(() => _autoPlay = value);
                      })),
          const SizedBox(height: AppSpace.s16),
          OutlinedButton.icon(
              onPressed:
                  _saving ? null : () => _tts.speak('Welcome to StudyDeck AI.'),
              icon: const Icon(Icons.volume_up_outlined),
              label: const Text('Nghe thử giọng đọc')),
          TextButton(
              onPressed: () => _tts.stop(), child: const Text('Dừng phát')),
          const SizedBox(height: AppSpace.s8),
          const Text(
              'Giọng phát thực tế phụ thuộc bộ đọc văn bản được cài trên thiết bị.'),
        ],
      ]);
}
