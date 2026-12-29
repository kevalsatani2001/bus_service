import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show compute, kIsWeb;
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

/// Result of compressing a picked bus photo into a quota-friendly HD JPEG Data URI.
class CompressedBusPhoto {
  final String dataUrl;
  final int originalBytes;
  final int compressedBytes;
  final int width;
  final int height;
  final int quality;

  const CompressedBusPhoto({
    required this.dataUrl,
    required this.originalBytes,
    required this.compressedBytes,
    required this.width,
    required this.height,
    required this.quality,
  });

  double get compressedKb => compressedBytes / 1024.0;
  double get originalKb => originalBytes / 1024.0;

  int get savedPercent {
    if (originalBytes <= 0 || compressedBytes >= originalBytes) return 0;
    return (((originalBytes - compressedBytes) / originalBytes) * 100).round();
  }

  String get summaryBadge =>
      '${width}x$height HD • ${compressedKb.toStringAsFixed(0)} KB'
      '${savedPercent > 0 ? " ($savedPercent% saved)" : ""}';
}

class _CompressJob {
  final Uint8List bytes;
  final int maxDimension;
  final int targetMaxBytes;

  const _CompressJob({
    required this.bytes,
    required this.maxDimension,
    required this.targetMaxBytes,
  });
}

Map<String, dynamic> _compressInIsolate(_CompressJob job) {
  final decoded = img.decodeImage(job.bytes);
  if (decoded == null) {
    throw const FormatException('Unsupported or corrupted image file.');
  }

  final oriented = img.bakeOrientation(decoded);

  img.Image resizeToMax(img.Image src, int maxDim) {
    final longest = src.width > src.height ? src.width : src.height;
    if (longest <= maxDim) return src;
    if (src.width >= src.height) {
      return img.copyResize(
        src,
        width: maxDim,
        interpolation: img.Interpolation.average,
      );
    }
    return img.copyResize(
      src,
      height: maxDim,
      interpolation: img.Interpolation.average,
    );
  }

  final dimensionSteps = <int>[
    job.maxDimension,
    if (job.maxDimension > 1080) 1080,
    if (job.maxDimension > 920) 920,
  ];
  const qualitySteps = <int>[84, 78, 72, 66];

  late img.Image finalImg;
  late Uint8List finalBytes;
  var qualityUsed = qualitySteps.first;

  outer:
  for (final dim in dimensionSteps) {
    final candidate = resizeToMax(oriented, dim);
    for (final q in qualitySteps) {
      final encoded = Uint8List.fromList(img.encodeJpg(candidate, quality: q));
      finalImg = candidate;
      finalBytes = encoded;
      qualityUsed = q;
      if (encoded.lengthInBytes <= job.targetMaxBytes) {
        break outer;
      }
    }
  }

  return <String, dynamic>{
    'bytes': finalBytes,
    'width': finalImg.width,
    'height': finalImg.height,
    'quality': qualityUsed,
  };
}

/// Picks and smartly compresses bus exterior/interior/berth photos in a background isolate
/// to preserve crisp HD clarity (1280px) while keeping size ~80–125 KB so Firestore's
/// 1 MB doc limit and Firebase quota/egress stay minimal.
class BusImageService {
  BusImageService._();
  static final ImagePicker _picker = ImagePicker();

  static const int mainPhotoMaxDim = 1280;
  static const int mainPhotoTargetBytes = 125 * 1024; // ~125 KB raw (~166 KB base64)
  static const int berthPhotoMaxDim = 1120;
  static const int berthPhotoTargetBytes = 95 * 1024; // ~95 KB raw (~127 KB base64)
  static const int agencyLogoMaxDim = 320;
  static const int agencyLogoTargetBytes = 28 * 1024; // ~28 KB raw (~37 KB inline JPEG)

  /// Picks an agency brand logo and compresses it client-side to <= 28 KB
  /// so it stores cleanly inside `tenants/{tenantId}.logoUrl` with 0 Storage quota.
  static Future<CompressedBusPhoto?> pickAndCompressAgencyLogo({
    ImageSource source = ImageSource.gallery,
  }) async {
    final picked = await _picker.pickImage(
      source: source,
      maxWidth: kIsWeb ? null : 1024,
      maxHeight: kIsWeb ? null : 1024,
      imageQuality: kIsWeb ? null : 92,
    );
    if (picked == null) return null;

    final rawBytes = await picked.readAsBytes();
    return compressBytesToHdDataUrl(
      rawBytes,
      maxDimension: agencyLogoMaxDim,
      targetMaxBytes: agencyLogoTargetBytes,
    );
  }

  /// Validates whether [url] is a direct HTTP(S) image link or compressed safe Data URI.
  static bool isSupportedLogoUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return true;
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('data:image/jpeg;base64,') ||
        lower.startsWith('data:image/jpg;base64,') ||
        lower.startsWith('data:image/png;base64,') ||
        lower.startsWith('data:image/webp;base64,')) {
      return trimmed.indexOf(',') < trimmed.length - 4;
    }
    final uri = Uri.tryParse(trimmed);
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  /// Picks an image from Gallery or Camera and compresses it to HD JPEG Data URI.
  /// Returns `null` if the user cancels selection.
  static Future<CompressedBusPhoto?> pickAndCompressBusPhoto({
    required ImageSource source,
    bool isBerth = false,
  }) async {
    final picked = await _picker.pickImage(
      source: source,
      maxWidth: kIsWeb ? null : 1920,
      maxHeight: kIsWeb ? null : 1920,
      imageQuality: kIsWeb ? null : 92,
    );
    if (picked == null) return null;

    final rawBytes = await picked.readAsBytes();
    return compressBytesToHdDataUrl(
      rawBytes,
      maxDimension: isBerth ? berthPhotoMaxDim : mainPhotoMaxDim,
      targetMaxBytes: isBerth ? berthPhotoTargetBytes : mainPhotoTargetBytes,
    );
  }

  /// Compresses raw image bytes inside a background isolate (`compute`) into a crisp HD JPEG Data URI.
  static Future<CompressedBusPhoto> compressBytesToHdDataUrl(
    Uint8List rawBytes, {
    int maxDimension = mainPhotoMaxDim,
    int targetMaxBytes = mainPhotoTargetBytes,
  }) async {
    final job = _CompressJob(
      bytes: rawBytes,
      maxDimension: maxDimension,
      targetMaxBytes: targetMaxBytes,
    );
    final isTesting = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
    final result = isTesting
        ? _compressInIsolate(job)
        : await compute(_compressInIsolate, job);
    final compressed = result['bytes'] as Uint8List;
    final b64 = base64Encode(compressed);
    return CompressedBusPhoto(
      dataUrl: 'data:image/jpeg;base64,$b64',
      originalBytes: rawBytes.lengthInBytes,
      compressedBytes: compressed.lengthInBytes,
      width: result['width'] as int,
      height: result['height'] as int,
      quality: result['quality'] as int,
    );
  }

  static bool isDataImageUrl(String url) =>
      url.trim().toLowerCase().startsWith('data:image/');

  /// Estimates UTF-8 byte weight of a photo string (helps monitor Firestore 1 MB doc budget).
  static int estimateStoredBytes(String url) => url.length;

  static int estimateBusPhotosKb({
    required String exterior,
    required String interior,
    required List<String> berths,
  }) {
    var total = exterior.length + interior.length;
    for (final b in berths) {
      total += b.length;
    }
    return (total / 1024).ceil();
  }
}
