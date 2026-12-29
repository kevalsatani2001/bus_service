import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/sos_service.dart';
import 'package:bus_service/core/theme/app_design.dart';

/// Opens the 1-tap Highway Emergency / SOS modal sheet for Driver & Conductor.
Future<void> showDriverSosSheet(
  BuildContext context, {
  required Trip trip,
  required String driverName,
  required String driverPhone,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => DriverSosSheet(
      trip: trip,
      driverName: driverName,
      driverPhone: driverPhone,
    ),
  );
}

class DriverSosSheet extends StatefulWidget {
  final Trip trip;
  final String driverName;
  final String driverPhone;

  const DriverSosSheet({
    super.key,
    required this.trip,
    required this.driverName,
    required this.driverPhone,
  });

  @override
  State<DriverSosSheet> createState() => _DriverSosSheetState();
}

class _DriverSosSheetState extends State<DriverSosSheet> {
  final _noteCtrl = TextEditingController();

  SosEmergencyType _selectedType = SosEmergencyType.breakdown;
  double? _lat;
  double? _lng;
  bool _locating = true;
  bool _sending = false;
  Tenant? _tenant;
  String _busNumber = '';
  String _routeName = '';
  SosAlert? _activeAlert;

  @override
  void initState() {
    super.initState();
    _bootstrapContext();
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _bootstrapContext() async {
    final fs = FirestoreService.instance;
    final tenantFuture = fs.getTenant(widget.trip.tenantId);
    final busesFuture = fs.getBuses(widget.trip.tenantId);
    final routesFuture = fs.getRoutes(widget.trip.tenantId);
    final coordsFuture =
        SosService.instance.captureCurrentCoordinates(fallbackTrip: widget.trip);

    final results = await Future.wait([
      tenantFuture,
      busesFuture,
      routesFuture,
    ]);
    final coords = await coordsFuture;
    if (!mounted) return;

    final tenant = results[0] as Tenant?;
    final buses = results[1] as List<Bus>;
    final routes = results[2] as List<BusRoute>;
    final bus = buses.where((b) => b.id == widget.trip.busId).firstOrNull;
    final route = routes.where((r) => r.id == widget.trip.routeId).firstOrNull;

    final existing = SosService.instance.activeAlertsNotifier.value
        .where((a) => a.tripId == widget.trip.id && a.isLiveAlert)
        .firstOrNull;

    setState(() {
      _tenant = tenant;
      _busNumber = bus?.busNumber ?? widget.trip.busId;
      _routeName = route?.name ?? widget.trip.routeId;
      _lat = coords.$1;
      _lng = coords.$2;
      _locating = false;
      if (existing != null) {
        _activeAlert = existing;
        _selectedType = existing.type;
        if (_noteCtrl.text.isEmpty && existing.note.isNotEmpty) {
          _noteCtrl.text = existing.note;
        }
      }
    });
  }

  Future<void> _launchDial(String rawPhone, AppL10n l10n) async {
    final cleaned = rawPhone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.sosNoAgencyPhoneErr)),
      );
      return;
    }
    try {
      await launchUrl(Uri.parse('tel:$cleaned'));
    } catch (_) {}
  }

  Future<void> _launchWhatsApp(AppL10n l10n) async {
    final target = _tenant?.effectiveEmergencyPhone ?? '';
    final msg = SosService.buildEmergencyShareText(
      l10n: l10n,
      busNumber: _busNumber.isNotEmpty ? _busNumber : widget.trip.busId,
      tripId: widget.trip.id,
      routeName: _routeName,
      type: _activeAlert?.type ?? _selectedType,
      driverName: widget.driverName,
      driverPhone: widget.driverPhone,
      note: _noteCtrl.text.trim(),
      lat: _activeAlert?.latitude ?? _lat,
      lng: _activeAlert?.longitude ?? _lng,
    );
    try {
      await launchUrl(
        SosService.buildWhatsAppSosUrl(targetPhone: target, message: msg),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {}
  }

  Future<void> _launchSms(AppL10n l10n) async {
    final target = _tenant?.effectiveEmergencyPhone ?? '';
    final msg = SosService.buildEmergencyShareText(
      l10n: l10n,
      busNumber: _busNumber.isNotEmpty ? _busNumber : widget.trip.busId,
      tripId: widget.trip.id,
      routeName: _routeName,
      type: _activeAlert?.type ?? _selectedType,
      driverName: widget.driverName,
      driverPhone: widget.driverPhone,
      note: _noteCtrl.text.trim(),
      lat: _activeAlert?.latitude ?? _lat,
      lng: _activeAlert?.longitude ?? _lng,
    );
    try {
      await launchUrl(
        SosService.buildSmsSosUrl(targetPhone: target, message: msg),
      );
    } catch (_) {}
  }

  Future<void> _triggerSos(AppL10n l10n) async {
    if (_sending) return;
    setState(() => _sending = true);

    final delayEstimate = _selectedType == SosEmergencyType.breakdown
        ? 45
        : (_selectedType == SosEmergencyType.traffic ? 30 : 25);

    try {
      final alert = await SosService.instance.triggerSos(
        trip: widget.trip,
        busNumber: _busNumber.isNotEmpty ? _busNumber : widget.trip.busId,
        routeName: _routeName,
        driverName: widget.driverName,
        driverPhone: widget.driverPhone,
        type: _selectedType,
        note: _noteCtrl.text.trim(),
        delayMinutes: delayEstimate,
        latitude: _lat,
        longitude: _lng,
        calmPublicMessage: l10n.sosPublicCalmMessage(
          _selectedType.name,
          delayEstimate,
        ),
      );
      if (mounted) {
        setState(() {
          _activeAlert = alert;
          _sending = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _resolveActive(AppL10n l10n) async {
    final alert = _activeAlert;
    if (alert == null || _sending) return;
    setState(() => _sending = true);
    await SosService.instance.resolveSos(alert);
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.sosResolvedSnack),
        backgroundColor: Colors.green.shade700,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final emergencyPhone = _tenant?.effectiveEmergencyPhone ?? '';
    final backupPhone = _tenant?.backupHelplinePhone?.trim() ?? '';

    final categories = [
      (SosEmergencyType.breakdown, Icons.build_circle_outlined, const Color(0xFFD97706)),
      (SosEmergencyType.accident, Icons.emergency_rounded, const Color(0xFFDC2626)),
      (SosEmergencyType.medical, Icons.local_hospital_rounded, const Color(0xFFBE123C)),
      (SosEmergencyType.traffic, Icons.traffic_rounded, const Color(0xFFEA580C)),
    ];

    final presets = [
      l10n.sosPresetTyre,
      l10n.sosPresetEngine,
      l10n.sosPresetTraffic,
      l10n.sosPresetMedical,
    ];

    return SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Container(
            margin: EdgeInsets.only(
              top: 40,
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            decoration: BoxDecoration(
              color: AppDesign.surfaceOf(context),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              border: Border.all(color: const Color(0xFFDC2626).withValues(alpha: 0.35)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 28,
                  offset: const Offset(0, -6),
                ),
              ],
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppDesign.borderOf(context),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFDC2626).withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.sos_rounded,
                          color: Color(0xFFDC2626),
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.sosSheetTitle,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                color: AppDesign.inkOf(context),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              l10n.sosSheetSubtitle,
                              style: TextStyle(
                                fontSize: 12,
                                color: AppDesign.inkMutedOf(context),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: AppDesign.surfaceSubtleOf(context),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppDesign.borderOf(context)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _locating
                              ? Icons.gps_not_fixed_rounded
                              : (_lat != null
                                  ? Icons.my_location_rounded
                                  : Icons.location_off_rounded),
                          size: 16,
                          color: _lat != null ? AppDesign.emerald : Colors.orange,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _locating
                                ? l10n.sosLocationPending
                                : (_lat != null && _lng != null
                                    ? l10n.sosLocationCaptured(_lat!, _lng!)
                                    : l10n.sosLocationUnavailable),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppDesign.inkOf(context),
                            ),
                          ),
                        ),
                        Text(
                          _busNumber.isNotEmpty ? _busNumber : widget.trip.id,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: AppDesign.inkMutedOf(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_activeAlert != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDC2626).withValues(alpha: 0.11),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: const Color(0xFFDC2626).withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.notifications_active_rounded,
                            color: Color(0xFFDC2626),
                            size: 22,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              l10n.sosSentTitle,
                              style: const TextStyle(
                                color: Color(0xFFDC2626),
                                fontWeight: FontWeight.w900,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    childAspectRatio: 2.35,
                    children: categories.map((item) {
                      final type = item.$1;
                      final icon = item.$2;
                      final color = item.$3;
                      final selected = _selectedType == type;
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() => _selectedType = type),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: selected
                                ? color.withValues(alpha: 0.16)
                                : AppDesign.surfaceSubtleOf(context),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: selected ? color : AppDesign.borderOf(context),
                              width: selected ? 1.8 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(icon, color: color, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  l10n.sosTypeLabel(type.name),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: AppDesign.inkOf(context),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: presets
                        .map(
                          (p) => ActionChip(
                            visualDensity: VisualDensity.compact,
                            label: Text(p, style: const TextStyle(fontSize: 11.5)),
                            onPressed: () => setState(() => _noteCtrl.text = p),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _noteCtrl,
                    maxLines: 2,
                    maxLength: 200,
                    decoration: InputDecoration(
                      labelText: l10n.sosNoteLabel,
                      hintText: l10n.sosNoteHint,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFDC2626),
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: const Color(0xFFDC2626).withValues(alpha: 0.80),
                      disabledForegroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _sending ? null : () => _triggerSos(l10n),
                    icon: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.campaign_rounded),
                    label: Text(
                      l10n.sosSendBtn,
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppDesign.adaptiveAccent(context, Colors.green.shade800),
                            side: BorderSide(
                              color: AppDesign.adaptiveAccent(context, Colors.green.shade400),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.phone_in_talk_rounded, size: 18),
                          label: Text(
                            emergencyPhone.isNotEmpty
                                ? '${l10n.sosCallNightHelpline} ($emergencyPhone)'
                                : l10n.sosCallNightHelpline,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          onPressed: () => _launchDial(emergencyPhone, l10n),
                        ),
                      ),
                      if (backupPhone.isNotEmpty)
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.support_agent_rounded, size: 18),
                            label: Text(
                              '${l10n.sosCallBackupHelpline} ($backupPhone)',
                              overflow: TextOverflow.ellipsis,
                            ),
                            onPressed: () => _launchDial(backupPhone, l10n),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.chat_rounded, size: 17, color: Color(0xFF16A34A)),
                          label: Text(
                            l10n.sosShareWhatsAppBtn,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                          onPressed: () => _launchWhatsApp(l10n),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.sms_outlined, size: 17, color: Colors.indigo),
                          label: Text(
                            l10n.sosShareSmsBtn,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                          onPressed: () => _launchSms(l10n),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton.icon(
                          icon: const Icon(Icons.local_police_outlined, size: 16, color: Colors.redAccent),
                          label: Text(
                            l10n.sosCallPolice112,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                          onPressed: () => _launchDial('112', l10n),
                        ),
                      ),
                      Expanded(
                        child: TextButton.icon(
                          icon: const Icon(Icons.medical_services_outlined, size: 16, color: Colors.redAccent),
                          label: Text(
                            l10n.sosCallAmbulance108,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                          onPressed: () => _launchDial('108', l10n),
                        ),
                      ),
                    ],
                  ),
                  if (_activeAlert != null) ...[
                    const SizedBox(height: 6),
                    TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: Colors.green.shade700),
                      icon: const Icon(Icons.check_circle_outline_rounded),
                      label: Text(
                        l10n.sosResolveBtn,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      onPressed: _sending ? null : () => _resolveActive(l10n),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
