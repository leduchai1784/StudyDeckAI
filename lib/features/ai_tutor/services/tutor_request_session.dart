import 'package:flutter/foundation.dart';
import '../../../core/storage/user_scope.dart';
import 'gemini_ai_tutor_service.dart';
import 'ai_error.dart';
import 'private_document_ai_service.dart';
import 'private_document_lookup.dart';

class TutorRequestJob {
  TutorRequestJob(this.question, this.mode,
      {this.chat, this.file, this.documentHistory});
  final String question, mode;
  final GeminiAiTutorService? chat;
  final PrivateDocumentInput? file;
  final GeminiAiTutorService? documentHistory;
  final DateTime timestamp = DateTime.now();
  bool running = true, historyFailed = false;
  Object? error;
  PrivateDocumentAiReply? reply;
  int? historyRevision;
  bool historySaved = false;
  Object? historyError;
  late final Future<void> done;
}

/// Files/drafts stay in process memory. Completed document text joins the
/// account-scoped Tutor history. Account revocation retires pending work.
class TutorRequestSession extends ChangeNotifier {
  static final shared = TutorRequestSession();
  TutorRequestSession() : _lease = UserScope.instance.capture() {
    UserScope.instance.addListener(_ownerChanged);
  }
  UserLease _lease;
  bool _disposed = false, _picking = false;
  int _revision = 0;
  PrivateDocumentInput? _file;
  TutorRequestJob? _job;
  Object? _pickError;
  final _documents = <TutorRequestJob>[];
  String _documentDraft = '', _ordinaryDraft = '', _chatDraft = '';
  String get documentDraft => _lease.isCurrent ? _documentDraft : '';
  set documentDraft(String value) {
    if (_lease.isCurrent) _documentDraft = value;
  }

  String get ordinaryDraft => _lease.isCurrent ? _ordinaryDraft : '';
  set ordinaryDraft(String value) {
    if (_lease.isCurrent) _ordinaryDraft = value;
  }

  String get chatDraft => _lease.isCurrent ? _chatDraft : '';
  set chatDraft(String value) {
    if (_lease.isCurrent) _chatDraft = value;
  }

  TutorRequestJob? get job => _lease.isCurrent ? _job : null;
  PrivateDocumentInput? get file => _lease.isCurrent ? _file : null;
  bool get picking => _lease.isCurrent && _picking;
  bool get busy => picking || (job?.running ?? false);
  List<TutorRequestJob> get documents =>
      _lease.isCurrent ? List.unmodifiable(_documents) : const [];
  Object? get documentError => _lease.isCurrent
      ? (_job?.file != null ? _job?.error : null) ?? _pickError
      : null;

  void _ownerChanged() {
    if (_disposed || _lease.isCurrent) return;
    _clear();
    _lease = UserScope.instance.capture();
    notifyListeners();
  }

  void _clear() {
    ++_revision;
    _job?.chat?.cancelCurrentRequest();
    _job = null;
    _file = null;
    _picking = false;
    _pickError = null;
    _documents.clear();
    _documentDraft = _ordinaryDraft = _chatDraft = '';
  }

  void _admit() {
    _ownerChanged();
    _lease.validate(writing: true);
    if (_disposed || busy) {
      throw StateError('A Tutor request is already pending.');
    }
  }

  bool _current(UserLease lease, int revision) =>
      !_disposed && lease.isCurrent && revision == _revision;

  Future<void> pick(PrivateDocumentPicker picker) async {
    _admit();
    final lease = _lease;
    final revision = ++_revision;
    _picking = true;
    _pickError = null;
    notifyListeners();
    try {
      final selected = await picker();
      if (!_current(lease, revision) || selected == null) return;
      validatePrivateDocumentFile(selected);
      if (selected.bytes.isEmpty) {
        throw const PrivateDocumentException(PrivateDocumentError.empty);
      }
      _file = selected;
      _documents.clear();
      _job = null;
      documentDraft = '';
    } catch (error) {
      if (_current(lease, revision)) _pickError = error;
    } finally {
      if (_current(lease, revision)) {
        _picking = false;
        notifyListeners();
      }
    }
  }

