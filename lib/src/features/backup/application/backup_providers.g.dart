// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'backup_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(backupService)
final backupServiceProvider = BackupServiceProvider._();

final class BackupServiceProvider
    extends $FunctionalProvider<BackupService, BackupService, BackupService>
    with $Provider<BackupService> {
  BackupServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'backupServiceProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$backupServiceHash();

  @$internal
  @override
  $ProviderElement<BackupService> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  BackupService create(Ref ref) {
    return backupService(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(BackupService value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<BackupService>(value),
    );
  }
}

String _$backupServiceHash() => r'eabda789163221e4688eff15bb17aa37c572954c';

/// When the newest automatic snapshot was taken, or null when there is none.
///
/// The sidebar's "last backup" (DESIGN.md §12.1). The snapshot is the one copy
/// the app keeps a record of: a `.chronus` bundle goes wherever the user saves
/// it, and nothing here knows whether it is still there. Never fails: a folder
/// that cannot be read shows no date rather than an error.

@ProviderFor(lastSnapshot)
final lastSnapshotProvider = LastSnapshotProvider._();

/// When the newest automatic snapshot was taken, or null when there is none.
///
/// The sidebar's "last backup" (DESIGN.md §12.1). The snapshot is the one copy
/// the app keeps a record of: a `.chronus` bundle goes wherever the user saves
/// it, and nothing here knows whether it is still there. Never fails: a folder
/// that cannot be read shows no date rather than an error.

final class LastSnapshotProvider
    extends
        $FunctionalProvider<
          AsyncValue<DateTime?>,
          DateTime?,
          FutureOr<DateTime?>
        >
    with $FutureModifier<DateTime?>, $FutureProvider<DateTime?> {
  /// When the newest automatic snapshot was taken, or null when there is none.
  ///
  /// The sidebar's "last backup" (DESIGN.md §12.1). The snapshot is the one copy
  /// the app keeps a record of: a `.chronus` bundle goes wherever the user saves
  /// it, and nothing here knows whether it is still there. Never fails: a folder
  /// that cannot be read shows no date rather than an error.
  LastSnapshotProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'lastSnapshotProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$lastSnapshotHash();

  @$internal
  @override
  $FutureProviderElement<DateTime?> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<DateTime?> create(Ref ref) {
    return lastSnapshot(ref);
  }
}

String _$lastSnapshotHash() => r'c6d1398e88712ad58338ccc1940f873059ca0bf0';
