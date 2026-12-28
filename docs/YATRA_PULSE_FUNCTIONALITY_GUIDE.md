# Yatra Pulse — Complete Functionality & Architecture Guide

**Live Web Platform:** https://yatra-pulse.web.app  
**Fast Public Ticket Tracker:** `https://yatra-pulse.web.app/track.html?ticket=<TICKET_ID>`  
**Supported Platforms:** Android, iOS, Web, macOS, Windows (`YatraPulse.exe`)

> **સારાંશ (Gujarati Overview):** **Yatra Pulse** એ ઇન્ટરસિટી અને હાઇવે ટ્રાવેલ બસ ઓપરેટરો માટે બનાવેલું Multi-Tenant SaaS પ્લેટફોર્મ છે. એક જ સિસ્ટમમાં **Passenger (યાત્રી)**, **Driver / Conductor (બસ સ્ટાફ)**, **Travel Agency (ટ્રાવેલ ઓફિસ)** અને **App Owner / Sub-Admin** એમ ચાર પોર્ટલ સુરક્ષિત RBAC અને ઓછામાં ઓછા Firebase ખર્ચ સાથે કામ કરે છે.

![Yatra Pulse Four-Portal UI Showcase](images/yatra_pulse_functionality_showcase.png)

---

## 1. Four Role-Based Portals & Capabilities

### A. Passenger Portal (`No Login Required`)
- **Zero-Signup Tracking:** Passengers can scan any ticket's QR code, open a WhatsApp live-tracking link (`yatra-pulse.web.app/track.html?ticket=...`), or enter their Ticket ID directly without logging in.
- **Standalone Static Web Tracker (`web/track.html`):**
  - Caches static ticket + route + trip details in `localStorage` and memory TTL cache so refreshes do **0 duplicate Firestore reads**.
  - Streams live bus GPS coordinates, speed (`km/h`), heading, delay badge, and stop-by-stop timeline directly from compact Realtime Database payloads.
- **Live Map, ETA & Bus Photos:**
  - Interactive Leaflet/OpenStreetMap (`flutter_map`) route polyline with custom live bus pin.
  - Real-time stop ETA engine (`EtaService`) accounting for live speed, remaining highway distance, and conductor-reported departure delays.
  - HD exterior & interior/berth photo gallery (`BusPhotoImage`).
  - Direct **Call Driver / Agency** and **Share Live Link on WhatsApp** actions.

### B. Travel Agency Portal (`Role: agent` — 9 Command Workspace Tabs)
![Agency Command Center](../assets/images/agency_portal_hero.jpg)

1. **Overview & Revenue Analytics:**
   - KPI summary (`Today`, `7 Days`, `All Time`) with customizable baseline ₹/seat, total revenue, seat occupancy %, and live active fleet counter.
   - Interactive `fl_chart` weekly revenue **Area / Bar** chart, route-wise revenue **Donut** breakdown, boarding check-in progress, and top pickup hotspots.
2. **Live GPS Fleet Map:**
   - Single-screen telemetry map tracking every live coach owned by the agency.
3. **Buses & HD Media Studio (`BusPhotoUploader`):**
   - Register **2+1 Sleeper** (Lower + Upper decks, configurable single/double berth orientation) or **2+2 Seater** coaches.
   - Automatic client-side isolate compression (`BusImageService`: ~80–125 KB crisp HD JPEG Data URIs) so photos load fast while keeping Firestore documents small.
4. **Highway Route Builder (`RouteBuilderSheet`):**
   - OSRM road geometry + local Gujarat settlements database (`gujarat_places.tsv`) with fuzzy phonetic search.
   - **Tight Snapped Corridor Filtering:** Auto-discovers highway stops along `0.45 km` (`>= 60 km` highways) or `0.65 km` (`< 60 km` routes), excludes off-highway noise (`outpost`, `quarry`, `gidc`, etc.), enforces `4.2 km` highway spacing, and snaps stop pins cleanly onto the highway polyline so routes never appear as detours.
   - Supports switching between `All Gamda` and `Major Cities` (`pop >= 10,000`).
5. **Trips Lifecycle Manager:**
   - Schedule trips, assign bus + route + driver + conductor, edit/delete trips, and inspect completion status.
6. **2-Column Seat Booking Studio (`TicketBookingForm`):**
   - Route-ordered **Boarding → Drop** selection with exact pickup time & distance previews.
   - Side-by-side interactive **Lower & Upper** deck seat selector on desktop/tablet viewports.
   - Supports alternate passenger WhatsApp number and **0-read contention-free Ticket ID** generation (`TICK-<Base32>`).
   - **Instant A5 Boarding Pass PDF + WhatsApp Dispatch (`TicketPdfBuilder`):** Generates mobile-friendly PDF passes with embedded QR code + clickable tracking URL and native Android WhatsApp Intent / share-sheet delivery.
7. **Morning Trip Memo & Manifest (`MorningMemoTab`):**
   - Pickup-point grouped passenger manifest with instant check-in status and downloadable **Morning Memo PDF**.
8. **Agency Crew Management:**
   - Agencies provision and manage their own **Drivers** and **Conductors** directly (public self-signup is permanently disabled).
