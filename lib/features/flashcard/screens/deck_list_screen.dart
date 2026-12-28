import '../../../core/widgets/custom_loading.dart';
import '../../../core/storage/user_scope.dart';
import '../../../shared/responsive/responsive_builder.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/custom_button.dart';
import '../../../models/edu_word.dart';
import '../../../models/user_deck_progress.dart';
import '../../../services/eduwords_service.dart';
import '../../../services/flashcard_progress_service.dart';
import '../../../services/tts_service.dart';
import '../widgets/vocabulary_audio_feedback.dart';
import '../widgets/personal_word_picker.dart';

class DeckListScreen extends StatefulWidget {
  const DeckListScreen({super.key});

  @override
  State<DeckListScreen> createState() => _DeckListScreenState();
}

class _DeckListScreenState extends State<DeckListScreen> {
  final EduwordsService _eduwordsService = EduwordsService();
  final FlashcardProgressService _progressService = FlashcardProgressService();
  final TtsService _ttsService = TtsService();
  final _wordPlaybackOwner = Object();
  final _audioLease = UserScope.instance.capture();

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _isLoading = true;

  // Filter States: 'all' (Tất cả), 'decks' (Bộ thẻ), 'words' (Từ vựng)
  String _filterType = 'all';
  String?
      _selectedLevelFilter; // null / 'ALL', 'PERSONAL', 'A1', 'A2', 'B1', 'B2', 'C1', 'C2'
  String?
      _selectedStatusFilter; // null / 'ALL', 'IN_PROGRESS', 'COMPLETED', 'NOT_STARTED'

  Map<String, List<EduWord>> _groupedWords = {};
  Map<String, Set<int>> _masteredWordsMap = {};
  Map<String, UserDeckProgress> _deckProgressMap = {};
  Set<int> _favoriteWordIds = {};
  final Set<String> _savedSourceKeys = {};
  bool _wordPickerOpen = false;

  bool _isWordSaved(EduWord word) => word.level.toUpperCase() == 'PERSONAL' ||
      _favoriteWordIds.contains(word.id) ||
      _savedSourceKeys.contains(FlashcardProgressService.savedSourceWordKey(word));

