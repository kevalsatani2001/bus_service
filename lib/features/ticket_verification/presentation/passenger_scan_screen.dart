import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:io' show Platform;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:bus_service/core/blocs/theme_bloc.dart';
import 'package:bus_service/core/config/app_config.dart';
import 'package:bus_service/core/config/app_flavor.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/widgets/language_switch_button.dart';
import 'package:bus_service/core/widgets/theme_toggle_button.dart';

class PassengerScanScreen extends StatefulWidget {
  const PassengerScanScreen({super.key});

  @override
  State<PassengerScanScreen> createState() => _PassengerScanScreenState();
}

class _PassengerScanScreenState extends State<PassengerScanScreen> {
  MobileScannerController? _scannerController;
  final TextEditingController _ticketIdController = TextEditingController();
  bool _isProcessing = false;

  bool get _supportsNativeCameraScanner =>
      kIsWeb || Platform.isAndroid || Platform.isIOS || Platform.isMacOS;

  @override
  void initState() {
    super.initState();
    if (!_isTesting && _supportsNativeCameraScanner) {
      _scannerController = MobileScannerController();
    }
  }

  @override
  void dispose() {
    _scannerController?.dispose();
    _ticketIdController.dispose();
    super.dispose();
  }

  bool get _isTesting => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  Color _parseHexColor(String hex) {
    try {
      final buffer = StringBuffer();
      if (hex.length == 6 || hex.length == 7) buffer.write('ff');
      buffer.write(hex.replaceFirst('#', ''));
      return Color(int.parse(buffer.toString(), radix: 16));
    } catch (_) {
      return Colors.indigo;
    }
  }

