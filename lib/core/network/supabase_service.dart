import 'package:supabase_flutter/supabase_flutter.dart';
import '../../app/config/supabase_config.dart';
import '../utils/logger.dart';
import '../storage/user_scope.dart';

class SupabaseService {
  static SupabaseService? _instance;

  SupabaseService._();

  static SupabaseService get instance {
    _instance ??= SupabaseService._();
    return _instance!;
  }

  static Future<bool> init() async {
    try {
      SupabaseConfig.validate();
      await Supabase.initialize(
        url: SupabaseConfig.url,
        publishableKey: SupabaseConfig.anonKey,
        debug: false,
      );
      UserScope.instance.attach(Supabase.instance.client);
      AppLogger.log(
          'Supabase successfully initialized with URL: ${SupabaseConfig.url}');
      return true;
    } catch (e) {
      AppLogger.log('Failed to initialize Supabase: ${e.runtimeType}');
      return false;
    }
  }

  SupabaseClient get client => Supabase.instance.client;
  GoTrueClient get auth => Supabase.instance.client.auth;
  SupabaseStorageClient get storage => Supabase.instance.client.storage;
}
