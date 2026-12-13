import '../core/storage/user_scope.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/constants/supabase_tables.dart';
import '../core/network/supabase_service.dart';
import '../models/deck.dart';
import '../models/flashcard.dart';

class FlashcardService {
  final UserLease _lease = UserScope.instance.capture();
  String _owner([String? requested]) {
    _lease.validate(writing: true);
    if (requested != null && requested != _lease.owner) {
      throw const UserScopeException();
    }
    return _lease.owner!;
  }

  final SupabaseClient _client = SupabaseService.instance.client;

  // Fetch Decks of user
  Future<List<DeckModel>> fetchDecks(String userId) async {
    final owner = _owner(userId);
    final response = await _client
        .from(SupabaseTables.decks)
        .select()
        .eq('user_id', owner)
        .order('created_at', ascending: false);

    _lease.validate();
    return (response as List).map((json) => DeckModel.fromJson(json)).toList();
  }

  // Fetch Flashcards due for review (SM-2 Algorithm requirement)
  Future<List<FlashcardModel>> fetchDueFlashcards(String deckId) async {
    _owner();
    final now = DateTime.now().toIso8601String();
    final response = await _client
        .from(SupabaseTables.flashcards)
        .select()
        .eq('deck_id', deckId)
        .lte('next_review_at', now)
        .order('next_review_at', ascending: true);

    _lease.validate();
    return (response as List)
        .map((json) => FlashcardModel.fromJson(json))
        .toList();
  }

  // Create new Deck
  Future<DeckModel> createDeck(String userId, String name,
      {String? description}) async {
    final owner = _owner(userId);
    final response = await _client
        .from(SupabaseTables.decks)
        .insert({
          'user_id': owner,
          'name': name,
          'description': description,
          'is_ai_generated': false,
          'created_at': DateTime.now().toIso8601String(),
        })
        .select()
        .single();

    _lease.validate();
    return DeckModel.fromJson(response);
  }

  // Update Flashcard SM-2 attributes after review
  Future<void> updateFlashcardReview(
    String flashcardId, {
    required double easeFactor,
    required int intervalDays,
    required DateTime nextReviewAt,
    required int repetitionCount,
  }) async {
    _owner();
    await _client.from(SupabaseTables.flashcards).update({
      'ease_factor': easeFactor,
      'interval_days': intervalDays,
      'next_review_at': nextReviewAt.toIso8601String(),
      'repetition_count': repetitionCount,
      'last_reviewed_at': DateTime.now().toIso8601String(),
    }).eq('id', flashcardId);
    _lease.validate();
  }
}
