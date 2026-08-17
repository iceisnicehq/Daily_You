import 'package:daily_you/config_provider.dart';
import 'package:daily_you/l10n/generated/app_localizations.dart';
import 'package:daily_you/time_manager.dart';
import 'package:daily_you/utils/backup_restore_utils.dart';
import 'package:daily_you/utils/google_drive_backup.dart';
import 'package:daily_you/widgets/confirm_dialog.dart';
import 'package:daily_you/widgets/delete_confirm_dialog.dart';
import 'package:daily_you/widgets/settings_icon_action.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class DriveBackupSettings extends StatefulWidget {
  const DriveBackupSettings({super.key});

  @override
  State<DriveBackupSettings> createState() => _DriveBackupSettingsState();
}

class _DriveBackupSettingsState extends State<DriveBackupSettings> {
  final GoogleDriveBackup _drive = GoogleDriveBackup.instance;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    await _drive.restoreSession();
    if (mounted) setState(() {});
  }

  Future<void> _showError(String message) async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    await showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.errorTitle),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child:
                Text(MaterialLocalizations.of(dialogContext).okButtonLabel),
          ),
        ],
      ),
    );
  }

  Future<void> _connect() async {
    final l10n = AppLocalizations.of(context)!;
    setState(() => _busy = true);
    final success = await _drive.signIn();
    if (!mounted) return;
    setState(() => _busy = false);
    if (!success) await _showError(l10n.driveConnectFailed);
  }

  Future<void> _disconnect() async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.driveDisconnect,
      message: l10n.driveDisconnectMessage,
      confirmLabel: l10n.driveDisconnect,
    );
    if (!confirmed) return;
    await _drive.signOut();
    if (mounted) setState(() {});
  }

  Future<void> _backupNow() async {
    final l10n = AppLocalizations.of(context)!;
    final statusNotifier = ValueNotifier<String>(l10n.creatingBackupStatus("0"));
    BackupRestoreUtils.showLoadingStatus(context, statusNotifier);

    final success = await _drive.backupNow(
      (status) => statusNotifier.value = status,
      progressLabel: l10n.creatingBackupStatus,
    );

    if (!mounted) return;
    Navigator.of(context).pop();
    setState(() {});
    if (!success) await _showError(l10n.backupErrorDescription);
  }

  Future<void> _openRestorePicker() async {
    final l10n = AppLocalizations.of(context)!;
    setState(() => _busy = true);
    final backups = await _drive.listBackups();
    if (!mounted) return;
    setState(() => _busy = false);

    final selected = await showDialog<DriveBackup>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.driveRestoreTitle),
        content: SizedBox(
          width: 360,
          child: backups.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(l10n.driveNoBackups),
                )
              : SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final backup in backups)
                      ListTile(
                        title: Text(
                          backup.modifiedTime != null
                              ? TimeManager.formatDate(
                                  backup.modifiedTime!, dialogContext)
                              : backup.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: backup.size != null
                            ? Text(_formatSize(backup.size!))
                            : null,
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_rounded),
                          onPressed: () async {
                            Navigator.of(dialogContext).pop();
                            await _deleteBackup(backup);
                          },
                        ),
                        onTap: () =>
                            Navigator.of(dialogContext).pop(backup),
                      ),
                    ],
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child:
                Text(MaterialLocalizations.of(dialogContext).cancelButtonLabel),
          ),
        ],
      ),
    );

    if (selected != null) await _confirmRestore(selected);
  }

  Future<void> _deleteBackup(DriveBackup backup) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDeleteConfirmDialog(
      context,
      message: l10n.driveDeleteBackupMessage(backup.name),
    );
    if (!confirmed) return;
    await _drive.deleteBackup(backup.id);
    if (mounted) setState(() {});
  }

  Future<void> _confirmRestore(DriveBackup backup) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.warningTitle,
      message: l10n.settingsRestorePromptDescription,
      confirmLabel: MaterialLocalizations.of(context).okButtonLabel,
    );
    if (!confirmed || !mounted) return;

    final statusNotifier =
        ValueNotifier<String>(l10n.restoringBackupStatus("0"));
    BackupRestoreUtils.showLoadingStatus(context, statusNotifier);

    final success = await _drive.restoreBackup(
      backup,
      (status) => statusNotifier.value = status,
      progressLabel: l10n.restoringBackupStatus,
      cleanUpLabel: l10n.cleanUpStatus,
    );

    if (!mounted) return;
    Navigator.of(context).pop();
    setState(() {});
    if (!success) await _showError(l10n.restoreErrorDescription);
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final configProvider = Provider.of<ConfigProvider>(context);
    final theme = Theme.of(context);
    final connected = _drive.isSignedIn;
    final lastBackup =
        DateTime.tryParse(configProvider.get(ConfigKey.driveLastBackup) ?? '');

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settingsGoogleDriveTitle),
        centerTitle: true,
      ),
      body: !_drive.isAvailable
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _drive.isSupported
                      ? l10n.driveNotConfigured
                      : l10n.driveUnavailable,
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView(
              children: [
                if (_busy) const LinearProgressIndicator(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Text(
                    l10n.driveAppFolderNote,
                    style: TextStyle(
                      fontSize: 13,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                SettingsIconAction(
                  title: connected
                      ? (_drive.accountEmail ??
                          configProvider.get(ConfigKey.driveBackupAccount) ??
                          l10n.settingsGoogleDriveTitle)
                      : l10n.driveConnect,
                  hint: connected ? null : l10n.driveNotConnected,
                  icon: Icon(connected
                      ? Icons.cloud_done_rounded
                      : Icons.cloud_off_rounded),
                  onPressed: connected ? _disconnect : _connect,
                ),
                if (connected) ...[
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8.0),
                    child: Divider(),
                  ),
                  SettingsIconAction(
                    title: l10n.driveBackupNow,
                    hint: lastBackup != null
                        ? l10n.driveLastBackup(
                            TimeManager.formatDate(lastBackup, context))
                        : null,
                    icon: const Icon(Icons.backup_rounded),
                    onPressed: _backupNow,
                  ),
                  SettingsIconAction(
                    title: l10n.driveRestoreTitle,
                    icon: const Icon(Icons.restore_rounded),
                    onPressed: _openRestorePicker,
                  ),
                  Padding(
                    padding: const EdgeInsets.only(
                        top: 8.0, bottom: 8.0, left: 16.0, right: 16.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.driveAutoBackupTitle,
                                style: const TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.w500),
                              ),
                              Text(
                                l10n.driveAutoBackupDescription,
                                style: const TextStyle(fontSize: 14),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: configProvider
                                  .get(ConfigKey.driveAutoBackup) ??
                              false,
                          onChanged: (value) => configProvider.set(
                              ConfigKey.driveAutoBackup, value),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}
