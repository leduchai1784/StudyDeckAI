import '../../../../core/widgets/custom_loading.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/stitch_bento_card.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../app/theme.dart';
import '../../../../services/listening_service.dart';
import '../../../../services/tts_service.dart';
import '../models/listening_test_model.dart';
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
  List<ListeningTest> _allTests = const [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadSelectedAccent();
    _loadTests();
  }

  Future<void> _loadTests({bool forceRefresh = false}) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      if (forceRefresh) ListeningService.effective.clearCache();
      final tests = await ListeningService.effective
          .fetchTests(forceRefresh: forceRefresh);
      if (mounted) {
        setState(() {
          _allTests = tests;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Không thể tải danh sách bài nghe từ máy chủ.';
          _isLoading = false;
        });
      }
    }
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
    final allTests = _allTests;

    // Gom nhóm các bài test theo từng tập Cambridge (10 đến 20) + bài bổ trợ
    final Map<int, List<ListeningTest>> cambridgeVolumes = {};
    final List<ListeningTest> generalTests = [];
    for (final test in allTests) {
      int? vol = test.bookSeries;
      if (vol == null) {
        final m = RegExp(r'cam(\d+)').firstMatch(test.id);
        if (m != null) vol = int.tryParse(m.group(1)!);
      }
      if (vol != null && vol > 0) {
        cambridgeVolumes.putIfAbsent(vol, () => []).add(test);
      } else {
        generalTests.add(test);
      }
    }
    final sortedVolumes = cambridgeVolumes.keys.toList()..sort();
    final cambridgeTestCount =
        cambridgeVolumes.values.fold<int>(0, (sum, list) => sum + list.length);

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

            // 2. Đề Thi Cambridge Header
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
                  if (!_isLoading && _errorMessage == null)
                    Text(
                      sortedVolumes.isNotEmpty
                          ? '$cambridgeTestCount Đề • ${sortedVolumes.length} Bộ (Cam ${sortedVolumes.first} – ${sortedVolumes.last})'
                          : '${allTests.length} Đề',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.of(context).onSurfaceVariant,
                          ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.s12),

            // 3. Danh sách các Bộ đề Cambridge từ DB
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(child: CustomLoading()),
              )
            else if (_errorMessage != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_errorMessage!),
                      const SizedBox(height: AppSpace.s8),
                      TextButton(
                        onPressed: () => _loadTests(forceRefresh: true),
                        child: const Text('Thử lại'),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              ...sortedVolumes.map((vol) {
                final tests = cambridgeVolumes[vol] ?? [];
                return _buildCambridgeBookCard(vol, tests);
              }),
              if (generalTests.isNotEmpty)
                StitchBentoCard(
                  icon: Icons.headphones_outlined,
                  title: 'Bài Nghe Bổ Trợ',
                  description: '${generalTests.length} bài nghe trên hệ thống',
                  iconBackgroundColor: AppTheme.tintIndigoBg,
                  iconColor: AppColors.of(context).primary,
                  showArrow: true,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => CambridgeTestsListScreen(
                        volume: 0,
                        tests: generalTests,
                      ),
                    ),
                  ),
                ),
            ],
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
