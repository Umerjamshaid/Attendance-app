class BackendConfig {
  static const url = String.fromEnvironment('SUPABASE_URL');
  static const publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );
  static const authRedirect = 'workcheck://auth/callback';
  static Uri? get ownerSignupPage {
    final uri = Uri.tryParse(const String.fromEnvironment('OWNER_SIGNUP_URL'));
    return uri != null &&
            uri.scheme == 'https' &&
            uri.host.isNotEmpty &&
            uri.userInfo.isEmpty
        ? uri
        : null;
  }
  static bool isAuthCallback(Uri uri) =>
      uri.scheme == 'workcheck' &&
      uri.authority == 'auth' &&
      uri.path == '/callback';
  static bool get isConfigured =>
      Uri.tryParse(url)?.scheme == 'https' &&
      publishableKey.startsWith('sb_publishable_');
}
