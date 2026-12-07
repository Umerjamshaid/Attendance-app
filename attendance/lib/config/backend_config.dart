class BackendConfig {
  static const url = String.fromEnvironment('SUPABASE_URL');
  static const publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );
  static const authRedirect = 'workcheck://auth/callback';
  static Uri? get ownerSignupPage =>
      _httpsPage(const String.fromEnvironment('OWNER_SIGNUP_URL'));
  static Uri? get officeUpgradePage =>
      _httpsPage(const String.fromEnvironment('OFFICE_UPGRADE_URL'));

  static Uri? _httpsPage(String value) {
    final uri = Uri.tryParse(value);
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
