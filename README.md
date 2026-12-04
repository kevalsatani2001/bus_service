# SmartTravel SaaS — Multi-Tenant Bus Operations & Live Tracking Platform

A full-stack **Flutter + Firebase** multi-tenant SaaS platform (`bus_service`) built for intercity & highway bus operators (with bilingual English + ગુજરાતી support across UI, stops, and manifests). Runs seamlessly on **Web, Android, and iOS** in **Light & Obsidian Dark** modes.

- **Live Web App:** https://building-guard-app.web.app
- **Public Ticket Tracker:** `https://building-guard-app.web.app/track.html?ticket=<TICKET_ID>`

---

## Key Capabilities

### 1. Four Role-Based Portals (`AppRouter` / `GoRouter`)
| Portal | Routes | Features |
| :--- | :--- | :--- |
| **Passenger Portal** *(No Login)* | `/passenger/scan`, `/passenger/trip-details/:ticketHash`, `/track`, `/track/:ticketHash` | QR scanner & manual Ticket ID lookup, live bus GPS map, stop-by-stop timeline with ETA & delay adjustment, bus HD interior/exterior photos. Standalone fast tracker at [web/track.html](web/track.html). |
| **Travel Agency Portal** | `/agency/login`, `/agency/dashboard` | Dynamic brand theming (`TenantThemeLoader`), 9-tab command workspace: Overview/Stats, Live GPS Fleet, Buses, Routes, Trips, Book Ticket / QR, Trip Memo / Bookings, Drivers & Conductors, Agency Profile. |
| **Driver / Conductor App** | `/driver/login`, `/driver/home`, `/driver/verify/:tripId`, `/driver/chart/:tripId` | Trip lifecycle (`Scheduled → Live → Completed`), live GPS broadcasting (`DriverTrackingService`), QR boarding scanner (`DriverValidatorScreen`), passenger chart & pickup list (`PassengerChartScreen`), departure delay reporting. |
| **Super Admin Panel** | `/admin/login`, `/admin/dashboard` | Approve/block travel agencies, create agencies + booking office agents, manage cross-tenant drivers/conductors/agents, monitor platform bookings & revenue. |

### 2. Executive Analytics & Live Operations (`AgencyOverviewTab`)
Implemented in [agency_overview_tab.dart](lib/web_panels/agency_dashboard/widgets/agency_overview_tab.dart):
- **Income & Occupancy KPIs:** Period switcher (`Today` | `7 Days` | `All Time`) + persisted customizable `Avg ₹/seat` baseline (`SharedPreferences`), Total Income (`₹`), Seat Occupancy %, Active Fleet live counter, and Routes & Check-In status.
- **Interactive Charts (`fl_chart`):**
  - *Weekly Booking Revenue:* Switchable **Area** spline curve and vertical **Bars** chart with `₹` + seat count tooltips and peak/average badges.
  - *Income & Seats by Route (`PieChart`):* Interactive Donut breakdown with touch selection.
  - *Boarding Check-In & Fleet Split (`PieChart`):* Real-time `Boarded` vs `Pending` QR scan progress + Sleeper/Seater coach count.
  - *Top Pickup Hotspots & Recent Bookings:* Ranked boarding-point volume bars and multi-seat booking feed.

### 3. Ticket Booking Studio, Seat Layouts & WhatsApp PDF
- **Interactive Coach Seat Maps ([sleeper_layout.dart](lib/features/seat_layout/widgets/sleeper_layout.dart)):**
  - Supports **2+1 Lower/Upper Sleeper Berths** (configurable single/double side) and **2+2 Seater Coaches** with multi-seat selection and animated selection feedback.
- **Desktop 2-Column Booking Studio ([ticket_booking_form.dart](lib/web_panels/agency_dashboard/widgets/ticket_booking_form.dart)):**
  - Route-ordered Boarding → Drop stop filtering with pickup time & distance previews, optional alternate WhatsApp number, and side-by-side seat map on wide screens (`>= 880px`).
- **Digital Boarding Pass & Morning Memo PDFs:**
  - [ticket_pdf_builder.dart](lib/web_panels/agency_dashboard/widgets/ticket_pdf_builder.dart): A5 mobile-optimized PDF boarding pass with embedded QR pass and clickable live-tracking link.
  - [morning_memo_pdf.dart](lib/web_panels/agency_dashboard/widgets/morning_memo_pdf.dart): A4 Trip Manifest PDF grouped for driver/office morning confirmation calls.
  - [morning_memo_tab.dart](lib/web_panels/agency_dashboard/widgets/morning_memo_tab.dart): Multi-column Web Bento grid / mobile list with `Call`, `WA PDF`, `PDF`, and `Cancel` actions.

### 4. Dynamic Route Builder & HD Bus Photos
- **Smart Highway Route Builder ([route_builder_sheet.dart](lib/web_panels/agency_dashboard/widgets/route_builder_sheet.dart)):** Full-screen OpenStreetMap (`flutter_map`) studio with OSRM highway routing, offline/local Gujarat gazetteer ([assets/data/gujarat_places.tsv](assets/data/gujarat_places.tsv)) handled by [route_discovery_service.dart](lib/core/services/route_discovery_service.dart), map-tap stop/via-point detection, and stop arrival timing estimates.
- **Quota-Safe HD Bus Photos ([bus_image_service.dart](lib/core/services/bus_image_service.dart)):** Client-side scaling & JPEG compression into compact HD Data URIs (Exterior, Interior, and up to 2 Berth photos) via Gallery, Camera, or URL ([bus_photo_uploader.dart](lib/web_panels/agency_dashboard/widgets/bus_photo_uploader.dart)).