  Future<void> _handleScannedData(String rawData) async {
    if (_isProcessing) return;

    setState(() {
      _isProcessing = true;
    });

    try {
      String? ticketId;
      String? tenantId;

      // Support public tracking URL QR (mytravels.com/track/TICK-1042)
      final urlTicketId = AppConfig.ticketIdFromUrl(rawData);
      if (urlTicketId != null) {
        ticketId = urlTicketId;
        if (!_isTesting) {
          final ticket = await FirestoreService.instance.getTicket(ticketId);
          tenantId = ticket?.tenantId ?? 'T1';
        } else {
          tenantId = 'T1';
        }
      } else {
        // Legacy JSON payload
        final payload = jsonDecode(rawData) as Map<String, dynamic>;
        tenantId = payload['tenantId'] as String?;
        ticketId = payload['ticketId'] as String?;
      }

      if (tenantId == null || ticketId == null) {
        throw const FormatException('Invalid QR code payload structure');
      }

      // 2. Fetch Tenant branding configs using cached FirestoreService
      String themeColorHex = '#3F51B5';
      String? logoUrl;
      String tenantName = 'Multi-Tenant Agency';

      if (!_isTesting) {
        final tenant = await FirestoreService.instance.getTenant(tenantId);
        if (tenant != null) {
          if (tenant.status == 'blocked' || !tenant.isActive) {
            throw Exception(AppL10n.read(context).ticketAgencySuspendedTitle);
          }
          themeColorHex = tenant.themeColorHex.isNotEmpty ? tenant.themeColorHex : '#3F51B5';
          logoUrl = tenant.logoUrl;
          tenantName = tenant.name;
        }
      } else {
        // Mock configurations for unit testing environment
        if (tenantId == 'mock-tenant-custom') {
          themeColorHex = '#E91E63'; // custom pink
          tenantName = 'Custom Test Agency';
        }
      }

      // 3. Update active theme color on-the-fly via ThemeBloc
      final activeColor = _parseHexColor(themeColorHex);
      if (mounted) {
        context.read<ThemeBloc>().add(ThemeLoadTenant(
          color: activeColor,
          logoUrl: logoUrl,
          tenantName: tenantName,
        ));
      }

      // 4. Navigate seamlessly to trip details view
      if (mounted) {
        context.go('/passenger/trip-details/$ticketId');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppL10n.read(context).invalidQrTicketSnack(e)),
            backgroundColor: Colors.red.shade600,
          ),
        );
      }
      setState(() {
        _isProcessing = false;
      });
    }
  }

  Future<void> _handleManualTicketId(String rawInput) async {
    final extracted = AppConfig.ticketIdFromUrl(rawInput) ?? rawInput.trim();
    if (extracted.isEmpty) return;
    if (_isProcessing) return;

    setState(() {
      _isProcessing = true;
    });

    try {
      String resolvedTicketId = extracted;
      String tenantId = 'mock-tenant-custom';
      String themeColorHex = '#3F51B5';
      String? logoUrl;
      String tenantName = 'Multi-Tenant Agency';

      if (!_isTesting) {
        final ticket = await FirestoreService.instance.getTicket(
          resolvedTicketId,
          tryUppercaseFallback: true,
        );
        if (ticket == null) {
          throw Exception(AppL10n.read(context).ticketNotFoundDb(resolvedTicketId));
        }
        resolvedTicketId = ticket.id;
        tenantId = ticket.tenantId;

        final tenant = await FirestoreService.instance.getTenant(tenantId);
        if (tenant != null) {
          if (tenant.status == 'blocked' || !tenant.isActive) {
            throw Exception(AppL10n.read(context).ticketAgencySuspendedTitle);
          }
          themeColorHex = tenant.themeColorHex.isNotEmpty ? tenant.themeColorHex : '#3F51B5';
          logoUrl = tenant.logoUrl;
          tenantName = tenant.name;
        }
      } else {
        if (resolvedTicketId == 'TCK-MOCK-999') {
          tenantId = 'mock-tenant-custom';
          themeColorHex = '#E91E63';
          tenantName = 'Custom Test Agency';
        }
      }

      final activeColor = _parseHexColor(themeColorHex);
      if (mounted) {
        context.read<ThemeBloc>().add(ThemeLoadTenant(
          color: activeColor,
          logoUrl: logoUrl,
          tenantName: tenantName,
        ));
      }

      if (mounted) {
        context.go('/passenger/trip-details/$resolvedTicketId');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppL10n.read(context).errorLocatingTicket(
                e.toString().replaceFirst('Exception: ', ''),
              ),
            ),
            backgroundColor: Colors.red.shade600,
          ),
        );
      }
      setState(() {
        _isProcessing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final themeColor = context.watch<ThemeBloc>().state.themeColor;
    final size = MediaQuery.of(context).size;
    final cutOut = math.min(size.width * 0.68, size.height * 0.36);

    if (size.width >= 860) {
      final isDark = AppDesign.isDark(context);
      return Scaffold(
        backgroundColor: AppDesign.canvasOf(context),
        body: AppDesign.ambientBackdrop(
          context,
          accent: themeColor,
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1020),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Minimalist Top Utility Bar matching RoleLoginScreen
                    Padding(
                      padding: const EdgeInsets.only(bottom: 18),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!AppFlavorConfig.isSingleRole || context.canPop()) ...[
                                InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () => context.canPop()
                                      ? context.pop()
                                      : context.go('/'),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 7),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.arrow_back_rounded,
                                          size: 16,
                                          color: AppDesign.inkOf(context),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          l10n.hubBackBtn,
                                          style: TextStyle(
                                            color: AppDesign.inkOf(context),
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                Container(
                                  width: 1,
                                  height: 18,
                                  margin:
                                      const EdgeInsets.symmetric(horizontal: 10),
                                  color: AppDesign.borderOf(context),
                                ),
                              ],
                              AppDesign.brandLogoBadge(
                                size: 28,
                                radius: 8,
                                accent: themeColor,
                              ),
                              const SizedBox(width: 9),
                              Text(
                                'Yatra Pulse',
                                style: TextStyle(
                                  color: AppDesign.inkOf(context),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ThemeModeButton(
                                  onDarkSurface: isDark, compact: true),
                              const SizedBox(width: 8),
                              LanguageSwitchButton(
                                  onDarkSurface: isDark, compact: true),
                            ],
                          ),
                        ],
                      ),
                    ),
                    // Unified Architectural Split Surface
                    Container(
                      decoration: BoxDecoration(
                        color: AppDesign.surfaceOf(context),
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : Colors.black.withValues(alpha: 0.07),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black
                                .withValues(alpha: isDark ? 0.48 : 0.08),
                            blurRadius: 42,
                            offset: const Offset(0, 20),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(28),
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Left Panel: full-bleed boarding pass photography + editorial overlay
                              Expanded(
                                flex: 10,
                                child: ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(minHeight: 490),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Image.asset(
                                        'assets/images/qr_boarding_pass.jpg',
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) =>
                                            const SizedBox.shrink(),
                                      ),
                                      DecoratedBox(
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            stops: const [0.0, 0.42, 0.74, 1.0],
                                            colors: [
                                              const Color(0xFF060A13)
                                                  .withValues(alpha: 0.14),
                                              const Color(0xFF060A13)
                                                  .withValues(alpha: 0.36),
                                              const Color(0xFF060A13)
                                                  .withValues(alpha: 0.85),
                                              const Color(0xFF060A13)
                                                  .withValues(alpha: 0.96),
                                            ],
                                          ),
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.all(34),
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.end,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                AppDesign.liveDot(
                                                  color: AppDesign.emerald,
                                                  size: 7,
                                                ),
                                                const SizedBox(width: 8),
                                                Flexible(
                                                  child: Text(
                                                    l10n.liveTelemetryReady,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color: Colors.white
                                                          .withValues(
                                                              alpha: 0.85),
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      letterSpacing: 1.2,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 12),
                                            Text(
                                              l10n.scanQrTicketTitle,
                                              style: const TextStyle(
                                                fontSize: 28,
                                                fontWeight: FontWeight.w800,
                                                color: Colors.white,
                                                letterSpacing: -0.6,
                                                height: 1.18,
                                              ),
                                            ),
                                            const SizedBox(height: 8),
                                            Text(
                                              l10n.scanOrEnterTickHint,
                                              style: TextStyle(
                                                color: Colors.white
                                                    .withValues(alpha: 0.76),
                                                fontSize: 13.5,
                                                height: 1.45,
                                              ),
                                            ),
                                            const SizedBox(height: 22),
                                            Container(
                                              height: 1,
                                              color: Colors.white
                                                  .withValues(alpha: 0.14),
                                            ),
                                            const SizedBox(height: 18),
                                            for (final item in [
                                              (
                                                Icons.qr_code_scanner_rounded,
                                                l10n.alignTicketQrBounds
                                              ),
                                              (
                                                Icons.radar_rounded,
                                                l10n.featureLiveRadarTitle
                                              ),
                                              (
                                                Icons.chat_outlined,
                                                l10n.tagWhatsappQr
                                              ),
                                            ])
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                    bottom: 10),
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                      item.$1,
                                                      size: 16,
                                                      color: themeColor,
                                                    ),
                                                    const SizedBox(width: 10),
                                                    Expanded(
                                                      child: Text(
                                                        item.$2,
                                                        style: TextStyle(
                                                          color: Colors.white
                                                              .withValues(
                                                                  alpha: 0.90),
                                                          fontSize: 13,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              // Right Panel: Calm QR viewfinder & manual lookup studio
                              Expanded(
                                flex: 10,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: AppDesign.surfaceOf(context),
                                    border: Border(
                                      left: BorderSide(
                                        color: isDark
                                            ? Colors.white
                                                .withValues(alpha: 0.06)
                                            : Colors.black
                                                .withValues(alpha: 0.05),
                                      ),
                                    ),
                                  ),
                                  padding:
                                      const EdgeInsets.fromLTRB(34, 34, 34, 32),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        l10n.alignTicketQrBounds,
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                          color: AppDesign.inkOf(context),
                                        ),
                                      ),
                                      const SizedBox(height: 14),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(18),
                                        child: SizedBox(
                                          height: 230,
                                          child: Stack(
                                            fit: StackFit.expand,
                                            children: [
                                              _buildScannerView(),
                                              IgnorePointer(
                                                child: Container(
                                                  decoration: ShapeDecoration(
                                                    shape:
                                                        QrScannerOverlayShape(
                                                      borderColor: themeColor,
                                                      borderRadius: 16,
                                                      borderLength: 24,
                                                      borderWidth: 6,
                                                      cutOutSize: 160,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 18),
                                      TextField(
                                        controller: _ticketIdController,
                                        onSubmitted: _handleManualTicketId,
                                        decoration: InputDecoration(
                                          hintText:
                                              l10n.enterTicketIdManuallyHint,
                                          prefixIcon: Icon(
                                            Icons.confirmation_number_outlined,
                                            color: themeColor,
                                          ),
                                          filled: true,
                                          fillColor: AppDesign.surfaceSubtleOf(
                                              context),
                                          border: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(14),
                                            borderSide: BorderSide(
                                              color:
                                                  AppDesign.borderOf(context),
                                            ),
                                          ),
                                          enabledBorder: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(14),
                                            borderSide: BorderSide(
                                              color:
                                                  AppDesign.borderOf(context),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 14),
                                      AppDesign.primaryButton(
                                        label: l10n.track,
                                        color: themeColor,
                                        icon: Icons.radar_rounded,
                                        loading: _isProcessing,
                                        onPressed: () => _handleManualTicketId(
                                            _ticketIdController.text),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppDesign.obsidian,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: (!AppFlavorConfig.isSingleRole || context.canPop())
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                onPressed: () => context.canPop() ? context.pop() : context.go('/'),
              )
            : null,
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: AppDesign.premiumPageTitle(
            context,
            l10n.scanQrTicketTitle,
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
          // 1. Mobile Camera Scanner / Mock Testing View
          Positioned.fill(
            child: _buildScannerView(),
          ),

          // 2. Translucent Overlay with scan target box
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                decoration: ShapeDecoration(
                  shape: QrScannerOverlayShape(
                    borderColor: themeColor,
                    borderRadius: 20,
                    borderLength: 30,
                    borderWidth: 8,
                    cutOutSize: cutOut,
                  ),
                ),
              ),
            ),
          ),

          // 3. Passenger controls container at the bottom
          Positioned(
            bottom: 30,
            left: 20,
            right: 20,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Frosted Glass Manual Entry & Info card
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: AppDesign.darkGlassDecoration(
                    borderColor: themeColor.withValues(alpha: 0.55),
                    radius: 22,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(9),
                            child: Image.asset(
                              'assets/images/qr_boarding_pass.jpg',
                              width: 34,
                              height: 34,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Icon(
                                Icons.qr_code_2_rounded,
                                color: themeColor,
                                size: 20,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              _isProcessing ? l10n.verifyingTicket : l10n.alignTicketQrBounds,
                              style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      
                      // Manual Input Field Row
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 46,
                              child: TextField(
                                controller: _ticketIdController,
                                onSubmitted: _handleManualTicketId,
                                style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w500),
                                decoration: InputDecoration(
                                  hintText: l10n.enterTicketIdManuallyHint,
                                  hintStyle: const TextStyle(color: Colors.white54, fontSize: 12.5),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  filled: true,
                                  fillColor: Colors.white.withValues(alpha: 0.10),
                                  enabledBorder: OutlineInputBorder(
                                    borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.22), width: 1),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderSide: BorderSide(color: themeColor, width: 1.7),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          SizedBox(
                            height: 46,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: themeColor,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: () => _handleManualTicketId(_ticketIdController.text),
                              child: const Icon(Icons.arrow_forward_rounded, size: 20),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScannerView() {
    if (_isTesting) {
      return Container(
        color: AppDesign.obsidian,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Opacity(
              opacity: 0.32,
              child: Image.asset(
                'assets/images/qr_boarding_pass.jpg',
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.videocam_off_outlined, color: Colors.white38, size: 58),
                  const SizedBox(height: 14),
                  Text(
                    AppL10n.of(context).cameraViewTestingMode,
                    style: const TextStyle(color: Colors.white70, fontSize: 16),
                  ),
                  const SizedBox(height: 22),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.qr_code),
                    label: Text(AppL10n.of(context).simulateScanTicket),
                    onPressed: () {
                      _handleScannedData(
                        '{"tenantId": "mock-tenant-custom", "tripId": "TR001", "ticketId": "TCK-MOCK-999"}'
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (!_supportsNativeCameraScanner || _scannerController == null) {
      return Container(
        color: AppDesign.obsidian,
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.qr_code_2_rounded,
                color: Colors.white.withValues(alpha: 0.72),
                size: 52,
              ),
              const SizedBox(height: 12),
              Text(
                AppL10n.of(context).enterTicketIdManuallyHint,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.8),
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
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

/// Custom shape overlay simulating the scanner alignment crosshairs
class QrScannerOverlayShape extends ShapeBorder {
  final Color borderColor;
  final double borderWidth;
  final double borderLength;
  final double borderRadius;
  final double cutOutSize;

  const QrScannerOverlayShape({
    this.borderColor = Colors.indigo,
    this.borderWidth = 8.0,
    this.borderLength = 30.0,
    this.borderRadius = 20.0,
    this.cutOutSize = 250.0,
  });

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) {
    return Path()
      ..addOval(Rect.fromCircle(
        center: rect.center,
        radius: cutOutSize / 2,
      ));
  }

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    return Path()..addRect(rect);
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final width = rect.width;
    final height = rect.height;
    final size = cutOutSize;

    final left = (width - size) / 2;
    final top = (height - size) / 2;
    final right = left + size;
    final bottom = top + size;

    final paint = Paint()
      ..color = Colors.black.withOpacity(0.5)
      ..style = PaintingStyle.fill;

    // Draw dark overlay borders around scanner viewport
    canvas.drawRect(Rect.fromLTRB(0, 0, width, top), paint);
    canvas.drawRect(Rect.fromLTRB(0, top, left, bottom), paint);
    canvas.drawRect(Rect.fromLTRB(right, top, width, bottom), paint);
    canvas.drawRect(Rect.fromLTRB(0, bottom, width, height), paint);

    final borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = borderWidth
      ..strokeCap = StrokeCap.round;

    final radius = Radius.circular(borderRadius);

    // Draw top left corner
    canvas.drawPath(
      Path()
        ..moveTo(left + borderLength, top)
        ..lineTo(left + borderRadius, top)
        ..arcToPoint(Offset(left, top + borderRadius), radius: radius)
        ..lineTo(left, top + borderLength),
      borderPaint,
    );

    // Draw top right corner
    canvas.drawPath(
      Path()
        ..moveTo(right - borderLength, top)
        ..lineTo(right - borderRadius, top)
        ..arcToPoint(Offset(right, top + borderRadius), radius: radius, clockwise: false)
        ..lineTo(right, top + borderLength),
      borderPaint,
    );

    // Draw bottom left corner
    canvas.drawPath(
      Path()
        ..moveTo(left + borderLength, bottom)
        ..lineTo(left + borderRadius, bottom)
        ..arcToPoint(Offset(left, bottom - borderRadius), radius: radius, clockwise: false)
        ..lineTo(left, bottom - borderLength),
      borderPaint,
    );

    // Draw bottom right corner
    canvas.drawPath(
      Path()
        ..moveTo(right - borderLength, bottom)
        ..lineTo(right - borderRadius, bottom)
        ..arcToPoint(Offset(right, bottom - borderRadius), radius: radius)
        ..lineTo(right, bottom - borderLength),
      borderPaint,
    );
  }

  @override
  ShapeBorder scale(double t) {
    return QrScannerOverlayShape(
      borderColor: borderColor,
      borderWidth: borderWidth * t,
      borderLength: borderLength * t,
      borderRadius: borderRadius * t,
      cutOutSize: cutOutSize * t,
    );
  }
}
