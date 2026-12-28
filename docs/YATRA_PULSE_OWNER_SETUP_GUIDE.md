# Yatra Pulse — Owner Setup, Deployment & Operations Guide

**Live Production URL:** https://yatra-pulse.web.app  
**Firebase Project ID:** `building-guard-app`  
**Firestore Named Database:** `bus-service`  
**Realtime Database:** `https://building-guard-app-default-rtdb.firebaseio.com`  
**GitHub Repository:** `https://github.com/kevalsatani2001/bus_service`

> **માલિક માટે માર્ગદર્શિકા (Owner Guide in Gujarati + English):** આ ગાઇડ ખાસ તમારા માટે છે — જેમાં **Web Hosting (`yatra-pulse.web.app`)**, **Firebase Blaze Quota Control**, **Security Rules Deploy**, **GitHub માંથી Windows `.exe` (`YatraPulse.exe`) બિલ્ડ**, **Android 5 Flavors APK**, અને **Sub-Admin / Agency / Driver Account Setup** ના બધા સ્ટેપ્સ આપેલા છે.

![Yatra Pulse Deployment and Flavors Matrix](images/yatra_pulse_owner_deployment.png)

---

## 1. Five Build Flavors (Role-Isolated Apps + Testing Hub)

Every user role can be distributed as a separate branded app or tested together using the `all` flavor:

| Flavor | App Display Name | Role(s) | Initial Route | Entrypoint (`lib/`) |
| :--- | :--- | :--- | :--- | :--- |
| **`all`** | `Yatra Pulse (All)` | All 4 portals (Testing) | `/` | `lib/main_all.dart` |
| **`passenger`** | `Yatra Pulse` | Passenger QR & Live Track | `/passenger/scan` | `lib/main_passenger.dart` |
| **`driver`** | `Yatra Crew` | Driver & Conductor (Shared) | `/driver/login` | `lib/main_driver.dart` |
| **`agency`** | `Yatra Agency` | Travel Agency Portal | `/agency/login` | `lib/main_agency.dart` |
| **`admin`** | `Yatra Admin` | App Owner & Sub-Admins | `/admin/login` | `lib/main_admin.dart` |

> **Single-Role Isolation:** When compiled with `passenger`, `driver`, `agency`, or `admin`, `AppRouter.redirectGuard` prevents navigating outside that role's allowed paths.

---

## 2. How to Build `YatraPulse.exe` for Windows via GitHub Actions

Because Flutter Windows desktop apps must be compiled on Windows, **`.github/workflows/build_windows.yml`** is pre-configured for one-click cloud builds on `windows-latest`:

1. Ensure latest commits are pushed to GitHub (`kevalsatani2001/bus_service`).
2. Open GitHub → **Actions** tab → select **Build Windows EXE**.
3. Click **Run workflow** → choose your desired **`flavor`** (`all`, `passenger`, `driver`, `agency`, or `admin`) → click **Run workflow**.
4. Wait ~4–6 minutes for the workflow to complete (`YatraPulse.exe` is built with `--release --dart-define=APP_FLAVOR=<flavor>`).
5. Scroll to **Artifacts** at the bottom of the workflow run → download **`YatraPulse-windows-<flavor>.zip`**.
6. **Important:** Extract the entire `.zip` folder on your Windows PC and double-click **`YatraPulse.exe`** inside that folder (never move `YatraPulse.exe` alone without its `.dll` files and `data/` folder).

*Desktop note:* On Windows (which lacks a native camera scanner plugin in `mobile_scanner`), QR/Boarding screens automatically show an inline Ticket ID / USB barcode scanner input field.

---

## 3. Firebase Hosting (`yatra-pulse.web.app`) & Security Rules Deploy

### Hosting Architecture
- Project ID remains `building-guard-app` (all existing Firestore, RTDB, Auth data, and mobile keys stay untouched).
- `firebase.json` pins `"hosting": { "site": "yatra-pulse" }`.
- Old site `building-guard-app.web.app` has been **disabled** (`404`), keeping **only `https://yatra-pulse.web.app` active** so hosting storage/bandwidth is not duplicated.

### Deploy Web App Updates
```bash
flutter build web
firebase deploy --only hosting --project building-guard-app
```