  TutorRequestJob sendChat(
      GeminiAiTutorService service, String question, String mode) {
    _admit();
    final job = TutorRequestJob(question, mode, chat: service);
    _job = job;
    final lease = _lease;
    final revision = ++_revision;
    job.done = _runChat(job, lease, revision);
    notifyListeners();
    return job;
  }

  Future<void> _runChat(
      TutorRequestJob job, UserLease lease, int revision) async {
    var history = true;
    try {
      await job.chat!.loadHistory();
      if (!_current(lease, revision)) return;
      history = false;
      await job.chat!.sendMessage(userText: job.question, modeTag: job.mode);
    } catch (error) {
      if (_current(lease, revision)) {
        job.error = error;
        if (chatDraft.isEmpty) chatDraft = job.question;
        job.historyFailed = history || error is AiHistoryReadException;
      }
    } finally {
      job.running = false;
      if (_current(lease, revision)) notifyListeners();
    }
  }

  TutorRequestJob sendDocument(
      PrivateDocumentAiService service, String question) {
    _admit();
    final selected = file;
    if (selected == null) throw StateError('No attached document.');
    final job = TutorRequestJob(question, 'document',
        file: selected, documentHistory: GeminiAiTutorService());
    _job = job;
    documentDraft = question;
    _pickError = null;
    final lease = _lease;
    final revision = ++_revision;
    job.done = _runDocument(job, service, lease, revision);
    notifyListeners();
    return job;
  }

  Future<void> _runDocument(TutorRequestJob job,
      PrivateDocumentAiService service, UserLease lease, int revision) async {
    try {
      job.historyRevision = await job.documentHistory!.prepareDocumentHistory();
      if (!_current(lease, revision)) return;
      final reply = await service.ask(job.file!, job.question, consent: true);
      if (!_current(lease, revision)) return;
      job.reply = reply;
      _documents.add(job);
      if (_documents.length > 30) _documents.removeAt(0);
      if (documentDraft.trim() == job.question) documentDraft = '';
      await _saveDocumentHistory(job);
    } catch (error) {
      if (_current(lease, revision)) job.error = error;
    } finally {
      job.running = false;
      if (_current(lease, revision)) notifyListeners();
    }
  }

  Future<void> _saveDocumentHistory(TutorRequestJob job) async {
    try {
      await job.documentHistory!.saveDocumentExchange(
          question: job.question,
          answer: job.reply!.text,
          filename: job.file!.filename,
          incomplete: job.reply!.truncated,
          timestamp: job.timestamp,
          revision: job.historyRevision!);
      job.historySaved = true;
      job.historyError = null;
    } catch (error) {
      // Keep an already received reply visible. A save failure must never
      // invite a paid resend or silently claim durable history.
      job.historyError = error;
    }
  }

  Future<void> retryDocumentHistory() async {
    _admit();
    final current = job;
    if (current?.reply == null || current!.historySaved) return;
    final lease = _lease;
    final revision = _revision;
    current.running = true;
    notifyListeners();
    try {
      await _saveDocumentHistory(current);
    } finally {
      current.running = false;
      if (_current(lease, revision)) notifyListeners();
    }
  }

  void clearCompletedDocuments() {
    _admit();
    _documents.clear();
    if (_job?.file != null) _job = null;
    notifyListeners();
  }

  void cancelChat() {
    if (job?.chat == null) return;
    ++_revision;
    _job?.chat?.cancelCurrentRequest();
    _job = null;
    notifyListeners();
  }

  void removeDocument() {
    _admit();
    ++_revision;
    _file = null;
    _pickError = null;
    if (_job?.file != null) _job = null;
    _documents.clear();
    documentDraft = '';
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    UserScope.instance.removeListener(_ownerChanged);
    _clear();
    super.dispose();
  }
}
