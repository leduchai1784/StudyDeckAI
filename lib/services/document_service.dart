import '../core/storage/user_scope.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/constants/supabase_tables.dart';
import '../core/network/supabase_service.dart';
import '../models/document.dart';

class DocumentService {
  final UserLease _lease = UserScope.instance.capture();
  String _owner([String? requested]) {
    _lease.validate(writing: true);
    if (requested != null && requested != _lease.owner) {
      throw const UserScopeException();
    }
    return _lease.owner!;
  }

  final SupabaseClient _client = SupabaseService.instance.client;

  // Fetch documents uploaded by user
  Future<List<DocumentModel>> fetchUserDocuments(String userId) async {
    final owner = _owner(userId);
    final response = await _client
        .from(SupabaseTables.documents)
        .select()
        .eq('user_id', owner)
        .order('uploaded_at', ascending: false);

    _lease.validate();
    return (response as List)
        .map((json) => DocumentModel.fromJson(json))
        .toList();
  }

  // Insert new document record for RAG processing
  Future<DocumentModel> createDocumentRecord({
    required String userId,
    required String fileName,
    required String filePath,
    required String fileType,
    int? fileSize,
  }) async {
    final owner = _owner(userId);
    final response = await _client
        .from(SupabaseTables.documents)
        .insert({
          'user_id': owner,
          'file_name': fileName,
          'file_path': filePath,
          'file_type': fileType,
          'file_size': fileSize,
          'status': 'processing',
          'uploaded_at': DateTime.now().toIso8601String(),
        })
        .select()
        .single();

    _lease.validate();
    return DocumentModel.fromJson(response);
  }
}
