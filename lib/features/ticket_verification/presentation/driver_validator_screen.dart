import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:io' show Platform;
import 'package:bus_service/core/config/app_config.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/widgets/language_switch_button.dart';
import 'passenger_scan_screen.dart';

class DriverValidatorScreen extends StatefulWidget {
  final String tripId;

  const DriverValidatorScreen({super.key, required this.tripId});

  @override
  State<DriverValidatorScreen> createState() => _DriverValidatorScreenState();
}

class _DriverValidatorScreenState extends State<DriverValidatorScreen> {
  MobileScannerController? _scannerController;
  final TextEditingController _manualTicketController = TextEditingController();
  final Map<String, Ticket> _manifestByTicketId = {};
  late final Stream<List<Ticket>> _manifestStream;
  bool _isProcessing = false;
  Timer? _overlayTimer;

  bool get _supportsNativeCameraScanner =>
      kIsWeb || Platform.isAndroid || Platform.isIOS || Platform.isMacOS;

  // Validation feedback state
  bool? _isSuccess;
  String? _statusMessage;
  String? _passengerName;
  String? _seatNumber;

  @override
  void initState() {
    super.initState();
    if (!_isTesting && _supportsNativeCameraScanner) {
      _scannerController = MobileScannerController();
    }
    _manifestStream = _isTesting
        ? Stream<List<Ticket>>.empty()
        : FirestoreService.instance.watchTripTickets(widget.tripId);
  }

  @override
  void dispose() {
    _scannerController?.dispose();
    _manualTicketController.dispose();
    _overlayTimer?.cancel();
    super.dispose();
  }