### 5. Design System, Full-Screen Forms, Animations & Cost Optimization
- **Obsidian Aurora & Dual Theme ([app_design.dart](lib/core/theme/app_design.dart), [theme_bloc.dart](lib/core/blocs/theme_bloc.dart)):** Automatic **System / Light / Dark** mode switching (`ThemeModeButton`) + dynamic per-agency color palette (`TenantThemeLoader`).
- **Full-Screen Studio Forms ([premium_form_dialog.dart](lib/core/widgets/premium_form_dialog.dart)):** Dedicated `PremiumFormScreen` routes for Add/Edit Bus, Driver/Conductor Crew, Schedule Trip, Route Builder, Add Agency, and Add Staff—preventing popup crowding on mobile.
- **UI Motion & Transitions:** Radar-pulsing live GPS beacons (`_PulsingLiveDot`), timer-free `FadeSlideEntrance` staggered reveals, `TactilePress` tap spring physics, `slideFadeRoute` / `GoRouter` `CustomTransitionPage`, and animated tab/deck switching.
- **Smart TTL Firebase Caching ([firestore_service.dart](lib/core/services/firestore_service.dart)):**
  - Memory TTL cache (`20m` static tenants/buses/routes, `10m` staff, `60s` dynamic trips, `45s` trip tickets), in-flight request coalescing, prefix cache invalidation on writes, and unlimited offline Firestore persistence (`databaseId: 'bus-service'`).
  - Stationary bus throttling & offline telemetry queue (`OfflineLocationQueue` in `driver_tracking_service.dart`) to minimize RTDB writes.
  - Persistent session restore (`AuthService.restoreSession` + `AuthBloc(initialSession:)`).

---

## Tech Stack
- **Framework:** Flutter (`sdk: ^3.12.0`), Dart
- **State Management & Routing:** `flutter_bloc`, `go_router`, `app_links`
- **Backend & Hosting:** `firebase_core`, `cloud_firestore` (`bus-service` database), `firebase_database` (RTDB live GPS), `firebase_auth`, Firebase Hosting
- **Maps, Charts & Media:** `flutter_map`, `latlong2`, `fl_chart`, `geolocator`, `flutter_background_service`, `qr_flutter`, `mobile_scanner`, `pdf`, `printing`, `image_picker`, `image`, `shared_preferences`, `url_launcher`, `crypto`

---

## Project Structure
```text
lib/
├── main.dart                                  # App bootstrap, deep links & session restore
├── firebase_options.dart                      # FlutterFire multi-platform configuration
├── core/
│   ├── blocs/                                 # AuthBloc, ThemeBloc
│   ├── config/app_config.dart                 # Tracking URL builders & ticket hash parsers
│   ├── models/                                # Bus, BusRoute, RouteStop, Tenant, Ticket, Trip, UserStaff
│   ├── navigation/                            # AppRouter (GoRouter guards) & PassengerHomeScreen
│   ├── services/                              # AuthService, FirestoreService (TTL), EtaService, RouteDiscovery, BusImageService
│   ├── theme/                                 # AppDesign tokens/motion & TenantThemeLoader
│   └── widgets/                               # PremiumFormScreen, PremiumFormDialog, BusPhotoImage, ThemeModeButton
├── features/
│   ├── auth/presentation/                     # RoleLoginScreen, AdminLoginScreen, AdminDashboardScreen
│   ├── driver/presentation/                   # PassengerChartScreen
│   ├── live_tracking/                         # TrackingBloc, DriverControlPanel, PassengerMapScreen, DriverTrackingService
│   ├── seat_layout/widgets/                   # SleeperLayout (2x1 sleeper & 2x2 seater)
│   └── ticket_verification/presentation/      # PassengerScanScreen & DriverValidatorScreen
└── web_panels/agency_dashboard/
    ├── presentation/                          # AgencyDashboardScreen
    └── widgets/                               # AgencyOverviewTab, LiveFleetTab, MorningMemoTab, TicketBookingForm,
                                               # RouteBuilderSheet, BusPhotoUploaderSection, PDF builders & printers
```

---

## Getting Started

### Prerequisites
- Flutter SDK (`^3.12.0`)
- Firebase CLI (`firebase-tools`) if deploying Web/rules
- Android Studio / Xcode for mobile builds

### Install Dependencies
```bash
flutter pub get
```

### Run App Locally
```bash
# Web (Chrome)
flutter run -d chrome

# Android / Connected Device
flutter run
```

### Static Analysis & Automated Tests
All unit, service, navigation, responsive (`360px` phone & `1440px` desktop), dark-mode, and widget tests live under `test/` (including `agency_dashboard_screen_test.dart`, `route_discovery_test.dart`, `firestore_cost_optimization_test.dart`, `ticket_booking_form_test.dart`, `theme_mode_test.dart`, and more):
```bash
flutter analyze --no-fatal-infos --no-fatal-warnings
flutter test --reporter=compact
```

### Build & Deploy
```bash
# 1. Build Web & Deploy to Firebase Hosting (building-guard-app)
flutter build web
firebase deploy --only hosting

# 2. Build Android Debug APK (arm64)
flutter build apk --debug --target-platform android-arm64

# 3. Build Android Release APK
flutter build apk --release
```
