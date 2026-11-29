import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:googleapis/drive/v3.dart' show DriveApi;
import 'package:http/http.dart' as http;

import '../../../core/errors/app_exception.dart';
import '../domain/backup_file.dart';
import 'drive_config.dart';

/// The Google account that owns the Drive backups (D22). Behind an interface
/// so tests use a fake.
///
/// Google UI (the account sheet, the permission screen) shows only from
/// [signIn] and [ensureAuthorized], which run when the user taps backup or
/// restore. App start and the automatic backup use [authClient], which never
/// shows anything.
abstract interface class GoogleAccount {
  /// The account backups go to, or null.
  String? get email;

  /// Takes back the account the user signed in with earlier (its email is
  /// kept on the device). No UI, no network.
  void remember(String? email);

  /// Interactive sign-in plus Drive permission. Throws [BackupException].
  Future<String> signIn();

  /// Before a backup or restore the user asked for: gets the Drive
  /// permission, showing Google's screens only if they are needed. Signs in
  /// first when there is no account. Returns the email. Throws
  /// [BackupException].
  Future<String> ensureAuthorized();

  Future<void> signOut();

  /// An HTTP client that sends the Drive access token. Never shows UI: throws
  /// [BackupException] with [BackupError.needsPermission] when a token can't
  /// be had without it.
  Future<http.Client> authClient();

  /// Drops a token Drive refused (401), so the next call fetches a new one.
  Future<void> forgetToken();
}

/// google_sign_in 7.x: authentication (who) and authorization (Drive scope)
/// are separate steps. Only authorization is needed for a backup: on Android
/// it is asked for by email with prompting off, which never shows UI.
class GoogleSignInAccountService implements GoogleAccount {
  static const scopes = [DriveApi.driveFileScope];

  Future<void>? _init;
  String? _email;
  String? _token;

  GoogleSignIn get _gsi => GoogleSignIn.instance;

  Future<void> _ensureInit() => _init ??= _gsi.initialize(serverClientId: kGoogleServerClientId);

  @override
  String? get email => _email;

  @override
  void remember(String? email) {
    if (email != _email) _token = null;
    _email = (email == null || email.isEmpty) ? null : email;
  }

  @override
  Future<String> signIn() async {
    if (!isGoogleConfigured) throw const BackupException(BackupError.notConfigured);
    try {
      await _ensureInit();
      final user = await _gsi.authenticate(scopeHint: scopes);
      final authz = await user.authorizationClient.authorizeScopes(scopes);
      _email = user.email;
      _token = authz.accessToken;
      return user.email;
    } on GoogleSignInException catch (e) {
      throw _signInError(e, BackupError.signInFailed);
    }
  }

  @override
  Future<String> ensureAuthorized() async {
    final email = _email;
    if (email == null) return signIn();
    if (!isGoogleConfigured) throw const BackupException(BackupError.notConfigured);
    try {
      _token = await _authorize(email, prompt: false) ?? await _authorize(email, prompt: true);
      if (_token == null) throw const BackupException(BackupError.signInFailed);
      return email;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) throw _signInError(e, BackupError.signInFailed);
      // The account may be gone from the phone: let the user pick again.
      debugPrint('Authorization for $email failed, signing in again: $e');
      return signIn();
    }
  }

  @override
  Future<void> signOut() async {
    _email = null;
    _token = null;
    if (_init == null) return;
    try {
      await _gsi.signOut();
    } on Object catch (e) {
      debugPrint('Sign-out failed: $e');
    }
  }

  @override
  Future<http.Client> authClient() async {
    final email = _email;
    if (email == null) throw const BackupException(BackupError.notSignedIn);
    if (!isGoogleConfigured) throw const BackupException(BackupError.notConfigured);
    try {
      // Google caches the token on the phone and renews it when it expires,
      // so asking every time is cheap.
      _token = await _authorize(email, prompt: false);
    } on GoogleSignInException catch (e) {
      // Usually no internet: the token comes from Google's servers.
      throw BackupException(BackupError.network, '${e.code}: ${e.description}');
    }
    final token = _token;
    if (token == null) throw const BackupException(BackupError.needsPermission);
    return GoogleSignInClientAuthorization(accessToken: token).authClient(scopes: scopes);
  }

  @override
  Future<void> forgetToken() async {
    final token = _token;
    _token = null;
    if (token == null || _init == null) return;
    try {
      await _gsi.authorizationClient.clearAuthorizationToken(accessToken: token);
    } on Object catch (e) {
      debugPrint('Clearing the token failed: $e');
    }
  }

  /// Drive permission for [email]. With [prompt] false this never shows UI
  /// and returns null when UI would be needed.
  Future<String?> _authorize(String email, {required bool prompt}) async {
    await _ensureInit();
    final tokens = await GoogleSignInPlatform.instance.clientAuthorizationTokensForScopes(
      ClientAuthorizationTokensForScopesParameters(
        request: AuthorizationRequestDetails(
          scopes: scopes,
          userId: null,
          email: email,
          promptIfUnauthorized: prompt,
        ),
      ),
    );
    return tokens?.accessToken;
  }

  static BackupException _signInError(GoogleSignInException e, String otherwise) => BackupException(
    e.code == GoogleSignInExceptionCode.canceled ? BackupError.signInCancelled : otherwise,
    '${e.code}: ${e.description}',
  );
}
