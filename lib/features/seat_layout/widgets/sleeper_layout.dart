import 'package:flutter/material.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/bus.dart';
import 'package:bus_service/core/theme/app_design.dart';

/// Premium RedBus / AbhiBus style Indian Sleeper (1+2 / 2+1) & Seater (2+2) Selector.
/// Defaults to standard Indian RHD 1+2 sleeper layout:
/// Left (Entry/Curb side) = Single Window Berths | Aisle | Right (Driver side) = Double Cabin Berths.
class SleeperLayout extends StatefulWidget {
  /// List of seat numbers that are already booked and disabled.
  final List<String> bookedSeats;

  /// Tenant primary theme color used for active selected states.
  final Color? themeColor;

  /// Currently selected seat (for single-seat booking sync).
  final String? selectedSeat;

  /// Currently selected seats (for multi-seat booking sync).
  final Set<String>? selectedSeats;

  /// Number of sleeper berths per deck (standard 1+2 coach has 15 or 18 per deck).
  final int seatsPerDeck;

  /// Coach layout type (`sleeper` renders L/U 1+2 decks; `seater` renders 2+2 S1..SN coach).
  final BusLayoutType layoutType;

  /// Total seats rendered when [layoutType] is [BusLayoutType.seater].
  final int totalSeaterSeats;

  /// Whether multiple seats can stay highlighted simultaneously.
  final bool multiSelect;

  /// When true (or when container width >= 860), wide Web layouts render Lower & Upper decks side-by-side.
  final bool showBothDecksOnWide;

  /// List of seat numbers that are temporarily held on phone enquiry.
  final Set<String> heldSeats;

  /// When true on 1+2 / 2+1 sleeper coaches, double cabin seats (e.g. L2 & L3)
  /// auto-select together as one indivisible Double Sofa unit.
  final bool autoPairDoubleSofa;

  /// Callback triggered when an available seat is tapped.
  final ValueChanged<String> onSeatSelected;

  /// Optional callback fired with the full updated seat selection set
  /// (recommended when [autoPairDoubleSofa] is enabled).
  final ValueChanged<Set<String>>? onSeatsChanged;

  const SleeperLayout({
    super.key,
    required this.bookedSeats,
    this.heldSeats = const {},
    this.themeColor,
    this.selectedSeat,
    this.selectedSeats,
    this.seatsPerDeck = 15,
    this.layoutType = BusLayoutType.sleeper,
    this.totalSeaterSeats = 40,
    this.multiSelect = false,
    this.showBothDecksOnWide = false,
    this.autoPairDoubleSofa = true,
    required this.onSeatSelected,
    this.onSeatsChanged,
  });

  /// Returns the paired berth inside a double sofa cabin (e.g. `L2` <-> `L3`),
  /// or `null` if [seat] is a single window berth / seater seat.
  static String? doublePartnerFor(
    String seat, {
    int seatsPerDeck = 15,
    bool singleOnLeft = true,
  }) {
    final trimmed = seat.trim().toUpperCase();
    if (trimmed.length < 2) return null;
    final prefix = trimmed[0];
    if (prefix != 'L' && prefix != 'U') return null;
    final num = int.tryParse(trimmed.substring(1));
    if (num == null || num < 1 || num > seatsPerDeck) return null;
    final posInRow = (num - 1) % 3;
    int? partnerNum;
    if (singleOnLeft) {
      if (posInRow == 1) partnerNum = num + 1;
      if (posInRow == 2) partnerNum = num - 1;
    } else {
      if (posInRow == 0) partnerNum = num + 1;
      if (posInRow == 1) partnerNum = num - 1;
    }
    if (partnerNum == null || partnerNum < 1 || partnerNum > seatsPerDeck) {
      return null;
    }
    return '$prefix$partnerNum';
  }

  static bool isDoubleCabinSeat(
    String seat, {
    int seatsPerDeck = 15,
    bool singleOnLeft = true,
  }) =>
      doublePartnerFor(
        seat,
        seatsPerDeck: seatsPerDeck,
        singleOnLeft: singleOnLeft,
      ) !=
      null;

  @override
  State<SleeperLayout> createState() => _SleeperLayoutState();
}

