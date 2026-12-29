import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../services/private_document_lookup.dart';

/// Ephemeral session-local document retrieval. This sheet never receives a
/// catalog transport, storage client or generative model.
class PrivateDocumentLookupSheet extends StatefulWidget {
  const PrivateDocumentLookupSheet({
    super.key,
    required this.lease,
    required this.picker,
  });

  final UserLease lease;
  final PrivateDocumentPicker picker;

  @override
  State<PrivateDocumentLookupSheet> createState() =>
      _PrivateDocumentLookupSheetState();
}

class _PrivateDocumentLookupSheetState extends State<PrivateDocumentLookupSheet> {
  final _query = TextEditingController();
  PrivateDocument? _document;
  List<PrivateDocumentCitation>? _hits;
  String? _error;
  bool _loading = false;
  int _epoch = 0;

  bool get _current => widget.lease.owner != null && widget.lease.isCurrent;

  @override
  void initState() {
    super.initState();
    widget.lease.scope.addListener(_scopeChanged);
  }

  void _scopeChanged() {
    if (!mounted || _current) return;
    setState(() {
      ++_epoch;
      _document = null;
      _hits = null;
      _query.clear();
      _error = null;
      _loading = false;
    });
  }

  @override
  void dispose() {
    widget.lease.scope.removeListener(_scopeChanged);
    ++_epoch;
    _document = null;
    _hits = null;
    _query.dispose();
    super.dispose();
  }

  bool _owns(int epoch) => mounted && _current && _epoch == epoch;

  Future<void> _pick() async {
    if (!_current || _loading) return;
    final epoch = ++_epoch;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final input = await widget.picker();
      if (!_owns(epoch)) return;
      if (input == null) return; // Cancellation preserves prior file/results.
      // A replacement, even one with the same name, is a different source.
      setState(() {
        _document = null;
        _hits = null;
        _query.clear();
      });
      final document = PrivateDocument.parse(input);
      if (_owns(epoch)) setState(() => _document = document);
    } on PrivateDocumentException catch (error) {
      if (!_owns(epoch)) return;
      setState(() {
        _document = null;
        _hits = null;
        _query.clear();
        _error = switch (error.kind) {
          PrivateDocumentError.unsupported =>
            'Chỉ hỗ trợ TXT và DOCX. PDF và ảnh chưa hỗ trợ.',
          PrivateDocumentError.oversized => 'Tệp vượt quá giới hạn 256 KB.',
          PrivateDocumentError.empty => 'Tệp không có văn bản để tra cứu.',
          PrivateDocumentError.invalidText => 'Tệp không phải văn bản UTF-8 hợp lệ.',
          PrivateDocumentError.invalidDocument => 'DOCX không đọc được hoặc có nội dung không được hỗ trợ.',
          PrivateDocumentError.tooComplex => 'Tệp có quá nhiều dòng hoặc đoạn.',
          PrivateDocumentError.unreadable => 'Không thể đọc tệp. Hãy chọn lại.',
        };
      });
    } catch (_) {
      if (!_owns(epoch)) return;
      setState(() {
        _document = null;
        _hits = null;
        _query.clear();
        _error = 'Không thể đọc tệp. Hãy chọn lại.';
      });
    } finally {
      if (_owns(epoch)) setState(() => _loading = false);
    }
  }

  void _remove() {
    if (!_current || _loading) return;
    setState(() {
      ++_epoch;
      _document = null;
      _hits = null;
      _error = null;
      _query.clear();
    });
  }

  void _lookup(String text) {
    if (!_current || _loading || _document == null ||
        text.trim().isEmpty || text.length > privateDocumentMaxQuery) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _hits = _document!.search(text));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Read the current lease every build, even before asynchronous notification.
    final current = _current;
    final doc = current ? _document : null;
    final hits = current ? _hits : null;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(
        heightFactor: .82,
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
                child: Row(
                  children: [
                    Expanded(child: Text('Tệp của tôi', style: theme.textTheme.titleLarge)),
                    IconButton(
                      tooltip: 'Đóng',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  physics: const ClampingScrollPhysics(),
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.all(AppSpace.s16),
                  children: [
                    if (!current)
                      const Text('Phiên tài khoản đã thay đổi. Tệp không còn khả dụng.')
                    else ...[
                      const Text('Chỉ trong phiên này, không gửi lên máy chủ.'),
                      const SizedBox(height: AppSpace.s8),
                      OutlinedButton.icon(
                        key: const ValueKey('private-document-pick'),
                        onPressed: _loading ? null : _pick,
                        icon: const Icon(Icons.upload_file_outlined),
                        label: Text(doc == null ? 'Tải tệp' : 'Đổi tệp'),
                      ),
                      if (_loading) const LinearProgressIndicator(),
                      const Text('TXT, DOCX · tối đa 256 KB.'),
                      if (doc == null)
                        const Text('PDF và ảnh chưa hỗ trợ.'),
                      if (_error != null)
                        Semantics(
                          liveRegion: true,
                          child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                        ),
                      if (doc != null) ...[
                        Card(
                          margin: const EdgeInsets.symmetric(vertical: AppSpace.s8),
                          child: ListTile(
                            leading: const Icon(Icons.description_outlined),
                            title: Text(doc.filename, key: const ValueKey('private-document-filename')),
                            trailing: IconButton(
                              key: const ValueKey('private-document-remove'),
                              tooltip: 'Bỏ tệp',
                              onPressed: _loading ? null : _remove,
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ),
                        ),
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _query,
                          builder: (_, value, __) => TextField(
                            key: const ValueKey('private-document-query'),
                            controller: _query,
                            enabled: !_loading,
                            maxLines: 2,
                            minLines: 1,
                            textInputAction: TextInputAction.search,
                            onChanged: (_) {
                              if (_hits != null) setState(() => _hits = null);
                            },
                            onSubmitted: _lookup,
                            decoration: InputDecoration(
                              labelText: 'Tìm trong tệp',
                              errorText: value.text.length > privateDocumentMaxQuery
                                  ? 'Tối đa 300 ký tự.' : null,
                              suffixIcon: IconButton(
                                key: const ValueKey('private-document-search'),
                                tooltip: 'Tra cứu trong tệp',
                                onPressed: !_loading && value.text.trim().isNotEmpty &&
                                    value.text.length <= privateDocumentMaxQuery
                                    ? () => _lookup(value.text) : null,
                                icon: const Icon(Icons.search_rounded),
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (hits != null) ...[
                        const SizedBox(height: AppSpace.s16),
                        if (hits.isEmpty)
                          Semantics(liveRegion: true, child: const Text('Chưa tìm thấy đoạn phù hợp trong tệp.'))
                        else ...[
                          Text('Trích đoạn liên quan', style: theme.textTheme.titleMedium),
                          for (final hit in hits)
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(AppSpace.s12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('${hit.filename} · ${hit.locator}', style: theme.textTheme.labelLarge),
                                    const SizedBox(height: AppSpace.s8),
                                    SelectableText(hit.excerpt),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ],
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
