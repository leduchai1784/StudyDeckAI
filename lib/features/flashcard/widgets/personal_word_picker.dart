import 'package:flutter/material.dart';

import '../../../core/storage/user_scope.dart';
import '../../../models/edu_word.dart';
import '../../../models/user_custom_deck.dart';
import '../../../services/flashcard_progress_service.dart';
import '../../../shared/widgets/foundation_buttons.dart';

/// All vocabulary entry points use the same account-bound picker. Reading
/// choices does not write; selecting a deck is distinct from saving the word.
Future<PersonalWordSaveResult?> showPersonalWordPicker(
  BuildContext context, {
  required EduWord word,
  required UserLease lease,
  required FlashcardProgressService service,
}) {
  return showModalBottomSheet<PersonalWordSaveResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: false,
    enableDrag: false,
    builder: (_) => _PersonalWordPicker(
      word: word,
      lease: lease,
      service: service,
    ),
  );
}

class _PersonalWordPicker extends StatefulWidget {
  const _PersonalWordPicker({
    required this.word,
    required this.lease,
    required this.service,
  });
  final EduWord word;
  final UserLease lease;
  final FlashcardProgressService service;

  @override
  State<_PersonalWordPicker> createState() => _PersonalWordPickerState();
}

class _PersonalWordPickerState extends State<_PersonalWordPicker> {
  final _name = TextEditingController();
  List<UserCustomDeck> _decks = const [];
  String? _selected;
  bool _create = false, _loading = true, _loadError = false;
  bool _saving = false, _saveError = false, _closing = false;
  bool get _current => widget.lease.owner != null && widget.lease.isCurrent;

  @override
  void initState() {
    super.initState();
    widget.lease.scope.addListener(_accountChanged);
    _load();
  }

  @override
  void dispose() {
    widget.lease.scope.removeListener(_accountChanged);
    _name.dispose();
    super.dispose();
  }

  void _accountChanged() {
    if (!mounted || _current) return;
    setState(() {
      _decks = const [];
      _selected = null;
      _create = false;
      _loading = false;
      _saving = false;
      _name.clear();
    });
  }

  Future<void> _load() async {
    if (!_current) {
      setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _loadError = false;
    });
    try {
      final decks = await widget.service.getPersonalWordPickerDecks();
      if (!mounted || !_current) return;
      setState(() {
        _decks = decks;
        _selected = null;
        _create = decks.isEmpty;
      });
    } catch (_) {
      if (mounted && _current) setState(() => _loadError = true);
    } finally {
      if (mounted && _current) setState(() => _loading = false);
    }
  }

  bool get _canSave =>
      _current && !_saving && !_loading && !_loadError &&
      (_create ? _name.text.trim().isNotEmpty : _selected != null);

  Future<void> _save() async {
    if (!_canSave || _closing) return;
    setState(() {
      _saving = true;
      _saveError = false;
    });
    try {
      final result = await widget.service.saveSourceWordToPersonalDeck(
        source: widget.word,
        deckId: _create ? null : _selected,
        newDeckName: _create ? _name.text : null,
      );
      if (!mounted || !_current || ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      _closing = true;
      Navigator.of(context).pop(result);
    } catch (_) {
      if (mounted && _current) setState(() => _saveError = true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _close() {
    if (_saving || _closing || ModalRoute.of(context)?.isCurrent != true) return;
    _closing = true;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return PopScope(
      canPop: !_saving,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(bottom: keyboard),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .86,
              maxWidth: 560,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
                  child: Row(children: [
                    Expanded(child: Text('Lưu vào bộ thẻ',
                        style: Theme.of(context).textTheme.titleLarge)),
                    IconButton(
                      tooltip: 'Đóng',
                      onPressed: _saving ? null : _close,
                      icon: const Icon(Icons.close),
                    ),
                  ]),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: !_current
                        ? Text(widget.lease.owner == null
                            ? 'Đăng nhập để lưu từ vào bộ thẻ cá nhân.'
                            : 'Tài khoản đã thay đổi. Hãy mở lại bài.')
                        : _loading
                            ? const Center(child: Padding(
                                padding: EdgeInsets.all(16),
                                child: CircularProgressIndicator()))
                            : _loadError
                                ? Column(children: [
                                    const Text('Chưa đọc được danh sách bộ thẻ.'),
                                    TextButton(onPressed: _load,
                                        child: const Text('Thử lại')),
                                  ])
                                : Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      Text(widget.word.title,
                                          style: Theme.of(context).textTheme.titleMedium),
                                      Text(widget.word.displayMeaning),
                                      const SizedBox(height: 12),
                                      if (_decks.isEmpty)
                                        const Text('Bạn chưa có bộ thẻ. Tạo bộ mới để lưu từ này.'),
                                      for (final deck in _decks)
                                        ListTile(
                                          key: ValueKey('save-word-deck-${deck.id}'),
                                          contentPadding: EdgeInsets.zero,
                                          leading: Icon(!_create && _selected == deck.id
                                              ? Icons.radio_button_checked
                                              : Icons.radio_button_unchecked,
                                              color: colors.primary),
                                          title: Text(deck.name),
                                          subtitle: deck.description.isEmpty
                                              ? null : Text(deck.description),
                                          enabled: !_saving,
                                          onTap: () => setState(() {
                                            _selected = deck.id;
                                            _create = false;
                                            _saveError = false;
                                          }),
                                        ),
                                      ListTile(
                                        key: const ValueKey('save-word-new-deck'),
                                        contentPadding: EdgeInsets.zero,
                                        leading: Icon(_create
                                            ? Icons.radio_button_checked
                                            : Icons.add_circle_outline,
                                            color: colors.primary),
                                        title: const Text('Tạo bộ thẻ mới'),
                                        enabled: !_saving,
                                        onTap: () => setState(() {
                                          _create = true;
                                          _selected = null;
                                          _saveError = false;
                                        }),
                                      ),
                                      if (_create)
                                        TextField(
                                          key: const ValueKey('save-word-new-name'),
                                          controller: _name,
                                          enabled: !_saving,
                                          maxLength: 80,
                                          decoration: const InputDecoration(
                                            labelText: 'Tên bộ thẻ',
                                            border: OutlineInputBorder(),
                                          ),
                                          onChanged: (_) => setState(() {}),
                                        ),
                                      if (_saveError)
                                        Text('Chưa lưu được từ. Vui lòng thử lại.',
                                            style: TextStyle(color: colors.error)),
                                    ],
                                  ),
                  ),
                ),
                if (_current && !_loading && !_loadError)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: PrimaryButton(
                      label: _saving ? 'Đang lưu…' : 'Lưu từ',
                      loading: _saving,
                      onPressed: _canSave ? _save : null,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
