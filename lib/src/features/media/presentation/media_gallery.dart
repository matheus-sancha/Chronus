import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import '../../../app/tokens.dart';
import '../../../common/confirm_dialog.dart';
import '../../../common/page_layout.dart';
import '../../../data/database/database.dart';
import '../../../data/database/enums.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../application/media_providers.dart';

const _imageTypeGroup = XTypeGroup(
  label: 'images',
  extensions: ['jpg', 'jpeg', 'png', 'heic', 'heif', 'webp', 'gif', 'bmp'],
);

/// On-floor photos are documentation, not archival captures. Downscaling on the
/// way in keeps the media folder — and every PDF and `.chronus` bundle that
/// carries it — from ballooning on a modern phone sensor.
const _maxPhotoEdge = 2000.0;
const _photoQuality = 85;

/// Whether the platform can capture a photo, i.e. whether `image_picker` has a
/// camera here. It does not on Windows, where it degrades to a file dialog.
bool get _canCapturePhoto => Platform.isIOS || Platform.isAndroid;

/// Opens the photo gallery for one owner (a study or, most often, an operation
/// instance). Full-screen so it works the same on desktop and phone.
Future<void> showMediaGallery(
  BuildContext context, {
  required MediaOwnerType ownerType,
  required String ownerId,
  required String title,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog.fullscreen(
      child: _MediaGalleryScreen(
        ownerType: ownerType,
        ownerId: ownerId,
        title: title,
      ),
    ),
  );
}

class _MediaGalleryScreen extends ConsumerWidget {
  const _MediaGalleryScreen({
    required this.ownerType,
    required this.ownerId,
    required this.title,
  });

  final MediaOwnerType ownerType;
  final String ownerId;
  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final items =
        ref.watch(mediaForOwnerProvider((ownerType, ownerId))).value ??
            const <MediaAttachment>[];
    final basePath = ref.watch(appMediaBasePathProvider).value;

    return Scaffold(
      // The page header, so the gallery reads as a page of the app rather than
      // a sheet over it; adding a photo is its main action (DESIGN.md §12.6).
      appBar: PageHeader(
        path: [HeaderStep(title)],
        actions: [
          FilledButton.icon(
            onPressed: () => _addPhoto(context, ref),
            icon: const Icon(Icons.add_a_photo_outlined, size: 18),
            label: Text(l10n.addPhoto),
          ),
          IconButton(
            icon: const Icon(Icons.close),
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      body: (items.isEmpty || basePath == null)
          ? Center(
              child: Text(
                items.isEmpty ? l10n.photosEmpty : '',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            )
          : GridView.builder(
              padding: PageHeader.bodyPadding,
              gridDelegate:
                  const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 180,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
              ),
              itemCount: items.length,
              itemBuilder: (context, i) {
                final media = items[i];
                final path = _absolute(basePath, media);
                return InkWell(
                  onTap: () => _viewPhoto(context, ref, media, path),
                  child: ClipRRect(
                    borderRadius: Radii.all,
                    child: Image.file(File(path), fit: BoxFit.cover),
                  ),
                );
              },
            ),
    );
  }

  String _absolute(String basePath, MediaAttachment media) =>
      p.joinAll([basePath, ...media.relativePath.split('/')]);

  Future<void> _addPhoto(BuildContext context, WidgetRef ref) async {
    final sourcePath = await _pickPhoto(context);
    if (sourcePath == null) return;
    await ref.read(mediaRepositoryProvider).addFile(
          ownerType: ownerType,
          ownerId: ownerId,
          kind: MediaKind.photo,
          sourcePath: sourcePath,
        );
  }

  /// Resolves a source file for a new photo, or null if the user backed out.
  ///
  /// On a phone or tablet the analyst is standing at the machine, so capture
  /// comes first and the library is the fallback. `image_picker` also transcodes
  /// the iPhone's HEIC to JPEG, which the file dialog does not — and
  /// `pw.MemoryImage` in the PDF export only decodes JPEG/PNG.
  Future<String?> _pickPhoto(BuildContext context) async {
    if (!_canCapturePhoto) {
      final file = await openFile(acceptedTypeGroups: [_imageTypeGroup]);
      return file?.path;
    }

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (sheetContext) {
        final l10n = AppLocalizations.of(sheetContext);
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: Text(l10n.addPhotoCamera),
                onTap: () =>
                    Navigator.of(sheetContext).pop(ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: Text(l10n.addPhotoLibrary),
                onTap: () =>
                    Navigator.of(sheetContext).pop(ImageSource.gallery),
              ),
            ],
          ),
        );
      },
    );
    if (source == null) return null;

    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: _maxPhotoEdge,
      maxHeight: _maxPhotoEdge,
      imageQuality: _photoQuality,
    );
    return picked?.path;
  }

  Future<void> _viewPhoto(
    BuildContext context,
    WidgetRef ref,
    MediaAttachment media,
    String path,
  ) {
    return showDialog<void>(
      context: context,
      builder: (_) => _PhotoViewer(media: media, path: path),
    );
  }
}

/// Enlarged photo with caption + delete.
class _PhotoViewer extends ConsumerWidget {
  const _PhotoViewer({required this.media, required this.path});

  final MediaAttachment media;
  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Dialog(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: InteractiveViewer(child: Image.file(File(path)))),
          if (media.caption != null && media.caption!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(media.caption!,
                  style: Theme.of(context).textTheme.bodyMedium),
            ),
          OverflowBar(
            alignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                icon: const Icon(Icons.label_outline),
                label: Text(l10n.captionLabel),
                onPressed: () => _editCaption(context, ref),
              ),
              TextButton.icon(
                icon: const Icon(Icons.delete_outline),
                label: Text(l10n.actionDelete),
                onPressed: () => _delete(context, ref),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l10n.actionCancel),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _editCaption(BuildContext context, WidgetRef ref) async {
    final caption = await showDialog<String>(
      context: context,
      builder: (_) => _CaptionDialog(initial: media.caption),
    );
    if (caption == null) return;
    await ref.read(mediaRepositoryProvider).setCaption(media.id, caption);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await confirmDelete(
      context,
      title: l10n.deletePhotoTitle,
      message: l10n.deletePhotoMessage,
    );
    if (!confirmed) return;
    await ref.read(mediaRepositoryProvider).remove(media);
    if (context.mounted) Navigator.of(context).pop();
  }
}

class _CaptionDialog extends StatefulWidget {
  const _CaptionDialog({required this.initial});

  final String? initial;

  @override
  State<_CaptionDialog> createState() => _CaptionDialogState();
}

class _CaptionDialogState extends State<_CaptionDialog> {
  late final _controller = TextEditingController(text: widget.initial ?? '');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.captionLabel),
      content: TextField(
        controller: _controller,
        autofocus: true,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: Text(l10n.actionSave),
        ),
      ],
    );
  }
}