class _SleeperLayoutState extends State<SleeperLayout> {
  static const Color _availableAccent = Color(0xFF16A34A); // RedBus/AbhiBus green
  final Set<String> _selectedSeats = {};
  int _activeDeck = 0; // 0 = Lower, 1 = Upper
  bool _singleOnLeft = true; // Standard Indian 1+2: Single Left (Door), Double Right (Driver)
  late bool _autoPairDoubleSofa = widget.autoPairDoubleSofa;

  Color get _primaryColor => widget.themeColor ?? Colors.indigo;

  @override
  void initState() {
    super.initState();
    if (widget.selectedSeats != null) {
      _selectedSeats.addAll(widget.selectedSeats!);
    } else if (widget.selectedSeat != null) {
      _selectedSeats.add(widget.selectedSeat!);
    }
  }

  @override
  void didUpdateWidget(covariant SleeperLayout oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedSeats != null) {
      _selectedSeats
        ..clear()
        ..addAll(widget.selectedSeats!);
    } else if (!widget.multiSelect && widget.selectedSeat != oldWidget.selectedSeat) {
      _selectedSeats.clear();
      if (widget.selectedSeat != null) {
        _selectedSeats.add(widget.selectedSeat!);
      }
    }
  }

  int _availableCount(String prefix) {
    var booked = 0;
    for (var i = 1; i <= widget.seatsPerDeck; i++) {
      if (widget.bookedSeats.contains('$prefix$i')) booked++;
    }
    return (widget.seatsPerDeck - booked).clamp(0, widget.seatsPerDeck);
  }

  int _availableSeaterCount() {
    var booked = 0;
    for (var i = 1; i <= widget.totalSeaterSeats; i++) {
      if (widget.bookedSeats.contains('S$i')) booked++;
    }
    return (widget.totalSeaterSeats - booked).clamp(0, widget.totalSeaterSeats);
  }

  void _handleSeatTap(String seatLabel) {
    final partner = (_autoPairDoubleSofa &&
            widget.layoutType == BusLayoutType.sleeper)
        ? SleeperLayout.doublePartnerFor(
            seatLabel,
            seatsPerDeck: widget.seatsPerDeck,
            singleOnLeft: _singleOnLeft,
          )
        : null;
    if (partner != null &&
        (widget.bookedSeats.contains(partner) ||
            widget.heldSeats.contains(partner))) {
      return;
    }

    setState(() {
      final targets = <String>[
        seatLabel,
        if (partner != null) partner,
      ];
      final allAlreadySelected = targets.every(_selectedSeats.contains);
      if (widget.multiSelect) {
        if (allAlreadySelected) {
          _selectedSeats.removeAll(targets);
        } else {
          _selectedSeats.addAll(targets);
        }
      } else {
        if (allAlreadySelected) {
          _selectedSeats.clear();
        } else {
          _selectedSeats
            ..clear()
            ..addAll(targets);
        }
      }
    });
    widget.onSeatsChanged?.call(Set<String>.from(_selectedSeats));
    widget.onSeatSelected(seatLabel);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppDesign.isDark(context);
    final isSeater = widget.layoutType == BusLayoutType.seater;
    final lowerFree = _availableCount('L');
    final upperFree = _availableCount('U');
    final seaterFree = _availableSeaterCount();
    final activePrefix = _activeDeck == 0 ? 'L' : 'U';

    Widget buildCoachCard({
      required String deckPrefix,
      required int freeCount,
      double maxWidth = 364,
      bool animateSwitch = true,
    }) {
      final deckBody = isSeater
          ? _buildSeaterGrid()
          : (animateSwitch
              ? AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: Offset(deckPrefix == 'U' ? 0.04 : -0.04, 0),
                        end: Offset.zero,
                      ).animate(anim),
                      child: child,
                    ),
                  ),
                  child: KeyedSubtree(
                    key: ValueKey('deck_${deckPrefix}_$_singleOnLeft'),
                    child: _buildBerthGrid(deckPrefix),
                  ),
                )
              : KeyedSubtree(
                  key: ValueKey('deck_${deckPrefix}_$_singleOnLeft'),
                  child: _buildBerthGrid(deckPrefix),
                ));

      return Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? const [Color(0xFF141D2F), Color(0xFF0E1525)]
                    : const [Colors.white, Color(0xFFF5F8FD)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: isDark ? const Color(0xFF2B3954) : const Color(0xFFCFD8E6),
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.34 : 0.08),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildBusCockpit(
                  freeCount,
                  isSeater: isSeater,
                  deckPrefix: deckPrefix,
                ),
                deckBody,
                _buildBusRear(isSeater: isSeater),
              ],
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final showDualDecks = !isSeater &&
            (constraints.maxWidth >= 860 ||
                (widget.showBothDecksOnWide && constraints.maxWidth >= 580));
        final coachMaxW = isSeater && constraints.maxWidth >= 520 ? 420.0 : 364.0;
        final singleCoachCard = buildCoachCard(
          deckPrefix: activePrefix,
          freeCount: isSeater
              ? seaterFree
              : (activePrefix == 'L' ? lowerFree : upperFree),
          maxWidth: coachMaxW,
        );

        final Widget coachArea;
        if (showDualDecks) {
          coachArea = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildDualDeckBadge(
                      title: AppL10n.of(context).lowerBerth,
                      freeCount: lowerFree,
                      icon: Icons.airline_seat_flat_angled_rounded,
                    ),
                    const SizedBox(height: 10),
                    buildCoachCard(
                      deckPrefix: 'L',
                      freeCount: lowerFree,
                      maxWidth: 340,
                      animateSwitch: false,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildDualDeckBadge(
                      title: AppL10n.of(context).upperBerth,
                      freeCount: upperFree,
                      icon: Icons.layers_outlined,
                    ),
                    const SizedBox(height: 10),
                    buildCoachCard(
                      deckPrefix: 'U',
                      freeCount: upperFree,
                      maxWidth: 340,
                      animateSwitch: false,
                    ),
                  ],
                ),
              ),
            ],
          );
        } else {
          coachArea = singleCoachCard;
        }

        return Column(
          mainAxisSize:
              constraints.hasBoundedHeight ? MainAxisSize.max : MainAxisSize.min,
          children: [
            // 1. Segmented Deck Switcher (or 2x2 Seater Coach header)
            if (isSeater)
              Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: coachMaxW),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: _primaryColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _primaryColor.withValues(alpha: 0.25)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.event_seat_rounded, size: 17, color: _primaryColor),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            AppL10n.of(context).seaterCoachHeader(seaterFree),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: _primaryColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else if (!showDualDecks)
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppDesign.surfaceSubtleOf(context),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppDesign.borderOf(context)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _buildDeckTab(
                            index: 0,
                            title: AppL10n.of(context).lowerBerth,
                            freeCount: lowerFree,
                            icon: Icons.airline_seat_flat_angled_rounded,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: _buildDeckTab(
                            index: 1,
                            title: AppL10n.of(context).upperBerth,
                            freeCount: upperFree,
                            icon: Icons.layers_outlined,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            if (!showDualDecks) const SizedBox(height: 10),

            // 2. RedBus / AbhiBus Color Legend + Quick Orientation Toggle
            Wrap(
              spacing: 14,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _buildLegendItem(
                  label: AppL10n.of(context).availableSeatLegend,
                  fill: AppDesign.surfaceOf(context),
                  border: _availableAccent,
                  accent: _availableAccent,
                ),
                _buildLegendItem(
                  label: AppL10n.of(context).selectedSeatLegend,
                  fill: _primaryColor,
                  border: _primaryColor,
                  accent: Colors.white,
                  showCheck: true,
                ),
                _buildLegendItem(
                  label: AppL10n.of(context).bookedSeatLegend,
                  fill: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                  border: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                  accent: AppDesign.inkMutedOf(context),
                  isLocked: true,
                ),
                if (widget.heldSeats.isNotEmpty)
                  _buildLegendItem(
                    label: AppL10n.of(context).holdLegendLabel,
                    fill: const Color(0xFFFEF3C7),
                    border: const Color(0xFFD97706),
                    accent: const Color(0xFFB45309),
                  ),
                if (!isSeater) ...[
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => setState(() => _singleOnLeft = !_singleOnLeft),
                    child: Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppDesign.surfaceSubtleOf(context),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppDesign.borderOf(context)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.swap_horiz_rounded,
                              size: 14, color: _primaryColor),
                          const SizedBox(width: 3),
                          Text(
                            _singleOnLeft ? '1+2' : '2+1',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _primaryColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => setState(
                        () => _autoPairDoubleSofa = !_autoPairDoubleSofa),
                    child: Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: _autoPairDoubleSofa
                            ? _primaryColor.withValues(alpha: 0.12)
                            : AppDesign.surfaceSubtleOf(context),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _autoPairDoubleSofa
                              ? _primaryColor.withValues(alpha: 0.45)
                              : AppDesign.borderOf(context),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _autoPairDoubleSofa
                                ? Icons.weekend_rounded
                                : Icons.splitscreen_rounded,
                            size: 13,
                            color: _autoPairDoubleSofa
                                ? _primaryColor
                                : AppDesign.inkMutedOf(context),
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              AppL10n.of(context).doubleSofaLockLabel,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: _autoPairDoubleSofa
                                    ? _primaryColor
                                    : AppDesign.inkMutedOf(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),

            const SizedBox(height: 12),

            // 3. Realistic Indian Sleeper Coach Frame
            if (constraints.hasBoundedHeight)
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: coachArea,
                ),
              )
            else
              coachArea,
          ],
        );
      },
    );
  }

  Widget _buildDualDeckBadge({
    required String title,
    required int freeCount,
    required IconData icon,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _primaryColor.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _primaryColor.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 15, color: _primaryColor),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              AppL10n.of(context).deckFreeSummary(title, freeCount),
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: AppDesign.inkOf(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeckTab({
    required int index,
    required String title,
    required int freeCount,
    required IconData icon,
  }) {
    final active = _activeDeck == index;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: () => setState(() => _activeDeck = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          decoration: BoxDecoration(
            color: active ? _primaryColor : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: _primaryColor.withValues(alpha: 0.28),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      icon,
                      size: 14,
                      color: active ? Colors.white : AppDesign.inkMutedOf(context),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                        color: active ? Colors.white : AppDesign.inkOf(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 3),
              Text(
                AppL10n.of(context).deckAvailableTotal(freeCount, widget.seatsPerDeck),
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: active
                      ? Colors.white.withValues(alpha: 0.9)
                      : const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLegendItem({
    required String label,
    required Color fill,
    required Color border,
    required Color accent,
    bool showCheck = false,
    bool isLocked = false,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 20,
          height: 14,
          decoration: BoxDecoration(
            color: fill,
            border: Border.all(color: border, width: 1.5),
            borderRadius: BorderRadius.circular(4),
          ),
          child: showCheck
              ? Icon(Icons.check, size: 10, color: accent)
              : (isLocked
                  ? Icon(Icons.close_rounded, size: 10, color: accent)
                  : null),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: Color(0xFF475569),
          ),
        ),
      ],
    );
  }

  Widget _buildBusCockpit(
    int freeOnDeck, {
    bool isSeater = false,
    String? deckPrefix,
  }) {
    final prefix = deckPrefix ?? (_activeDeck == 0 ? 'L' : 'U');
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 11),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF0B1221), Color(0xFF162139)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: Column(
        children: [
          // Panoramic windshield strip
          Container(
            width: 116,
            height: 4,
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          Row(
            children: [
              // Left side: Indian curb-side Passenger Entry Door
              Expanded(
                child: Row(
                  children: [
                    const Icon(Icons.sensor_door_outlined,
                        size: 16, color: Colors.white70),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        AppL10n.of(context).entry,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                ),
                child: Text(
                  isSeater
                      ? AppL10n.of(context).seaterDeckCount(freeOnDeck)
                      : (prefix == 'L'
                          ? AppL10n.of(context).lowerDeckCount(freeOnDeck)
                          : AppL10n.of(context).upperDeckCount(freeOnDeck)),
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              // Right side: Indian RHD Driver Steering Wheel
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(
                      child: Text(
                        AppL10n.of(context).driver,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    const _SteeringWheelIcon(),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBusRear({bool isSeater = false}) {
    final isDark = AppDesign.isDark(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0D1422) : const Color(0xFFEEF2F6),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
        border: Border(
          top: BorderSide(
            color: isDark ? const Color(0xFF26334D) : const Color(0xFFE2E8F0),
            width: 1.5,
          ),
        ),
      ),
      child: Center(
        child: Text(
          isSeater
              ? AppL10n.of(context).rearSeater22
              : (_singleOnLeft
                  ? AppL10n.of(context).rearSleeper12
                  : AppL10n.of(context).rearSleeper21),
          style: TextStyle(
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.4,
          ),
        ),
      ),
    );
  }

  Widget _buildSeaterGrid() {
    final isDark = AppDesign.isDark(context);
    final total = widget.totalSeaterSeats.clamp(16, 60);
    final totalRows = (total / 4).ceil();

    Widget buildSeaterTile(int seatNum, {bool isWindow = false}) {
      if (seatNum > total) return const SizedBox.shrink();
      final seatLabel = 'S$seatNum';
      final isBooked = widget.bookedSeats.contains(seatLabel);
      final isSelected = _selectedSeats.contains(seatLabel);

      final Color bg;
      final Color border;
      final Color txt;
      if (isBooked) {
        bg = isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
        border = isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
        txt = isDark ? const Color(0xFF64748B) : const Color(0xFF64748B);
      } else if (isSelected) {
        bg = _primaryColor;
        border = _primaryColor;
        txt = Colors.white;
      } else {
        bg = isDark ? const Color(0xFF182235) : Colors.white;
        border = _availableAccent;
        txt = isDark ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A);
      }

      return MouseRegion(
        cursor: isBooked ? SystemMouseCursors.basic : SystemMouseCursors.click,
        child: TactilePress(
          pressedScale: isBooked ? 1.0 : 0.92,
          child: GestureDetector(
          onTap: isBooked ? null : () => _handleSeatTap(seatLabel),
          child: AnimatedScale(
            scale: isSelected ? 1.03 : 1.0,
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 170),
              height: 52,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: border, width: 1.6),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: _primaryColor.withValues(alpha: 0.28),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isBooked ? Icons.lock_outline_rounded : Icons.event_seat_rounded,
                size: 16,
                color: isSelected
                    ? Colors.white
                    : (isBooked ? const Color(0xFF64748B) : _availableAccent),
              ),
              const SizedBox(height: 2),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    seatLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: txt,
                      decoration: isBooked ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  if (isWindow && !isBooked && !isSelected)
                    Text(
                      '•W',
                      style: TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w800,
                        color: _availableAccent,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        ),
        ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Center(
                    child: Text(
                      AppL10n.of(context).left2Seats,
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF64748B),
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  flex: 1,
                  child: Center(
                    child: Text(
                      AppL10n.of(context).aisleLabel,
                      style: const TextStyle(
                        fontSize: 8,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF94A3B8),
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Center(
                    child: Text(
                      AppL10n.of(context).right2Seats,
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF64748B),
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          for (var r = 0; r < totalRows; r++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    flex: 1,
                    child: buildSeaterTile(r * 4 + 1, isWindow: true),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 1,
                    child: buildSeaterTile(r * 4 + 2),
                  ),
                  const Expanded(flex: 1, child: SizedBox()),
                  Expanded(
                    flex: 1,
                    child: buildSeaterTile(r * 4 + 3),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 1,
                    child: buildSeaterTile(r * 4 + 4, isWindow: true),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBerthGrid(String prefix) {
    final totalRows = (widget.seatsPerDeck / 3).ceil();

    final l10n = AppL10n.of(context);
    final leftHeader = Expanded(
      flex: _singleOnLeft ? 10 : 21,
      child: Center(
        child: Text(
          _singleOnLeft ? l10n.singleWindowLabel : l10n.doubleCabinLabel,
          style: const TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            color: Color(0xFF64748B),
            letterSpacing: 0.6,
          ),
        ),
      ),
    );
    final rightHeader = Expanded(
      flex: _singleOnLeft ? 21 : 10,
      child: Center(
        child: Text(
          _singleOnLeft ? l10n.doubleCabinLabel : l10n.singleWindowLabel,
          style: const TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            color: Color(0xFF64748B),
            letterSpacing: 0.6,
          ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                leftHeader,
                Expanded(
                  flex: 4,
                  child: Center(
                    child: Text(
                      l10n.aisleLabel,
                      style: const TextStyle(
                        fontSize: 8,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF94A3B8),
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ),
                rightHeader,
              ],
            ),
          ),
          for (var row = 0; row < totalRows; row++) ...[
            if (row > 0) const SizedBox(height: 10),
            Row(
              children: _singleOnLeft
                  ? [
                      // Standard Indian RedBus/AbhiBus 1+2: Single Left | Aisle | Double Right
                      Expanded(
                        flex: 10,
                        child: _buildBerthCell(
                          prefix,
                          (row * 3) + 1,
                          windowSide: _WindowSide.left,
                        ),
                      ),
                      _buildAisleSpacer(),
                      Expanded(
                        flex: 21,
                        child: _buildDoubleCabin(
                          prefix,
                          (row * 3) + 2,
                          (row * 3) + 3,
                          windowSide: _WindowSide.right,
                        ),
                      ),
                    ]
                  : [
                      // Flipped 2+1 option: Double Left | Aisle | Single Right
                      Expanded(
                        flex: 21,
                        child: _buildDoubleCabin(
                          prefix,
                          (row * 3) + 1,
                          (row * 3) + 2,
                          windowSide: _WindowSide.left,
                        ),
                      ),
                      _buildAisleSpacer(),
                      Expanded(
                        flex: 10,
                        child: _buildBerthCell(
                          prefix,
                          (row * 3) + 3,
                          windowSide: _WindowSide.right,
                        ),
                      ),
                    ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAisleSpacer() {
    return Expanded(
      flex: 4,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(
            4,
            (_) => Container(
              width: 2,
              height: 6,
              margin: const EdgeInsets.symmetric(vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFCBD5E1),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDoubleCabin(
    String prefix,
    int firstNum,
    int secondNum, {
    required _WindowSide windowSide,
  }) {
    final s1 = '$prefix$firstNum';
    final s2 = '$prefix$secondNum';
    final pairSelected =
        _selectedSeats.contains(s1) && _selectedSeats.contains(s2);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: pairSelected
            ? _primaryColor.withValues(alpha: 0.08)
            : AppDesign.surfaceSubtleOf(context),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: pairSelected
              ? _primaryColor.withValues(alpha: 0.55)
              : (_autoPairDoubleSofa
                  ? _primaryColor.withValues(alpha: 0.25)
                  : AppDesign.borderOf(context)),
          width: _autoPairDoubleSofa ? 1.3 : 1.0,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildBerthCell(
              prefix,
              firstNum,
              windowSide:
                  windowSide == _WindowSide.left ? _WindowSide.left : null,
            ),
          ),
          SizedBox(width: _autoPairDoubleSofa ? 3 : 5),
          Expanded(
            child: _buildBerthCell(
              prefix,
              secondNum,
              windowSide:
                  windowSide == _WindowSide.right ? _WindowSide.right : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBerthCell(
    String prefix,
    int seatNumber, {
    _WindowSide? windowSide,
  }) {
    if (seatNumber > widget.seatsPerDeck) {
      return const SizedBox.shrink();
    }
    final seatLabel = '$prefix$seatNumber';
    final isBooked = widget.bookedSeats.contains(seatLabel);
    final isHeld = !isBooked && widget.heldSeats.contains(seatLabel);
    final isSelected = _selectedSeats.contains(seatLabel);

    return _SleeperSeatWidget(
      label: seatLabel,
      isBooked: isBooked,
      isHeld: isHeld,
      isSelected: isSelected,
      isWindow: windowSide != null,
      themeColor: _primaryColor,
      availableAccent: _availableAccent,
      onTap: () {
        if (!isBooked && !isHeld) {
          _handleSeatTap(seatLabel);
        }
      },
    );
  }
}

enum _WindowSide { left, right }

class _SteeringWheelIcon extends StatelessWidget {
  const _SteeringWheelIcon();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFF334155), width: 2.2),
      ),
      child: Center(
        child: Container(
          width: 7,
          height: 7,
          decoration: const BoxDecoration(
            color: Color(0xFF334155),
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}

class _SleeperSeatWidget extends StatefulWidget {
  final String label;
  final bool isBooked;
  final bool isHeld;
  final bool isSelected;
  final bool isWindow;
  final Color themeColor;
  final Color availableAccent;
  final VoidCallback onTap;

  const _SleeperSeatWidget({
    required this.label,
    required this.isBooked,
    this.isHeld = false,
    required this.isSelected,
    required this.isWindow,
    required this.themeColor,
    required this.availableAccent,
    required this.onTap,
  });

  @override
  State<_SleeperSeatWidget> createState() => _SleeperSeatWidgetState();
}

class _SleeperSeatWidgetState extends State<_SleeperSeatWidget> {
  bool _isTapping = false;

  @override
  Widget build(BuildContext context) {
    final isDark = AppDesign.isDark(context);
    final blocked = widget.isBooked || widget.isHeld;
    final Color backgroundColor;
    final Color borderColor;
    final Color pillowFill;
    final Color pillowBorder;
    final Color textColor;

    if (widget.isBooked) {
      backgroundColor = isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
      borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
      pillowFill = isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
      pillowBorder = isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
      textColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    } else if (widget.isHeld) {
      backgroundColor = isDark ? const Color(0xFF422006) : const Color(0xFFFEF3C7);
      borderColor = const Color(0xFFD97706);
      pillowFill = isDark ? const Color(0xFF78350F) : const Color(0xFFFDE68A);
      pillowBorder = const Color(0xFFD97706);
      textColor = isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E);
    } else if (widget.isSelected) {
      backgroundColor = widget.themeColor;
      borderColor = widget.themeColor;
      pillowFill = Colors.white.withValues(alpha: 0.30);
      pillowBorder = Colors.white.withValues(alpha: 0.70);
      textColor = Colors.white;
    } else {
      backgroundColor = isDark ? const Color(0xFF182235) : Colors.white;
      borderColor = widget.availableAccent.withValues(alpha: 0.75);
      pillowFill = isDark ? const Color(0xFF24324B) : const Color(0xFFF1F5F9);
      pillowBorder = isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
      textColor = isDark ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A);
    }

    return MouseRegion(
      cursor: blocked
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      child: GestureDetector(
      onTapDown: (_) {
        if (!blocked) setState(() => _isTapping = true);
      },
      onTapUp: (_) {
        if (!blocked) setState(() => _isTapping = false);
      },
      onTapCancel: () {
        if (!blocked) setState(() => _isTapping = false);
      },
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _isTapping ? 0.93 : 1.0,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 84,
          padding: const EdgeInsets.fromLTRB(5, 6, 5, 7),
          decoration: BoxDecoration(
            color: backgroundColor,
            border: Border.all(
              color: borderColor,
              width: widget.isSelected ? 2 : 1.6,
            ),
            borderRadius: BorderRadius.circular(10),
            boxShadow: widget.isSelected
                ? [
                    BoxShadow(
                      color: widget.themeColor.withValues(alpha: 0.30),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : (blocked
                    ? null
                    : [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 3,
                          offset: const Offset(0, 1.5),
                        ),
                      ]),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Sleeper Pillow Cushion (RedBus / AbhiBus pod silhouette)
              Container(
                height: 15,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: pillowFill,
                  border: Border.all(color: pillowBorder, width: 1),
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
              if (widget.isSelected)
                const Icon(Icons.check_circle_rounded,
                    size: 16, color: Colors.white)
              else if (widget.isBooked)
                const Icon(Icons.lock_outline_rounded,
                    size: 14, color: Color(0xFF64748B))
              else if (widget.isHeld)
                const Icon(Icons.hourglass_bottom_rounded,
                    size: 14, color: Color(0xFFD97706))
              else if (widget.isWindow)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: widget.availableAccent.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'W',
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                      color: widget.availableAccent,
                    ),
                  ),
                )
              else
                const SizedBox(height: 10),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                  decoration:
                      widget.isBooked ? TextDecoration.lineThrough : null,
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}
