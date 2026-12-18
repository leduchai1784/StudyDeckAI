import '../../../../core/widgets/custom_loading.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/stitch_bento_card.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/theme.dart';
import '../data/reading_mock_data.dart';
import '../data/reading_sample_cluster.dart';
import '../models/reading_test_model.dart';
import '../models/reading_result_model.dart';
import '../services/reading_progress_service.dart';
import '../../../../models/user_deck_progress.dart';
import '../../../../services/flashcard_progress_service.dart';
import '../../../../shared/widgets/app_back_button.dart';
import 'cambridge_reading_tests_screen.dart';

class ReadingHubScreen extends StatefulWidget {
  const ReadingHubScreen({super.key});

  @override
  State<ReadingHubScreen> createState() => _ReadingHubScreenState();
}

class _ReadingHubScreenState extends State<ReadingHubScreen> {
  final ReadingProgressService _progressService = ReadingProgressService();

  String _searchQuery = '';
  Map<String, ReadingTestResult> _resultsMap = {};
  bool _isLoading = true;
  bool _openingSampleWords = false;

  @override
  void initState() {
    super.initState();
    _loadResults();
  }

  Future<void> _loadResults() async {
    final allResults = await _progressService.getAllResults();
    final Map<String, ReadingTestResult> map = {};
    for (final r in allResults) {
      map[r.testId] = r;
    }
    if (mounted) {
      setState(() {
        _resultsMap = map;
        _isLoading = false;
      });
    }
  }

  Future<void> _openSampleReading(ReadingTest test) async {
    await context.push('/reading/practice', extra: {'test': test});
    if (mounted) await _loadResults();
  }

  Widget? _sampleResult(String id) {
    final result = _resultsMap[id];
    return result == null
        ? null
        : Text(
            'Đã làm: ${result.correctCount}/${result.totalQuestions} câu đúng');
  }

  Future<void> _openSampleWords() async {
    if (_openingSampleWords) return;
    _openingSampleWords = true;
    try {
      final progress =
          await FlashcardProgressService().getDeckProgress('SAMPLE_LIBRARY');
      if (!mounted) return;
      await context.push('/flashcard-review', extra: {
        'level': 'SAMPLE_LIBRARY',
        'levelTitle': 'Từ vựng: Thư viện cộng đồng',
        'mode': 'study',
        'customWords': ReadingSampleCluster.words,
        'startIndex': progress?.status == DeckStatus.inProgress
            ? progress!.lastStudiedIndex
            : 0,
      });
    } finally {
      _openingSampleWords = false;
    }
  }

