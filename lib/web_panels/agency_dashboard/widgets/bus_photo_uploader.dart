import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/services/bus_image_service.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/widgets/bus_photo_image.dart';
import 'package:bus_service/core/widgets/premium_form_dialog.dart';

/// Smart HD photo uploader for Bus Exterior, Interior, and Sleeper Berths.
/// Automatically compresses camera/gallery images in a background isolate to crisp
/// ~1280px HD JPEG Data URIs (~80-125 KB) to save Firebase quota & stay well under 1 MB/doc.
class BusPhotoUploaderSection extends StatefulWidget {
  final Color primaryColor;
  final String exteriorUrl;
  final String interiorUrl;
  final List<String> berthUrls;
  final ValueChanged<String> onExteriorChanged;
  final ValueChanged<String> onInteriorChanged;
  final ValueChanged<List<String>> onBerthsChanged;

  const BusPhotoUploaderSection({
    super.key,
    required this.primaryColor,
    required this.exteriorUrl,
    required this.interiorUrl,
    required this.berthUrls,
    required this.onExteriorChanged,
    required this.onInteriorChanged,
    required this.onBerthsChanged,
  });

  @override
  State<BusPhotoUploaderSection> createState() =>
      _BusPhotoUploaderSectionState();
}

class _BusPhotoUploaderSectionState extends State<BusPhotoUploaderSection> {
  final Map<String, String> _slotStats = {};
  bool _busy = false;
  String? _error;

  static const int _maxTotalPhotoKb = 760;

  int get _totalKb => BusImageService.estimateBusPhotosKb(
        exterior: widget.exteriorUrl,
        interior: widget.interiorUrl,
        berths: widget.berthUrls,
      );

  Future<void> _pickPhoto({
    required String slotKey,
    required ImageSource source,
    required bool isBerth,
    required ValueChanged<CompressedBusPhoto> onPicked,
  }) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await BusImageService.pickAndCompressBusPhoto(
        source: source,
        isBerth: isBerth,
      );
      if (!mounted) return;
      if (result == null) {
        setState(() => _busy = false);
        return;
      }

      final previousSlotKb = slotKey == 'exterior'
          ? (widget.exteriorUrl.length / 1024).ceil()
          : (slotKey == 'interior'
              ? (widget.interiorUrl.length / 1024).ceil()
              : 0);
      final incomingKb = (result.dataUrl.length / 1024).ceil();
      final projectedKb = _totalKb - previousSlotKb + incomingKb;

      if (projectedKb > _maxTotalPhotoKb) {
        final l10n = AppL10n.read(context);
        setState(() {
          _busy = false;
          _error = l10n.photoSizeLimitError(_maxTotalPhotoKb);
        });
        return;
      }

