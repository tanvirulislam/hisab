import 'package:shared_preferences/shared_preferences.dart';

/// Per-device conveniences that are NOT part of backups (D10): last-used
/// account, and so on.
abstract interface class LocalPrefs {
  String? getString(String key);
  Future<void> setString(String key, String value);
}

abstract final class LocalPrefKeys {
  static const String lastAccountId = 'last_account_id';

  /// Highest alert level already announced per budget (JSON map), so each
  /// threshold notifies once on this device.
  static const String budgetAlertLevels = 'budget_alert_levels';

  /// Last speech language chosen on the voice screen ('bn' / 'en').
  static const String voiceLanguage = 'voice_language';

  /// '1' when voice sentences are understood by AI (D26). Per device and off
  /// by default: turning it on sends text to Google.
  static const String voiceAi = 'voice_ai';

  // Drive backup (D22). Per-device state, never part of a backup.
  /// Epoch millis of the last successful backup.
  static const String backupLastSuccess = 'backup_last_success';

  /// Data fingerprint at the last successful backup.
  static const String backupFingerprint = 'backup_fingerprint';

  /// Last failure as JSON `{"code": ..., "at": epochMillis}`, or empty.
  static const String backupLastError = 'backup_last_error';

  /// Email of the Google account backups go to, or empty when signed out.
  /// Kept here so neither start-up nor the Backup screen has to sign in.
  static const String backupAccount = 'backup_account';

  /// Drive ID of the "Hisab Backup" folder.
  static const String backupFolderId = 'backup_folder_id';

  /// '1' once the fresh-install restore offer was answered or is no longer needed.
  static const String backupRestoreOfferDone = 'backup_restore_offer_done';

  static const Set<String> all = {
    lastAccountId,
    budgetAlertLevels,
    voiceLanguage,
    voiceAi,
    backupLastSuccess,
    backupFingerprint,
    backupLastError,
    backupFolderId,
    backupAccount,
    backupRestoreOfferDone,
  };
}

class SharedLocalPrefs implements LocalPrefs {
  SharedLocalPrefs._(this._prefs);

  final SharedPreferencesWithCache _prefs;

  static Future<SharedLocalPrefs> create() async {
    final prefs = await SharedPreferencesWithCache.create(
      cacheOptions: const SharedPreferencesWithCacheOptions(
        allowList: LocalPrefKeys.all,
      ),
    );
    return SharedLocalPrefs._(prefs);
  }

  @override
  String? getString(String key) => _prefs.getString(key);

  @override
  Future<void> setString(String key, String value) =>
      _prefs.setString(key, value);
}

class InMemoryLocalPrefs implements LocalPrefs {
  InMemoryLocalPrefs([Map<String, String>? initial]) : _values = {...?initial};

  final Map<String, String> _values;

  @override
  String? getString(String key) => _values[key];

  @override
  Future<void> setString(String key, String value) async =>
      _values[key] = value;
}
