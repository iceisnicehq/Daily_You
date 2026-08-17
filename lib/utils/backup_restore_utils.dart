import 'dart:io';

import 'package:daily_you/database/app_database.dart';
import 'package:daily_you/database/image_storage.dart';
import 'package:daily_you/utils/file_layer.dart';
import 'package:daily_you/utils/zip_utils.dart';
import 'package:flutter/material.dart';
import 'package:daily_you/l10n/generated/app_localizations.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';

class BackupRestoreUtils {
  /// Name for a new backup archive, stamped with the current time.
  static String backupFileName() =>
      "daily_you_backup_${DateTime.now().toIso8601String().replaceAll(':', '-')}.zip";

  /// Builds a backup archive in the temporary directory and returns it.
  ///
  /// The archive holds the database file and the image folder, so everything
  /// stored in the database, goals included, travels with it. Callers own the
  /// returned file and are responsible for deleting it.
  static Future<File> createBackupArchive(
    String fileName,
    void Function(String) updateStatus, {
    String Function(String percent)? progressLabel,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final archive = File(join(tempDir.path, fileName));

    await ZipUtils.compress(
      archive.path,
      [await AppDatabase.instance.getInternalPath()],
      [await ImageStorage.instance.getInternalFolder()],
      onProgress: (percent) {
        final rounded = "${percent.round()}";
        updateStatus(progressLabel?.call(rounded) ?? rounded);
      },
    );

    return archive;
  }

  /// Restores the database and images from [archive].
  ///
  /// Returns false when the archive holds no database.
  static Future<bool> restoreFromArchive(
    File archive,
    void Function(String) updateStatus, {
    String Function(String percent)? progressLabel,
    String? cleanUpLabel,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final restoreFolder = Directory(join(tempDir.path, "Restore"));

    try {
      await restoreFolder.create(recursive: true);
      await ZipUtils.extract(archive.path, restoreFolder.path,
          onProgress: (percent) {
        final rounded = "${percent.round()}";
        updateStatus(progressLabel?.call(rounded) ?? rounded);
      });

      final tempDb = File(join(restoreFolder.path, 'daily_you.db'));
      if (!await tempDb.exists()) return false;

      // Import database
      await AppDatabase.instance.close();
      await File(await AppDatabase.instance.getInternalPath())
          .writeAsBytes(await tempDb.readAsBytes());
      await AppDatabase.instance.open();
      await AppDatabase.instance.updateExternalDatabase();

      // Import images. These will be garbage collected after import
      if (await Directory(join(restoreFolder.path, "Images")).exists()) {
        // Also show cleanup status here since images may take awhile
        if (cleanUpLabel != null) updateStatus(cleanUpLabel);
        var files = Directory(join(restoreFolder.path, "Images")).list();
        final internalImagePath = await ImageStorage.instance.getInternalFolder();
        await for (FileSystemEntity fileEntity in files) {
          if (fileEntity is File) {
            await File(join(internalImagePath, basename(fileEntity.path)))
                .writeAsBytes(await fileEntity.readAsBytes());
          }
        }
        if (ImageStorage.instance.usingExternalLocation()) {
          await ImageStorage.instance.syncImageFolder(true);
        }
      }
      return true;
    } finally {
      if (await restoreFolder.exists()) {
        await restoreFolder.delete(recursive: true);
      }
    }
  }

  static Future<bool> backupToZip(
      BuildContext context, void Function(String) updateStatus) async {
    final l10n = AppLocalizations.of(context)!;
    bool exportSuccessful = true;
    final exportedZipName = backupFileName();
    File? tempExportZipFile;

    try {
      final savePath = await FileLayer.pickDirectory();
      if (savePath == null) return false;

      // Create archive
      updateStatus(l10n.creatingBackupStatus("0"));
      tempExportZipFile = await createBackupArchive(
        exportedZipName,
        updateStatus,
        progressLabel: l10n.creatingBackupStatus,
      );

      // Save archive
      updateStatus(l10n.tranferStatus("0"));
      await FileLayer.copyToExternalLocation(
          tempExportZipFile.path, savePath, exportedZipName,
          onProgress: (percent) {
        updateStatus(l10n.tranferStatus("${percent.round()}"));
      });
    } catch (e) {
      updateStatus("$e");
      await Future.delayed(Duration(seconds: 5));
      exportSuccessful = false;
    }

    // Delete temp files
    updateStatus(l10n.cleanUpStatus);
    if (tempExportZipFile != null && await tempExportZipFile.exists()) {
      await tempExportZipFile.delete();
    }

    return exportSuccessful;
  }

  static Future<bool> restoreFromZip(
      BuildContext context, void Function(String) updateStatus) async {
    final l10n = AppLocalizations.of(context)!;
    var importSuccessful = true;
    var tempDir = await getTemporaryDirectory();
    final tempZipName = "temp_backup.zip";
    final tempZipFile = File(join(tempDir.path, tempZipName));

    try {
      String? archive = await FileLayer.pickFile(
          allowedExtensions: ['zip'], mimeTypes: ['application/zip']);

      if (archive == null) return false;

      // Import archive
      updateStatus(l10n.tranferStatus("0"));
      await FileLayer.copyFromExternalLocation(
          archive, tempDir.path, tempZipName, onProgress: (percent) {
        updateStatus(l10n.tranferStatus("${percent.round()}"));
      });

      // Restore archive
      updateStatus(l10n.restoringBackupStatus("0"));
      importSuccessful = await restoreFromArchive(
        tempZipFile,
        updateStatus,
        progressLabel: l10n.restoringBackupStatus,
        cleanUpLabel: l10n.cleanUpStatus,
      );
    } catch (e) {
      updateStatus("$e");
      await Future.delayed(Duration(seconds: 5));
      importSuccessful = false;
    }

    // Delete temp files
    updateStatus(l10n.cleanUpStatus);
    if (await tempZipFile.exists()) {
      await tempZipFile.delete();
    }

    return importSuccessful;
  }

  static void showLoadingStatus(
      BuildContext context, ValueNotifier<String> statusNotifier) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return PopScope(
          canPop: false,
          child: Dialog(
            child: Container(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  const SizedBox(height: 20),
                  ValueListenableBuilder<String>(
                    valueListenable: statusNotifier,
                    builder: (context, message, child) {
                      return Text(message, textAlign: TextAlign.center);
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
