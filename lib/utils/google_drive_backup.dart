import 'dart:io';

import 'package:daily_you/config_provider.dart';
import 'package:daily_you/utils/backup_restore_utils.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';

/// The Web OAuth client id, supplied at build time so no credential is ever
/// committed:
///
///     flutter build apk --dart-define=GOOGLE_SERVER_CLIENT_ID=...
///
/// Required on Android: google_sign_in signs in through Credential Manager,
/// which refuses to start without one. Authorizing the Drive scope separately
/// relies on the Android OAuth client, which is matched by package name and
/// signing certificate fingerprint rather than by any value stored here. See
/// docs/GOOGLE_DRIVE_SETUP.md.
const String _serverClientId =
    String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

/// A backup file stored in the app's private Drive folder.
class DriveBackup {
  final String id;
  final String name;
  final DateTime? modifiedTime;
  final int? size;

  const DriveBackup({
    required this.id,
    required this.name,
    this.modifiedTime,
    this.size,
  });
}

/// Backs the app's database and images up to the user's Google Drive.
///
/// Uploads go to the Drive application data folder, which is private to this
/// app: it does not appear in the user's Drive, no other app can read it, and
/// the app never asks for access to anything else in the account.
class GoogleDriveBackup {
  static final GoogleDriveBackup instance = GoogleDriveBackup._init();

  GoogleDriveBackup._init();

  final Logger _logger = Logger('GoogleDriveBackup');

  static const List<String> _scopes = [drive.DriveApi.driveAppdataScope];

  /// The Drive folder that is private to this app.
  static const String _appFolder = 'appDataFolder';

  /// How many backups to keep before the oldest are removed.
  static const int _keepBackups = 5;

  GoogleSignInAccount? _account;
  bool _initialized = false;

  /// google_sign_in supports Android, iOS, macOS, and the web. This app also
  /// ships on Linux, where Drive backup is simply unavailable.
  bool get isSupported => Platform.isAndroid;

  /// Whether this build carries a Google client id. A build without one can
  /// never sign in, so the UI says so rather than failing at the prompt.
  bool get isConfigured => _serverClientId.isNotEmpty;

  bool get isAvailable => isSupported && isConfigured;

  bool get isSignedIn => _account != null;