      setState(() {
        _slotStats[slotKey] = result.summaryBadge;
        _busy = false;
      });
      onPicked(result);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = AppL10n.read(context).photoProcessError(e);
        });
      }
    }
  }

  Future<void> _promptUrlInput({
    required String title,
    required String initialValue,
    required ValueChanged<String> onApply,
  }) async {
    final l10n = AppL10n.read(context);
    final ctrl = TextEditingController(
      text: BusImageService.isDataImageUrl(initialValue) ? '' : initialValue,
    );
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => PremiumFormDialog(
        title: l10n.photoUrlDialogTitle(title),
        subtitle: l10n.pasteHttpsImageSub,
        icon: Icons.link_rounded,
        accentColor: widget.primaryColor,
        submitLabel: l10n.applyUrlBtn,
        maxWidth: 400,
        onSubmit: () => Navigator.pop(ctx, ctrl.text.trim()),
        child: TextField(
          controller: ctrl,
          decoration: premiumInputDecoration(
            ctx,
            label: l10n.imageUrlHttpsLabel,
            hint: 'https://example.com/bus.jpg',
            prefixIcon: Icons.link_rounded,
            accent: widget.primaryColor,
          ),
        ),
      ),
    );
    if (result != null) {
      onApply(result);
    }
  }

  Widget _buildSingleSlot({
    required String slotKey,
    required String title,
    required String subtitle,
    required String currentUrl,
    required ValueChanged<String> onChanged,
  }) {
    final l10n = AppL10n.of(context);
    final hasPhoto = currentUrl.trim().isNotEmpty;
    final stats = _slotStats[slotKey];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppDesign.surfaceSubtleOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppDesign.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: AppDesign.inkOf(context),
                      ),
                    ),
                    Text(
                      stats ??
                          (hasPhoto && BusImageService.isDataImageUrl(currentUrl)
                              ? l10n.hdCompressedSize((currentUrl.length * 0.75 / 1024).round())
                              : subtitle),
                      style: TextStyle(
                        fontSize: 11,
                        color: AppDesign.inkMutedOf(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (hasPhoto)
                IconButton(
                  tooltip: l10n.removePhotoTooltip,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 19),
                  onPressed: _busy
                      ? null
                      : () {
                          _slotStats.remove(slotKey);
                          onChanged('');
                        },
                ),
            ],
          ),
          if (hasPhoto) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 110,
              child: BusPhotoImage(
                imageUrl: currentUrl,
                height: 110,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                  ),
                  onPressed: _busy
                      ? null
                      : () => _pickPhoto(
                            slotKey: slotKey,
                            source: ImageSource.gallery,
                            isBerth: false,
                            onPicked: (res) => onChanged(res.dataUrl),
                          ),
                  icon: const Icon(Icons.photo_library_outlined, size: 15),
                  label: Text(
                    hasPhoto ? l10n.changeBtn : l10n.galleryBtn,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) ...[
                const SizedBox(width: 6),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                    ),
                    onPressed: _busy
                        ? null
                        : () => _pickPhoto(
                              slotKey: slotKey,
                              source: ImageSource.camera,
                              isBerth: false,
                              onPicked: (res) => onChanged(res.dataUrl),
                            ),
                    icon: const Icon(Icons.photo_camera_outlined, size: 15),
                    label: Text(
                      l10n.cameraBtn,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 6),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                ),
                onPressed: _busy
                    ? null
                    : () => _promptUrlInput(
                          title: title,
                          initialValue: currentUrl,
                          onApply: (val) {
                            _slotStats.remove(slotKey);
                            onChanged(val);
                          },
                        ),
                icon: const Icon(Icons.link_rounded, size: 15),
                label: Text(
                  l10n.urlBtn,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final totalKb = _totalKb;
    final budgetRatio = (totalKb / _maxTotalPhotoKb).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.add_a_photo_outlined, size: 16, color: widget.primaryColor),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                l10n.busHdPhotosHeader,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                  color: AppDesign.inkOf(context),
                ),
              ),
            ),
            AppDesign.statusBadge(
              label: '$totalKb / $_maxTotalPhotoKb KB',
              color: budgetRatio > 0.85 ? Colors.deepOrange : AppDesign.emerald,
            ),
          ],
        ),
        const SizedBox(height: 6),
        LinearProgressIndicator(
          value: budgetRatio,
          minHeight: 4,
          borderRadius: BorderRadius.circular(4),
          backgroundColor: AppDesign.borderOf(context),
          color: budgetRatio > 0.85 ? Colors.deepOrange : widget.primaryColor,
        ),
        if (_busy) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: widget.primaryColor,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                l10n.compressingHdImage,
                style: TextStyle(fontSize: 11.5, color: AppDesign.inkMutedOf(context)),
              ),
            ],
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 11.5)),
        ],
        const SizedBox(height: 10),
        _buildSingleSlot(
          slotKey: 'exterior',
          title: l10n.exteriorPhotoTitle,
          subtitle: l10n.autoScaled1280Sub,
          currentUrl: widget.exteriorUrl,
          onChanged: widget.onExteriorChanged,
        ),
        const SizedBox(height: 10),
        _buildSingleSlot(
          slotKey: 'interior',
          title: l10n.interiorSeatsPhotoTitle,
          subtitle: l10n.autoScaled1280Sub,
          currentUrl: widget.interiorUrl,
          onChanged: widget.onInteriorChanged,
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppDesign.surfaceSubtleOf(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppDesign.borderOf(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      l10n.berthSleeperPhotosOptional,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                        color: AppDesign.inkOf(context),
                      ),
                    ),
                  ),
                  if (widget.berthUrls.length < 2)
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: _busy
                          ? null
                          : () => _pickPhoto(
                                slotKey: 'berth_${widget.berthUrls.length}',
                                source: ImageSource.gallery,
                                isBerth: true,
                                onPicked: (res) => widget.onBerthsChanged([
                                  ...widget.berthUrls,
                                  res.dataUrl,
                                ]),
                              ),
                      icon: const Icon(Icons.add_photo_alternate_outlined, size: 16),
                      label: Text(l10n.addBtn),
                    ),
                ],
              ),
              if (widget.berthUrls.isEmpty)
                Text(
                  l10n.berthCurtainChargingHint,
                  style: TextStyle(fontSize: 11, color: AppDesign.inkMutedOf(context)),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < widget.berthUrls.length; i++)
                      Stack(
                        children: [
                          BusPhotoImage(
                            imageUrl: widget.berthUrls[i],
                            width: 110,
                            height: 76,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          Positioned(
                            top: 4,
                            right: 4,
                            child: InkWell(
                              onTap: _busy
                                  ? null
                                  : () {
                                      final updated = List<String>.from(widget.berthUrls)
                                        ..removeAt(i);
                                      widget.onBerthsChanged(updated);
                                    },
                              child: Container(
                                padding: const EdgeInsets.all(3),
                                decoration: const BoxDecoration(
                                  color: Colors.black54,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.close, size: 13, color: Colors.white),
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}
