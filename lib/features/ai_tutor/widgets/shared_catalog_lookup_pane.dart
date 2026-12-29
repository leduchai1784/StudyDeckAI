import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../core/widgets/custom_loading.dart';
import '../services/shared_catalog_lookup_service.dart';
import '../services/private_document_lookup.dart';
import 'private_document_lookup_sheet.dart';
import '../services/shared_catalog_synthesis_service.dart';
import 'shared_catalog_synthesis_screen.dart';

/// Dedicated, ephemeral source-only pane. Never writes Tutor chat history.
class SharedCatalogLookupPane extends StatefulWidget {
  const SharedCatalogLookupPane({
    super.key,
    required this.service,
    required this.scope,
    required this.accessLease,
    required this.checking,
    required this.onRetryAccess,
    this.initialPrompt,
    this.synthesisService,
    this.modelPreflightService,
    this.documentPicker,
  });

  final SharedCatalogLookupService service;
  final UserScope scope;
  final UserLease? accessLease;
  final bool checking;
  final VoidCallback onRetryAccess;
  final String? initialPrompt;
  final SharedCatalogSynthesisService? synthesisService;
  final SharedCatalogModelPreflightService? modelPreflightService;
  @visibleForTesting
  final PrivateDocumentPicker? documentPicker;

  @override
  State<SharedCatalogLookupPane> createState() => _SharedCatalogLookupPaneState();
}

class _SharedCatalogLookupPaneState extends State<SharedCatalogLookupPane> {
  final _controller = TextEditingController();
  late final SharedCatalogSynthesisService? _synthesis =
      widget.service.publicExamples
          ? null
          : widget.synthesisService ?? SharedCatalogSynthesisService.maybeProduction();
  late final SharedCatalogModelPreflightService? _preflight =
      widget.service.publicExamples
          ? null
          : widget.modelPreflightService ?? SharedCatalogModelPreflightService.maybeProduction();
  late UserLease _lease;
  int _epoch = 0;
  bool _busy = false;
  bool _opening = false;
  bool _preflightBusy = false;
  SharedModelPreflightStatus? _modelStatus;
  bool _sourceSheetOpen = false;
  SharedCatalogLookupReply? _result;
  String? _error, _retryQuery;

  bool get _authorized =>
      _lease.isCurrent && _lease.owner != null &&
      widget.accessLease?.isCurrent == true &&
      widget.accessLease?.owner == _lease.owner &&
      widget.accessLease?.generation == _lease.generation;

  @override
  void initState() {
    super.initState();
    _lease = widget.scope.capture();
    _controller.text = widget.initialPrompt ?? '';
    widget.scope.addListener(_scopeChanged);
  }