  bool get _isTesting => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  Future<void> _handleScannedData(String rawData) async {
    if (_isProcessing) return;

    setState(() {
      _isProcessing = true;
      _isSuccess = null;
      _statusMessage = null;
      _passengerName = null;
      _seatNumber = null;
    });

    try {
      String? ticketId;
      String? tripId;

      final trimmedRaw = rawData.trim();
      final urlTicketId = AppConfig.ticketIdFromUrl(trimmedRaw);
      if (urlTicketId != null) {
        ticketId = urlTicketId;
        if (!_isTesting) {
          final ticket = _manifestByTicketId[ticketId] ??
              await FirestoreService.instance.getTicket(ticketId);
          if (ticket == null) throw Exception(AppL10n.read(context).invalidTicketError);
          tripId = ticket.tripId;
        } else {
          tripId = widget.tripId;
        }
      } else if (!trimmedRaw.startsWith('{') && trimmedRaw.isNotEmpty) {
        ticketId = trimmedRaw.toUpperCase();
        if (!_isTesting) {
          final ticket = _manifestByTicketId[ticketId] ??
              await FirestoreService.instance.getTicket(ticketId);
          if (ticket == null) throw Exception(AppL10n.read(context).invalidTicketError);
          tripId = ticket.tripId;
        } else {
          tripId = widget.tripId;
        }
      } else {
        final payload = jsonDecode(trimmedRaw) as Map<String, dynamic>;
        ticketId = payload['ticketId'] as String?;
        tripId = payload['tripId'] as String?;
      }

      if (ticketId == null || tripId == null) {
        throw FormatException(AppL10n.read(context).invalidTicketError);
      }

      // 2. Validate ticket using active trip manifest cache first (saves extra Firestore reads per scan!)
      String passengerName = 'Unknown Passenger';
      String seatNumber = 'N/A';
      String ticketTripId = '';
      bool isAlreadyScanned = false;
      bool isCancelledTicket = false;

      if (!_isTesting) {
        final ticket = _manifestByTicketId[ticketId] ??
            await FirestoreService.instance.getTicket(ticketId, forceRefresh: true);
        if (ticket == null) {
          throw Exception(AppL10n.read(context).invalidTicketError);
        }
        final tenant = await FirestoreService.instance.getTenant(ticket.tenantId);
        if (tenant != null && (tenant.status == 'blocked' || !tenant.isActive)) {
          throw Exception(AppL10n.read(context).ticketAgencySuspendedTitle);
        }
        passengerName = ticket.passengerName;
        seatNumber = ticket.seatNumber;
        ticketTripId = ticket.tripId;
        isAlreadyScanned = ticket.isScanned;
        isCancelledTicket = ticket.isCancelled;
      } else {
        // Mock validations inside test environments
        ticketTripId = tripId;
        if (ticketId == 'mock-tck-wrong-trip') {
          ticketTripId = 'TR-OTHER';
        } else if (ticketId == 'mock-tck-already-scanned') {
          isAlreadyScanned = true;
        } else if (ticketId == 'mock-tck-cancelled') {
          isCancelledTicket = true;
        } else if (ticketId == 'mock-tck-not-found') {
          throw Exception(AppL10n.read(context).invalidTicketError);
        }
        passengerName = 'Jane Doe';
        seatNumber = '14A';
      }

      // 3. Validation Rules
      if (isCancelledTicket) {
        throw Exception(AppL10n.read(context).ticketCancelledScanTitle);
      }
      if (ticketTripId != widget.tripId) {
        throw Exception(AppL10n.read(context).invalidTicketError);
      }

      if (isAlreadyScanned) {
        throw Exception(AppL10n.read(context).ticketAlreadyUsedError);
      }

      // 4. Mark checked-in true in Firestore & update manifest cache
      if (!_isTesting) {
        await FirestoreService.instance.markTicketScanned(ticketId);
      }

      // 5. Emit Pleasant Auditory Cue & Haptics (Bypassed during tests)
      if (!_isTesting) {
        await SystemSound.play(SystemSoundType.click);
        await HapticFeedback.lightImpact();
      }

      // Show success overlay banner
      setState(() {
        _isSuccess = true;
        _statusMessage = AppL10n.read(context).checkedInBanner;
        _passengerName = passengerName;
        _seatNumber = seatNumber;
      });
    } catch (e) {
      // Show failed overlay banner
      setState(() {
        _isSuccess = false;
        final errMsg = e.toString().replaceFirst('Exception: ', '');
        if (errMsg.contains('not found') || errMsg.contains('format') || errMsg.contains('payload')) {
          _statusMessage = AppL10n.read(context).invalidTicketError;
        } else {
          _statusMessage = errMsg;
        }
      });
      // Emit error alert vibration/sound
      if (!_isTesting) {
        SystemSound.play(SystemSoundType.alert);
        HapticFeedback.vibrate();
      }
    } finally {
      // Auto dismiss verification overlay after 2.5 seconds to resume scans
      _overlayTimer = Timer(const Duration(milliseconds: 2500), () {
        if (mounted) {
          setState(() {
            _isSuccess = null;
            _statusMessage = null;
            _passengerName = null;
            _seatNumber = null;
            _isProcessing = false;
          });
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Single live trip manifest stream shared for both tally counter and zero-read QR checks.
    final Stream<List<int>> tallyStream = _isTesting
        ? Stream.value([2, 5])
        : _manifestStream.map((tickets) {
            _manifestByTicketId
              ..clear()
              ..addEntries(tickets.map((t) => MapEntry(t.id, t)));
            final active = tickets.where((t) => !t.isCancelled).toList();
            final total = active.length;
            final scanned = active.where((t) => t.isScanned).length;
            return [scanned, total];
          });

    final l10n = AppL10n.of(context);
    return Scaffold(
      backgroundColor: AppDesign.obsidian,
      appBar: AppBar(
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: AppDesign.premiumPageTitle(
            context,
            l10n.boardingVerificationTitle,
            accent: Colors.indigoAccent,
            fontSize: 18.5,
            onDarkSurface: true,
            showAccentBar: false,
          ),
        ),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 12),
            child: LanguageSwitchButton(onDarkSurface: true, compact: true),
          ),
        ],
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: Stack(
        children: [
          // 1. Mobile Camera Scanner
          Positioned.fill(
            child: _buildScannerView(),
          ),

          // 2. Translucent Overlay Shape
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                decoration: ShapeDecoration(
                  shape: QrScannerOverlayShape(
                    borderColor: _isSuccess == null
                        ? Colors.blue.shade600
                        : (_isSuccess! ? Colors.green : Colors.red),
                    borderRadius: 20,
                    borderLength: 30,
                    borderWidth: 8,
                    cutOutSize: math.min(
                      MediaQuery.of(context).size.width * 0.68,
                      MediaQuery.of(context).size.height * 0.42,
                    ),
                  ),
                ),
              ),
            ),
          ),

          // 3. Boarding Tally Counter (Sticky on top of scanner overlay)
          Positioned(
            top: 20,
            left: 20,
            right: 20,
            child: Center(
              child: StreamBuilder<List<int>>(
                stream: tallyStream,
                builder: (context, snapshot) {
                  final scannedCount = snapshot.data?[0] ?? 0;
                  final totalBooked = snapshot.data?[1] ?? 0;

                  final progress = totalBooked > 0 ? (scannedCount / totalBooked).clamp(0.0, 1.0) : 0.0;
                  return Container(
                    constraints: const BoxConstraints(maxWidth: 320),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                    decoration: AppDesign.darkGlassDecoration(
                      borderColor: Colors.blue.withValues(alpha: 0.45),
                      radius: 20,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          l10n.boardedCountTally(scannedCount, totalBooked),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                            letterSpacing: 0.3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 5,
                            backgroundColor: Colors.white.withValues(alpha: 0.16),
                            valueColor: const AlwaysStoppedAnimation<Color>(Colors.greenAccent),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),

          // 4. Status Verification Banner Overlay (Centered)
          if (_isSuccess != null)
            Positioned.fill(
              child: AnimatedOpacity(
                opacity: _isSuccess != null ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 200),
                child: Container(
                  color: Colors.black87,
                  child: Center(
                    child: Card(
                      color: _isSuccess! ? Colors.green.shade900 : Colors.red.shade900,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                      margin: const EdgeInsets.symmetric(horizontal: 32),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 32.0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _isSuccess! ? Icons.check_circle_outline : Icons.error_outline,
                              color: Colors.white,
                              size: 72,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              _statusMessage ?? '',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 20,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            if (_isSuccess! && _passengerName != null) ...[
                              const SizedBox(height: 16),
                              Text(
                                l10n.passengerLabel(_passengerName ?? ''),
                                style: const TextStyle(color: Colors.white70, fontSize: 15),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                l10n.seatNumberLabel(_seatNumber ?? ''),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // 5. Manual Scanning Status Text
          if (_isSuccess == null)
            Positioned(
              bottom: 60,
              left: 20,
              right: 20,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                  decoration: AppDesign.darkGlassDecoration(
                    borderColor: Colors.white.withValues(alpha: 0.16),
                    radius: 999,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_isProcessing)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      else
                        const Icon(Icons.qr_code_scanner, color: Colors.white70, size: 20),
                      const SizedBox(width: 12),
                      Text(
                        _isProcessing ? l10n.validatingTicket : l10n.readyToVerifyTickets,
                        style: const TextStyle(color: Colors.white, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildScannerView() {
    final l10n = AppL10n.of(context);
    if (_isTesting) {
      return Container(
        color: Colors.grey.shade900,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.qr_code_scanner, color: Colors.white24, size: 64),
            const SizedBox(height: 16),
            Text(
              l10n.driverScannerTestMode,
              style: const TextStyle(color: Colors.white70, fontSize: 16),
            ),
            const SizedBox(height: 24),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                  icon: const Icon(Icons.check, color: Colors.white),
                  label: Text(l10n.simulateValidScan, style: const TextStyle(color: Colors.white)),
                  onPressed: () {
                    _handleScannedData(
                      '{"ticketId": "mock-tck-valid", "tripId": "${widget.tripId}"}'
                    );
                  },
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
                  icon: const Icon(Icons.warning, color: Colors.white),
                  label: Text(l10n.simulateWrongTrip, style: const TextStyle(color: Colors.white)),
                  onPressed: () {
                    _handleScannedData(
                      '{"ticketId": "mock-tck-wrong-trip", "tripId": "${widget.tripId}"}'
                    );
                  },
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.purple),
                  icon: const Icon(Icons.repeat, color: Colors.white),
                  label: Text(l10n.simulateRecheck, style: const TextStyle(color: Colors.white)),
                  onPressed: () {
                    _handleScannedData(
                      '{"ticketId": "mock-tck-already-scanned", "tripId": "${widget.tripId}"}'
                    );
                  },
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                  icon: const Icon(Icons.error, color: Colors.white),
                  label: Text(l10n.simulateInvalid, style: const TextStyle(color: Colors.white)),
                  onPressed: () {
                    _handleScannedData(
                      '{"ticketId": "mock-tck-not-found", "tripId": "${widget.tripId}"}'
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      );
    }

    if (!_supportsNativeCameraScanner || _scannerController == null) {
      return Container(
        color: AppDesign.obsidian,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.qr_code_scanner_rounded,
                  color: Colors.white.withValues(alpha: 0.72),
                  size: 54,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _manualTicketController,
                  style: const TextStyle(color: Colors.white),
                  onSubmitted: (val) {
                    if (val.trim().isNotEmpty) _handleScannedData(val.trim());
                  },
                  decoration: InputDecoration(
                    hintText: l10n.enterTicketIdManuallyHint,
                    hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.55)),
                    prefixIcon: const Icon(Icons.confirmation_number_outlined, color: Colors.white70),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.check_circle_outline, color: Colors.greenAccent),
                      onPressed: () {
                        final val = _manualTicketController.text.trim();
                        if (val.isNotEmpty) _handleScannedData(val);
                      },
                    ),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.08),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return MobileScanner(
      controller: _scannerController!,
      onDetect: (capture) {
        final List<Barcode> barcodes = capture.barcodes;
        for (final barcode in barcodes) {
          final rawVal = barcode.rawValue;
          if (rawVal != null) {
            _handleScannedData(rawVal);
            break;
          }
        }
      },
    );
  }
}