  List<Map<String, dynamic>> get _levelDecksConfig => [
        {
          'level': 'PERSONAL',
          'levelLabel': 'Bộ thẻ Cá Nhân',
          'title': 'Bộ từ của bản thân',
          'badgeColor': AppTheme.tintPurpleBg,
          'badgeTextColor': AppTheme.tintPurpleText,
        },
        {
          'level': 'A1',
          'levelLabel': 'A1 - Cơ bản',
          'title': 'Từ vựng Cấp A1 - Sơ Cấp',
          'badgeColor': AppTheme.tintGreenBg,
          'badgeTextColor': AppTheme.tintGreenText,
        },
        {
          'level': 'A2',
          'levelLabel': 'A2 - Sơ cấp',
          'title': 'Từ vựng Cấp A2 - Sơ Trung Cấp',
          'badgeColor': AppTheme.tintIndigoBg,
          'badgeTextColor': AppTheme.tintIndigoText,
        },
        {
          'level': 'B1',
          'levelLabel': 'B1 - Trung cấp',
          'title': 'Từ vựng Cấp B1 - Trung Cấp',
          'badgeColor': AppColors.of(context).primaryContainer,
          'badgeTextColor': AppColors.of(context).primary,
        },
        {
          'level': 'B2',
          'levelLabel': 'B2 - Trung cao cấp',
          'title': 'Từ vựng Cấp B2 - Trung Cao Cấp',
          'badgeColor': AppTheme.tintAmberBg,
          'badgeTextColor': AppTheme.tintAmberText,
        },
        {
          'level': 'C1',
          'levelLabel': 'C1 - Cao cấp',
          'title': 'Từ vựng Cấp C1 - Cao Cấp',
          'badgeColor': AppTheme.tintPurpleBg,
          'badgeTextColor': AppTheme.tintPurpleText,
        },
        {
          'level': 'C2',
          'levelLabel': 'C2 - Tinh hoa',
          'title': 'Từ vựng Cấp C2 - Thành Thạo',
          'badgeColor': AppTheme.tintGreenBg,
          'badgeTextColor': AppTheme.tintGreenText,
        },
      ];

  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_audioOwnerChanged);
    _ttsService.init();
    _loadRealtimeData();
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_audioOwnerChanged);
    _ttsService.stopOwned(_wordPlaybackOwner);
    _searchController.dispose();
    super.dispose();
  }

  void _audioOwnerChanged() {
    if (mounted && !_audioLease.isCurrent) {
      _ttsService.stopOwned(_wordPlaybackOwner);
      setState(() {
        _favoriteWordIds.clear();
        _savedSourceKeys.clear();
        _groupedWords.clear();
        _deckProgressMap.clear();
        _masteredWordsMap.clear();
        _isLoading = false;
      });
    }
  }

  void _playWord(EduWord word) {
    bool current() => mounted && _audioLease.isCurrent;
    if (!current()) return;
    playVocabularyWord(context, _ttsService, word.title,
        owner: _wordPlaybackOwner, isCurrent: current);
  }

  Future<void> _loadRealtimeData() async {
    setState(() => _isLoading = true);
    final groupedData = await _eduwordsService.fetchWordsByLevel();
    final progressMap = await _progressService.getAllDeckProgress();
    final favoriteIds = await _progressService.getFavoriteWordIds();
    Set<String> savedKeys = {};
    try {
      savedKeys = await _progressService.getSavedSourceWordKeys();
    } catch (_) {
      // Keep source vocabulary available when private saved data cannot load.
    }

    final Map<String, Set<int>> masteredMap = {};

    for (final key in groupedData.keys) {
      final masteredSet = await _progressService.getMasteredWordIds(key);
      masteredMap[key] = masteredSet;
    }

    if (mounted && _audioLease.isCurrent) {
      setState(() {
        _groupedWords = groupedData;
        _masteredWordsMap = masteredMap;
        _deckProgressMap = progressMap;
        _favoriteWordIds = favoriteIds;
        _savedSourceKeys
          ..clear()
          ..addAll(savedKeys);
        _isLoading = false;
      });
    }
  }

  Future<void> _saveWord(EduWord word, {BuildContext? sourceContext}) async {
    if (!mounted || !_audioLease.isCurrent || _wordPickerOpen) return;
    _wordPickerOpen = true;
    try {
      final result = await showPersonalWordPicker(
        sourceContext ?? context,
        word: word,
        lease: _audioLease,
        service: _progressService,
      );
      if (!mounted || !_audioLease.isCurrent || result == null) return;
      setState(() => _savedSourceKeys.add(
          FlashcardProgressService.savedSourceWordKey(word)));
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(result.alreadySaved
            ? 'Từ đã có trong bộ thẻ ${result.deckName}.'
            : 'Đã lưu vào bộ thẻ ${result.deckName}.'),
      ));
    } finally {
      _wordPickerOpen = false;
    }
  }

  // --- Filtering Decks & Words By Keyword ---
  static String _normalizeText(String text) {
    var str = text.toLowerCase().trim();
    const withDia =
        'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
    const withoutDia =
        'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
    for (int i = 0; i < withDia.length; i++) {
      str = str.replaceAll(withDia[i], withoutDia[i]);
    }
    return str;
  }

  List<Map<String, dynamic>> _getFilteredDecks() {
    List<Map<String, dynamic>> list = _levelDecksConfig;

    // Lọc theo cấp độ
    if (_selectedLevelFilter != null && _selectedLevelFilter != 'ALL') {
      list = list
          .where((d) =>
              (d['level'] as String).toUpperCase() == _selectedLevelFilter)
          .toList();
    }

    // Lọc theo trạng thái
    if (_selectedStatusFilter != null && _selectedStatusFilter != 'ALL') {
      list = list.where((d) {
        final lvl = (d['level'] as String).toUpperCase();
        final progress = _deckProgressMap[lvl];
        final isCompleted = progress?.isCompleted ?? false;
        final isInProgress = progress != null &&
            progress.status == DeckStatus.inProgress &&
            !isCompleted;
        if (_selectedStatusFilter == 'COMPLETED') return isCompleted;
        if (_selectedStatusFilter == 'IN_PROGRESS') return isInProgress;
        if (_selectedStatusFilter == 'NOT_STARTED') {
          return !isCompleted && !isInProgress;
        }
        return true;
      }).toList();
    }

    if (_searchQuery.trim().isEmpty) return list;
    final rawQ = _searchQuery.trim().toLowerCase();
    final normQ = _normalizeText(rawQ);
    return list.where((deck) {
      final title = (deck['title'] as String).toLowerCase();
      final titleNorm = _normalizeText(deck['title'] as String);
      final level = (deck['level'] as String).toLowerCase();
      final label = (deck['levelLabel'] as String).toLowerCase();
      final labelNorm = _normalizeText(deck['levelLabel'] as String);
      return title.contains(rawQ) ||
          titleNorm.contains(normQ) ||
          level.contains(rawQ) ||
          label.contains(rawQ) ||
          labelNorm.contains(normQ);
    }).toList();
  }

  List<EduWord> _getFilteredWords() {
    final List<EduWord> allWords = [];
    _groupedWords.forEach((levelKey, words) {
      if (levelKey == 'IELTS' || levelKey == 'SAMPLE_LIBRARY') return;
      if (_selectedLevelFilter == null ||
          _selectedLevelFilter == 'ALL' ||
          _selectedLevelFilter == levelKey.toUpperCase()) {
        allWords.addAll(words);
      }
    });

    final rawQuery = _searchQuery.trim().toLowerCase();
    if (rawQuery.isEmpty) {
      return allWords;
    }

    final normalizedQuery = _normalizeText(rawQuery);
    final queryTokens = normalizedQuery
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();

    // Map each word with its keyword relevance score (điểm càng thấp ưu tiên càng cao)
    final List<MapEntry<EduWord, int>> scoredWords = [];

    for (final w in allWords) {
      final titleLower = w.title.toLowerCase().trim();
      final titleNorm = _normalizeText(w.title);
      final viLower = w.viword.toLowerCase().trim();
      final viNorm = _normalizeText(w.viword);

      // Chỉ tìm theo KEYWORD: từ tiếng Anh (title) hoặc nghĩa tiếng Việt (viword)
      final bool matchesTitle =
          titleLower.contains(rawQuery) || titleNorm.contains(normalizedQuery);
      final bool matchesVi =
          viLower.contains(rawQuery) || viNorm.contains(normalizedQuery);

      // Khớp đa từ khóa (nếu gõ nhiều từ)
      bool allTokensMatch = queryTokens.isNotEmpty;
      for (final token in queryTokens) {
        final inTitle = titleLower.contains(token) || titleNorm.contains(token);
        final inVi = viLower.contains(token) || viNorm.contains(token);
        if (!inTitle && !inVi) {
          allTokensMatch = false;
          break;
        }
      }

      if (matchesTitle ||
          matchesVi ||
          (queryTokens.length > 1 && allTokensMatch)) {
        // Xếp hạng độ liên quan của từ khóa
        int score = 100;

        if (titleLower == rawQuery || titleNorm == normalizedQuery) {
          score = 1; // 1. Khớp chính xác từ tiếng Anh
        } else if (titleLower.startsWith(rawQuery) ||
            titleNorm.startsWith(normalizedQuery)) {
          score = 2; // 2. Bắt đầu bằng từ khóa (ví dụ "y" -> "Year", "Young")
        } else if (titleLower
                .split(RegExp(r'\s+'))
                .any((part) => part.startsWith(rawQuery)) ||
            titleNorm
                .split(RegExp(r'\s+'))
                .any((part) => part.startsWith(normalizedQuery))) {
          score = 3; // 3. Từ con trong cụm từ tiếng Anh bắt đầu bằng từ khóa
        } else if (viLower == rawQuery || viNorm == normalizedQuery) {
          score = 4; // 4. Khớp chính xác nghĩa tiếng Việt
        } else if (viLower.startsWith(rawQuery) ||
            viNorm.startsWith(normalizedQuery)) {
          score =
              5; // 5. Nghĩa tiếng Việt bắt đầu bằng từ khóa (ví dụ "tre" -> "Trẻ, trẻ tuổi")
        } else if (viLower
                .split(RegExp(r'[,;\s]+'))
                .any((part) => part.trim().startsWith(rawQuery)) ||
            viNorm
                .split(RegExp(r'[,;\s]+'))
                .any((part) => part.trim().startsWith(normalizedQuery))) {
          score = 6; // 6. Từ con trong nghĩa tiếng Việt bắt đầu bằng từ khóa
        } else if (matchesTitle) {
          score = 7; // 7. Chứa từ khóa trong từ tiếng Anh
        } else {
          score = 8; // 8. Chứa từ khóa trong nghĩa tiếng Việt
        }

        scoredWords.add(MapEntry(w, score));
      }
    }

    // Sắp xếp theo mức độ ưu tiên từ khóa, sau đó theo bảng chữ cái
    scoredWords.sort((a, b) {
      final cmp = a.value.compareTo(b.value);
      if (cmp != 0) return cmp;
      return a.key.title.toLowerCase().compareTo(b.key.title.toLowerCase());
    });

    return scoredWords.map((e) => e.key).toList();
  }

  Map<String, Color> _getLevelBadgeColors(String level) {
    switch (level.toUpperCase()) {
      case 'PERSONAL':
        return {'bg': AppTheme.tintPurpleBg, 'text': AppTheme.tintPurpleText};
      case 'A1':
        return {'bg': AppTheme.tintGreenBg, 'text': AppTheme.tintGreenText};
      case 'A2':
        return {'bg': AppTheme.tintIndigoBg, 'text': AppTheme.tintIndigoText};
      case 'B1':
        return {
          'bg': AppColors.of(context).primaryContainer,
          'text': AppColors.of(context).primary
        };
      case 'B2':
        return {'bg': AppTheme.tintAmberBg, 'text': AppTheme.tintAmberText};
      case 'C1':
        return {'bg': AppTheme.tintPurpleBg, 'text': AppTheme.tintPurpleText};
      case 'C2':
        return {'bg': AppTheme.tintGreenBg, 'text': AppTheme.tintGreenText};
      default:
        return {
          'bg': AppTheme.tintIndigoBg,
          'text': AppColors.of(context).primary
        };
    }
  }

  String _getStatusLabel(String status) {
    switch (status) {
      case 'IN_PROGRESS':
        return 'Đang học';
      case 'COMPLETED':
        return 'Đã hoàn thành';
      case 'NOT_STARTED':
        return 'Chưa học';
      default:
        return status;
    }
  }

  Future<void> _navigateToCreateCard() async {
    final res = await context.push<bool>('/personal-decks');
    if (res == true) {
      _loadRealtimeData();
    }
  }

  Future<void> _handleDeckTap(
      String level, String title, int totalCards) async {
    final upperKey = level.toUpperCase();

    // 0. PERSONAL DECK: Open Personal Decks management screen
    if (upperKey == 'PERSONAL') {
      final res = await context.push<bool>('/personal-decks');
      if (res == true) {
        _loadRealtimeData();
      }
      return;
    }

    final progress = _deckProgressMap[upperKey];

    // 1. DECK COMPLETED: Open DeckDetailScreen
    if (progress != null && progress.isCompleted) {
      await context.push(
        '/deck-detail',
        extra: {
          'deckId': upperKey,
          'deckTitle': title,
        },
      );
      _loadRealtimeData();
      return;
    }

    // 2. DECK IN PROGRESS: Prompt user to resume or restart
    if (progress != null &&
        progress.status == DeckStatus.inProgress &&
        progress.lastStudiedIndex > 0) {
      final resumeIndex = progress.lastStudiedIndex;
      final cardNumber = resumeIndex + 1;

      final choice = await showModalBottomSheet<String>(
        context: context,
        backgroundColor: AppColors.of(context).surfaceContainerLowest,
        shape: const RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(AppRadius.hero)),
        ),
        builder: (ctx) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.of(context)
                            .outlineVariant
                            .withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpace.s16),
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppColors.of(context).onSurface,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Bạn đang học dở bộ thẻ này ($cardNumber/$totalCards thẻ). Bạn muốn tiếp tục hay học lại từ đầu?',
                    style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                          color: AppColors.of(context).onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: AppSpace.s20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () => Navigator.pop(ctx, 'resume'),
                      icon: Icon(Icons.play_arrow_rounded,
                          color: AppColors.of(context).surface),
                      label: Text('Tiếp tục học (Từ thẻ $cardNumber)'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.of(context).primary,
                        foregroundColor: AppColors.of(context).surface,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.button)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.pop(ctx, 'restart'),
                      icon: Icon(Icons.refresh_rounded,
                          color: AppColors.of(context).onSurface),
                      label: const Text('Học lại từ thẻ đầu tiên'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.of(context).onSurface,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        side: BorderSide(
                            color: AppColors.of(context).outlineVariant),
                        shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.button)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );

      if (!mounted) return;
      if (choice == 'resume') {
        await context.push(
          '/flashcard-review',
          extra: {
            'level': upperKey,
            'levelTitle': title,
            'mode': 'study',
            'startIndex': resumeIndex,
          },
        );
        _loadRealtimeData();
      } else if (choice == 'restart') {
        await context.push(
          '/flashcard-review',
          extra: {
            'level': upperKey,
            'levelTitle': title,
            'mode': 'study',
            'startIndex': 0,
          },
        );
        _loadRealtimeData();
      }
      return;
    }

    // 3. NOT STARTED: Normal study from card 0
    if (!mounted) return;
    await context.push(
      '/flashcard-review',
      extra: {
        'level': upperKey,
        'levelTitle': title,
        'mode': 'study',
        'startIndex': 0,
      },
    );
    _loadRealtimeData();
  }

  // --- Filter Bottom Sheet Modal ---
  void _showFilterBottomSheet() {
    String tempFilterType = _filterType;
    String? tempLevel = _selectedLevelFilter ?? 'ALL';
    String? tempStatus = _selectedStatusFilter ?? 'ALL';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            return Container(
              decoration: BoxDecoration(
                color: AppColors.of(context).surface,
                borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(AppRadius.hero)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                    child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Handle Bar
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.of(context).outlineVariant,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.s16),

                    // Header Row
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                            child: Text('Bộ lọc tìm kiếm',
                                style: Theme.of(context).textTheme.titleLarge)),
                        IconButton(
                          icon: Icon(Icons.close_rounded,
                              size: AppDimensions.iconSmall,
                              color: AppColors.of(context).onSurfaceVariant),
                          onPressed: () => Navigator.pop(ctx),
                          padding: EdgeInsets.zero,
                          constraints:
                              const BoxConstraints(minWidth: 48, minHeight: 48),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // 1. Phân loại nội dung
                    Text(
                      'HIỂN THỊ NỘI DUNG',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.of(context).onSurfaceVariant,
                            letterSpacing: 0.8,
                          ),
                    ),
                    const SizedBox(height: AppSpace.s8),
                    Wrap(
                      spacing: 8,
                      children: [
                        _buildFilterOptionChip(
                          label: 'Tất cả',
                          icon: Icons.grid_view_rounded,
                          isSelected: tempFilterType == 'all',
                          onTap: () =>
                              setModalState(() => tempFilterType = 'all'),
                        ),
                        _buildFilterOptionChip(
                          label: 'Bộ thẻ',
                          icon: Icons.collections_bookmark_rounded,
                          isSelected: tempFilterType == 'decks',
                          onTap: () =>
                              setModalState(() => tempFilterType = 'decks'),
                        ),
                        _buildFilterOptionChip(
                          label: 'Từ vựng',
                          icon: Icons.translate_rounded,
                          isSelected: tempFilterType == 'words',
                          onTap: () =>
                              setModalState(() => tempFilterType = 'words'),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.s16),

                    // 2. Cấp độ / Bộ thẻ
                    Text(
                      'CẤP ĐỘ / BỘ THẺ',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.of(context).onSurfaceVariant,
                            letterSpacing: 0.8,
                          ),
                    ),
                    const SizedBox(height: AppSpace.s8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _buildFilterOptionChip(
                          label: 'Tất cả cấp độ',
                          isSelected: tempLevel == 'ALL',
                          onTap: () => setModalState(() => tempLevel = 'ALL'),
                        ),
                        _buildFilterOptionChip(
                          label: 'Cá nhân',
                          isSelected: tempLevel == 'PERSONAL',
                          onTap: () =>
                              setModalState(() => tempLevel = 'PERSONAL'),
                        ),
                        ...['A1', 'A2', 'B1', 'B2', 'C1', 'C2'].map((lvl) {
                          return _buildFilterOptionChip(
                            label: lvl,
                            isSelected: tempLevel == lvl,
                            onTap: () => setModalState(() => tempLevel = lvl),
                          );
                        }),
                      ],
                    ),
                    const SizedBox(height: AppSpace.s16),

                    // 3. Trạng thái học
                    Text(
                      'TRẠNG THÁI TIẾN ĐỘ',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.of(context).onSurfaceVariant,
                            letterSpacing: 0.8,
                          ),
                    ),
                    const SizedBox(height: AppSpace.s8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _buildFilterOptionChip(
                          label: 'Tất cả trạng thái',
                          isSelected: tempStatus == 'ALL',
                          onTap: () => setModalState(() => tempStatus = 'ALL'),
                        ),
                        _buildFilterOptionChip(
                          label: 'Đang học',
                          isSelected: tempStatus == 'IN_PROGRESS',
                          onTap: () =>
                              setModalState(() => tempStatus = 'IN_PROGRESS'),
                        ),
                        _buildFilterOptionChip(
                          label: 'Đã hoàn thành',
                          isSelected: tempStatus == 'COMPLETED',
                          onTap: () =>
                              setModalState(() => tempStatus = 'COMPLETED'),
                        ),
                        _buildFilterOptionChip(
                          label: 'Chưa học',
                          isSelected: tempStatus == 'NOT_STARTED',
                          onTap: () =>
                              setModalState(() => tempStatus = 'NOT_STARTED'),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.s24),

                    // Action buttons: Đặt lại & Áp dụng
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () {
                              setModalState(() {
                                tempFilterType = 'all';
                                tempLevel = 'ALL';
                                tempStatus = 'ALL';
                              });
                            },
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.of(context).onSurface,
                              side: BorderSide(
                                  color: AppColors.of(context).outlineVariant),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.button)),
                            ),
                            child: Text('Đặt lại',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall!
                                    .copyWith(fontWeight: FontWeight.bold)),
                          ),
                        ),
                        const SizedBox(width: AppSpace.s12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () {
                              setState(() {
                                _filterType = tempFilterType;
                                _selectedLevelFilter =
                                    tempLevel == 'ALL' ? null : tempLevel;
                                _selectedStatusFilter =
                                    tempStatus == 'ALL' ? null : tempStatus;
                              });
                              Navigator.pop(ctx);
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.of(context).primary,
                              foregroundColor: AppColors.of(context).surface,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.button)),
                            ),
                            child: Text('Áp dụng',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall!
                                    .copyWith(fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ],
                    ),
                  ],
                )),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildFilterOptionChip({
    required String label,
    IconData? icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.input),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.of(context).primaryContainer
              : AppColors.backgroundOf(context),
          borderRadius: BorderRadius.circular(AppRadius.input),
          border: Border.all(
            color: isSelected
                ? AppColors.of(context).primary
                : AppColors.of(context).outlineVariant,
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: AppDimensions.iconExtraSmall,
                color: isSelected
                    ? AppColors.of(context).primary
                    : AppColors.of(context).onSurfaceVariant,
              ),
              const SizedBox(width: 6),
            ],
            Flexible(
                child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    color: isSelected
                        ? AppColors.of(context).primary
                        : AppColors.of(context).onSurface,
                  ),
            )),
          ],
        ),
      ),
    );
  }

  // --- Word Detail Modal ---
  void _showWordDetailModal(EduWord word) {
    final badgeColors = _getLevelBadgeColors(word.level);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            final isCurrentFav = _isWordSaved(word);
            return Container(
              decoration: BoxDecoration(
                color: AppColors.of(context).surface,
                borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(AppRadius.hero)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Handle Bar
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.of(context).outlineVariant,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Header Row
                    Wrap(
                      runSpacing: AppSpace.s8,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: badgeColors['bg'],
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'CẤP ${word.level.toUpperCase()}',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                  color: badgeColors['text'],
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                        ),
                        if (word.formattedPartOfSpeech.isNotEmpty) ...[
                          const SizedBox(width: AppSpace.s8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.of(context).primaryContainer,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              word.formattedPartOfSpeech,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium!
                                  .copyWith(
                                    color: AppColors.of(context).primary,
                                    fontWeight: FontWeight.bold,
                                    fontStyle: FontStyle.italic,
                                  ),
                            ),
                          ),
                        ],
                        IconButton(
                          icon: Icon(
                            isCurrentFav
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            color: isCurrentFav
                                ? AppTheme.brandAccent
                                : AppColors.of(context).onSurfaceVariant,
                            size: AppDimensions.iconMedium,
                          ),
                          tooltip: 'Lưu vào bộ thẻ',
                          onPressed: () async {
                            await _saveWord(word, sourceContext: modalContext);
                            if (modalContext.mounted && _audioLease.isCurrent) {
                              setModalState(() {});
                            }
                          },
                        ),
                        IconButton(
                          icon: Icon(Icons.close_rounded,
                              size: AppDimensions.iconSmall,
                              color: AppColors.of(context).onSurfaceVariant),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.s12),

                    // Word Title & Audio
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                word.title,
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineMedium!
                                    .copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.of(context).onSurface,
                                    ),
                              ),
                              if (word.transcription.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  word.formattedTranscription,
                                  style: AppTheme.ipaStyle(
                                    context: context,
                                    fontSize: 14.5,
                                    color:
                                        AppColors.of(context).onSurfaceVariant,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: _audioLease.isCurrent ? () => _playWord(word) : null,
                          icon: const Icon(Icons.volume_up_rounded,
                              size: AppDimensions.iconSmall),
                          label: const Text('Phát âm'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor:
                                AppColors.of(context).primaryContainer,
                            foregroundColor: AppColors.of(context).primary,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.button)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.s16),
                    Divider(
                        color: AppColors.of(context).outlineVariant, height: 1),
                    const SizedBox(height: 14),

                    // Meaning
                    Text(
                      word.viword.isNotEmpty
                          ? 'NGHĨA TIẾNG VIỆT'
                          : 'GIẢI NGHĨA TIẾNG ANH',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.of(context).onSurfaceVariant,
                            letterSpacing: 0.8,
                          ),
                    ),
                    const SizedBox(height: AppSpace.s4),
                    Text(
                      word.displayMeaning,
                      style: Theme.of(context).textTheme.titleLarge!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.of(context).primary,
                          ),
                    ),
                    const SizedBox(height: 14),

                    // Definition
                    if ((word.viword.isNotEmpty &&
                            word.description.isNotEmpty) ||
                        word.videscription.isNotEmpty) ...[
                      Text(
                        'GIẢI NGHĨA',
                        style:
                            Theme.of(context).textTheme.labelMedium!.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.of(context).onSurfaceVariant,
                                  letterSpacing: 0.8,
                                ),
                      ),
                      const SizedBox(height: AppSpace.s4),
                      if (word.viword.isNotEmpty && word.description.isNotEmpty)
                        Text(
                          word.description,
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium!
                              .copyWith(
                                  color: AppColors.of(context).onSurface,
                                  height: 1.35),
                        ),
                      if (word.videscription.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          word.videscription,
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium!
                              .copyWith(
                                  color: AppColors.of(context).onSurfaceVariant,
                                  height: 1.35),
                        ),
                      ],
                      const SizedBox(height: 14),
                    ],

                    // Example
                    if (word.example.isNotEmpty) ...[
                      Text(
                        'VÍ DỤ CÂU',
                        style:
                            Theme.of(context).textTheme.labelMedium!.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.of(context).onSurfaceVariant,
                                  letterSpacing: 0.8,
                                ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.backgroundOf(context),
                          borderRadius: BorderRadius.circular(AppRadius.input),
                          border: Border.all(
                              color: AppColors.of(context).outlineVariant),
                        ),
                        child: Text(
                          word.example,
                          style:
                              Theme.of(context).textTheme.bodyMedium!.copyWith(
                                    fontStyle: FontStyle.italic,
                                    color: AppColors.of(context).onSurface,
                                    height: 1.4,
                                  ),
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],

                    // Action Button: Học bộ thẻ này
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          Navigator.pop(ctx);
                          if ((word.level.toUpperCase() == 'IELTS' ||
                                  word.customDeckId == 'SAMPLE_LIBRARY') &&
                              word.customDeckId != null) {
                            final deckId = word.customDeckId!;
                            final group = deckId == 'SAMPLE_LIBRARY'
                                ? 'SAMPLE_LIBRARY'
                                : 'IELTS';
                            final words = (_groupedWords[group] ?? [])
                                .where((item) => item.customDeckId == deckId)
                                .toList();
                            if (words.isEmpty) return;
                            final progress =
                                await _progressService.getDeckProgress(deckId);
                            if (!mounted) return;
                            await context.push('/flashcard-review', extra: {
                              'level': deckId,
                              'levelTitle': deckId == 'SAMPLE_LIBRARY'
                                  ? 'Thư viện cộng đồng'
                                  : 'Từ vựng IELTS',
                              'mode': 'study',
                              'customWords': words,
                              'startIndex':
                                  progress?.status == DeckStatus.inProgress
                                      ? progress!.lastStudiedIndex
                                      : 0,
                            });
                            if (!mounted) return;
                            _loadRealtimeData();
                            return;
                          }
                          final deckConfig = _levelDecksConfig.firstWhere(
                            (d) =>
                                (d['level'] as String).toUpperCase() ==
                                word.level.toUpperCase(),
                            orElse: () => _levelDecksConfig.first,
                          );
                          final title = deckConfig['title'] as String;
                          final count =
                              _groupedWords[word.level.toUpperCase()]?.length ??
                                  0;
                          _handleDeckTap(word.level, title, count);
                        },
                        icon: Icon(Icons.school_rounded,
                            color: AppColors.of(context).surface,
                            size: AppDimensions.iconSmall),
                        label: Text(word.customDeckId == 'SAMPLE_LIBRARY'
                            ? 'Học bộ thẻ Thư viện cộng đồng'
                            : 'Học bộ thẻ ${word.level.toUpperCase()}'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.of(context).primary,
                          foregroundColor: AppColors.of(context).surface,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.button)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // --- Word Card Item Widget ---
  Widget _buildWordCard(EduWord word) {
    final isFav = _isWordSaved(word);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.of(context).outline, width: 1.5),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: () => _showWordDetailModal(word),
          child: Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 14.0, vertical: 12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Word title, Phonetic, Audio button, Favorite button
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              word.title,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium!
                                  .copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.of(context).onSurface,
                                  ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (word.formattedPartOfSpeech.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppTheme.tintIndigoBg,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                word.formattedPartOfSpeech,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium!
                                    .copyWith(
                                      fontWeight: FontWeight.w700,
                                      fontStyle: FontStyle.italic,
                                      color: AppColors.of(context).primary,
                                    ),
                              ),
                            ),
                          ],
                          if (word.transcription.isNotEmpty) ...[
                            const SizedBox(width: AppSpace.s8),
                            Flexible(
                              child: Text(
                                word.formattedTranscription,
                                style: AppTheme.ipaStyle(
                                  context: context,
                                  fontSize: 13.5,
                                  color: AppColors.of(context).onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.volume_up_rounded,
                          color: AppColors.of(context).primary,
                          size: AppDimensions.iconMedium),
                      onPressed: _audioLease.isCurrent ? () => _playWord(word) : null,
                      tooltip: 'Phát âm',
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 48, minHeight: 48),
                    ),
                    const SizedBox(width: AppSpace.s4),
                    IconButton(
                      icon: Icon(
                        isFav ? Icons.star_rounded : Icons.star_outline_rounded,
                        color: isFav
                            ? AppTheme.brandAccent
                            : AppColors.of(context).onSurfaceVariant,
                        size: AppDimensions.iconMedium,
                      ),
                      onPressed: _audioLease.isCurrent ? () => _saveWord(word) : null,
                      tooltip: 'Lưu từ này',
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 48, minHeight: 48),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.s4),

                // Vietnamese Meaning
                Text(
                  word.displayMeaning,
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.of(context).primary,
                      ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // --- Deck Card Item Widget ---
  Widget _buildDeckCard(Map<String, dynamic> deck) {
    final level = deck['level'] as String;
    final levelLabel = deck['levelLabel'] as String;
    final title = deck['title'] as String;
    final badgeColor = deck['badgeColor'] as Color;
    final badgeTextColor = deck['badgeTextColor'] as Color;

    final words = _groupedWords[level] ?? [];
    final count = words.length;

    final upperKey = level.toUpperCase();
    final progress = _deckProgressMap[upperKey];
    final isCompleted = progress?.isCompleted ?? false;
    final isInProgress = progress != null &&
        progress.status == DeckStatus.inProgress &&
        !isCompleted;

    // Progress calculation
    final double progressRatio = isCompleted
        ? 1.0
        : (isInProgress
            ? (progress.progress / 100.0).clamp(0.0, 1.0)
            : (count > 0
                ? ((_masteredWordsMap[level]?.length ?? 0) / count)
                : 0.0));
    final int percent = (progressRatio * 100).round();

    // Status badge & color
    Color statusThemeColor = badgeTextColor;
    Widget? statusBadge;
    if (level != 'PERSONAL') {
      if (isCompleted) {
        statusThemeColor = AppTheme.success;
        statusBadge = Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: AppTheme.tintGreenBg,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Wrap(
            runSpacing: AppSpace.s8,
            children: [
              const Icon(Icons.check_circle_rounded,
                  color: AppTheme.success, size: AppDimensions.iconExtraSmall),
              const SizedBox(width: AppSpace.s4),
              Text(
                'ĐÃ HOÀN THÀNH',
                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                      color: AppTheme.success,
                      fontWeight: FontWeight.bold,
                    ),
              ),
            ],
          ),
        );
      } else if (isInProgress) {
        statusThemeColor = AppTheme.brandAccent;
        statusBadge = Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: AppTheme.brandAccentLight,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            'ĐANG HỌC',
            style: Theme.of(context).textTheme.labelMedium!.copyWith(
                  color: AppTheme.tintAmberText,
                  fontWeight: FontWeight.bold,
                ),
          ),
        );
      } else {
        statusBadge = Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.backgroundOf(context),
            borderRadius: BorderRadius.circular(4),
            border:
                Border.all(color: AppColors.of(context).outline, width: 1.5),
          ),
          child: Text(
            'CHƯA HỌC',
            style: Theme.of(context).textTheme.labelMedium!.copyWith(
                  color: AppColors.of(context).onSurfaceVariant,
                  fontWeight: FontWeight.bold,
                ),
          ),
        );
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: isCompleted
              ? AppTheme.success.withValues(alpha: 0.4)
              : AppColors.of(context).outlineVariant,
          width: 1.0,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: () => _handleDeckTap(level, title, count),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Badges Row
                Wrap(
                  spacing: AppSpace.s8,
                  runSpacing: AppSpace.s8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: badgeColor,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        levelLabel,
                        style:
                            Theme.of(context).textTheme.labelMedium!.copyWith(
                                  color: badgeTextColor,
                                  fontWeight: FontWeight.bold,
                                ),
                      ),
                    ),
                    if (statusBadge != null) ...[
                      const SizedBox(width: AppSpace.s8),
                      statusBadge,
                    ],
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      color: AppColors.of(context).onSurfaceVariant,
                      size: AppDimensions.iconExtraSmall,
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Title
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).onSurface,
                      ),
                ),
                const SizedBox(height: AppSpace.s4),

                // Subtitle
                Text(
                  level == 'PERSONAL'
                      ? '$count thẻ'
                      : (isCompleted
                          ? '$count thẻ • Đã hoàn thành 100%'
                          : (isInProgress
                              ? '$count thẻ • Đã học ${progress.completedCards}/$count'
                              : '$count thẻ')),
                  style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                        color: AppColors.of(context).onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: AppSpace.s12),

                // If PERSONAL: Show "Thêm từ của bạn" button
                if (level == 'PERSONAL') ...[
                  CustomButton(
                      label: 'Thêm từ của bạn',
                      secondary: true,
                      icon: Icons.add_circle_outline_rounded,
                      onPressed: _navigateToCreateCard),
                ] else ...[
                  // Progress Row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Tiến độ',
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                              color: AppColors.of(context).onSurfaceVariant,
                            ),
                      ),
                      Text(
                        '$percent%',
                        style:
                            Theme.of(context).textTheme.labelMedium!.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: statusThemeColor,
                                ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // Progress Bar
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: progressRatio,
                      minHeight: 5,
                      backgroundColor: AppColors.of(context).outlineVariant,
                      valueColor:
                          AlwaysStoppedAnimation<Color>(statusThemeColor),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRemovableFilterChip({
    required String label,
    required VoidCallback onRemove,
  }) {
    return Container(
      padding: const EdgeInsets.only(left: 10, right: 4, top: 4, bottom: 4),
      decoration: BoxDecoration(
        color: AppColors.of(context).primaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.input),
        border: Border.all(
            color: AppColors.of(context).primary.withValues(alpha: 0.25)),
      ),
      child: Wrap(
        runSpacing: AppSpace.s8,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium!.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppColors.of(context).primary,
                ),
          ),
          const SizedBox(width: AppSpace.s4),
          InkWell(
            onTap: onRemove,
            borderRadius: BorderRadius.circular(AppRadius.card),
            child: Padding(
              padding: const EdgeInsets.all(2.0),
              child: Icon(Icons.close_rounded,
                  size: AppDimensions.iconExtraSmall,
                  color: AppColors.of(context).primary),
            ),
          ),
        ],
      ),
    );
  }

  // --- Views for Different Filter Modes ---
  Widget _buildDecksOnlyView(List<Map<String, dynamic>> decks) {
    if (decks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 48.0),
          child: Column(
            children: [
              Icon(Icons.search_off_rounded,
                  size: 48, color: AppColors.of(context).onSurfaceVariant),
              const SizedBox(height: AppSpace.s12),
              Text(
                _searchQuery.isNotEmpty
                    ? 'Không tìm thấy bộ thẻ phù hợp với "$_searchQuery"'
                    : 'Không có bộ thẻ nào phù hợp với bộ lọc đã chọn',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                      color: AppColors.of(context).onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          runSpacing: AppSpace.s8,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Text(
              'Danh sách bộ thẻ (${decks.length})',
              style: Theme.of(context).textTheme.titleSmall!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurface,
                  ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s12),
        ListView.separated(
          physics: const NeverScrollableScrollPhysics(),
          shrinkWrap: true,
          itemCount: decks.length,
          separatorBuilder: (_, __) => const SizedBox(height: 14),
          itemBuilder: (context, index) => _buildDeckCard(decks[index]),
        ),
      ],
    );
  }

  Widget _buildWordsOnlyView(List<EduWord> words) {
    if (words.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 48.0),
          child: Column(
            children: [
              Icon(Icons.search_off_rounded,
                  size: 48, color: AppColors.of(context).onSurfaceVariant),
              const SizedBox(height: AppSpace.s12),
              Text(
                _searchQuery.isNotEmpty
                    ? 'Không tìm thấy từ vựng phù hợp với "$_searchQuery"'
                    : 'Không có từ vựng nào phù hợp với bộ lọc đã chọn',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                      color: AppColors.of(context).onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          runSpacing: AppSpace.s8,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Text(
              'Danh sách từ vựng (${words.length} từ)',
              style: Theme.of(context).textTheme.titleSmall!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurface,
                  ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s12),
        ListView.separated(
          physics: const NeverScrollableScrollPhysics(),
          shrinkWrap: true,
          itemCount: words.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, index) => _buildWordCard(words[index]),
        ),
      ],
    );
  }

  Widget _buildAllContentView(
      List<Map<String, dynamic>> decks, List<EduWord> words) {
    final bool isFiltered = _searchQuery.isNotEmpty ||
        (_selectedLevelFilter != null && _selectedLevelFilter != 'ALL') ||
        (_selectedStatusFilter != null && _selectedStatusFilter != 'ALL');

    if (!isFiltered) {
      // Default initial view: All Flashcard Decks
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tất cả bộ thẻ cấp độ',
            style: Theme.of(context).textTheme.titleMedium!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.of(context).onSurface,
                ),
          ),
          const SizedBox(height: AppSpace.s12),
          ListView.separated(
            physics: const NeverScrollableScrollPhysics(),
            shrinkWrap: true,
            itemCount: decks.length,
            separatorBuilder: (_, __) => const SizedBox(height: 14),
            itemBuilder: (context, index) => _buildDeckCard(decks[index]),
          ),
        ],
      );
    }

    // Filtered view: Shows matching decks AND matching words
    if (decks.isEmpty && words.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 48.0),
          child: Column(
            children: [
              Icon(Icons.search_off_rounded,
                  size: 48, color: AppColors.of(context).onSurfaceVariant),
              const SizedBox(height: AppSpace.s12),
              Text(
                'Không tìm thấy bộ thẻ hoặc từ vựng nào phù hợp với "$_searchQuery"',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                      color: AppColors.of(context).onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Matching Decks Section
        if (decks.isNotEmpty) ...[
          Wrap(
            runSpacing: AppSpace.s8,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                'Bộ thẻ (${decks.length})',
                style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.of(context).onSurface,
                    ),
              ),
              if (_filterType == 'all')
                InkWell(
                  onTap: () => setState(() => _filterType = 'decks'),
                  child: Text(
                    'Xem chỉ bộ thẻ',
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                          fontWeight: FontWeight.w600,
                          color: AppColors.of(context).primary,
                        ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          ListView.separated(
            physics: const NeverScrollableScrollPhysics(),
            shrinkWrap: true,
            itemCount: decks.length,
            separatorBuilder: (_, __) => const SizedBox(height: AppSpace.s12),
            itemBuilder: (context, index) => _buildDeckCard(decks[index]),
          ),
          const SizedBox(height: AppSpace.s24),
        ],

        // Matching Words Section
        if (words.isNotEmpty) ...[
          Wrap(
            runSpacing: AppSpace.s8,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                'Từ vựng tìm thấy (${words.length} từ)',
                style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.of(context).onSurface,
                    ),
              ),
              if (_filterType == 'all')
                InkWell(
                  onTap: () => setState(() => _filterType = 'words'),
                  child: Text(
                    'Xem chỉ từ vựng',
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                          fontWeight: FontWeight.w600,
                          color: AppColors.of(context).primary,
                        ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          ListView.separated(
            physics: const NeverScrollableScrollPhysics(),
            shrinkWrap: true,
            itemCount: words.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) => _buildWordCard(words[index]),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_audioLease.isCurrent) {
      return const LearningPage(
        title: 'Bộ thẻ Flashcard',
        showBackButton: true,
        children: [LearningStatePanel(
          kind: LearningStateKind.error,
          message: 'Tài khoản đã thay đổi. Hãy mở lại bộ thẻ.',
        )],
      );
    }
    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppColors.backgroundOf(context),
        body: const ResponsiveContent(
            child: Center(
          child: CustomLoading(),
        )),
      );
    }

    final filteredDecks = _getFilteredDecks();
    final filteredWords = _getFilteredWords();
    final hasActiveCustomFilters =
        (_selectedLevelFilter != null && _selectedLevelFilter != 'ALL') ||
            (_selectedStatusFilter != null && _selectedStatusFilter != 'ALL') ||
            _filterType != 'all';

    return LearningPage(
      title: 'Bộ thẻ Flashcard',
      showBackButton: true,
      actions: [
        IconButton(
            onPressed: _navigateToCreateCard,
            tooltip: 'Thêm bộ thẻ',
            icon: const Icon(Icons.add))
      ],
      children: [
        // 2. Search & Filter Bar
        Row(
          children: [
            Expanded(
              child: Container(
                constraints: const BoxConstraints(minHeight: 52),
                decoration: BoxDecoration(
                  color: AppColors.of(context).surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(AppRadius.input),
                  border: Border.all(
                      color: AppColors.of(context).outline, width: 1.5),
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: (val) => setState(() => _searchQuery = val),
                  style: Theme.of(context).textTheme.bodyMedium!,
                  decoration: InputDecoration(
                    hintText: _filterType == 'words'
                        ? 'Tìm từ vựng tiếng Anh, nghĩa tiếng Việt...'
                        : (_filterType == 'decks'
                            ? 'Tìm bộ thẻ theo tên, cấp độ...'
                            : 'Tìm kiếm từ vựng, bộ thẻ...'),
                    hintStyle: Theme.of(context).textTheme.bodyMedium!.copyWith(
                          color: AppColors.of(context).onSurfaceVariant,
                        ),
                    prefixIcon: Icon(Icons.search,
                        color: AppColors.of(context).onSurfaceVariant,
                        size: AppDimensions.iconSmall),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: Icon(Icons.clear_rounded,
                                color: AppColors.of(context).onSurfaceVariant,
                                size: AppDimensions.iconSmall),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),

            // Filter Tune Button
            Container(
              width: 52,
              constraints: const BoxConstraints(minHeight: 52),
              decoration: BoxDecoration(
                color: hasActiveCustomFilters
                    ? AppColors.of(context).primaryContainer
                    : AppColors.of(context).surfaceContainerLowest,
                borderRadius: BorderRadius.circular(AppRadius.input),
                border: Border.all(
                  color: hasActiveCustomFilters
                      ? AppColors.of(context).primary
                      : AppColors.of(context).outlineVariant,
                  width: hasActiveCustomFilters ? 1.5 : 1.0,
                ),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  IconButton(
                    icon: Icon(
                      Icons.tune,
                      color: hasActiveCustomFilters
                          ? AppColors.of(context).primary
                          : AppColors.of(context).onSurface,
                      size: AppDimensions.iconSmall,
                    ),
                    onPressed: _showFilterBottomSheet,
                    tooltip: 'Bộ lọc nâng cao',
                  ),
                  if (hasActiveCustomFilters)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: AppColors.of(context).primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        if (hasActiveCustomFilters) ...[
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Wrap(
              runSpacing: AppSpace.s8,
              children: [
                if (_filterType != 'all')
                  _buildRemovableFilterChip(
                    label:
                        _filterType == 'decks' ? 'Lọc: Bộ thẻ' : 'Lọc: Từ vựng',
                    onRemove: () => setState(() => _filterType = 'all'),
                  ),
                if (_selectedLevelFilter != null &&
                    _selectedLevelFilter != 'ALL') ...[
                  const SizedBox(width: 6),
                  _buildRemovableFilterChip(
                    label: 'Cấp: $_selectedLevelFilter',
                    onRemove: () => setState(() => _selectedLevelFilter = null),
                  ),
                ],
                if (_selectedStatusFilter != null &&
                    _selectedStatusFilter != 'ALL') ...[
                  const SizedBox(width: 6),
                  _buildRemovableFilterChip(
                    label: _getStatusLabel(_selectedStatusFilter!),
                    onRemove: () =>
                        setState(() => _selectedStatusFilter = null),
                  ),
                ],
                const SizedBox(width: 6),
                InkWell(
                  onTap: () => setState(() {
                    _filterType = 'all';
                    _selectedLevelFilter = null;
                    _selectedStatusFilter = null;
                  }),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: Text(
                      'Xóa lọc',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppColors.of(context).primary,
                          ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpace.s16),

        // 4. Content Area: Filtered Content
        if (_filterType == 'decks')
          _buildDecksOnlyView(filteredDecks)
        else if (_filterType == 'words')
          _buildWordsOnlyView(filteredWords)
        else
          _buildAllContentView(filteredDecks, filteredWords),

        const SizedBox(height: AppSpace.s24),
      ],
    );
  }
}
