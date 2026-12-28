import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../app/theme.dart';
import '../../../models/edu_word.dart';
import '../../../shared/widgets/learn_hub.dart';
import 'cefr_exercise_controls.dart';

/// Giao diện chế độ Luyện nghe chính tả (Listening Mode)
/// - Nghe audio chuẩn 1.0x và chậm 0.75x, ẩn từ vựng và gõ chính tả
/// - Khi kiểm tra:
///   + Đúng: Báo xanh, tự động phát âm lại, lật 3D sang mặt sau hiển thị chi tiết từ vựng và câu ví dụ.
///   + Sai: Báo đỏ, lật 3D sang mặt sau hiển thị 'Đáp án: [Từ vựng]' để người học đối chiếu.
/// - Nhấn 'Tiếp tục' để chuyển sang từ tiếp theo.
/// - Thiết kế an toàn chống tràn màn hình (Overflow-Proof) khi bàn phím ảo hiển thị.
class FlashcardListeningView extends StatefulWidget {
  final EduWord word;
  final bool cefrLayout;
  final ValueChanged<bool> onAnswer;
  final Future<String?> Function(double rate) onPlayAudio;

  const FlashcardListeningView({
    super.key,
    required this.word,
    this.cefrLayout = false,
    required this.onAnswer,
    required this.onPlayAudio,
  });

  @override
  State<FlashcardListeningView> createState() => _FlashcardListeningViewState();
}