  String? get accountEmail => _account?.email;

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    await GoogleSignIn.instance.initialize(serverClientId: _serverClientId);
    _initialized = true;
  }

  /// Signs back in without prompting, for a session the user already granted.
  /// Returns whether an account was restored.
  Future<bool> restoreSession() async {
    if (!isAvailable) return false;
    try {
      await _ensureInitialized();
      _account = await GoogleSignIn.instance.attemptLightweightAuthentication();
      return _account != null;
    } catch (error, stackTrace) {
      _logger.info('Silent Drive sign-in failed', error, stackTrace);
      return false;
    }
  }

  /// Prompts the user to sign in and grant access to the app folder.
  /// Returns whether the app ended up authorized.
  Future<bool> signIn() async {
    if (!isAvailable) return false;
    try {
      await _ensureInitialized();
      _account = await GoogleSignIn.instance.authenticate(scopeHint: _scopes);
      final authorization =
          await _account?.authorizationClient.authorizeScopes(_scopes);
      if (authorization == null) return false;

      await ConfigProvider.instance
          .set(ConfigKey.driveBackupAccount, _account?.email);
      return true;
    } catch (error, stackTrace) {
      // A cancelled sign-in lands here too, which is not worth surfacing.
      _logger.info('Drive sign-in failed', error, stackTrace);
      _account = null;
      return false;
    }
  }

  Future<void> signOut() async {
    if (!isAvailable) return;
    try {
      await _ensureInitialized();
      await GoogleSignIn.instance.disconnect();
    } catch (error, stackTrace) {
      _logger.info('Drive sign-out failed', error, stackTrace);
    }
    _account = null;
    await ConfigProvider.instance.set(ConfigKey.driveBackupAccount, null);
    await ConfigProvider.instance.set(ConfigKey.driveAutoBackup, false);
  }

  /// A Drive client authorized for the app folder, or null when the user has
  /// not granted access.
  Future<drive.DriveApi?> _driveApi() async {
    if (!isAvailable) return null;
    await _ensureInitialized();

    final account = _account ??
        await GoogleSignIn.instance.attemptLightweightAuthentication();
    if (account == null) return null;
    _account = account;

    final headers =
        await account.authorizationClient.authorizationHeaders(_scopes);
    if (headers == null) return null;

    return drive.DriveApi(_AuthorizedClient(headers));
  }

  /// Creates a backup archive and uploads it, then prunes older backups.
  /// Returns whether the upload succeeded.
  Future<bool> backupNow(void Function(String) updateStatus,
      {String Function(String percent)? progressLabel}) async {
    File? archive;
    try {
      final api = await _driveApi();
      if (api == null) return false;

      archive = await BackupRestoreUtils.createBackupArchive(
        BackupRestoreUtils.backupFileName(),
        updateStatus,
        progressLabel: progressLabel,
      );

      final media = drive.Media(archive.openRead(), await archive.length());
      await api.files.create(
        drive.File()
          ..name = basename(archive.path)
          ..parents = [_appFolder],
        uploadMedia: media,
      );

      await ConfigProvider.instance.set(
          ConfigKey.driveLastBackup, DateTime.now().toIso8601String());
      await _pruneOldBackups(api);
      return true;
    } catch (error, stackTrace) {
      _logger.severe('Drive backup failed', error, stackTrace);
      return false;
    } finally {
      if (archive != null && await archive.exists()) {
        await archive.delete();
      }
    }
  }

  /// The backups in the app folder, newest first.
  Future<List<DriveBackup>> listBackups() async {
    try {
      final api = await _driveApi();
      if (api == null) return [];

      final result = await api.files.list(
        spaces: _appFolder,
        $fields: 'files(id,name,modifiedTime,size)',
        orderBy: 'modifiedTime desc',
        pageSize: 100,
      );

      return [
        for (final file in result.files ?? <drive.File>[])
          if (file.id != null)
            DriveBackup(
              id: file.id!,
              name: file.name ?? file.id!,
              modifiedTime: file.modifiedTime?.toLocal(),
              size: int.tryParse(file.size ?? ''),
            ),
      ];
    } catch (error, stackTrace) {
      _logger.severe('Listing Drive backups failed', error, stackTrace);
      return [];
    }
  }

  /// Downloads [backup] and restores the database and images from it.
  /// Returns whether the restore succeeded.
  Future<bool> restoreBackup(
    DriveBackup backup,
    void Function(String) updateStatus, {
    String Function(String percent)? progressLabel,
    String? cleanUpLabel,
  }) async {
    File? archive;
    try {
      final api = await _driveApi();
      if (api == null) return false;

      final media = await api.files.get(
        backup.id,
        downloadOptions: drive.DownloadOptions.fullMedia,
      ) as drive.Media;

      final tempDir = await getTemporaryDirectory();
      archive = File(join(tempDir.path, 'drive_restore.zip'));
      final sink = archive.openWrite();
      await media.stream.pipe(sink);

      return await BackupRestoreUtils.restoreFromArchive(
        archive,
        updateStatus,
        progressLabel: progressLabel,
        cleanUpLabel: cleanUpLabel,
      );
    } catch (error, stackTrace) {
      _logger.severe('Drive restore failed', error, stackTrace);
      return false;
    } finally {
      if (archive != null && await archive.exists()) {
        await archive.delete();
      }
    }
  }

  Future<void> deleteBackup(String fileId) async {
    try {
      final api = await _driveApi();
      if (api == null) return;
      await api.files.delete(fileId);
    } catch (error, stackTrace) {
      _logger.severe('Deleting Drive backup failed', error, stackTrace);
    }
  }

  /// Runs a backup if automatic backups are on and the last one is a day old.
  Future<void> backupIfDue() async {
    if (!isAvailable) return;
    if (!(ConfigProvider.instance.get(ConfigKey.driveAutoBackup) ?? false)) {
      return;
    }
    if (!isDue()) return;

    await backupNow((_) {});
  }

  /// Whether a full day has passed since the last successful backup.
  bool isDue() {
    final last = ConfigProvider.instance.get(ConfigKey.driveLastBackup);
    if (last == null) return true;
    final lastTime = DateTime.tryParse(last);
    if (lastTime == null) return true;
    return DateTime.now().difference(lastTime) >= const Duration(days: 1);
  }

  Future<void> _pruneOldBackups(drive.DriveApi api) async {
    try {
      final backups = await listBackups();
      if (backups.length <= _keepBackups) return;
      for (final stale in backups.sublist(_keepBackups)) {
        await api.files.delete(stale.id);
      }
    } catch (error, stackTrace) {
      // Keeping the folder tidy is not worth failing a good backup over.
      _logger.info('Pruning old Drive backups failed', error, stackTrace);
    }
  }
}

/// Adds the signed-in user's authorization headers to every Drive request.
class _AuthorizedClient extends http.BaseClient {
  final Map<String, String> _headers;
  final http.Client _inner = http.Client();

  _AuthorizedClient(this._headers);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(_headers);
    return _inner.send(request);
  }

  @override
  void close() {
    _inner.close();
    super.close();
  }
}
