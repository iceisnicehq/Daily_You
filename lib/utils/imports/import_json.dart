import 'dart:convert';

import 'package:daily_you/models/entry.dart';
import 'package:daily_you/models/goal.dart';
import 'package:daily_you/models/image.dart';
import 'package:daily_you/models/tag_icon_type.dart';
import 'package:daily_you/providers/entries_provider.dart';
import 'package:daily_you/providers/entry_images_provider.dart';
import 'package:daily_you/providers/goals_provider.dart';
import 'package:daily_you/utils/file_layer.dart';
import 'package:daily_you/utils/imports/import_helpers.dart';

Future<bool> importFromJson(Function(String) updateStatus) async {
  updateStatus("0%");

  var selectedFile = await FileLayer.pickFile(
      allowedExtensions: ['json'], mimeTypes: ['application/json']);
  if (selectedFile == null) return false;

  var bytes = await FileLayer.getFileBytes(selectedFile);
  if (bytes == null) return false;
  final decoded = json.decode(utf8.decode(bytes.toList()));

  // The original format is a bare array of logs. A file may instead be an
  // object carrying goals alongside those logs, so accept both.
  final List<dynamic> jsonData;
  final List<dynamic> goalData;
  if (decoded is Map<String, dynamic>) {
    jsonData = (decoded['entries'] as List<dynamic>?) ?? const [];
    goalData = (decoded['goals'] as List<dynamic>?) ?? const [];
  } else {
    jsonData = decoded as List<dynamic>;
    goalData = const [];
  }

  final goalIdsByImportedId = await _importGoals(goalData);

  final totalEntries = jsonData.length;
  var processedEntries = 0;

  for (var entry in jsonData) {
    final timeCreated = DateTime.parse(entry['timeCreated']);
    if (!EntriesProvider.instance.hasEntryAtTimestamp(timeCreated)) {
      var addedEntry = await EntriesProvider.instance.add(
        Entry(
            text: entry['text'],
            mood: entry['mood'] as int?,
            timeCreate: timeCreated,
            timeModified: DateTime.parse(entry['timeModified'])),
        skipUpdate: true,
      );
      // Support old imgPath field
      if (entry['imgPath'] != null) {
        await EntryImagesProvider.instance.add(
            EntryImage(
                entryId: addedEntry.id,
                imgPath: entry['imgPath'],
                imgRank: 0,
                timeCreate: DateTime.now()),
            skipUpdate: true);
      }
      if (entry['images'] != null) {
        for (var img in entry['images']) {
          await EntryImagesProvider.instance.add(
              EntryImage(
                  entryId: addedEntry.id,
                  imgPath: img['imgPath'],
                  imgRank: img['imgRank'] as int,
                  timeCreate: DateTime.parse(img['timeCreated'])),
              skipUpdate: true);
        }
      }
    }

    // Goals completed on this log's day, referenced by their id in the file.
    if (entry['goals'] != null) {
      for (final importedId in entry['goals']) {
        final goalId = goalIdsByImportedId[importedId];
        if (goalId == null) continue;
        await GoalsProvider.instance.setCompleted(goalId, timeCreated, true);
      }
    }

    processedEntries += 1;
    updateStatus("${((processedEntries / totalEntries) * 100).round()}%");
  }

  await finishImport(updateStatus, syncImages: true);
  return true;
}

/// Creates any goals in [goalData] that are not already present, and maps the
/// file's goal ids onto the ids they were given in the database.
///
/// A goal already present by name is reused rather than duplicated, so
/// importing the same file twice does not multiply goals.
Future<Map<dynamic, int>> _importGoals(List<dynamic> goalData) async {
  final idMap = <dynamic, int>{};
  if (goalData.isEmpty) return idMap;

  for (final raw in goalData) {
    final name = raw['name'] as String?;
    if (name == null || name.isEmpty) continue;

    final existing = GoalsProvider.instance.goals
        .where((goal) => goal.name == name)
        .firstOrNull;
    if (existing != null) {
      idMap[raw['id']] = existing.id!;
      continue;
    }

    final now = DateTime.now();
    final added = await GoalsProvider.instance.add(Goal(
      name: name,
      icon: raw['icon'] as String?,
      iconType: TagIconType.fromInt(raw['iconType'] as int?),
      color: raw['color'] as int?,
      startDate: raw['startDate'] != null
          ? DateTime.parse(raw['startDate'])
          : now,
      frequencyType: GoalFrequencyType.fromInt(raw['frequencyType'] as int?),
      frequencyValue: (raw['frequencyValue'] as int?) ?? 7,
      reminderMinutes: raw['reminderMinutes'] as int?,
      reminderNote: raw['reminderNote'] as String?,
      status: GoalStatus.fromInt(raw['status'] as int?),
      timeCreate: now,
      timeModified: now,
    ));
    idMap[raw['id']] = added.id!;
  }

  return idMap;
}
