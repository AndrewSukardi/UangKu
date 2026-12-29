import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:UangKu/services/receipt_alignment.dart';

const maxPhotoBytes = 192 * 1024;
const _longEdge = 1600;

typedef PhotoPicker =
    Future<Uint8List?> Function(
      ImageSource source, {
      Future<void> Function(String path)? onOriginal,
    });

final photoPickerProvider = Provider<PhotoPicker>((ref) => _pickPhoto);

class PhotoLimitExceeded implements Exception {}

Future<List<XFile>> pickGalleryFiles(int limit) async {
  final files = await ImagePicker().pickMultiImage(
    requestFullMetadata: false,
    limit: limit,
  );
  // Some system pickers ignore the limit. Check before scanning any pages.
  if (files.length > limit) throw PhotoLimitExceeded();
  return files;
}

Future<List<Uint8List>> pickGalleryPhotos({
  required int limit,
  Future<void> Function(String path)? onOriginal,
}) async {
  final files = await pickGalleryFiles(limit);
  // Decode one image at a time, in the order returned by the picker.
  return [
    for (final file in files)
      await prepareTransactionPhoto(file, onOriginal: onOriginal),
  ];
}

Future<Uint8List?> _pickPhoto(
  ImageSource source, {
  Future<void> Function(String path)? onOriginal,
}) async {
  final picked = await ImagePicker().pickImage(
    source: source,
    requestFullMetadata: false,
  );
  if (picked == null) return null;
  return prepareTransactionPhoto(picked, onOriginal: onOriginal);
}

Future<Uint8List> prepareTransactionPhoto(
  XFile picked, {
  Future<void> Function(String path)? onOriginal,
  bool alignReceipt = false,
}) async {
  File? corrected;
  try {
    if (alignReceipt && onOriginal != null) {
      try {
        final pixels = await _decode(
          await ui.ImmutableBuffer.fromFilePath(picked.path),
          2400,
        );
        final jpeg = await compute(_align, pixels);
        if (jpeg != null) {
          final dir = await Directory.systemTemp.createTemp('aligned-');
          corrected = File('${dir.path}/receipt.jpg');
          await corrected.writeAsBytes(jpeg);
        }
      } catch (_) {
        // A failed correction must never prevent attaching the original.
        if (corrected != null) await _discardCorrection(corrected);
        corrected = null;
      }
    }
    final path = corrected?.path ?? picked.path;
    // Read small print before resizing. Only the compressed JPEG is retained.
    await onOriginal?.call(path);
    // Let the engine read the file without a second full copy in Dart memory.
    return await compressPhoto(await ui.ImmutableBuffer.fromFilePath(path));
  } finally {
    if (corrected != null) await _discardCorrection(corrected);
    // On phones the picker supplies a temporary copy. Never delete a file
    // outside this app's cache or temporary directory.
    if (Platform.isAndroid || Platform.isIOS) {
      try {
        final file = File(picked.path);
        final path = await file.resolveSymbolicLinks();
        final temp = Platform.isIOS
            ? Directory.systemTemp
            : await getTemporaryDirectory();
        final root = await temp.resolveSymbolicLinks();
        if (path.startsWith('$root/')) await file.delete();
      } catch (_) {
        // The OS can reclaim cache files if cleanup fails.
      }
    }
  }
}

Future<void> _discardCorrection(File file) async {
  try {
    if (await file.exists()) await file.delete();
    await file.parent.delete();
  } on FileSystemException {
    // The operating system can reclaim temporary files.
  }
}

Future<Uint8List> compressPhoto(ui.ImmutableBuffer source) async {
  return compute(_encodePhoto, await _decode(source, _longEdge));
}

Future<(int, int, ByteData)> _decode(
  ui.ImmutableBuffer source,
  int limit,
) async {
  // Decode at display size using the platform codecs, including orientation.
  final codec = await ui.instantiateImageCodecWithSize(
    source,
    getTargetSize: (width, height) {
      final scale = math.min(1.0, limit / math.max(width, height));
      return ui.TargetImageSize(
        width: math.max(1, (width * scale).round()),
        height: math.max(1, (height * scale).round()),
      );
    },
  );
  late final (int, int, ByteData) pixels;
  try {
    final image = (await codec.getNextFrame()).image;
    try {
      final data = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      pixels = (image.width, image.height, data!);
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
  return pixels;
}

Uint8List? _align((int, int, ByteData) pixels) {
  final corrected = straightenReceipt(_image(pixels));
  return corrected == null ? null : img.encodeJpg(corrected, quality: 94);
}

img.Image _image((int, int, ByteData) pixels) {
  final (width, height, rgba) = pixels;
  return img.Image.fromBytes(
    width: width,
    height: height,
    bytes: rgba.buffer,
    bytesOffset: rgba.offsetInBytes,
    numChannels: 4,
  );
}

Uint8List _encodePhoto((int, int, ByteData) pixels) {
  // Only pixels go into the JPEG. Camera metadata stays off the transaction.
  var image = _image(pixels);
  var quality = 78;
  while (true) {
    final jpeg = img.encodeJpg(image, quality: quality);
    if (jpeg.length <= maxPhotoBytes) return jpeg;
    // Prefer readable text over very low JPEG quality on noisy photos.
    final scale = math.min(0.85, math.sqrt(maxPhotoBytes / jpeg.length));
    image = img.copyResize(
      image,
      width: math.max(1, (image.width * scale).floor()),
      height: math.max(1, (image.height * scale).floor()),
      interpolation: img.Interpolation.average,
    );
    quality = 70;
  }
}