### Deploy Security Rules (Firestore `bus-service` + RTDB)
Whenever `firestore.rules` or `database.rules.json` are updated:
```bash
firebase deploy --only firestore:rules,database --project building-guard-app
```

### Blaze Plan Cost Safety Checklist
- **Hosting Free Tier on Blaze:** First **10 GB storage** and **10 GB/month data transfer** are free regardless of multiple sites.
- **Keep old site disabled:** Do not deploy duplicate web bundles to `building-guard-app.web.app`.
- **Set Google Cloud Budget Alert:** Configure a monthly budget alert (e.g., ₹100 / $1) in Google Cloud Console → Billing → Budgets & alerts for immediate traffic spike alerts.
- **Future OAuth Auth:** If you enable Google Sign-In later, add `yatra-pulse.web.app` under Firebase Console → **Authentication → Settings → Authorized domains** (Email/Password login works without changes).

---

## 4. Android, iOS & macOS Builds

### Android Release APKs (5 Flavors)
Run from the workspace root:
```bash
# Unified testing APK
flutter build apk --release --flavor all -t lib/main_all.dart

# Production role-specific APKs
flutter build apk --release --flavor passenger -t lib/main_passenger.dart
flutter build apk --release --flavor driver -t lib/main_driver.dart
flutter build apk --release --flavor agency -t lib/main_agency.dart
flutter build apk --release --flavor admin -t lib/main_admin.dart
```
> *Side-by-side install tip:* Currently all Android flavors share `com.smarttravel.saas` in `android/app/build.gradle.kts` so one `google-services.json` works immediately. If you want a single phone to install `Yatra Pulse` and `Yatra Crew` simultaneously, register additional Android apps (`com.smarttravel.saas.passenger`, `.driver`, `.agency`, `.admin`) in Firebase Console, download the updated `google-services.json`, and add `applicationIdSuffix` per flavor.

### iOS & macOS
- **iOS (`ios/Runner/`):** Configured with Obsidian launch canvas (`LaunchScreen.storyboard`), camera (`NSCameraUsageDescription`), photo library (`NSPhotoLibraryUsageDescription`), and background location permissions (`Info.plist`). Build via `flutter build ipa` / Xcode on macOS.
- **macOS (`macos/Runner/`):** Configured with `com.apple.security.network.client`, camera, location, and file-picker sandbox entitlements (`DebugProfile.entitlements` & `Release.entitlements`). Build via `flutter build macos --release`.
- **Linux Desktop:** Official FlutterFire C++ plugins are not provided for Linux desktop; Linux users can run the live Web App (`https://yatra-pulse.web.app`).

---

## 5. First-Time Owner & Staff Onboarding Flow

![Architecture and RBAC Flow](images/yatra_pulse_architecture_flow.png)

Because public self-registration is disabled for security:

1. **Create Your First Super Admin (`admin`) User (One-Time Setup):**
   - In **Firebase Console → Authentication → Users**, create your owner email/password account and copy its **UID**.
   - In **Firestore (`bus-service` database) → `staff` collection**, create a document with ID = `<OWNER_UID>`:
     ```json
     {
       "uid": "<OWNER_UID>",
       "name": "App Owner",
       "phone": "<YOUR_PHONE>",
       "email": "<YOUR_EMAIL>",
       "role": "admin",
       "tenantId": "",
       "isActive": true
     }
     ```
2. **Provision Sub-Admins (Owner Only):**
   - Sign in as Owner (`Yatra Admin`) → open the **Sub-Admins** tab → create `subAdmin` users with their email, phone, and temporary password.
3. **Provision Travel Agencies (`agent`):**
   - From **Yatra Admin → Agencies → Add Agency**, create the travel agency and its login account; assign accent theme color and approve status (`isActive: true`).
4. **Provision Drivers & Conductors (`driver` / `conductor`):**
   - Either the **App Owner / Sub-Admin** (selecting the target agency) or the **Travel Agency** inside its own **Drivers & Conductors** tab can register drivers and conductors. They immediately sign into **`Yatra Crew`**.

---

## 6. Automated Test & Quality Verification Command

Always run before pushing major releases:
```bash
flutter analyze lib test --no-fatal-infos --no-fatal-warnings
flutter test --reporter=compact
```
*(All 136 unit, widget, responsive, quota-cache, RBAC, route-discovery, and PDF tests verify core platform integrity.)*
