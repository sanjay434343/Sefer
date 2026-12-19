/// Central Supabase configuration for Sefer.
///
/// Defaults point to project `iyxdprprqeditvlnuumz` and its publishable key.
/// Override via `--dart-define=SUPABASE_URL=...` and
/// `--dart-define=SUPABASE_PUBLISHABLE_KEY=...` for staging/other environments.
class SupabaseConfig {
  SupabaseConfig._();

  static const String projectRef = 'iyxdprprqeditvlnuumz';

  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://iyxdprprqeditvlnuumz.supabase.co',
  );

  static const String publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_91TMk8EXhRRydHsOiinA1Q_3VaKxABK',
  );

  static const String confirmEmailUrl = '$url/functions/v1/confirm-email';
  static const String cachedFeedUrl = '$url/functions/v1/cached-feed';

  /// Storage bucket hard caps (matching server `storage.buckets` policy).
  static const String stampsBucket = 'stamps';
  static const int maxStampBytes = 60 * 1024; // 60 KB target WebP
  static const int maxAvatarBytes = 22 * 1024; // 22 KB target WebP
}
