import 'package:meta/meta.dart';

/// SaaS subscription plan configurable by the App Owner (CRUD in Admin Panel).
///
/// Drivers & Conductors are always unlimited (`unlimitedStaff = true`);
/// limits primarily govern coach count (`maxBuses == 0` means Unlimited).
@immutable
class SubscriptionPlan {
  final String id;
  final String name;
  final int monthlyPriceInr;
  final int yearlyPriceInr;
  final int maxBuses; // 0 = Unlimited
  final bool unlimitedStaff;
  final int durationDays;
  final String badge;
  final String description;
  final bool isActive;
  final int sortOrder;

  const SubscriptionPlan({
    required this.id,
    required this.name,
    required this.monthlyPriceInr,
    this.yearlyPriceInr = 0,
    this.maxBuses = 3,
    this.unlimitedStaff = true,
    this.durationDays = 30,
    this.badge = '',
    this.description = '',
    this.isActive = true,
    this.sortOrder = 0,
  });

  bool get isUnlimitedBuses => maxBuses <= 0;

  /// Seeded out-of-the-box SaaS tiers matching Yatra Pulse pricing;
  /// Owner can edit, add, toggle, or delete any of these in Admin -> Plans.
  static const List<SubscriptionPlan> defaultPlans = [
    SubscriptionPlan(
      id: 'demo',
      name: 'Free Demo',
      monthlyPriceInr: 0,
      yearlyPriceInr: 0,
      maxBuses: 1,
      unlimitedStaff: true,
      durationDays: 7,
      badge: '7-DAY TRIAL',
      description: '1 Bus • Unlimited Drivers/Conductors • Full Live GPS & QR Pass trial',
      isActive: true,
      sortOrder: 0,
    ),
    SubscriptionPlan(
      id: 'starter',
      name: 'Starter',
      monthlyPriceInr: 999,
      yearlyPriceInr: 9999,
      maxBuses: 3,
      unlimitedStaff: true,
      durationDays: 30,
      badge: 'FREE SETUP',
      description: 'Up to 3 Buses • Unlimited Drivers/Conductors • QR + WhatsApp PDF • Live GPS',
      isActive: true,
      sortOrder: 1,
    ),
    SubscriptionPlan(
      id: 'growth',
      name: 'Growth',
      monthlyPriceInr: 1999,
      yearlyPriceInr: 19999,
      maxBuses: 8,
      unlimitedStaff: true,
      durationDays: 30,
      badge: 'POPULAR',
      description: 'Up to 8 Buses • Unlimited Drivers/Conductors • Analytics • Highway Routes • YatraPulse.exe',
      isActive: true,
      sortOrder: 2,
    ),
    SubscriptionPlan(
      id: 'business',
      name: 'Business',
      monthlyPriceInr: 3499,
      yearlyPriceInr: 34999,
      maxBuses: 15,
      unlimitedStaff: true,
      durationDays: 30,
      badge: '',
      description: 'Up to 15 Buses • Unlimited Drivers/Conductors • Multi-Counter Support & Priority Help',
      isActive: true,
      sortOrder: 3,
    ),
    SubscriptionPlan(
      id: 'enterprise',
      name: 'Enterprise',
      monthlyPriceInr: 5999,
      yearlyPriceInr: 59999,
      maxBuses: 35,
      unlimitedStaff: true,
      durationDays: 30,
      badge: 'WHITE-LABEL',
      description: '35+ Buses • Unlimited Drivers/Conductors • Custom Domain & Branded App Builds',
      isActive: true,
      sortOrder: 4,
    ),
  ];

  SubscriptionPlan copyWith({
    String? id,
    String? name,
    int? monthlyPriceInr,
    int? yearlyPriceInr,
    int? maxBuses,
    bool? unlimitedStaff,
    int? durationDays,
    String? badge,
    String? description,
    bool? isActive,
    int? sortOrder,
  }) {
    return SubscriptionPlan(
      id: id ?? this.id,
      name: name ?? this.name,
      monthlyPriceInr: monthlyPriceInr ?? this.monthlyPriceInr,
      yearlyPriceInr: yearlyPriceInr ?? this.yearlyPriceInr,
      maxBuses: maxBuses ?? this.maxBuses,
      unlimitedStaff: unlimitedStaff ?? this.unlimitedStaff,
      durationDays: durationDays ?? this.durationDays,
      badge: badge ?? this.badge,
      description: description ?? this.description,
      isActive: isActive ?? this.isActive,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  factory SubscriptionPlan.fromJson(Map<String, dynamic> json) {
    return SubscriptionPlan(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      monthlyPriceInr: (json['monthlyPriceInr'] as num?)?.toInt() ?? 0,
      yearlyPriceInr: (json['yearlyPriceInr'] as num?)?.toInt() ?? 0,
      maxBuses: (json['maxBuses'] as num?)?.toInt() ?? 0,
      unlimitedStaff: json['unlimitedStaff'] as bool? ?? true,
      durationDays: (json['durationDays'] as num?)?.toInt() ?? 30,
      badge: json['badge'] as String? ?? '',
      description: json['description'] as String? ?? '',
      isActive: json['isActive'] as bool? ?? true,
      sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'monthlyPriceInr': monthlyPriceInr,
      'yearlyPriceInr': yearlyPriceInr,
      'maxBuses': maxBuses,
      'unlimitedStaff': unlimitedStaff,
      'durationDays': durationDays,
      'badge': badge,
      'description': description,
      'isActive': isActive,
      'sortOrder': sortOrder,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SubscriptionPlan &&
        other.id == id &&
        other.name == name &&
        other.monthlyPriceInr == monthlyPriceInr &&
        other.yearlyPriceInr == yearlyPriceInr &&
        other.maxBuses == maxBuses &&
        other.unlimitedStaff == unlimitedStaff &&
        other.durationDays == durationDays &&
        other.badge == badge &&
        other.description == description &&
        other.isActive == isActive &&
        other.sortOrder == sortOrder;
  }

  @override
  int get hashCode => Object.hash(
        id,
        name,
        monthlyPriceInr,
        yearlyPriceInr,
        maxBuses,
        unlimitedStaff,
        durationDays,
        badge,
        description,
        isActive,
        sortOrder,
      );
}
