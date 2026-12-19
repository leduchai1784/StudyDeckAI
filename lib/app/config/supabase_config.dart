class SupabaseConfig {
  static const String _defaultUrl = 'https://sxrbxlsuuqidjrpgzxwb.supabase.co';
  static const String _defaultKey = 'sb_publishable_OPnwWovDvn3btALZyRMrug_TY0mBna3';

  static const _ragPreview = bool.fromEnvironment('ENABLE_TUTOR_RAG');
  static const _stagingUrl =
      String.fromEnvironment('STUDYDECK_STAGING_SUPABASE_URL');
  static const _stagingKey =
      String.fromEnvironment('STUDYDECK_STAGING_SUPABASE_PUBLISHABLE_KEY');

  static const String url = _ragPreview ? _stagingUrl : _defaultUrl;
  static const String anonKey = _ragPreview ? _stagingKey : _defaultKey;

  static void validate() {
    if (_ragPreview &&
        (_stagingUrl == _defaultUrl ||
            !RegExp(r'^https://[a-z0-9]{20}\.supabase\.co
  static const String authRedirectUrlMobile = 'studydeckai://login-callback';
  static const String authRedirectUrlWeb = 'https://app.studydeck.ai/login-callback';
}
)
                .hasMatch(_stagingUrl) ||
            !RegExp(r'^sb_publishable_[A-Za-z0-9_-]+
  static const String authRedirectUrlMobile = 'studydeckai://login-callback';
  static const String authRedirectUrlWeb = 'https://app.studydeck.ai/login-callback';
}
).hasMatch(_stagingKey))) {
      throw StateError('RAG Preview requires separate Supabase staging.');
    }
  }

  // Auth Redirect URLs
  static const String authRedirectUrlMobile = 'studydeckai://login-callback';
  static const String authRedirectUrlWeb = 'https://app.studydeck.ai/login-callback';
}
