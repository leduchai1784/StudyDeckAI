import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/stitch_bento_card.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../app/theme.dart';
import '../../../../services/tts_service.dart';
import '../models/listening_test_model.dart';
import '../data/listening_mock_data.dart';
import 'dictation_library_screen.dart';
import 'listening_ipa_screen.dart';
import '../../../../shared/widgets/app_back_button.dart';

import 'cambridge_tests_list_screen.dart';

class ListeningHubScreen extends StatefulWidget {
  const ListeningHubScreen({super.key});

  @override
  State<ListeningHubScreen> createState() => _ListeningHubScreenState();
}

class _ListeningHubScreenState extends State<ListeningHubScreen> {
  String _selectedAccent = 'en-GB'; // Default 'en-GB' or 'en-US'

  @override
  void initState() {
    super.initState();
    _loadSelectedAccent();
  }

  Future<void> _loadSelectedAccent() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('studydeck_listening_accent');
      if (saved != null && (saved == 'en-GB' || saved == 'en-US')) {
        if (mounted) setState(() => _selectedAccent = saved);
      }
    } catch (_) {}
  }

  Future<void> _setAccent(String langCode) async {
    if (_selectedAccent == langCode) return;
    setState(() => _selectedAccent = langCode);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('studydeck_listening_accent', langCode);
      await TtsService()
          .setVoice(langCode == 'en-GB' ? TtsVoice.uk : TtsVoice.us);
    } catch (_) {}
  }

  Color _getVolumeColor(int vol) {
    switch (vol % 6) {
      case 0:
        return AppColors.of(context).primary; // Indigo
      case 1:
        return AppTheme.tintGreenText; // Teal
      case 2:
        return const Color(0xFF2563EB); // Blue
      case 3:
        return AppTheme.tintPurpleText; // Purple
      case 4:
        return AppTheme.tintAmberText; // Amber
      case 5:
      default:
        return AppColors.of(context).error; // Rose
    }
  }

  Color _getVolumeBgColor(int vol) {
    switch (vol % 6) {
      case 0:
        return AppColors.of(context).primaryContainer;
      case 1:
        return AppTheme.tintGreenBg;
      case 2:
        return AppTheme.tintIndigoBg;
      case 3:
        return AppTheme.tintPurpleBg;
      case 4:
        return AppTheme.tintAmberBg;
      case 5:
      default:
        return AppColors.of(context).errorContainer;
    }
  }

  @override
  Widget build(BuildContext context) {
    const allTests = ListeningMockData.allTests;

    // Gom nhóm các bài test theo từng tập Cambridge (10 đến 20)
    final Map<int, List<ListeningTest>> cambridgeVolumes = {};
    for (final test in allTests) {
      final m = RegExp(r'cam(\d+)').firstMatch(test.id);
      if (m != null) {
        final vol = int.parse(m.group(1)!);
        cambridgeVolumes.putIfAbsent(vol, () => []).add(test);
      }
    }
    final sortedVolumes = cambridgeVolumes.keys.toList()..sort();

    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0,
        leading: const AppBackButton(),
        title: Text(
          'Luyện Nghe IELTS',
          style: Theme.of(context).textTheme.titleLarge!.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.of(context).onSurface,
              ),
        ),
      ),
      body: ResponsiveContent(
          child: SingleChildScrollView(
        padding: EdgeInsets.all(
            AppSpace.pagePadding(MediaQuery.sizeOf(context).width)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildAccentSelectorHeader(),
            const SizedBox(height: AppSpace.s16),
// 1. LUYỆN TẬP BỔ TRỢ Section
            _buildDailyTrainingSection(),
            const SizedBox(height: 22),

            // 2. Đề Thi Cambridge Header (Đồng bộ chuẩn phong cách với Section 1)
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text('ĐỀ THI CAMBRIDGE',
                      style: Theme.of(context).textTheme.titleSmall),
                  Text(
                    '${allTests.length} Đề • ${sortedVolumes.length} Bộ (Cam 10 – 20)',
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppColors.of(context).onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.s12),

            // 3. Danh sách các Bộ đề Cambridge (Ấn vào mới hiện các test)
            ...sortedVolumes.map((vol) {
              final tests = cambridgeVolumes[vol] ?? [];
              return _buildCambridgeBookCard(vol, tests);
            }),
            const SizedBox(height: AppSpace.s32),
          ],
        ),
      )),
    );
  }

  // Card hiển thị cho từng bộ Cambridge (Đồng bộ 100% kích thước & typography với Training Card)
  Widget _buildCambridgeBookCard(int volume, List<ListeningTest> tests) {
    final color = _getVolumeColor(volume);
    final bgColor = _getVolumeBgColor(volume);
    final bandText =
        tests.isNotEmpty ? tests.first.bandTarget : 'Band 6.0 – 7.5';

    return StitchBentoCard(
      icon: Icons.menu_book_outlined,
      title: 'Cambridge IELTS $volume',
      description: '${tests.length} bài test • $bandText',
      iconBackgroundColor: bgColor,
      iconColor: color,
      showArrow: true,
      onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
              builder: (context) =>
                  CambridgeTestsListScreen(volume: volume, tests: tests))),
    );
  }

  // 1. LUYỆN TẬP BỔ TRỢ (Form vuông bo 12px)
  Widget _buildDailyTrainingSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('LUYỆN TẬP BỔ TRỢ', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: AppSpace.s12),

        // Card 1: Chép chính tả
        _buildTrainingCard(
          icon: Icons.mic_none_rounded,
          iconBgColor: AppColors.of(context).primaryContainer,
          iconColor: AppColors.of(context).primary,
          title: 'Chép chính tả',
          badgeText: 'Audio & Luyện gõ',
          subtitle: 'Luyện phản xạ gõ & bắt từ khoá chuẩn',
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (context) => const DictationLibraryScreen()),
            );
          },
        ),
        const SizedBox(height: 10),

        // Card 2: Phân biệt âm IPA
        _buildTrainingCard(
          icon: Icons.volume_up_outlined,
          iconBgColor: AppTheme.tintGreenBg,
          iconColor: AppTheme.tintGreenText,
          title: 'Phân biệt âm IPA',
          badgeText: '42 Cặp âm',
          subtitle: 'Bắt chuẩn nguyên âm ngắn & phụ âm đuôi',
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (context) => const ListeningIpaScreen()),
            );
          },
        ),
      ],
    );
  }

  // Component Thẻ Luyện tập bổ trợ (Form vuông bo 12px)
  Widget _buildTrainingCard({
    required IconData icon,
    required Color iconBgColor,
    required Color iconColor,
    required String title,
    required String badgeText,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return StitchBentoCard(
      icon: icon,
      title: title,
      description: subtitle,
      iconBackgroundColor: iconBgColor,
      iconColor: iconColor,
      status: badgeText,
      showArrow: true,
      onTap: onTap,
    );
  }

  Widget _buildAccentSelectorHeader() {
    return Wrap(spacing: AppSpace.s8, runSpacing: AppSpace.s8, children: [
      _buildAccentToggleItem(label: '🇬🇧 UK', langCode: 'en-GB'),
      _buildAccentToggleItem(label: '🇺🇸 US', langCode: 'en-US'),
    ]);
  }

  Widget _buildAccentToggleItem(
      {required String label, required String langCode}) {
    final isSelected = _selectedAccent == langCode;
    return Semantics(
      selected: isSelected,
      child: TextButton(
        onPressed: () => _setAccent(langCode),
        style: TextButton.styleFrom(
          backgroundColor: isSelected
              ? AppColors.of(context).primaryContainer
              : AppColors.of(context).surface,
          foregroundColor: isSelected
              ? AppColors.of(context).primary
              : AppColors.of(context).onSurfaceVariant,
        ),
        child: Text(label),
      ),
    );
  }
}
