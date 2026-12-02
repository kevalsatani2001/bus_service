import 'package:flutter/material.dart';

/// Premium RedBus / AbhiBus style Indian Sleeper Bus Deck & Berth Selector.
/// Defaults to standard Indian RHD 1+2 layout:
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

  /// Whether multiple seats can stay highlighted simultaneously.
  final bool multiSelect;

  /// Callback triggered when an available seat is tapped.
  final ValueChanged<String> onSeatSelected;

  const SleeperLayout({
    super.key,
    required this.bookedSeats,
    this.themeColor,
    this.selectedSeat,
    this.selectedSeats,
    this.seatsPerDeck = 15,
    this.multiSelect = false,
    required this.onSeatSelected,
  });

  @override
  State<SleeperLayout> createState() => _SleeperLayoutState();
}

class _SleeperLayoutState extends State<SleeperLayout> {
  static const Color _availableAccent = Color(0xFF16A34A); // RedBus/AbhiBus green
  final Set<String> _selectedSeats = {};
  int _activeDeck = 0; // 0 = Lower, 1 = Upper
  bool _singleOnLeft = true; // Standard Indian 1+2: Single Left (Door), Double Right (Driver)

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

  void _handleSeatTap(String seatLabel) {
    setState(() {
      if (widget.multiSelect) {
        if (_selectedSeats.contains(seatLabel)) {
          _selectedSeats.remove(seatLabel);
        } else {
          _selectedSeats.add(seatLabel);
        }
      } else {
        if (_selectedSeats.contains(seatLabel)) {
          _selectedSeats.clear();
        } else {
          _selectedSeats
            ..clear()
            ..add(seatLabel);
        }
      }
    });
    widget.onSeatSelected(seatLabel);
  }