  Color _getVolumeColor(int vol) {
    switch (vol % 6) {
      case 0:
        return AppColors.of(context).primary; // Navy
      case 1:
        return AppTheme.tintGreenText; // Teal
      case 2:
        return AppColors.of(context).primary; // Blue
      case 3:
        return AppTheme.tintPurpleText; // Teal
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
    const allTests = ReadingMockData.allTests;

    // Gom nhóm các bài test theo từng tập Cambridge (14 đến 20)
    final Map<int, List<ReadingTest>> cambridgeVolumes = {};
    for (final test in allTests) {
      final m = RegExp(r'(\d+)').firstMatch(test.bookSeries) ??
          RegExp(r'cam(\d+)').firstMatch(test.id);
      if (m != null) {
        final vol = int.parse(m.group(1)!);
        cambridgeVolumes.putIfAbsent(vol, () => []).add(test);
      }
    }
    // Sắp xếp thứ tự mới nhất lên đầu: Cam 20, Cam 19, Cam 18, Cam 15, Cam 14
    final sortedVolumes = cambridgeVolumes.keys.toList()
      ..sort((a, b) => b.compareTo(a));

    // Tìm kiếm nếu người dùng nhập query
    List<ReadingTest> searchResults = [];
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      searchResults = allTests.where((t) {
        if (t.title.toLowerCase().contains(q)) return true;
        if (t.bookSeries.toLowerCase().contains(q)) return true;
        for (final p in t.passages) {
          if (p.title.toLowerCase().contains(q)) return true;
        }
        return false;
      }).toList();
    }

    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0,
        leading: const AppBackButton(),
        title: Text(
          'Luyện Đọc IELTS Reading',
          style: Theme.of(context).textTheme.titleLarge!.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.of(context).onSurface,
              ),
        ),
      ),
      body: ResponsiveContent(
          reading: true,
          child: _isLoading
              ? Center(
                  child: CustomLoading(color: AppColors.of(context).primary),
                )
              : SingleChildScrollView(
                  padding: EdgeInsets.all(
                      AppSpace.pagePadding(MediaQuery.sizeOf(context).width)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          '${allTests.length} đề · ${sortedVolumes.length} bộ Cambridge',
                          style: Theme.of(context).textTheme.bodyMedium),
                      const SizedBox(height: AppSpace.s12),
// 1. Search Bar
                      TextField(
                        onChanged: (val) =>
                            setState(() => _searchQuery = val.trim()),
                        decoration: InputDecoration(
                          hintText:
                              'Tìm kiếm đề Reading (Cam 20, Nutmeg, AI...)...',
                          hintStyle: Theme.of(context)
                              .textTheme
                              .bodyMedium!
                              .copyWith(
                                  color:
                                      AppColors.of(context).onSurfaceVariant),
                          prefixIcon: Icon(Icons.search_rounded,
                              color: AppColors.of(context).onSurfaceVariant,
                              size: AppDimensions.iconSmall),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: Icon(Icons.close_rounded,
                                      size: AppDimensions.iconSmall,
                                      color: AppColors.of(context)
                                          .onSurfaceVariant),
                                  onPressed: () =>
                                      setState(() => _searchQuery = ''),
                                )
                              : null,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          filled: true,
                          fillColor: AppColors.of(context).surface,
                          border: OutlineInputBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.input),
                            borderSide: BorderSide(
                                color: AppColors.of(context).outlineVariant),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.input),
                            borderSide: BorderSide(
                                color: AppColors.of(context).outlineVariant),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.input),
                            borderSide: BorderSide(
                                color: AppColors.of(context).primary),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpace.s16),

                      if (_searchQuery.isEmpty) ...[
                        Text('Học theo chủ đề: Thư viện cộng đồng',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium!
                                .copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.of(context).onSurface)),
                        const SizedBox(height: AppSpace.s4),
                        Text('Bài mẫu A2–B1 · nội dung đang chờ duyệt',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall!
                                .copyWith(
                                    color: AppColors.of(context)
                                        .onSurfaceVariant)),
                        ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('1. Bài đọc: Thư viện cộng đồng'),
                            subtitle: _sampleResult(
                                ReadingSampleCluster.assessment.id),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => _openSampleReading(
                                ReadingSampleCluster.assessment)),
                        ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('2. Từ vựng trong bài đọc'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: _openSampleWords),
                        ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('3. Ngữ pháp: So sánh hơn'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => context
                                    .push('/grammar/lesson', extra: {
                                  'lessonId': ReadingSampleCluster.grammarId,
                                  'initialSubtopicIndex': 0
                                })),
                        ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                                '4. Luyện đọc tiếp: Công viên khu phố'),
                            subtitle:
                                _sampleResult(ReadingSampleCluster.practice.id),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => _openSampleReading(
                                ReadingSampleCluster.practice)),
                        const Divider(),
                        const SizedBox(height: AppSpace.s12),
                      ],

                      // 2. Chế độ hiển thị: Khi đang tìm kiếm vs Khi xem danh sách các bộ Cambridge
                      if (_searchQuery.isNotEmpty) ...[
                        // Kết quả tìm kiếm
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Text('KẾT QUẢ TÌM KIẾM',
                                  style:
                                      Theme.of(context).textTheme.titleSmall),
                              Text(
                                '${searchResults.length} đề phù hợp',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall!
                                    .copyWith(
                                        color: AppColors.of(context)
                                            .onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (searchResults.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(32),
                            alignment: Alignment.center,
                            child: Column(
                              children: [
                                Icon(Icons.search_off_rounded,
                                    size: 44,
                                    color:
                                        AppColors.of(context).onSurfaceVariant),
                                const SizedBox(height: 10),
                                Text(
                                  'Không tìm thấy đề thi phù hợp với "$_searchQuery"',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium!
                                      .copyWith(
                                          color: AppColors.of(context)
                                              .onSurfaceVariant),
                                ),
                              ],
                            ),
                          )
                        else
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: searchResults.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: AppSpace.s12),
                            itemBuilder: (context, index) {
                              final test = searchResults[index];
                              final result = _resultsMap[test.id];
                              return _buildTestCard(test, result);
                            },
                          ),
                      ] else ...[
                        // Section Title
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Text('ĐỀ THI CAMBRIDGE',
                                  style:
                                      Theme.of(context).textTheme.titleSmall),
                              Text(
                                '${allTests.length} Đề • ${sortedVolumes.length} Bộ (Cam 14 – 20)',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium!
                                    .copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.of(context)
                                          .onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpace.s12),

                        // Danh sách các bộ sách Cambridge (Ấn vào từng bộ để xem đề)
                        ...sortedVolumes.map((vol) {
                          final tests = cambridgeVolumes[vol] ?? [];
                          return _buildCambridgeBookCard(vol, tests);
                        }),
                      ],
                      const SizedBox(height: AppSpace.s32),
                    ],
                  ),
                )),
    );
  }

  // Card hiển thị từng bộ sách Cambridge ở màn hình ngoài
  Widget _buildCambridgeBookCard(int volume, List<ReadingTest> tests) {
    final color = _getVolumeColor(volume);
    final bgColor = _getVolumeBgColor(volume);
    final totalQuestions =
        tests.fold<int>(0, (sum, t) => sum + t.totalQuestions);

    int completedCount = 0;
    for (final t in tests) {
      if (_resultsMap.containsKey(t.id)) {
        completedCount++;
      }
    }

    return StitchBentoCard(
      icon: Icons.menu_book_outlined,
      title: 'Cambridge IELTS $volume',
      description: '${tests.length} bài test • $totalQuestions câu hỏi',
      status: completedCount > 0
          ? 'Đã làm $completedCount/${tests.length} bài'
          : null,
      iconBackgroundColor: bgColor,
      iconColor: color,
      showArrow: true,
      onTap: () async {
        await Navigator.push(
            context,
            MaterialPageRoute(
                builder: (context) =>
                    CambridgeReadingTestsScreen(volume: volume, tests: tests)));
        if (mounted) await _loadResults();
      },
    );
  }

  // Card hiển thị bài test khi tìm kiếm
  Widget _buildTestCard(ReadingTest test, ReadingTestResult? result) {
    final bool isCompleted = result != null;

    return StitchBentoCard(
      icon: Icons.article_outlined,
      title: test.title,
      description: [
        '${test.bookSeries} · ${test.bandTarget}',
        for (final passage in test.passages)
          'Part ${passage.partNumber}: ${passage.title}',
        '${test.totalQuestions} câu · ${test.durationMinutes} phút',
      ].join('\n'),
      iconBackgroundColor: AppTheme.tintPurpleBg,
      iconColor: AppTheme.tintPurpleText,
      status: isCompleted
          ? 'Band ${result.bandScore.toStringAsFixed(1)} · Làm lại'
          : 'Làm bài ngay',
      showArrow: true,
      onTap: () async {
        await context.push('/reading/practice', extra: {'test': test});
        if (mounted) await _loadResults();
      },
    );
  }
}