9. **Agency Profile & Tenant Branding:**
   - Live accent color picker (`TenantThemeLoader`) + agency branding applied dynamically for agency staff and tracking passengers.

### C. Driver & Conductor App (`Yatra Crew` — Roles: `driver`, `conductor`)
![Driver and Conductor Crew Portal](../assets/images/driver_crew_hero.jpg)

- **Unified Crew Portal:** Drivers and Conductors share the `Yatra Crew` flavor/login screen with tenant-scoped trip visibility.
- **Trip Lifecycle (`Scheduled → Live → Completed`):**
  - One-tap **Start Trip** broadcasts live GPS from Android/iOS foreground background service (`FlutterBackgroundService`) or Desktop/Web foreground `Geolocator` fallback.
  - **Offline Location Queue:** Queues GPS fixes locally if highway cellular connectivity drops and auto-syncs when signal returns.
  - **Completed Trip Auto-Cleanup:** Automatically cleans up ephemeral live RTDB telemetry when a trip completes to save storage and egress.
  - **Delay Broadcasting:** Report live departure/traffic delays (`+10`, `+15`, `+30` min) reflected instantly in passenger ETAs.
- **Zero-Read QR Boarding Validator (`DriverValidatorScreen`):**
  - Uses a single shared `watchTripTickets` manifest stream to validate unlimited boarding scans at **0 extra Firestore reads per scan**.
  - Instant visual + haptic feedback for **Valid**, **Already Boarded (Recheck)**, **Wrong Trip**, and **Cancelled Ticket**.
  - Desktop/Windows fallback accepts Ticket ID or USB barcode scanner input seamlessly.
- **Passenger Chart (`PassengerChartScreen`):** Stop-grouped pickup list with direct tap-to-call passenger buttons.

### D. App Owner & Sub-Admin Console (`Yatra Admin` — Roles: `admin`, `subAdmin`)
- **Strict Provisioning Hierarchy (Zero Public Signup):**
  - **App Owner (`admin`)** can create/approve/block **Agencies (`agent`)**, provision **Drivers & Conductors** for any agency, and create/manage **Sub-Admins (`subAdmin`)**.
  - **Sub-Admins (`subAdmin`)** can manage agencies and drivers/conductors, while Sub-Admin management itself remains strictly locked to the **App Owner (`admin`)** in both UI and `firestore.rules`.

---

## 2. Security, RBAC & Firebase Quota Optimization

![Security and Cost-Saving Architecture](images/yatra_pulse_architecture_flow.png)

### Zero-Contention & Quota-Saving Mechanisms
| Optimization Layer | How It Works | Impact on Firebase Quota |
| :--- | :--- | :--- |
| **Contention-Free Ticket IDs** | `TICK-` + 2-char agency bucket + 5-char UTC epoch seconds + 3-char secure monotonic Base32 entropy (`32,768` IDs/sec/bucket). | **0 Firestore reads & 0 writes** per ID generation across 50–500+ agencies. |
| **2-Tier TTL Cache** | In-memory cache (`20m` static, `10m` staff, `60s` trips, `45s` tickets) + persistent `SharedPreferences` TTL (`5–15m`). | Eliminates repeated network reads across screen changes & app restarts. |
| **In-Place Cache Patching** | Create/update/delete calls patch cached lists and docs in memory instead of forcing `forceRefresh`. | **0 post-mutation re-reads** for CRUD operations. |
| **Shared Linger Manifest Stream** | `watchTripTickets(tripId)` shares one broadcast stream per trip with brief linger eviction. | Prevents duplicate Firestore snapshot listeners across charts/tabs. |
| **Motion-Adaptive GPS Throttle** | Pushes RTDB fixes when moved `>= 15 m` or speed `>= 3 km/h`; throttles stationary/noisy GPS (`> 80 m` accuracy) to **30s heartbeats**. | Cuts RTDB writes & bandwidth by up to 80% during stops/traffic. |
| **Cached `web/track.html`** | Stores verified ticket + trip metadata in `localStorage` with TTL, streaming only live RTDB telemetry on reload. | Scales public QR scans to 50–60+ agencies with minimal Firestore reads. |

### Security Hardening Summary
- **No Public Registration:** All self-signup toggles removed from Passenger, Agency, Driver, and Admin UIs; `firestore.rules` blocks client-side privilege escalation.
- **No Plaintext PINs:** Removed plaintext `pin` storage from Firestore `staff` documents and `SharedPreferences`; authentication runs strictly through **Firebase Auth** tokens.
- **Server-Side RBAC (`firestore.rules` & `database.rules.json`):** Enforces active agency status, tenant isolation (`callerStaff().tenantId == tenantId`), Super-Admin-only Sub-Admin control, and bounded GPS coordinates (`speed <= 160`, valid lat/lng).

---

## 3. Multilingual UI & Visual Experience
- **Languages:** Full live switching between **English**, **ગુજરાતી (Gujarati)**, and **हिन्दी (Hindi)** via `AppL10n`.
- **Adaptive Themes:** Crisp Daylight Light mode & Obsidian Night mode (`#0A0F1E`) plus per-agency dynamic accent branding.
- **Single Seamless Launch Splash:** Uses one clean pre-launch surface handing directly into `AnimatedSplashOverlay` (`2.4s` skip-enabled brand entrance).
