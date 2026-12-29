import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../services/shared_catalog_lookup_service.dart';
import '../services/shared_catalog_synthesis_service.dart';

/// Entry exists only on the independent source-only lookup surface.
class SharedCatalogSynthesisEntry extends StatefulWidget {
  const SharedCatalogSynthesisEntry({
    super.key,
    required this.service,
    required this.lookup,
    required this.scope,
  });

  final SharedCatalogSynthesisService service;
  final SharedCatalogLookupService lookup;
  final UserScope scope;

  @override
  State<SharedCatalogSynthesisEntry> createState() =>
      _SharedCatalogSynthesisEntryState();
}

class _SharedCatalogSynthesisEntryState
    extends State<SharedCatalogSynthesisEntry> {
  late final UserLease _lease;
  bool _available = false;
  bool _consented = false;

  @override
  void initState() {
    super.initState();
    _lease = widget.scope.capture();
    _probe();
  }

  Future<void> _probe() async {
    final result = await widget.service.isAvailable();
    if (!mounted || !_lease.isCurrent || _lease.owner == null) return;
    var consent = false;
    try {
      consent = await widget.service.consentStatus();
    } catch (_) {
      // Availability alone must not authorize a provider request.
    }
    if (mounted && _lease.isCurrent && _lease.owner != null) {
      setState(() {
        _available = result;
        _consented = consent;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if ((!_available && !_consented) || !_lease.isCurrent) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerRight,
      child: TextButton.icon(
        key: const ValueKey('shared-synthesis-entry'),
        icon: const Icon(Icons.auto_awesome_outlined),
        label: Text(_available ? 'Thử hỏi AI theo học liệu' : 'Quản lý đồng ý thử nghiệm'),
        onPressed: () async {
          if (!_lease.isCurrent) return;
          await Navigator.of(context).push<void>(MaterialPageRoute(
            builder: (_) => SharedCatalogSynthesisScreen(
              service: widget.service,
              lookup: widget.lookup,
              scope: widget.scope,
            ),
          ));
          if (mounted && _lease.isCurrent) await _probe();
        },
      ),
    );
  }
}

class SharedCatalogSynthesisScreen extends StatefulWidget {
  const SharedCatalogSynthesisScreen({
    super.key,
    required this.service,
    required this.lookup,
    required this.scope,
  });

  final SharedCatalogSynthesisService service;
  final SharedCatalogLookupService lookup;
  final UserScope scope;

  @override
  State<SharedCatalogSynthesisScreen> createState() =>
      _SharedCatalogSynthesisScreenState();
}

class _SharedCatalogSynthesisScreenState
    extends State<SharedCatalogSynthesisScreen> {
  late final UserLease _lease;
  int _epoch = 0;
  bool _available = false;
  bool? _consented;
  bool _busy = true;
  bool _revoking = false;
  bool _revokePending = false;
  SharedSynthesisReply? _answer;
  SharedCatalogCitation? _opened;
  String? _error;

  bool get _current => mounted && _lease.isCurrent && _lease.owner != null;
  bool _owns(int epoch) => _current && _epoch == epoch;

  @override
  void initState() {
    super.initState();
    _lease = widget.scope.capture();
    widget.scope.addListener(_scopeChanged);
    _probe();
  }

  void _scopeChanged() {
    if (!mounted || _lease.isCurrent) return;
    setState(() {
      ++_epoch;
      _answer = null;
      _opened = null;
      _consented = null;
      _available = _busy = _revoking = false;
      _error = null;
    });
  }

  @override
  void dispose() {
    widget.scope.removeListener(_scopeChanged);
    ++_epoch;
    super.dispose();
  }

  Future<void> _probe() async {
    if (!_current) return;
    final epoch = ++_epoch;
    setState(() {
      _busy = true;
      _error = null;
      _answer = null;
      _opened = null;
      _available = false;
      _consented = null;
    });
    try {
      final available = await widget.service.isAvailable();
      if (!_owns(epoch)) return;
      final consent = await widget.service.consentStatus();
      if (!_owns(epoch)) return;
      setState(() {
        _available = available;
        _consented = consent;
      });
    } catch (_) {
      if (_owns(epoch)) {
        setState(() => _error = 'Chưa kiểm tra được quyền sử dụng.');
      }
    } finally {
      if (_owns(epoch)) setState(() => _busy = false);
    }
  }

  Future<void> _accept() async {
    if (!_current || !_available || _consented != false || _busy) return;
    final epoch = ++_epoch;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final consent = await widget.service.acceptConsent();
      if (!_owns(epoch)) return;
      setState(() {
        _consented = consent;
        if (!consent) _error = 'Chưa ghi nhận đồng ý.';
      });
    } catch (_) {
      if (_owns(epoch)) {
        setState(() => _error = 'Không thể ghi nhận đồng ý. Vui lòng thử lại.');
      }
    } finally {
      if (_owns(epoch)) setState(() => _busy = false);
    }
  }

  Future<void> _revoke() async {
    if (!_current || _consented != true || _revoking) return;
    final epoch = ++_epoch;
    setState(() {
      _revoking = true;
      _revokePending = true;
      _busy = false;
      _answer = null;
      _opened = null;
      _error = null;
    });
    try {
      final consent = await widget.service.revokeConsent();
      if (!_owns(epoch)) return;
      setState(() {
        _consented = consent;
        if (!consent) _revokePending = false;
        if (consent) _error = 'Chưa thu hồi được đồng ý.';
      });
    } catch (_) {
      if (_owns(epoch)) {
        setState(() => _error = 'Không thể thu hồi. Vui lòng thử lại.');
      }
    } finally {
      if (_owns(epoch)) setState(() => _revoking = false);
    }
  }

  Future<void> _ask() async {
    if (!_current || !_available || _consented != true || _busy || _revoking || _revokePending) {
      return;
    }
    final epoch = ++_epoch;
    setState(() {
      _busy = true;
      _answer = null;
      _opened = null;
      _error = null;
    });
    try {
      final ticket = await widget.service.prepare();
      if (!_owns(epoch)) return;
      final result = await widget.service.synthesize(ticket);
      if (!_owns(epoch)) return;
      setState(() => _answer = result);
    } catch (_) {
      if (_owns(epoch)) {
        setState(() => _error = 'Không thể hỏi AI theo học liệu.');
      }
    } finally {
      if (_owns(epoch)) setState(() => _busy = false);
    }
  }

  Future<void> _open(SharedCatalogCitation citation) async {
    if (!_current || _busy || _revoking || _answer?.citation != citation) {
      return;
    }
    final epoch = ++_epoch;
    setState(() {
      _busy = true;
      _opened = null;
      _error = null;
    });
    try {
      final result = await widget.lookup.openCitation(citation.reference);
      if (!_owns(epoch)) return;
      setState(() {
        if (result == null) {
          _answer = null;
          _error = 'Nguồn học liệu không còn khả dụng.';
        } else {
          _opened = result;
        }
      });
    } catch (_) {
      if (!_owns(epoch)) return;
      setState(() {
        _answer = null;
        _error = 'Không thể kiểm tra lại nguồn.';
      });
    } finally {
      if (_owns(epoch)) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final citation = _answer?.citation;
    return Scaffold(
      appBar: AppBar(title: const Text('Hỏi AI theo học liệu')),
      body: SafeArea(
        child: ListView(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.all(AppSpace.s16),
          children: [
            if (!_current)
              const Text('Phiên đăng nhập không còn khả dụng.')
            else ...[
              if (!_available && !_busy) ...[
                const Text('Thử nghiệm chưa khả dụng.'),
                TextButton(onPressed: _probe, child: const Text('Thử lại')),
              ],
              if (_available && _consented == false) ...[
                const Text(
                  'Thử nghiệm: gửi đúng một trích đoạn Word Atlas đã duyệt '
                  'đến dịch vụ AI bên ngoài DeepSeek ($sharedSynthesisModel) để chọn trích đoạn. '
                  'Không gửi câu hỏi, dữ liệu cá nhân hoặc lịch sử hỏi đáp. '
                  'Không lưu lịch sử thử nghiệm.',
                ),
                const SizedBox(height: AppSpace.s12),
                FilledButton(
                  key: const ValueKey('shared-synthesis-accept'),
                  onPressed: _busy ? null : _accept,
                  child: const Text('Đồng ý thử nghiệm'),
                ),
              ],
              if (_available && _consented == true) ...[
                Text('Câu hỏi mẫu', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: AppSpace.s8),
                const SelectableText(sharedSynthesisQuery),
                const SizedBox(height: AppSpace.s12),
                FilledButton.icon(
                  key: const ValueKey('shared-synthesis-ask'),
                  icon: const Icon(Icons.auto_awesome_outlined),
                  onPressed: _busy || _revoking || _revokePending ? null : _ask,
                  label: const Text('Hỏi AI'),
                ),
              ],
              if (_consented == true)
                TextButton(
                  key: const ValueKey('shared-synthesis-revoke'),
                  onPressed: _revoking ? null : _revoke,
                  child: const Text('Thu hồi đồng ý'),
                ),
              if (_busy || _revoking)
                const Center(child: CircularProgressIndicator()),
              if (_error != null)
                Semantics(liveRegion: true, child: Text(_error!)),
              if (_answer != null && citation == null)
                const Text('Chưa tìm thấy học liệu phù hợp.'),
              if (citation != null) ...[
                const SizedBox(height: AppSpace.s16),
                Text('Trích đoạn do AI chọn ($sharedSynthesisModel)',
                    style: Theme.of(context).textTheme.titleMedium),
                SelectableText(citation.excerpt,
                    key: const ValueKey('shared-synthesis-excerpt')),
                TextButton.icon(
                  key: const ValueKey('shared-synthesis-source'),
                  onPressed: _busy || _revoking ? null : () => _open(citation),
                  icon: const Icon(Icons.menu_book_outlined),
                  label: const Text('Mở nguồn'),
                ),
              ],
              if (_opened != null) ...[
                Text(_opened!.title,
                    style: Theme.of(context).textTheme.titleMedium),
                SelectableText(_opened!.excerpt),
                Text(_opened!.attribution),
                SelectableText(_opened!.sourceUrl.toString()),
                SelectableText('${_opened!.licenseId} · ${_opened!.licenseUrl}'),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