  @override
  Widget build(BuildContext context) {
    final lowerFree = _availableCount('L');
    final upperFree = _availableCount('U');
    final activePrefix = _activeDeck == 0 ? 'L' : 'U';

    final coachCard = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 364),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: const Color(0xFFCBD5E1), width: 2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildBusCockpit(activePrefix == 'L' ? lowerFree : upperFree),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: KeyedSubtree(
                  key: ValueKey('deck_${activePrefix}_$_singleOnLeft'),
                  child: _buildBerthGrid(activePrefix),
                ),
              ),
              _buildBusRear(),
            ],
          ),
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        return Column(
          mainAxisSize:
              constraints.hasBoundedHeight ? MainAxisSize.max : MainAxisSize.min,
          children: [
            // 1. Segmented Deck Switcher (Lower / Upper with free counts)
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _buildDeckTab(
                      index: 0,
                      title: 'Lower Berth (નીચલો માળ)',
                      freeCount: lowerFree,
                      icon: Icons.airline_seat_flat_angled_rounded,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: _buildDeckTab(
                      index: 1,
                      title: 'Upper Berth (ઉપલો માળ)',
                      freeCount: upperFree,
                      icon: Icons.layers_outlined,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 10),

            // 2. RedBus / AbhiBus Color Legend + Quick Orientation Toggle
            Wrap(
              spacing: 14,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _buildLegendItem(
                  label: 'Available',
                  fill: Colors.white,
                  border: _availableAccent,
                  accent: _availableAccent,
                ),
                _buildLegendItem(
                  label: 'Selected',
                  fill: _primaryColor,
                  border: _primaryColor,
                  accent: Colors.white,
                  showCheck: true,
                ),
                _buildLegendItem(
                  label: 'Booked',
                  fill: const Color(0xFFE2E8F0),
                  border: const Color(0xFFCBD5E1),
                  accent: const Color(0xFF64748B),
                  isLocked: true,
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => _singleOnLeft = !_singleOnLeft),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFCBD5E1)),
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
              ],
            ),

            const SizedBox(height: 12),

            // 3. Realistic Indian Sleeper Coach Frame
            if (constraints.hasBoundedHeight)
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: coachCard,
                ),
              )
            else
              coachCard,
          ],
        );
      },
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
                      color: active ? Colors.white : const Color(0xFF475569),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                        color: active ? Colors.white : const Color(0xFF334155),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '$freeCount/${widget.seatsPerDeck} available',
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

  Widget _buildBusCockpit(int freeOnDeck) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: const BoxDecoration(
        color: Color(0xFFEEF2F6),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1.5)),
      ),
      child: Column(
        children: [
          // Windshield bar at very front of bus
          Container(
            width: 110,
            height: 4,
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF94A3B8).withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          Row(
            children: [
              // Left side: Indian curb-side Passenger Entry Door
              const Expanded(
                child: Row(
                  children: [
                    Icon(Icons.sensor_door_outlined,
                        size: 16, color: Color(0xFF334155)),
                    SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'Entry',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Color(0xFF334155),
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
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Text(
                  _activeDeck == 0
                      ? 'LOWER ($freeOnDeck)'
                      : 'UPPER ($freeOnDeck)',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: _primaryColor,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              // Right side: Indian RHD Driver Steering Wheel
              const Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(
                      child: Text(
                        'Driver',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Color(0xFF334155),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    SizedBox(width: 5),
                    _SteeringWheelIcon(),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBusRear() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(
        color: Color(0xFFEEF2F6),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
        border: Border(top: BorderSide(color: Color(0xFFE2E8F0), width: 1.5)),
      ),
      child: Center(
        child: Text(
          _singleOnLeft
              ? 'REAR OF BUS  •  1+2 SLEEPER COACH'
              : 'REAR OF BUS  •  2+1 SLEEPER COACH',
          style: const TextStyle(
            color: Color(0xFF64748B),
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.4,
          ),
        ),
      ),
    );
  }

  Widget _buildBerthGrid(String prefix) {
    final totalRows = (widget.seatsPerDeck / 3).ceil();

    final leftHeader = Expanded(
      flex: _singleOnLeft ? 10 : 21,
      child: Center(
        child: Text(
          _singleOnLeft ? 'SINGLE (W)' : 'DOUBLE CABIN',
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
          _singleOnLeft ? 'DOUBLE CABIN' : 'SINGLE (W)',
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
                const Expanded(
                  flex: 4,
                  child: Center(
                    child: Text(
                      'AISLE',
                      style: TextStyle(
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
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFE2E8F0)),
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
          const SizedBox(width: 5),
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
    final isSelected = _selectedSeats.contains(seatLabel);

    return _SleeperSeatWidget(
      label: seatLabel,
      isBooked: isBooked,
      isSelected: isSelected,
      isWindow: windowSide != null,
      themeColor: _primaryColor,
      availableAccent: _availableAccent,
      onTap: () {
        if (!isBooked) {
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
  final bool isSelected;
  final bool isWindow;
  final Color themeColor;
  final Color availableAccent;
  final VoidCallback onTap;

  const _SleeperSeatWidget({
    required this.label,
    required this.isBooked,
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
    final Color backgroundColor;
    final Color borderColor;
    final Color pillowFill;
    final Color pillowBorder;
    final Color textColor;

    if (widget.isBooked) {
      backgroundColor = const Color(0xFFE2E8F0);
      borderColor = const Color(0xFFCBD5E1);
      pillowFill = const Color(0xFFCBD5E1);
      pillowBorder = const Color(0xFF94A3B8);
      textColor = const Color(0xFF64748B);
    } else if (widget.isSelected) {
      backgroundColor = widget.themeColor;
      borderColor = widget.themeColor;
      pillowFill = Colors.white.withValues(alpha: 0.30);
      pillowBorder = Colors.white.withValues(alpha: 0.70);
      textColor = Colors.white;
    } else {
      backgroundColor = Colors.white;
      borderColor = widget.availableAccent.withValues(alpha: 0.75);
      pillowFill = const Color(0xFFF1F5F9);
      pillowBorder = const Color(0xFFCBD5E1);
      textColor = const Color(0xFF0F172A);
    }

    return GestureDetector(
      onTapDown: (_) {
        if (!widget.isBooked) setState(() => _isTapping = true);
      },
      onTapUp: (_) {
        if (!widget.isBooked) setState(() => _isTapping = false);
      },
      onTapCancel: () {
        if (!widget.isBooked) setState(() => _isTapping = false);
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
                : (widget.isBooked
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
    );
  }
}