  @override
  void didUpdateWidget(covariant SharedCatalogLookupPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accessLease != null && !_authorized) {
      ++_epoch;
      _result = null;
      _error = null;
      _retryQuery = null;
      _busy = _opening = _sourceSheetOpen = _preflightBusy = false;
      _modelStatus = null;
    }
  }

  void _scopeChanged() {
    if (!mounted || _lease.isCurrent) return;
    setState(() {
      ++_epoch;
      _lease = widget.scope.capture();
      _controller.clear();
      _result = null;
      _error = _retryQuery = null;
      _busy = _opening = _sourceSheetOpen = _preflightBusy = false;
      _modelStatus = null;
    });
  }

  @override
  void dispose() {
    widget.scope.removeListener(_scopeChanged);
    ++_epoch;
    _controller.dispose();
    super.dispose();
  }

  bool _owns(UserLease lease, int epoch) =>
      mounted && lease.isCurrent && _epoch == epoch && _authorized;

  Future<void> _checkModel() async {
    final service = _preflight;
    if (service == null || !_authorized || _busy || _opening ||
        _sourceSheetOpen || _preflightBusy) {
      return;
    }
    final lease = _lease;
    final epoch = ++_epoch;
    FocusScope.of(context).unfocus();
    setState(() {
      _preflightBusy = true;
      _modelStatus = null;
    });
    try {
      final status = await service.check();
      if (!_owns(lease, epoch)) return;
      setState(() => _modelStatus = status);
    } catch (_) {
      if (!_owns(lease, epoch)) return;
      setState(() => _modelStatus = SharedModelPreflightStatus.unavailable);
    } finally {
      if (_owns(lease, epoch)) setState(() => _preflightBusy = false);
    }
  }

  Widget _modelPreflightControl(BuildContext context, bool enabled) {
    final status = _modelStatus;
    final String? label;
    switch (status) {
      case SharedModelPreflightStatus.listed:
        label = '$sharedPreflightModel: có trong danh sách API. '
            'Phiên bản theo tài liệu DeepSeek: $sharedPreflightDocumentedVersion.';
        break;
      case SharedModelPreflightStatus.notListed:
        label = '$sharedPreflightModel: không có trong danh sách API.';
        break;
      case SharedModelPreflightStatus.unavailable:
        label = '$sharedPreflightModel: chưa xác minh được.';
        break;
      case null:
        label = null;
        break;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton.icon(
          key: const ValueKey('shared-model-preflight-check'),
          onPressed: enabled ? _checkModel : null,
          icon: _preflightBusy
              ? const SizedBox(
                  width: 18, height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.verified_outlined),
          label: const Text('Kiểm tra model DeepSeek'),
        ),
        if (label != null)
          Semantics(
            liveRegion: true,
            child: Text(label,
                key: const ValueKey('shared-model-preflight-status'),
                style: Theme.of(context).textTheme.bodyMedium),
          ),
      ],
    );
  }

  Future<void> _lookup(String raw) async {
    final query = raw.trim();
    if (!_authorized || _busy || _opening || _sourceSheetOpen || _preflightBusy || query.isEmpty || query.length > 300) {
      return;
    }
    final lease = _lease;
    final epoch = ++_epoch;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _result = null;
      _error = _retryQuery = null;
    });
    try {
      final result = await widget.service.lookup(query);
      if (!_owns(lease, epoch)) return;
      setState(() => _result = result);
    } catch (_) {
      if (!_owns(lease, epoch)) return;
      setState(() {
        _error = 'Không thể tra cứu học liệu. Vui lòng thử lại.';
        _retryQuery = query;
      });
    } finally {
      if (_owns(lease, epoch)) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _openCitation(SharedCatalogCitation citation) async {
    if (!_authorized ||
        _busy ||
        _opening ||
        _sourceSheetOpen ||
        _preflightBusy ||
        _result?.citations.contains(citation) != true) {
      return;
    }
    final lease = _lease;
    final epoch = ++_epoch;
    setState(() => _opening = true);
    try {
      final current = await widget.service.openCitation(citation.reference);
      if (!mounted || !_owns(lease, epoch)) return;
      if (current == null) {
        setState(() {
          _result = null;
          _error = 'Nguồn học liệu không còn khả dụng.';
          _retryQuery = _controller.text.trim();
        });
        return;
      }
      // Network recheck finished. Keep interactions locked while the sheet
      // is open, but stop the loading animation before displaying the source.
      setState(() {
        _opening = false;
        _sourceSheetOpen = true;
      });
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (sheetContext) => AnimatedBuilder(
          animation: widget.scope,
          builder: (_, __) => SafeArea(
            child: FractionallySizedBox(
              heightFactor: .7,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text('Nguồn học liệu',
                              style: Theme.of(sheetContext).textTheme.titleLarge),
                        ),
                        IconButton(
                          tooltip: 'Đóng',
                          onPressed: () => Navigator.of(sheetContext).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: !lease.isCurrent
                        ? const Center(child: Text('Nguồn không còn khả dụng.'))
                        : ListView(
                            physics: const ClampingScrollPhysics(),
                            padding: const EdgeInsets.all(AppSpace.s16),
                            children: [
                              Text(current.title,
                                  style: Theme.of(sheetContext).textTheme.titleMedium),
                              const SizedBox(height: AppSpace.s12),
                              SelectableText(current.excerpt,
                                  key: const ValueKey('shared-rag-opened-excerpt')),
                              const SizedBox(height: AppSpace.s16),
                              Text(current.attribution),
                              const SizedBox(height: AppSpace.s8),
                              SelectableText(current.sourceUrl.toString()),
                              SelectableText('${current.licenseId} · ${current.licenseUrl}'),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    } catch (_) {
      if (!_owns(lease, epoch)) return;
      setState(() {
        // Do not leave old quote visible after source recheck failure.
        _result = null;
        _error = 'Không thể kiểm tra lại nguồn học liệu.';
        _retryQuery = _controller.text.trim();
      });
    } finally {
      if (_owns(lease, epoch)) {
        setState(() {
          _opening = false;
          _sourceSheetOpen = false;
        });
      }
    }
  }

  Future<void> _openPrivateDocument() async {
    if (!_lease.isCurrent || _lease.owner == null || _busy ||
        _opening || _sourceSheetOpen || _preflightBusy) {
      return;
    }
    final lease = _lease;
    FocusScope.of(context).unfocus();
    setState(() => _sourceSheetOpen = true);
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => PrivateDocumentLookupSheet(
          lease: lease,
          picker: widget.documentPicker ?? pickPrivateDocument,
        ),
      );
    } finally {
      if (mounted && lease.isCurrent) {
        setState(() => _sourceSheetOpen = false);
      }
    }
  }

  Widget _buildResults(BuildContext context) {
    if (widget.checking) {
      return const Center(child: CustomLoading());
    }
    if (!_authorized) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Học liệu chưa khả dụng.'),
          if (_lease.owner != null)
            TextButton(onPressed: widget.onRetryAccess, child: const Text('Thử lại')),
        ],
      );
    }
    if (_busy) {
      return const Center(child: CustomLoading());
    }
    if (_error != null) {
      final lease = _lease;
      final epoch = _epoch;
      final retry = _retryQuery;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(liveRegion: true, child: Text(_error!)),
          if (retry != null && retry.isNotEmpty)
            TextButton(
              key: const ValueKey('shared-rag-retry'),
              onPressed: () {
                if (_owns(lease, epoch)) _lookup(retry);
              },
              child: const Text('Thử lại'),
            ),
        ],
      );
    }
    final result = _result;
    if (result == null) {
      return Text(widget.service.publicExamples
          ? 'Nhập từ tiếng Anh để tra cứu ví dụ có nguồn.'
          : 'Nhập từ hoặc câu hỏi để tra cứu học liệu.');
    }
    if (!result.hasEvidence) {
      return Semantics(
        liveRegion: true,
        child: const Text('Chưa tìm thấy học liệu phù hợp.'),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Trích đoạn học liệu',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: AppSpace.s8),
        for (final citation in result.citations)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.s12),
            child: Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.s12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(citation.title,
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: AppSpace.s4),
                    SelectableText(citation.excerpt),
                    TextButton.icon(
                      key: ValueKey('shared-rag-citation-${citation.reference.chunkId}'),
                      onPressed: _opening || _sourceSheetOpen
                          ? null
                          : () => _openCitation(citation),
                      icon: const Icon(Icons.menu_book_outlined),
                      label: const Text('Mở nguồn'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_opening) const Center(child: CustomLoading()),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final enabled = _authorized && !_busy && !_opening && !_sourceSheetOpen && !_preflightBusy;
    return Column(
      children: [
        if (_authorized && _synthesis != null)
          SharedCatalogSynthesisEntry(
            key: ValueKey('shared-synthesis-${_lease.generation}'),
            service: _synthesis!,
            lookup: widget.service,
            scope: widget.scope,
          ),
        Expanded(
          child: ListView(
            physics: const ClampingScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.all(AppSpace.s16),
            children: [
              if (_lease.isCurrent && _lease.owner != null &&
                  (kIsWeb || widget.documentPicker != null))
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: const ValueKey('shared-rag-private-document'),
                    onPressed: !_busy && !_opening && !_sourceSheetOpen && !_preflightBusy
                        ? _openPrivateDocument : null,
                    icon: const Icon(Icons.upload_file_outlined),
                    label: const Text('Tải tệp'),
                  ),
                ),
              if (_authorized && _preflight != null)
                _modelPreflightControl(context, enabled),
              _buildResults(context),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(AppSpace.s12),
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: _controller,
            builder: (context, value, _) {
              final text = value.text.trim();
              return TextField(
                key: const ValueKey('shared-rag-query'),
                controller: _controller,
                enabled: enabled,
                minLines: 1,
                maxLines: 2,
                textInputAction: TextInputAction.search,
                onSubmitted: (value) => _lookup(value),
                decoration: InputDecoration(
                  hintText: widget.service.publicExamples
                      ? 'Tra cứu ví dụ có nguồn…'
                      : 'Tra cứu học liệu…',
                  errorText: text.length > 300 ? 'Tối đa 300 ký tự.' : null,
                  suffixIcon: IconButton(
                    key: const ValueKey('shared-rag-submit'),
                    tooltip: 'Tra cứu',
                    onPressed: enabled && text.isNotEmpty && text.length <= 300
                        ? () => _lookup(text)
                        : null,
                    icon: const Icon(Icons.search_rounded),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
