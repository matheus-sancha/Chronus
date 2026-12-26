import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../data/app_directory.dart';
import '../../../data/database/database_providers.dart';
import 'backup_service.dart';

part 'backup_providers.g.dart';

@riverpod
BackupService backupService(Ref ref) {
  return BackupService(
    ref.watch(appDatabaseProvider),
    appDataDirectory,
  );
}

/// When the newest automatic snapshot was taken, or null when there is none.
///
/// The sidebar's "last backup" (DESIGN.md §12.1). The snapshot is the one copy
/// the app keeps a record of: a `.chronus` bundle goes wherever the user saves
/// it, and nothing here knows whether it is still there. Never fails: a folder
/// that cannot be read shows no date rather than an error.
@riverpod
Future<DateTime?> lastSnapshot(Ref ref) async {
  try {
    final snapshots = await ref.watch(backupServiceProvider).listSnapshots();
    return snapshots.isEmpty
        ? null
        : BackupService.snapshotTakenAt(snapshots.first);
  } catch (_) {
    return null;
  }
}
