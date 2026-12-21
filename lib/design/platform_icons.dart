import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// True on an iPhone or iPad. The app then uses iPhone wording ("Photos") and iPhone-style
/// symbols. These are Flutter's own symbols drawn in that style, not Apple's app icons.
bool get isIosLook => defaultTargetPlatform == TargetPlatform.iOS;

/// Where pictures come from: Photos on iPhone, Gallery on Android.
IconData get photosIcon =>
    isIosLook ? CupertinoIcons.photo_on_rectangle : Icons.photo_library_outlined;

/// The phone's own file app (Files on iPhone, Files on Android).
IconData get filesIcon =>
    isIosLook ? CupertinoIcons.folder : Icons.folder_open_outlined;
