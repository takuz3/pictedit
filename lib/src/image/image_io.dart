import 'dart:typed_data';

import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

import 'image_codec.dart';
import 'loaded_image.dart';

/// Platform glue for getting an image in and the rendered result out, kept thin
/// and isolated so the rest of the app depends only on [LoadedImage] / bytes and
/// the testable decode/export core stays plugin-free.
///
/// Uses Flutter-team / community plugins that are compatible with Flutter's
/// built-in Kotlin (image_picker, share_plus) for reliable Android + iOS builds.
class ImageIO {
  ImageIO._();

  static final ImagePicker _picker = ImagePicker();

  /// Picks an image from the device gallery and decodes it, or returns null if
  /// the user cancels.
  static Future<LoadedImage?> pickImageFromGallery() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return null;
    final bytes = await picked.readAsBytes();
    return decodeLoadedImage(bytes);
  }

  /// Opens the system share sheet with the exported image so the user can save
  /// it to Photos/Files, copy it, or send it to another app — covering both the
  /// "save" and "copy" use cases with native, permission-light UX.
  ///
  /// Returns false if the user dismissed the sheet without acting.
  static Future<bool> shareImageBytes(
    Uint8List bytes, {
    required String fileExtension,
    required String mimeType,
  }) async {
    final fileName = 'pictedit_export.$fileExtension';
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: mimeType, name: fileName)],
        // fromData has no real path, so give the shared file a proper name.
        fileNameOverrides: [fileName],
      ),
    );
    return result.status != ShareResultStatus.dismissed;
  }

  /// Saves the exported image directly to the device gallery / camera roll.
  /// gal detects the format (PNG/JPEG) from the bytes. Throws [GalException] on
  /// permission denial or failure, which the caller surfaces via a SnackBar.
  static Future<void> saveToGallery(
    Uint8List bytes, {
    String name = 'pictedit',
  }) {
    return Gal.putImageBytes(bytes, name: name);
  }
}
