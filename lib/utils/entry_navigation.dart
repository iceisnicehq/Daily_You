import 'package:daily_you/models/entry.dart';
import 'package:daily_you/pages/edit_entry_page.dart';
import 'package:daily_you/pages/entries_list_page.dart';
import 'package:daily_you/pages/entry_timeline_page.dart';
import 'package:daily_you/providers/entries_provider.dart';
import 'package:daily_you/time_manager.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Opens the log for [date] the way tapping a calendar day does: a day with
/// several logs opens as a timeline, a single log opens directly, and an empty
/// day starts a new log unless [createIfMissing] is false.
///
/// [entries] are the logs already known for that day, so callers holding them
/// do not pay for a second lookup.
Future<void> openLogForDate(
  BuildContext context,
  DateTime date, {
  List<Entry>? entries,
  bool createIfMissing = true,
}) async {
  final entriesProvider = context.read<EntriesProvider>();
  final dayEntries = entries ?? entriesProvider.getEntriesForDate(date);

  if (dayEntries.length > 1) {
    await EntryTimelinePage.pushForDay(context, date);
    return;
  }

  if (dayEntries.length == 1) {
    await Navigator.of(context).push(MaterialPageRoute(
      allowSnapshotting: false,
      builder: (context) => EntriesListPage(
        index: entriesProvider.getIndexOfEntry(dayEntries.first.id!),
        getEntries: () => entriesProvider.entries,
      ),
    ));
    return;
  }

  if (!createIfMissing) return;

  await Navigator.of(context).push(MaterialPageRoute(
    allowSnapshotting: false,
    builder: (context) => AddEditEntryPage(
      overrideCreateDate:
          TimeManager.currentTimeOnDifferentDate(date).copyWith(isUtc: false),
    ),
  ));
}
