import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import 'glass_surface.dart' show showGlassSheet;
import 'n_sheet.dart';
import 'n_widgets.dart';

/// True on iPhone and iPad, where the picture library is called Photos.
bool get picturesAreCalledPhotos => defaultTargetPlatform == TargetPlatform.iOS;

/// Name of the picture library on this phone: Photos on iPhone, Gallery on Android.
String galleryName() => picturesAreCalledPhotos ? t('photos') : t('galleryWord');

/// The one "add" sheet: Camera, Gallery (Photos on iPhone) and Files. Used by the + button
/// on the bottom bar and by the My Files empty state.
Future<void> showAddSheet(
  BuildContext context, {
  required VoidCallback onCamera,
  required VoidCallback onGallery,
  required VoidCallback onFiles,
}) => showGlassSheet<void>(
  context: context,
  showDragHandle: true,
  builder: (ctx) => SafeArea(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NSheetTitle(t('addPhotosOrFiles')),
        NSheetRow(
          sf: 'camera',
          hue: NHue.blue,
          title: t('camera'),
          subtitle: t('addCamSub'),
          onTap: () {
            Navigator.pop(ctx);
            onCamera();
          },
        ),
        NSheetRow(
          sf: 'gallery',
          hue: NHue.pink,
          title: galleryName(),
          subtitle: t('pickPicturesSub'),
          onTap: () {
            Navigator.pop(ctx);
            onGallery();
          },
        ),
        NSheetRow(
          sf: 'files',
          hue: NHue.green,
          title: t('filesWord'),
          subtitle: t('openPdfWordPicSub'),
          onTap: () {
            Navigator.pop(ctx);
            onFiles();
          },
        ),
      ],
    ),
  ),
);