class _FlashcardListeningViewState extends State<FlashcardListeningView>
    with TickerProviderStateMixin {
  late AnimationController _flipController;
  late Animation<double> _flipAnimation;
  late AnimationController _cursorController;
  late FocusNode _focusNode;

  final TextEditingController _textController = TextEditingController();
  bool _showMeaningHint = false;
  bool? _isCorrect;
  bool _submitted = false;
  bool _isCardFlipped = false;
  double _lastRate = 0.5;
  bool _heard = false, _playing = false, _audioFailed = false;
  int _audioRevision = 0;
  String? _audioSource;

  @override
  void initState() {
    super.initState();
    _flipController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _flipAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _flipController, curve: Curves.easeInOutCubic),
    );
    _focusNode = FocusNode();
    _cursorController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 550),
    )..repeat(reverse: true);

    _play(0.5); // Phát âm lần đầu tốc độ chuẩn 1.0x
  }

  @override
  void didUpdateWidget(covariant FlashcardListeningView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.word.id != widget.word.id) {
      _resetState();
      _play(0.5);
    }
  }

  void _resetState() {
    _flipController.reset();
    _textController.clear();
    _showMeaningHint = false;
    _isCorrect = null;
    _submitted = false;
    _isCardFlipped = false;
    _audioRevision++;
    _heard = false;
    _playing = false;
    _audioFailed = false;
    _audioSource = null;
    _focusNode.canRequestFocus = true;
    _cursorController.repeat(reverse: true);
  }

  @override
  void dispose() {
    _audioRevision++;
    _flipController.dispose();
    _cursorController.dispose();
    _focusNode.dispose();
    _textController.dispose();
    super.dispose();
  }

  void _onTapSlot() {
    if (_submitted) {
      _toggleFlip();
      return;
    }
    _textController.selection = TextSelection.fromPosition(
      TextPosition(offset: _textController.text.length),
    );
    _focusNode.requestFocus();
    SystemChannels.textInput.invokeMethod('TextInput.show');
    setState(() {});
  }

  void _checkAnswer() {
    if (_submitted || !_heard || _textController.text.trim().isEmpty) return;
    final input = _textController.text.trim().toLowerCase();
    final target = widget.word.title.trim().toLowerCase();
    final correct = input == target;

    _focusNode.canRequestFocus = false;
    _focusNode.unfocus();
    FocusManager.instance.primaryFocus?.unfocus();
    SystemChannels.textInput.invokeMethod('TextInput.hide');
    _cursorController.stop();

    setState(() {
      _isCorrect = correct;
      _submitted = true;
      _isCardFlipped = true;
    });

    _play(0.5);
    _flipController.forward();
  }

  void _toggleFlip() {
    if (!_submitted) return;
    if (_flipController.isAnimating) return;
    _focusNode.canRequestFocus = false;
    _focusNode.unfocus();
    FocusManager.instance.primaryFocus?.unfocus();
    SystemChannels.textInput.invokeMethod('TextInput.hide');
    if (_isCardFlipped) {
      _flipController.reverse();
      setState(() {
        _isCardFlipped = false;
      });
    } else {
      _flipController.forward();
      setState(() {
        _isCardFlipped = true;
      });
    }
  }

  Future<void> _play(double rate) async {
    final revision = ++_audioRevision;
    final word = widget.word.id;
    setState(() {
      _lastRate = rate;
      _playing = true;
      _audioFailed = false;
    });
    String? source;
    try {
      source = await widget.onPlayAudio(rate);
    } catch (_) {
      source = null;
    }
    if (!mounted || revision != _audioRevision || widget.word.id != word) return;
    setState(() {
      _playing = false;
      _audioFailed = source == null;
      if (source != null) {
        _heard = true;
        _audioSource = source;
      }
    });
  }

  void _onContinue() {
    widget.onAnswer(_isCorrect ?? false);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Thẻ Flashcard trung tâm với hiệu ứng lật 3D (chạm vào thẻ để lật qua lại sau khi đã nộp)
        Expanded(
          child: GestureDetector(
            key: const ValueKey('flashcard_listening_card'),
            behavior: HitTestBehavior.opaque,
            onTap: _submitted ? _toggleFlip : null,
            child: AnimatedBuilder(
              animation: _flipAnimation,
              builder: (context, child) {
                final angle = _flipAnimation.value * pi;
                final transform = Matrix4.identity()
                  ..setEntry(3, 2, 0.001)
                  ..rotateY(angle);

                return Transform(
                  transform: transform,
                  alignment: Alignment.center,
                  child: angle >= (pi / 2)
                      ? Transform(
                          transform: Matrix4.identity()..rotateY(pi),
                          alignment: Alignment.center,
                          child: _buildCardBack(context),
                        )
                      : _buildCardFront(context),
                );
              },
            ),
          ),
        ),

        const SizedBox(height: AppSpace.s12),

        // Hàng nút tương tác dưới đáy thẻ
        _buildBottomActions(),
      ],
    );
  }

  Widget _waveform(BuildContext context) => Container(
        width: widget.cefrLayout ? 56 : 72,
        height: widget.cefrLayout ? 56 : 72,
        decoration: BoxDecoration(
          color: const Color(0xFF2563EB).withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(AppRadius.button),
        ),
        child: Icon(
          Icons.graphic_eq_rounded,
          size: widget.cefrLayout ? 30 : 38,
          color: AppColors.of(context).primary,
        ),
      );

  // --- MẶT TRƯỚC (Front: Tai nghe sóng âm, nút tốc độ & Dấu gạch chân nhập chính tả) ---
  Widget _buildCardFront(BuildContext context) {
    final targetWord = widget.word.title.trim();
    final targetLen = targetWord.length;

    double slotWidth;
    double slotHeight;
    double fontSize;
    double spacing;

    if (targetLen <= 4) {
      slotWidth = 44;
      slotHeight = 52;
      fontSize = 24;
      spacing = 10;
    } else if (targetLen <= 7) {
      slotWidth = 36;
      slotHeight = 44;
      fontSize = 20;
      spacing = 8;
    } else if (targetLen <= 10) {
      slotWidth = 28;
      slotHeight = 36;
      fontSize = 17;
      spacing = 6;
    } else {
      slotWidth = 22;
      slotHeight = 30;
      fontSize = 14;
      spacing = 4;
    }

    final activeCursorIndex = _textController.text.length;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd), // 12px
        border: Border.all(color: AppColors.of(context).outline, width: 1.5),
        boxShadow: const [
          AppColors.cardShadow,
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          // Keep the CEFR header bounded at narrow/large-text widths.
          if (widget.cefrLayout)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(Icons.headphones_rounded,
                      size: AppDimensions.iconSmall,
                      color: AppColors.of(context).primary),
                  const SizedBox(width: AppSpace.s8),
                  Expanded(
                    child: Text(
                      'Luyện nghe chính tả',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.of(context).primary,
                          ),
                    ),
                  ),
                ]),
                if (_showMeaningHint) ...[
                  const SizedBox(height: AppSpace.s4),
                  Text(
                    _displayLabel(widget.word.displayMeaning),
                    style: Theme.of(context).textTheme.titleSmall!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppColors.of(context).primary,
                        ),
                  ),
                ],
              ],
            )
          else
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppTheme.radiusXs),
                ),
                child: Wrap(
                  runSpacing: AppSpace.s8,
                  children: [
                    Icon(Icons.headphones_rounded,
                        size: AppDimensions.iconExtraSmall,
                        color: AppColors.of(context).primary),
                    const SizedBox(width: AppSpace.s4),
                    Text(
                      'Luyện nghe chính tả',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.of(context).primary,
                          ),
                    ),
                  ],
                ),
              ),
              if (_showMeaningHint)
                Flexible(
                  child: Text(
                    _displayLabel(widget.word.displayMeaning),
                    style: Theme.of(context).textTheme.titleSmall!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppColors.of(context).primary,
                        ),
                  ),
                ),
            ],
          ),

          const SizedBox(height: AppSpace.s8),

          // Body: Căn giữa theo chiều dọc, cuộn an toàn chống tràn khi bàn phím mở
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // CEFR has only the two explicit playback controls.
                    // Keep the waveform as a decorative visual, not a third
                    // action. Legacy non-CEFR replay remains unchanged.
                    if (widget.cefrLayout)
                      ExcludeSemantics(child: _waveform(context))
                    else
                      InkWell(
                        onTap: () => _play(_lastRate),
                        borderRadius: BorderRadius.circular(AppRadius.button),
                        child: _waveform(context),
                      ),

                    const SizedBox(height: 14),

                    // 2 nút phát âm: Chuẩn 1.0x & Chậm 0.75x
                    Wrap(
                      runSpacing: AppSpace.s8,
                      alignment: WrapAlignment.center,
                      children: [
                        ElevatedButton.icon(
                          onPressed: () => _play(0.5), // Chuẩn 1.0x
                          icon: const Icon(Icons.volume_up_rounded,
                              size: AppDimensions.iconSmall),
                          label: Text(widget.cefrLayout ? 'Nghe' : 'Nghe 1.0x'),
                          style: widget.cefrLayout
                              ? cefrHubButtonStyle(context)
                              : ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF2563EB),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 10),
                                  shape: RoundedRectangleBorder(
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.button),
                                  ),
                                  elevation: 0,
                                ),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton.icon(
                          onPressed: () => _play(0.375), // Chậm 0.75x
                          icon: const Icon(Icons.slow_motion_video_rounded,
                              size: AppDimensions.iconSmall),
                          label: Text(widget.cefrLayout
                              ? 'Nghe chậm'
                              : 'Chậm 0.75x'),
                          style: widget.cefrLayout
                              ? cefrHubButtonStyle(context, tint: LearnHub.sky)
                              : OutlinedButton.styleFrom(
                                  foregroundColor:
                                      AppColors.of(context).primary,
                                  side: BorderSide(
                                      color: AppColors.of(context).primary),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 10),
                                  shape: RoundedRectangleBorder(
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.button),
                                  ),
                                ),
                        ),
                      ],
                    ),

                    const SizedBox(height: AppSpace.s8),
                    if (_playing)
                      const Text('Đang phát âm thanh...')
                    else if (_audioFailed)
                      const Text('Chưa phát được. Thử lại hoặc đổi nguồn trong cài đặt.')
                    else if (_audioSource != null)
                      Text(_audioSource!, style: Theme.of(context).textTheme.bodySmall),
                    if (!_heard && !_playing && !_audioFailed)
                      const Text('Nghe hết từ trước khi kiểm tra.'),
                    const SizedBox(height: AppSpace.s12),

                    // Cụm các dấu gạch chân tương ứng với số lượng ký tự trong từ
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _onTapSlot,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          // TextField ẩn để bắt sự kiện gõ từ bàn phím hệ điều hành
                          if (!_submitted)
                            Positioned(
                              width: 1,
                              height: 1,
                              child: Opacity(
                                opacity: 0.0,
                                child: TextField(
                                  controller: _textController,
                                  focusNode: _focusNode,
                                  autofocus: true,
                                  keyboardType: TextInputType.text,
                                  maxLength: targetLen,
                                  textInputAction: TextInputAction.done,
                                  enableSuggestions: false,
                                  autocorrect: false,
                                  textCapitalization: TextCapitalization.none,
                                  decoration: const InputDecoration(
                                    counterText: '',
                                    border: InputBorder.none,
                                    contentPadding: EdgeInsets.zero,
                                  ),
                                  onChanged: (val) {
                                    if (_textController.selection.baseOffset !=
                                        _textController.text.length) {
                                      _textController.selection =
                                          TextSelection.fromPosition(
                                        TextPosition(
                                            offset:
                                                _textController.text.length),
                                      );
                                    }
                                    setState(() {});
                                  },
                                  onSubmitted: (_) {
                                    if (_textController.text
                                        .trim()
                                        .isNotEmpty) {
                                      _checkAnswer();
                                    }
                                  },
                                ),
                              ),
                            ),

                          // Dãy dấu gạch chân đại diện cho từng ký tự
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: spacing,
                            runSpacing: 8,
                            children: List.generate(targetLen, (index) {
                              final text = _textController.text;
                              final isFilled = index < text.length;
                              final char = isFilled ? text[index] : '';
                              final isCurrent =
                                  !_submitted && index == activeCursorIndex;
                              final targetChar = index < targetWord.length
                                  ? targetWord[index]
                                  : '';
                              final isMatch = isFilled &&
                                  char.toLowerCase() ==
                                      targetChar.toLowerCase();

                              Color underlineColor;
                              double underlineWidth = 2.5;
                              Color textColor;

                              if (_submitted) {
                                if (isMatch) {
                                  underlineColor = LearningArea.vocabulary.foregroundFor(context);
                                  textColor = underlineColor;
                                } else {
                                  underlineColor = AppColors.of(context).error;
                                  textColor = underlineColor;
                                }
                              } else if (isCurrent) {
                                underlineColor = AppColors.of(context).primary;
                                underlineWidth = 3.0;
                                textColor = AppColors.of(context).primary;
                              } else if (isFilled) {
                                underlineColor = AppColors.of(context).primary;
                                textColor = AppColors.of(context).onSurface;
                              } else {
                                underlineColor =
                                    AppColors.of(context).outlineVariant;
                                textColor = AppColors.of(context).onSurface;
                              }

                              return AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                width: slotWidth,
                                height: slotHeight,
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: underlineColor,
                                      width: underlineWidth,
                                    ),
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    if (char.isNotEmpty)
                                      Text(
                                        char,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall!
                                            .copyWith(
                                              fontSize: fontSize,
                                              fontWeight: FontWeight.bold,
                                              color: textColor,
                                            ),
                                      ),
                                    if (char.isEmpty &&
                                        isCurrent &&
                                        _focusNode.hasFocus)
                                      FadeTransition(
                                        opacity: _cursorController,
                                        child: Container(
                                          width: 2,
                                          height: fontSize * 0.85,
                                          color: AppColors.of(context).primary,
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            }),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Thông báo Đúng / Sai ở mép đáy mặt trước (đối xứng hoàn toàn với mặt sau khi đã nộp)
          if (_submitted) ...[
            const SizedBox(height: AppSpace.s12),
            Center(child: _buildResultBanner()),
          ],
        ],
      ),
    );
  }

  // --- MẶT SAU (Back: Chi tiết kiến thức như chế độ Gõ từ & Quiz) ---
  Widget _buildCardBack(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd), // 12px
        border: Border.all(color: AppColors.of(context).outline, width: 1.5),
        boxShadow: const [
          AppColors.cardShadow,
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Tag "TIẾNG ANH" (trái) + Loa (phải)
          CefrExerciseHeader(
            enabled: widget.cefrLayout,
            children: [
              Text(
                'TIẾNG ANH',
                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: AppColors.of(context).onSurfaceVariant,
                    ),
              ),
              if (widget.cefrLayout)
                CefrSpeakerButton(onPressed: () => _play(0.5))
              else
                IconButton(
                  icon: Icon(Icons.volume_up_rounded,
                      color: AppColors.of(context).primary,
                      size: AppDimensions.iconMedium),
                  onPressed: () => _play(0.5),
                  tooltip: 'Phát âm',
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),

          const SizedBox(height: AppSpace.s8),

          // Body: Căn giữa theo chiều dọc cho cân đối và đỡ trống thẻ
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: SizedBox(
                  width: double.infinity,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Từ vựng tiếng Anh to đậm
                      Text(
                        _displayLabel(widget.word.title),
                        style:
                            Theme.of(context).textTheme.displayMedium!.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.of(context).onSurface,
                                  letterSpacing: -0.5,
                                  height: 1.15,
                                ),
                      ),

                      const SizedBox(height: AppSpace.s8),

                      // Phiên âm IPA & Nghĩa tiếng Việt
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (widget
                              .word.formattedTranscription.isNotEmpty) ...[
                            Text(
                              widget.word.formattedTranscription,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium!
                                  .copyWith(
                                    fontWeight: FontWeight.w500,
                                    color:
                                        AppColors.of(context).onSurfaceVariant,
                                  ),
                            ),
                            Text(
                              ' · ',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium!
                                  .copyWith(
                                    fontWeight: FontWeight.bold,
                                    color:
                                        AppColors.of(context).onSurfaceVariant,
                                  ),
                            ),
                          ],
                          Text(
                            _displayLabel(widget.word.viword.isNotEmpty
                                ? widget.word.viword
                                : widget.word.description),
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium!
                                .copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.of(context).onSurface,
                                ),
                          ),
                        ],
                      ),

                      // Khối câu ví dụ (Example box với viền vàng hổ phách)
                      if (widget.word.example.isNotEmpty) ...[
                        const SizedBox(height: AppSpace.s16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.only(
                              left: 12, top: 4, bottom: 4),
                          decoration: const BoxDecoration(
                            border: Border(
                              left: BorderSide(
                                color: Color(0xFFF59E0B), // Vàng Amber
                                width: 3.5,
                              ),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '"${widget.word.example}"',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall!
                                    .copyWith(
                                      fontStyle: FontStyle.italic,
                                      fontWeight: FontWeight.w500,
                                      color: AppColors.of(context).onSurface,
                                      height: 1.4,
                                    ),
                              ),
                              if (_exampleSupportText.isNotEmpty) ...[
                                const SizedBox(height: AppSpace.s4),
                                Text(
                                  _displayLabel(_exampleSupportText),
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium!
                                      .copyWith(
                                        color: AppColors.of(context)
                                            .onSurfaceVariant,
                                        height: 1.3,
                                      ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Thông báo Đúng / Sai ở dưới đáy mặt sau (đối xứng hoàn toàn với mặt trước)
          if (_submitted) ...[
            const SizedBox(height: AppSpace.s12),
            Center(child: _buildResultBanner()),
          ],
        ],
      ),
    );
  }

  // --- BANNER THÔNG BÁO ĐÚNG / SAI ---
  Widget _buildResultBanner() {
    final isCorrect = _isCorrect == true;
    return Container(
      key: const ValueKey('result_box'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: isCorrect ? AppTheme.tintGreenBg : const Color(0xFFFFEBEA),
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            isCorrect ? Icons.check_circle_rounded : Icons.cancel_rounded,
            size: AppDimensions.iconSmall,
            color: isCorrect ? AppTheme.tintGreenText : AppTheme.error,
          ),
          const SizedBox(width: AppSpace.s8),
          Flexible(
            child: Text(
              isCorrect
                  ? 'Chính xác!'
                  : 'Đáp án: ${_displayLabel(widget.word.title)}',
              style: Theme.of(context).textTheme.titleSmall!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: isCorrect
                        ? AppTheme.tintGreenText
                        : AppTheme.error,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  // --- NÚT HÀNH ĐỘNG DƯỚI ĐÁY ---
  String get _exampleSupportText => widget.cefrLayout
      ? widget.word.exampleVi.trim()
      : (widget.word.videscription.isNotEmpty
          ? widget.word.videscription
          : widget.word.description);

  String _displayLabel(String value) =>
      cefrDisplayInitial(value, enabled: widget.cefrLayout);

  Widget _buildBottomActions() {
    if (_submitted) {
      // Khi đã nộp bài: Hiển thị nút Tiếp tục (Teal)
      return ConstrainedBox(
        constraints: const BoxConstraints(
            minHeight: AppDimensions.buttonMinHeight,
            minWidth: double.infinity),
        child: ElevatedButton(
          onPressed: _onContinue,
          style: widget.cefrLayout
              ? cefrHubButtonStyle(context)
              : ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F766E),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius.circular(AppRadius.button), // 8px
                  ),
                  elevation: 0,
                ),
          child: Wrap(
            runSpacing: AppSpace.s8,
            alignment: WrapAlignment.center,
            children: [
              Text(
                'Tiếp tục',
                style: flashcardActionLabelStyle(),
              ),
            ],
          ),
        ),
      );
    }

    // Khi chưa nộp: Nút Gợi ý nghĩa & Nút Kiểm tra
    return Row(
      children: [
        if (widget.cefrLayout)
          CefrHintButton(
            active: _showMeaningHint,
            onPressed: () =>
                setState(() => _showMeaningHint = !_showMeaningHint),
          )
        else
          OutlinedButton.icon(
            onPressed: () {
              setState(() {
                _showMeaningHint = !_showMeaningHint;
              });
            },
            icon: Icon(
              _showMeaningHint
                  ? Icons.lightbulb_rounded
                  : Icons.lightbulb_outline_rounded,
              size: AppDimensions.iconExtraSmall,
            ),
            label: const Text(
              'Gợi ý',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.button),
              ),
              side: BorderSide(color: AppColors.of(context).outlineVariant),
            ),
          ),
        const SizedBox(width: 10),
        Expanded(
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(minHeight: AppDimensions.buttonMinHeight),
            child: ElevatedButton(
              onPressed:
                  !_heard || _textController.text.trim().isEmpty ? null : _checkAnswer,
              style: widget.cefrLayout
                  ? cefrHubButtonStyle(context)
                  : ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: AppColors.of(context).surfaceContainerHighest,
                    disabledForegroundColor: AppColors.of(context).onSurfaceVariant,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.button),
                      ),
                      elevation: 0,
                    ),
              child: Text(
                'Kiểm tra',
                style: flashcardActionLabelStyle(),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
