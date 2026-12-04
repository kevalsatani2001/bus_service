import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/bus.dart';
import 'package:bus_service/core/theme/app_design.dart';

/// Displays either an inline compressed `data:image/...;base64,...` URI or a
/// standard `https://` URL cleanly across Web, Android, and iOS.
class BusPhotoImage extends StatefulWidget {
  final String imageUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;

  const BusPhotoImage({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
  });

  @override
  State<BusPhotoImage> createState() => _BusPhotoImageState();
}

class _BusPhotoImageState extends State<BusPhotoImage> {
  Uint8List? _decodedBytes;
  bool _decodeFailed = false;

  @override
  void initState() {
    super.initState();
    _prepareImage();
  }

  @override
  void didUpdateWidget(covariant BusPhotoImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _prepareImage();
    }
  }

  void _prepareImage() {
    final trimmed = widget.imageUrl.trim();
    if (trimmed.toLowerCase().startsWith('data:image/')) {
      final commaIdx = trimmed.indexOf(',');
      if (commaIdx != -1 && commaIdx + 1 < trimmed.length) {
        try {
          _decodedBytes = base64Decode(trimmed.substring(commaIdx + 1));
          _decodeFailed = false;
          return;
        } catch (_) {
          _decodedBytes = null;
          _decodeFailed = true;
          return;
        }
      }
      _decodedBytes = null;
      _decodeFailed = true;
    } else {
      _decodedBytes = null;
      _decodeFailed = false;
    }
  }

  Widget _placeholder(IconData icon, String label) {
    final bg = AppDesign.surfaceSubtleOf(context);
    final muted = AppDesign.inkMutedOf(context);
    return Container(
      width: widget.width,
      height: widget.height,
      color: bg,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: muted, size: 26),
            if (label.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  color: muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final trimmed = widget.imageUrl.trim();
    Widget child;

    if (trimmed.isEmpty) {
      child = _placeholder(Icons.directions_bus_outlined, l10n.noPhoto);
    } else if (_decodeFailed) {
      child = _placeholder(Icons.broken_image_outlined, l10n.invalidImage);
    } else if (_decodedBytes != null) {
      child = Image.memory(
        _decodedBytes!,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) =>
            _placeholder(Icons.broken_image_outlined, l10n.loadError),
      );
    } else if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      child = _placeholder(Icons.directions_bus_rounded, l10n.busPhoto);
    } else {
      child = Image.network(
        trimmed,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        loadingBuilder: (context, imgChild, progress) {
          if (progress == null) return imgChild;
          return Container(
            width: widget.width,
            height: widget.height,
            color: const Color(0xFFF1F5F9),
            child: const Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        },
        errorBuilder: (_, __, ___) =>
            _placeholder(Icons.broken_image_outlined, l10n.unableToLoad),
      );
    }

    if (widget.borderRadius != null) {
      return ClipRRect(
        borderRadius: widget.borderRadius!,
        child: child,
      );
    }
    return child;
  }
}

/// Opens a shared HD Bus Gallery sheet for passengers & agency operators
/// with tap-to-zoom InteractiveViewer support.
void showBusPhotoGallerySheet(BuildContext context, Bus bus) {
  final l10n = AppL10n.read(context);
  final hasAny = bus.exteriorPhotoUrl.isNotEmpty ||
      bus.interiorPhotoUrl.isNotEmpty ||
      bus.berthPhotoUrls.isNotEmpty;

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppDesign.surfaceOf(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.65,
      maxChildSize: 0.92,
      builder: (_, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.all(20),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.busGalleryTitle(bus.busNumber),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.pop(ctx),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (!hasAny)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(l10n.noBusPhotosUploaded),
              ),
            ),
          if (bus.exteriorPhotoUrl.isNotEmpty) ...[
            Text(l10n.exteriorPhoto, style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            _zoomablePhoto(context, bus.exteriorPhotoUrl, height: 190),
            const SizedBox(height: 16),
          ],
          if (bus.interiorPhotoUrl.isNotEmpty) ...[
            Text(l10n.interiorPhoto, style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            _zoomablePhoto(context, bus.interiorPhotoUrl, height: 190),
            const SizedBox(height: 16),
          ],
          if (bus.berthPhotoUrls.isNotEmpty) ...[
            Text(l10n.sleeperBerthsPhotos, style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            for (final url in bus.berthPhotoUrls)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _zoomablePhoto(context, url, height: 160),
              ),
          ],
        ],
      ),
    ),
  );
}

Widget _zoomablePhoto(BuildContext context, String url, {required double height}) {
  return GestureDetector(
    onTap: () => showDialog(
      context: context,
      builder: (dCtx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            InteractiveViewer(
              minScale: 0.8,
              maxScale: 4.0,
              child: Center(
                child: BusPhotoImage(
                  imageUrl: url,
                  fit: BoxFit.contain,
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                style: IconButton.styleFrom(backgroundColor: Colors.black54),
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.pop(dCtx),
              ),
            ),
          ],
        ),
      ),
    ),
    child: BusPhotoImage(
      imageUrl: url,
      height: height,
      width: double.infinity,
      borderRadius: BorderRadius.circular(14),
    ),
  );
}
