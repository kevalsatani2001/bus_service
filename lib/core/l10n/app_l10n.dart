import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../blocs/theme_bloc.dart';

/// Supported UI languages across Yatra Pulse (Flutter app & portals).
enum AppLanguage {
  en('en', 'EN', 'English', 'English'),
  gu('gu', 'ગુ', 'ગુજરાતી', 'Gujarati'),
  hi('hi', 'हि', 'हिन्दी', 'Hindi');

  final String code;
  final String shortBadge;
  final String nativeName;
  final String englishName;

  const AppLanguage(
    this.code,
    this.shortBadge,
    this.nativeName,
    this.englishName,
  );

  Locale get locale => Locale(code);

  static AppLanguage fromCode(String? value) {
    final normalized = (value ?? '').toLowerCase().trim();
    for (final lang in AppLanguage.values) {
      if (lang.code == normalized) return lang;
    }
    if (normalized.startsWith('gu')) return AppLanguage.gu;
    if (normalized.startsWith('hi')) return AppLanguage.hi;
    return AppLanguage.en;
  }
}

/// Centralized trilingual localization dictionary for Yatra Pulse.
///
/// Always safe to call even in isolated widget tests mounted without a
/// [ThemeBloc] provider (defaults gracefully to [AppLanguage.en]).
class AppL10n {
  final AppLanguage language;

  const AppL10n(this.language);

  static const AppL10n english = AppL10n(AppLanguage.en);

  /// Active language synced by [ThemeBloc] so non-BuildContext services
  /// (AuthService, DriverTrackingService, etc.) respond in the user's locale.
  static AppLanguage currentLanguage = AppLanguage.en;
  static AppL10n get current => AppL10n(currentLanguage);

  /// Subscribes to active language from [ThemeBloc] inside `build()`.
  static AppL10n of(BuildContext context) {
    try {
      return AppL10n(context.watch<ThemeBloc>().state.language);
    } catch (_) {
      return english;
    }
  }

  /// Reads active language once (safe inside callbacks/dialogs).
  static AppL10n read(BuildContext context) {
    try {
      return AppL10n(context.read<ThemeBloc>().state.language);
    } catch (_) {
      return english;
    }
  }

  String pick(String en, String gu, String hi) {
    switch (language) {
      case AppLanguage.en:
        return en;
      case AppLanguage.gu:
        return gu;
      case AppLanguage.hi:
        return hi;
    }
  }

  // ---------------------------------------------------------------------------
  // Brand & Common UI
  // ---------------------------------------------------------------------------
  String get appName => 'Yatra Pulse';
  String get languageTooltip =>
      pick('Change Language', 'ભાષા બદલો', 'भाषा बदलें');

  String get switchThemeTooltip => pick(
        'Switch Light / Dark Mode',
        'લાઇટ / ડાર્ક મોડ બદલો',
        'लाइट / डार्क मोड बदलें',
      );
  String get themeLightShort => pick('Light', 'લાઇટ', 'लाइट');
  String get themeDarkShort => pick('Dark', 'ડાર્ક', 'डार्क');
  String get themeAutoShort => pick('Auto', 'ઓટો', 'ऑटो');
  String get lightMode => pick('Light Mode', 'લાઇટ મોડ', 'लाइट मोड');
  String get darkMode => pick('Dark Mode', 'ડાર્ક મોડ', 'डार्क मोड');
  String get systemAuto =>
      pick('System (Auto)', 'સિસ્ટમ (ઓટો)', 'सिस्टम (ऑटो)');

  String get cancel => pick('Cancel', 'રદ કરો', 'रद्द करें');
  String get dismiss => pick('Dismiss', 'બંધ કરો', 'बंद करें');
  String get close => pick('Close', 'બંધ કરો', 'बंद करें');
  String get save => pick('Save', 'સાચવો', 'सहेजें');
  String get delete => pick('Delete', 'કાઢી નાખો', 'हटाएं');
  String get edit => pick('Edit', 'ફેરફાર કરો', 'संपादित करें');
  String get refresh => pick('Refresh', 'રિફ્રેશ કરો', 'रीफ्रेश करें');
  String get logout => pick('Logout', 'લોગઆઉટ', 'लॉगआउट');
  String get retry => pick('Retry', 'ફરી પ્રયાસ કરો', 'पुनः प्रयास करें');
  String get loading =>
      pick('Loading...', 'લોડ થઈ રહ્યું છે...', 'लोड हो रहा है...');
  String get driverRole => driver;
  String get conductorRole => conductor;
  String get staffFallback => staff;
  String get destinationFallback =>
      pick('destination', 'ગંતવ્ય સ્થાન', 'गंतव्य स्थान');
  String get error => pick('Error', 'ભૂલ', 'त्रुटि');
  String get seatUpper => seat;
  String get navTrackQr => trackQrShort;
  String get navDriver => driver;
  String get navAgency => agency;
  String get navAdmin => admin;
  String get heroSubtitle => homeHeroSubtitle;
  String get tagRealTimeGps => realtimeGpsTag;
  String get tagSleeper42 => sleeper42Tag;
  String get tagWhatsappQr => whatsappQrPassTag;
  String get highwayExpressOs => gujaratHighwayExpressOs;
  String get highwayExpressSub => smartStopEtaTag;
  String get webPlusAppBadge => webPlusApp;

  String roleDisplayName(String raw) {
    switch (raw.toLowerCase()) {
      case 'driver':
        return pick('DRIVER', 'ડ્રાઇવર', 'ड्राइवर');
      case 'conductor':
        return pick('CONDUCTOR', 'કંડક્ટર', 'कंडक्टर');
      case 'agency':
      case 'agent':
        return pick('AGENCY', 'એજન્સી', 'एजेंसी');
      case 'admin':
        return pick('ADMIN', 'એડમિન', 'एडमिन');
      default:
        return raw.toUpperCase();
    }
  }
  String get driver => pick('Driver', 'ડ્રાઇવર', 'ड्राइवर');
  String get conductor => pick('Conductor', 'કંડક્ટર', 'कंडक्टर');
  String get agent => pick('Agent', 'એજન્ટ', 'एजेंट');
  String get staff => pick('STAFF', 'સ્ટાફ', 'स्टाफ');
  String get agency => pick('Agency', 'એજન્સી', 'एजेंसी');
  String get admin => pick('Admin', 'એડમિન', 'एडमिन');
  String get entry => pick('Entry', 'પ્રવેશ', 'प्रवेश');
  String get seat => pick('SEAT', 'સીટ', 'सीट');
  String get naLabel => pick('N/A', 'ઉપલબ્ધ નથી', 'उपलब्ध नहीं');
  String get sleeper2x1 =>
      pick('Sleeper (2x1)', 'સ્લીપર (2x1)', 'स्लीपर (2x1)');
  String get seater2x2 =>
      pick('Seater (2x2)', 'સીટર (2x2)', 'सीटर (2x2)');
  String get requiredFieldsError => pick(
        'Please fill all required (*) fields',
        'કૃપા કરીને બધી જરૂરી (*) વિગતો ભરો',
        'कृपया सभी आवश्यक (*) फ़ील्ड भरें',
      );
  String get passwordMin6Error => pick(
        'Password must be at least 6 characters',
        'પાસવર્ડ ઓછામાં ઓછો ૬ અંકનો હોવો જોઈએ',
        'पासवर्ड कम से कम 6 अक्षरों का होना चाहिए',
      );
  String get phone10DigitsError => pick(
        'Phone must be 10 digits',
        'મોબાઈલ નંબર ૧૦ અંકનો હોવો જોઈએ',
        'मोबाइल नंबर 10 अंकों का होना चाहिए',
      );

  // ---------------------------------------------------------------------------
  // Splash Overlay
  // ---------------------------------------------------------------------------
  String get liveTransitOs =>
      pick('LIVE TRANSIT OS', 'લાઇવ ટ્રાન્ઝિટ OS', 'लाइव ट्रांजिट OS');
  String get splashTagline => pick(
        'Live GPS Tracking • Smart Routes • QR Boarding',
        'લાઇવ GPS ટ્રેકિંગ • સ્માર્ટ રૂટ • QR બોર્ડિંગ',
        'लाइव GPS ट्रैकिंग • स्मार्ट रूट • QR बोर्डिंग',
      );
  String get skip => pick('Skip', 'છોડો', 'छोड़ें');

  // ---------------------------------------------------------------------------
  // Bus Seat Validation
  // ---------------------------------------------------------------------------
  String get invalidSeatCount => pick(
        'Please enter a valid number of seats',
        'કૃપા કરીને સીટની યોગ્ય સંખ્યા દાખલ કરો',
        'कृपया सीटों की सही संख्या दर्ज करें',
      );
  String get sleeperSeatsMustBeEven => pick(
        'Sleeper bus must always have an even number of berths (e.g. 36, 38, 40, 42).',
        'સ્લીપર બસમાં બેઠક/સોફા હંમેશા બેકી સંખ્યામાં (Even: 36, 38, 40, 42) જ હોવા જોઈએ.',
        'स्लीपर बस में बर्थ/सोफा हमेशा सम संख्या (Even: 36, 38, 40, 42) में ही होने चाहिए।',
      );
  String sleeperSeatRangeError(int min, int max) => pick(
        'Sleeper bus seats must be between $min and $max (Max $max).',
        'સ્લીપર બસની સીટ $min થી $max (મહત્તમ $max) ની વચ્ચે જ હોઈ શકે.',
        'स्लीपर बस की सीटें $min से $max (अधिकतम $max) के बीच ही होनी चाहिए।',
      );
  String seaterSeatRangeError(int min, int max) => pick(
        'Seater bus seats must be between $min and $max.',
        'સીટર બસની સીટ $min થી $max ની વચ્ચે હોવી જોઈએ.',
        'सीटर बस की सीटें $min से $max के बीच होनी चाहिए।',
      );

  // ---------------------------------------------------------------------------
  // Bus Photos & Gallery
  // ---------------------------------------------------------------------------
  String get noPhoto => pick('No photo', 'ફોટો નથી', 'फोटो नहीं');
  String get invalidImage =>
      pick('Invalid image', 'અમાન્ય ફોટો', 'अमान्य छवि');
  String get loadError => pick('Load error', 'લોડ ભૂલ', 'लोड त्रुटि');
  String get busPhoto => pick('Bus Photo', 'બસ ફોટો', 'बस फोटो');
  String get unableToLoad =>
      pick('Unable to load', 'લોડ થઈ શક્યું નહીં', 'लोड नहीं हो सका');
  String busGalleryTitle(String busNumber) => pick(
        '$busNumber • Bus Gallery',
        '$busNumber • બસ ફોટો ગેલેરી',
        '$busNumber • बस फोटो गैलरी',
      );
  String get noBusPhotosUploaded => pick(
        'No photos uploaded for this coach yet.',
        'આ બસ માટે હજુ સુધી કોઈ ફોટા અપલોડ થયા નથી.',
        'इस बस के लिए अभी तक कोई फोटो अपलोड नहीं किया गया है।',
      );
  String get exteriorPhoto =>
      pick('Exterior Photo', 'બહારનો ફોટો (Exterior)', 'बाहरी फोटो (Exterior)');
  String get interiorPhoto => pick(
        'Interior / Cleanliness',
        'અંદરનો ફોટો / સ્વચ્છતા',
        'आंतरिक फोटो / स्वच्छता',
      );
  String get sleeperBerthsPhotos => pick(
        'Sleeper Berths / Coach Details',
        'સ્લીપર બર્થ / કોચ વિગતો',
        'स्लीपर बर्थ / कोच विवरण',
      );

  // ---------------------------------------------------------------------------
  // Passenger Home Screen
  // ---------------------------------------------------------------------------
  String get liveTransitPlatform => pick(
        'LIVE TRANSIT PLATFORM',
        'લાઇવ ટ્રાન્ઝિટ પ્લેટફોર્મ',
        'लाइव ट्रांजिट प्लेटफॉर्म',
      );
  String get trackQrShort => pick('Track QR', 'QR ટ્રેક', 'QR ट्रैक');
  String get homeHeroSubtitle => pick(
        'Live GPS tracking, smart highway routes, dual-deck seat maps & instant WhatsApp PDF boarding passes.',
        'લાઇવ GPS ટ્રેકિંગ, સ્માર્ટ હાઇવે રૂટ, ડ્યુઅલ-ડેક સીટ મેપ અને તરત WhatsApp PDF બોર્ડિંગ પાસ.',
        'लाइव GPS ट्रैकिंग, स्मार्ट हाईवे रूट, ड्यूल-डेक सीट मैप और तुरंत WhatsApp PDF बोर्डिंग पास।',
      );
  String get realtimeGpsTag =>
      pick('Real-Time GPS', 'રિયલ-ટાઇમ GPS', 'रियल-टाइम GPS');
  String get sleeper42Tag => pick(
        '42-Berth 2x1 Sleeper',
        '૪૨-બર્થ 2x1 સ્લીપર',
        '42-बर्थ 2x1 स्लीपर',
      );
  String get whatsappQrPassTag =>
      pick('WhatsApp QR Pass', 'WhatsApp QR પાસ', 'WhatsApp QR पास');
  String get trackBusWithQr =>
      pick('Track Bus with QR', 'QR થી બસ ટ્રેક કરો', 'QR से बस ट्रैक करें');
  String get openAgencyConsole => pick(
        'Open Agency Console',
        'એજન્સી કોન્સોલ ખોલો',
        'एजेंसी कंसोल खोलें',
      );
  String get liveTelemetryReady => pick(
        'LIVE TELEMETRY READY',
        'લાઇવ ટેલિમેટ્રી તૈયાર',
        'लाइव टेलीमेट्री तैयार',
      );
  String get gujaratHighwayExpressOs => pick(
        'Gujarat Highway Express OS',
        'ગુજરાત હાઇવે એક્સપ્રેસ OS',
        'गुजरात हाईवे एक्सप्रेस OS',
      );
  String get smartStopEtaTag => pick(
        'Smart Stop ETA • 2x1 Sleeper & 2x2 Seater',
        'સ્માર્ટ સ્ટોપ ETA • 2x1 સ્લીપર અને 2x2 સીટર',
        'स्मार्ट स्टॉप ETA • 2x1 स्लीपर और 2x2 सीटर',
      );
  String get webPlusApp => pick('WEB + APP', 'વેબ + એપ', 'वेब + ऐप');
  String get mobileHeroSubtitle => pick(
        'Live GPS tracking, smart routes & digital QR memo portal.',
        'લાઇવ GPS ટ્રેકિંગ, સ્માર્ટ રૂટ અને ડિજિટલ QR મેમો પોર્ટલ.',
        'लाइव GPS ट्रैकिंग, स्मार्ट रूट और डिजिटल QR मेमो पोर्टल।',
      );
  String get noLoginNeeded =>
      pick('NO LOGIN NEEDED', 'લોગિનની જરૂર નથી', 'लॉगिन की आवश्यकता नहीं');
  String get passengerPortal =>
      pick('Passenger Portal', 'પેસેન્જર પોર્ટલ', 'यात्री पोर्टल');
  String get scanQrTrackSubtitle => pick(
        'Scan QR code to track live bus',
        'QR સ્કેન કરીને લાઇવ બસ ટ્રેક કરો',
        'QR स्कैन करके लाइव बस ट्रैक करें',
      );
  String get workspacePortals =>
      pick('WORKSPACE PORTALS', 'વર્કસ્પેસ પોર્ટલ્સ', 'वर्कस्पेस पोर्टल');
  String get driverConductorTitle =>
      pick('Driver / Conductor', 'ડ્રાઇવર / કંડક્ટર', 'ड्राइवर / कंडक्टर');
  String get driverConductorSubtitle => pick(
        'Live GPS, passenger chart & QR verify',
        'લાઇવ GPS, પેસેન્જર ચાર્ટ અને QR ચકાસણી',
        'लाइव GPS, यात्री चार्ट और QR सत्यापन',
      );
  String get crewBadge => pick('CREW', 'ક્રૂ', 'क्रू');
  String get travelAgencyTitle => pick(
        'Travel Agency (Booking Office)',
        'ટ્રાવેલ એજન્સી (બુકિંગ ઓફિસ)',
        'ट्रैवल एजेंसी (बुकिंग ऑफिस)',
      );
  String get travelAgencySubtitle => pick(
        'Morning memo, PDF QR ticket & fleet map',
        'મોર્નિંગ મેમો, PDF QR ટિકિટ અને ફ્લીટ મેપ',
        'मॉर्निंग मेमो, PDF QR टिकट और फ्लीट मैप',
      );
  String get agencyBadge => pick('AGENCY', 'એજન્સી', 'एजेंसी');
  String get superAdminOwnerTitle => pick(
        'Super Admin (App Owner)',
        'સુપર એડમિન (એપ માલિક)',
        'सुपर एडमिन (ऐप मालिक)',
      );
  String get superAdminOwnerSubtitle => pick(
        'Agencies approval & staff directory',
        'એજન્સી મંજૂરી અને સ્ટાફ ડિરેક્ટરી',
        'एजेंसी अनुमोदन और स्टाफ निर्देशिका',
      );
  String get ownerBadge => pick('OWNER', 'માલિક', 'मालिक');
  String get passengerTrackingLabel =>
      pick('PASSENGER TRACKING', 'પેસેન્જર ટ્રેકિંગ', 'यात्री ट्रैकिंग');
  String get scanOrEnterTickHint => pick(
        'Scan your QR boarding pass or enter TICK ID above to view live bus route, ETA & driver status.',
        'લાઇવ બસ રૂટ, ETA અને ડ્રાઇવર સ્ટેટસ જોવા માટે તમારો QR બોર્ડિંગ પાસ સ્કેન કરો અથવા ઉપર TICK ID નાખો.',
        'लाइव बस रूट, ETA और ड्राइवर स्थिति देखने के लिए अपना QR बोर्डिंग पास स्कैन करें या ऊपर TICK ID दर्ज करें।',
      );
  String get platformCapabilities => pick(
        'PLATFORM CAPABILITIES',
        'પ્લેટફોર્મ સુવિધાઓ',
        'प्लेटफ़ॉर्म क्षमताएँ',
      );
  String get multiTenantSystemTitle => pick(
        'Multi-Tenant Fleet & Passenger Tracking System',
        'મલ્ટી-ટેનન્ટ ફ્લીટ અને પેસેન્જર ટ્રેકિંગ સિસ્ટમ',
        'मल्टी-टेनेंट फ्लीट और यात्री ट्रैकिंग सिस्टम',
      );
  String get responsiveWebAppSub => pick(
        'Responsive Web • Android App • Real-Time RTDB Telemetry',
        'રિસ્પોન્સિવ વેબ • એન્ડ્રોઇડ એપ • રિયલ-ટાઇમ RTDB ટેલિમેટ્રી',
        'रिस्पॉन्सिव वेब • एंड्रॉइड ऐप • रियल-टाइम RTDB टेलीमेट्री',
      );
  String get featureLiveRadarTitle =>
      pick('Live Highway Radar', 'લાઇવ હાઇવે રડાર', 'लाइव हाईवे रडार');
  String get featureLiveRadarDesc => pick(
        'Sub-second GPS location, bus speed & live stop-by-stop ETA clock.',
        'સેકન્ડ-દર-સેકન્ડ GPS લોકેશન, બસની ઝડપ અને દરેક સ્ટોપનો લાઇવ ETA સમય.',
        'हर सेकंड की GPS लोकेशन, बस की गति और हर स्टॉप का लाइव ETA समय।',
      );
  String get featureSeatStudioTitle => pick(
        'Dual-Deck Seat Studio',
        'ડ્યુઅલ-ડેક સીટ સ્ટુડિયો',
        'ड्यूल-डेक सीट स्टूडियो',
      );
  String get featureSeatStudioDesc => pick(
        '2x1 Sleeper (24–42 even berths) & 2x2 Seater live booking map.',
        '2x1 સ્લીપર (૨૪–૪૨ બેકી બર્થ) અને 2x2 સીટર લાઇવ બુકિંગ મેપ.',
        '2x1 स्लीपर (24–42 सम बर्थ) और 2x2 सीटर लाइव बुकिंग मैप।',
      );
  String get featureMemoPdfTitle =>
      pick('Morning Memo & PDF', 'મોર્નિંગ મેમો અને PDF', 'मॉर्निंग मेमो और PDF');
  String get featureMemoPdfDesc => pick(
        'Boarding-wise passenger call list, A4 PDF export & WhatsApp QR share.',
        'બોર્ડિંગ મુજબ પેસેન્જર કોલ લિસ્ટ, A4 PDF એક્સપોર્ટ અને WhatsApp QR શેર.',
        'बोर्डिंग के अनुसार यात्री कॉल लिस्ट, A4 PDF एक्सपोर्ट और WhatsApp QR शेयर।',
      );
  String get featureMultiAgencyTitle =>
      pick('Multi-Agency Cloud', 'મલ્ટી-એજન્સી ક્લાઉડ', 'मल्टी-एजेंसी क्लाउड');
  String get featureMultiAgencyDesc => pick(
        'Owner approvals, driver shift control & dynamic tenant branding.',
        'માલિક મંજૂરી, ડ્રાઇવર શિફ્ટ કંટ્રોલ અને ડાયનેમિક એજન્સી બ્રાન્ડિંગ.',
        'ओनर अनुमोदन, ड्राइवर शिफ्ट कंट्रोल और डायनेमिक एजेंसी ब्रांडिंग।',
      );
  String get enterTicketIdHint => pick(
        'Enter Ticket ID (e.g. TICK-1042)',
        'ટિકિટ ID દાખલ કરો (દા.ત. TICK-1042)',
        'टिकट ID दर्ज करें (उदा. TICK-1042)',
      );
  String get track => pick('Track', 'ટ્રેક કરો', 'ट्रैक करें');
  String get ticketIdMissingError => pick(
        'Ticket ID missing. Please scan your QR code again.',
        'ટિકિટ ID મળ્યો નથી. કૃપા કરીને ફરી QR કોડ સ્કેન કરો.',
        'टिकट ID नहीं मिला। कृपया अपना QR कोड दोबारा स्कैन करें।',
      );
  String get ticketNotFoundError => pick(
        'Ticket not found. Please verify your QR code.',
        'ટિકિટ મળી નથી. કૃપા કરીને તમારો QR કોડ ચકાસો.',
        'टिकट नहीं मिला। कृपया अपना QR कोड जांचें।',
      );
  String errorLoadingTracking(Object err) => pick(
        'Error loading tracking details: $err',
        'ટ્રેકિંગ વિગતો લોડ કરવામાં ભૂલ: $err',
        'ट्रैकिंग विवरण लोड करने में त्रुटि: $err',
      );

  // ---------------------------------------------------------------------------
  // Auth & Role Login / Super Admin
  // ---------------------------------------------------------------------------
  String get superAdminLoginTitle =>
      pick('Super Admin Login', 'સુપર એડમિન લોગિન', 'सुपर एडमिन लॉगिन');
  String get superAdminLoginSubtitle => pick(
        'App owner panel — manage agencies, staff and system',
        'એપ માલિક પેનલ — એજન્સીઓ, સ્ટાફ અને સિસ્ટમ મેનેજ કરો',
        'ऐप मालिक पैनल — एजेंसियाँ, स्टाफ और सिस्टम प्रबंधित करें',
      );
  String get agencyLoginTitle =>
      pick('Agency Login', 'એજન્સી લોગિન', 'एजेंसी लॉगिन');
  String get agencyLoginSubtitle => pick(
        'Booking office — book tickets, generate QR & manage trips',
        'બુકિંગ ઓફિસ — ટિકિટ બુક કરો, QR બનાવો અને ટ્રિપ મેનેજ કરો',
        'बुकिंग ऑफिस — टिकट बुक करें, QR बनाएं और ट्रिप प्रबंधित करें',
      );
  String get driverLoginTitle => pick(
        'Driver / Conductor Login',
        'ડ્રાઇવર / કંડક્ટર લોગિન',
        'ड्राइवर / कंडक्टर लॉगिन',
      );
  String get driverLoginSubtitle => pick(
        'GPS tracking, passenger chart & boarding verification',
        'GPS ટ્રેકિંગ, પેસેન્જર ચાર્ટ અને બોર્ડિંગ ચકાસણી',
        'GPS ट्रैकिंग, यात्री चार्ट और बोर्डिंग सत्यापन',
      );
  String get loginTab => pick('Login', 'લોગિન', 'लॉगिन');
  String get registerTab => pick('Register', 'નોંધણી', 'पंजीकरण');
  String get enterPhoneAndPin => pick(
        'Please enter phone number and PIN',
        'કૃપા કરીને ફોન નંબર અને પિન દાખલ કરો',
        'कृपया फ़ोन नंबर और पिन दर्ज करें',
      );
  String loginFailed(Object e) => pick(
        'Login failed: $e',
        'લોગિન નિષ્ફળ: $e',
        'लॉगिन विफल: $e',
      );
  String registrationFailed(Object e) => pick(
        'Registration failed: $e',
        'નોંધણી નિષ્ફળ: $e',
        'पंजीकरण विफल: $e',
      );
  String get agencyRegisterSuccess => pick(
        'Agency registered! Pending Super Admin approval.',
        'એજન્સી રજીસ્ટ્રેશન સફળ! સુપર એડમિન મંજૂરી માટે બાકી છે.',
        'एजेंसी पंजीकरण सफल! सुपर एडमिन अनुमोदन लंबित है।',
      );
  String get driverRegisterSuccess => pick(
        'Driver registered successfully! You can log in now.',
        'ડ્રાઈવર નોંધણી સફળ! હવે તમે લોગિન કરી શકો છો.',
        'ड्राइवर पंजीकरण सफल! अब आप लॉगिन कर सकते हैं।',
      );
  String get adminRegisterSuccess => pick(
        'Super Admin registered successfully!',
        'સુપર એડમિન નોંધણી સફળ!',
        'सुपर एडमिन पंजीकरण सफल!',
      );
  String get mobileNumberUpper =>
      pick('MOBILE NUMBER', 'મોબાઇલ નંબર', 'मोबाइल नंबर');
  String get mobileNumberLabel =>
      pick('Mobile Number', 'મોબાઇલ નંબર', 'मोबाइल नंबर');
  String get pinPasswordUpper =>
      pick('PIN / PASSWORD', 'પિન / પાસવર્ડ', 'पिन / पासवर्ड');
  String get pinPassword6PlusLabel => pick(
        'PIN / Password (6+ chars)',
        'પિન / પાસવર્ડ (૬+ અંક)',
        'पिन / पासवर्ड (6+ अक्षर)',
      );
  String get signingIn =>
      pick('Signing in...', 'લોગિન થઈ રહ્યું છે...', 'लॉगिन हो रहा है...');
  String get signInSecurely =>
      pick('Sign In Securely', 'સુરક્ષિત લોગિન કરો', 'सुरक्षित लॉगिन करें');
  String get agencyAndOwnerSection =>
      pick('Agency & Owner', 'એજન્સી અને માલિક', 'एजेंसी और मालिक');
  String get agencyNameReq =>
      pick('Agency Name *', 'એજન્સી નામ *', 'एजेंसी का नाम *');
  String get ownerNameReq =>
      pick('Owner Name *', 'માલિકનું નામ *', 'मालिक का नाम *');
  String get businessLicenseReq => pick(
        'Business License No. *',
        'બિઝનેસ લાઈસન્સ નં. *',
        'व्यवसाय लाइसेंस नं. *',
      );
  String get accountAndSecuritySection =>
      pick('Account & Security', 'એકાઉન્ટ અને સુરક્ષા', 'खाता और सुरक्षा');
  String get emailReq => pick('Email Address *', 'ઈમેલ *', 'ईमेल पता *');
  String get emailOpt =>
      pick('Email Address (Optional)', 'ઈમેલ (વૈકલ્પિક)', 'ईमेल पता (वैकल्पिक)');
  String get emailLabel => pick('Email Address', 'ઈમેલ', 'ईमेल पता');
  String get phoneReq => pick('Phone Number *', 'મોબાઈલ નંબર *', 'फ़ोन नंबर *');
  String get passwordReq6 => pick(
        'Password / PIN (6+ chars) *',
        'પાસવર્ડ / પિન (૬+ અંક) *',
        'पासवर्ड / पिन (6+ अक्षर) *',
      );
  String get registerAgencyBtn =>
      pick('Register Agency', 'એજન્સી નોંધણી કરો', 'एजेंसी पंजीकृत करें');
  String get noApprovedAgenciesMsg => pick(
        'No approved agencies available for registration. Please contact Super Admin.',
        'રજીસ્ટ્રેશન માટે કોઈ મંજૂર એજન્સી ઉપલબ્ધ નથી. કૃપા કરીને સુપર એડમિનનો સંપર્ક કરો.',
        'पंजीकरण के लिए कोई स्वीकृत एजेंसी उपलब्ध नहीं है। कृपया सुपर एडमिन से संपर्क करें।',
      );
  String get crewDetailsSection =>
      pick('Crew Details', 'ક્રૂ વિગતો', 'क्रू विवरण');
  String get fullNameReq => pick('Full Name *', 'આખું નામ *', 'पूरा नाम *');
  String get licenseBusLoginSection => pick(
        'License, Bus & Login',
        'લાઈસન્સ, બસ અને લોગિન',
        'लाइसेंस, बस और लॉगिन',
      );
  String get driverLicenseReq =>
      pick('Driver License Number *', 'ડ્રાઈવર લાઈસન્સ નં. *', 'ड्राइवर लाइसेंस नं. *');
  String get vehicleDetailsReq => pick(
        'Vehicle Number & Details *',
        'વાહન નંબર અને વિગત *',
        'वाहन नंबर और विवरण *',
      );
  String get selectAgencyReq =>
      pick('Select Agency *', 'એજન્સી પસંદ કરો *', 'एजेंसी चुनें *');
  String get registerDriverBtn =>
      pick('Register Driver', 'ડ્રાઈવર નોંધણી કરો', 'ड्राइवर पंजीकृत करें');
  String get superAdminSetupSection =>
      pick('Super Admin Setup', 'સુપર એડમિન સેટઅપ', 'सुपर एडमिन सेटअप');
  String get registerAdminBtn =>
      pick('Register Admin', 'એડમિન નોંધણી કરો', 'एडमिन पंजीकृत करें');

  // Admin Dashboard
  String get superAdminPanel =>
      pick('Super Admin Panel', 'સુપર એડમિન પેનલ', 'सुपर एडमिन पैनल');
  String get overviewTab => pick('Overview', 'ઓવરવ્યૂ', 'अवलोकन');
  String get agenciesTab => pick('Agencies', 'એજન્સીઓ', 'एजेंसियाँ');
  String get driversTab => pick('Drivers', 'ડ્રાઇવરો', 'ड्राइवर');
  String get addAgency => pick('Add Agency', 'એજન્સી ઉમેરો', 'एजेंसी जोड़ें');
  String get addStaffDriver =>
      pick('Add Staff/Driver', 'સ્ટાફ / ડ્રાઇવર ઉમેરો', 'स्टाफ / ड्राइवर जोड़ें');
  String get addDriver =>
      pick('Add Driver', 'ડ્રાઇવર ઉમેરો', 'ड्राइवर जोड़ें');
  String get agencyApprovedSnack =>
      pick('Agency Approved!', 'એજન્સી મંજૂર કરવામાં આવી છે!', 'एजेंसी स्वीकृत हो गई!');
  String get agencyBlockedSnack =>
      pick('Agency Blocked!', 'એજન્સી બ્લોક કરવામાં આવી છે!', 'एजेंसी ब्लॉक कर दी गई!');
  String get agencyUnblockedSnack => pick(
        'Agency Unblocked!',
        'એજન્સી અનબ્લોક કરવામાં આવી છે!',
        'एजेंसी अनब्लॉक कर दी गई!',
      );
  String get deleteAgencyTitle =>
      pick('Delete Agency?', 'એજન્સી કાઢી નાખવી છે?', 'एजेंसी हटाएं?');
  String get deleteAgencyBody => pick(
        'Are you sure you want to delete this agency? All associated staff will also be deleted.',
        'શું તમે ખરેખર આ એજન્સી કાઢી નાખવા માંગો છો? તેની સાથે જોડાયેલ બધો સ્ટાફ પણ કાઢી નાખવામાં આવશે.',
        'क्या आप वाकई इस एजेंसी को हटाना चाहते हैं? इससे जुड़ा सारा स्टाफ भी हटा दिया जाएगा।',
      );
  String get deleteUserTitle =>
      pick('Delete User?', 'યુઝર કાઢી નાખવો છે?', 'यूज़र हटाएं?');
  String get deleteUserBody => pick(
        'Are you sure you want to delete this driver/staff?',
        'શું તમે ખરેખર આ ડ્રાઇવર/સ્ટાફને કાઢી નાખવા માંગો છો?',
        'क्या आप वाकई इस ड्राइवर/स्टाफ को हटाना चाहते हैं?',
      );
  String get addAgencyDialogTitle =>
      pick('Add New Agency', 'નવી એજન્સી ઉમેરો', 'नई एजेंसी जोड़ें');
  String get addAgencyDialogSubtitle => pick(
        'Agency and booking office agent will be created together.',
        'એજન્સી અને બુકિંગ ઓફિસ એજન્ટ એકસાથે બનાવવામાં આવશે.',
        'एजेंसी और बुकिंग ऑफिस एजेंट एक साथ बनाए जाएंगे।',
      );
  String get newAgencyBadge =>
      pick('New Agency', 'નવી એજન્સી', 'नई एजेंसी');
  String get createAgencyBtn =>
      pick('Create Agency', 'એજન્સી બનાવો', 'एजेंसी बनाएं');
  String get loginAndContactSection =>
      pick('Login & Contact', 'લોગિન અને સંપર્ક', 'लॉगिन और संपर्क');
  String get phoneLoginReq => pick(
        'Phone/Login Number *',
        'ફોન / લોગિન નંબર *',
        'फ़ोन / लॉगिन नंबर *',
      );
  String get brandingAndApprovalSection => pick(
        'Branding & Approval',
        'બ્રાન્ડિંગ અને મંજૂરી',
        'ब्रांडिंग और अनुमोदन',
      );
  String get autoApproveAgency =>
      pick('Auto-Approve Agency', 'એજન્સી સીધી મંજૂર કરો', 'एजेंसी स्वतः स्वीकृत करें');
  String get directlyActivateAgency => pick(
        'Directly activate agency',
        'એજન્સીને તરત સક્રિય કરો',
        'एजेंसी को सीधे सक्रिय करें',
      );
  String get addStaffDialogTitle => pick(
        'Add Driver / Staff',
        'નવો ડ્રાઇવર / સ્ટાફ ઉમેરો',
        'नया ड्राइवर / स्टाफ जोड़ें',
      );
  String get addStaffDialogSubtitle => pick(
        'Assign crew or booking agent directly to an agency',
        'ક્રૂ અથવા બુકિંગ એજન્ટને સીધા એજન્સી સાથે જોડો',
        'क्रू या बुकिंग एजेंट को सीधे एजेंसी से जोड़ें',
      );
  String get newCrewBadge => pick('New Crew', 'નવો ક્રૂ', 'नया क्रू');
  String get saveStaffBtn =>
      pick('Save Staff', 'સ્ટાફ સાચવો', 'स्टाफ सहेजें');
  String get licenseVehicleRequiredForDrivers => pick(
        'License and Vehicle Number are required for drivers',
        'ડ્રાઇવર માટે લાઇસન્સ અને વાહન નંબર જરૂરી છે',
        'ड्राइवर के लिए लाइसेंस और वाहन नंबर आवश्यक हैं',
      );
  String get agencyAndRoleSection =>
      pick('Agency & Role', 'એજન્સી અને ભૂમિકા', 'एजेंसी और भूमिका');
  String get staffIdentityAccessSection => pick(
        'Staff Identity & Access',
        'સ્ટાફ ઓળખ અને એક્સેસ',
        'स्टाफ पहचान और एक्सेस',
      );
  String get nameReq => pick('Name *', 'નામ *', 'नाम *');
  String get mobileReq => pick('Mobile *', 'મોબાઇલ *', 'मोबाइल *');
  String get licenseNumberReq =>
      pick('License Number *', 'લાઇસન્સ નંબર *', 'लाइसेंस नंबर *');
  String get vehicleNumberReq =>
      pick('Vehicle Number *', 'વાહન નંબર *', 'वाहन नंबर *');
  String get platformControlCenter => pick(
        'PLATFORM CONTROL CENTER',
        'પ્લેટફોર્મ કંટ્રોલ સેન્ટર',
        'प्लेटफ़ॉर्म कंट्रोल सेंटर',
      );
  String get platformOverview =>
      pick('Platform Overview', 'પ્લેટફોર્મ ઓવરવ્યૂ', 'प्लेटफ़ॉर्म अवलोकन');
  String get adminOverviewSubtitle => pick(
        'App owner panel — manage all agencies, staff, and system metrics from here.',
        'તમારી એપનું માલિક પેનલ — અહીંથી બધી એજન્સીઓ અને સ્ટાફનું સંચાલન કરો.',
        'आपका ऐप ओनर पैनल — यहाँ से सभी एजेंसियों और स्टाफ का प्रबंधन करें।',
      );
  String get totalAgencies =>
      pick('Total Agencies', 'કુલ એજન્સીઓ', 'कुल एजेंसियाँ');
  String get totalDrivers =>
      pick('Total Drivers', 'કુલ ડ્રાઇવરો', 'कुल ड्राइवर');
  String get totalBookings =>
      pick('Total Bookings', 'કુલ બુકિંગ', 'कुल बुकिंग');
  String get totalRevenue =>
      pick('Total Revenue', 'કુલ આવક', 'कुल आय');
  String get liveBadge => pick('LIVE', 'લાઇવ', 'लाइव');
  String get quickGuideTitle => pick(
        'Quick Guide (For Owner)',
        'ઝડપી માર્ગદર્શિકા (માલિક માટે)',
        'त्वरित मार्गदर्शिका (मालिक के लिए)',
      );
  String get quickGuide1 => pick(
        '"Agencies" tab → approve pending agencies or add new agency (Mobile + Password)',
        '"એજન્સીઓ" ટેબ → બાકી એજન્સીઓ મંજૂર કરો અથવા નવી એજન્સી ઉમેરો (મોબાઇલ + પાસવર્ડ)',
        '"एजेंसियाँ" टैब → लंबित एजेंसियाँ स्वीकृत करें या नई एजेंसी जोड़ें (मोबाइल + पासवर्ड)',
      );
  String get quickGuide2 => pick(
        '"Drivers" tab → view driver details and filter by agency',
        '"ડ્રાઇવરો" ટેબ → ડ્રાઇવરની વિગતો જુઓ અને એજન્સી મુજબ ફિલ્ટર કરો',
        '"ड्राइवर" टैब → ड्राइवर विवरण देखें और एजेंसी के अनुसार फ़िल्टर करें',
      );
  String get quickGuide3 => pick(
        'Agencies can log in to manage buses, routes, and ticket bookings',
        'એજન્સી લોગિન કરીને બસ, રૂટ અને બુકિંગ સેવાઓનું સંચાલન કરી શકે છે',
        'एजेंसी लॉगिन करके बस, रूट और टिकट बुकिंग का प्रबंधन कर सकती है',
      );
  String get agenciesManagement =>
      pick('Agencies Management', 'એજન્સી મેનેજમેન્ટ', 'एजेंसी प्रबंधन');
  String get pendingApprovalTab =>
      pick('Pending Approval', 'મંજૂરી બાકી', 'अनुमोदन लंबित');
  String get approvedTab => pick('Approved', 'મંજૂર થયેલ', 'स्वीकृत');
  String get blockedTab => pick('Blocked', 'બ્લોક થયેલ', 'ब्लॉक');
  String get noPendingApprovals => pick(
        'No pending approvals',
        'કોઈ મંજૂરી બાકી નથી',
        'कोई अनुमोदन लंबित नहीं है',
      );
  String get noApprovedAgencies => pick(
        'No approved agencies',
        'કોઈ મંજૂર એજન્સી નથી',
        'कोई स्वीकृत एजेंसी नहीं है',
      );
  String get noBlockedAgencies => pick(
        'No blocked agencies',
        'કોઈ બ્લોક એજન્સી નથી',
        'कोई ब्लॉक एजेंसी नहीं है',
      );
  String ownerNameVal(String val) =>
      pick('Owner Name: $val', 'માલિકનું નામ: $val', 'मालिक का नाम: $val');
  String emailVal(String val) =>
      pick('Email: $val', 'ઈમેલ: $val', 'ईमेल: $val');
  String phoneLoginVal(String val) =>
      pick('Phone/Login ID: $val', 'ફોન/લોગિન ID: $val', 'फ़ोन/लॉगिन ID: $val');
  String licenseNoVal(String val) =>
      pick('License No: $val', 'લાઈસન્સ નં: $val', 'लाइसेंस नं.: $val');
  String staffMembersCount(int count) =>
      pick('$count Staff members', '$count સ્ટાફ સભ્યો', '$count स्टाफ सदस्य');
  String createdDateLabel(String d) =>
      pick('Created: $d', 'બનાવેલ: $d', 'निर्मित: $d');
  String get rejectAndDelete =>
      pick('Reject & Delete', 'રદ કરો અને કાઢો', 'अस्वीकारें और हटाएं');
  String get approve => pick('Approve', 'મંજૂર કરો', 'स्वीकृत करें');
  String get block => pick('Block', 'બ્લોક કરો', 'ब्लॉक करें');
  String get unblockAndApprove =>
      pick('Unblock & Approve', 'અનબ્લોક અને મંજૂર', 'अनब्लॉक और स्वीकृत करें');
  String get filterByAgency =>
      pick('Filter by Agency', 'એજન્સી દ્વારા ફિલ્ટર કરો', 'एजेंसी से फ़िल्टर करें');
  String get allAgencies =>
      pick('All Agencies', 'બધી એજન્સીઓ', 'सभी एजेंसियाँ');
  String get searchByNameOrPhone => pick(
        'Search by Name or Phone',
        'નામ અથવા ફોન દ્વારા શોધો',
        'नाम या फ़ोन से खोजें',
      );
  String get driversManagement =>
      pick('Drivers Management', 'ડ્રાઇવર મેનેજમેન્ટ', 'ड्राइवर प्रबंधन');
  String get noDriversFound => pick(
        'No drivers found matching criteria',
        'શરતો મુજબ કોઈ ડ્રાઇવર મળ્યો નથી',
        'मानदंडों से मेल खाने वाला कोई ड्राइवर नहीं मिला',
      );
  String driverRowSubtitle(
          String phone, String agencyName, String license, String vehicle) =>
      pick(
        'Phone: $phone • Agency: $agencyName\nLicense: $license • Vehicle: $vehicle',
        'ફોન: $phone • એજન્સી: $agencyName\nલાઇસન્સ: $license • વાહન: $vehicle',
        'फ़ोन: $phone • एजेंसी: $agencyName\nलाइसेंस: $license • वाहन: $vehicle',
      );
  String get removeDriverTooltip =>
      pick('Remove Driver', 'ડ્રાઇવર દૂર કરો', 'ड्राइवर हटाएं');

  // ---------------------------------------------------------------------------
  // Driver Home & Driver Control Panel & Validator & Chart
  // ---------------------------------------------------------------------------
  String get trackingActiveTitle =>
      pick('Live Tracking Active', 'લાઇવ ટ્રેકિંગ ચાલુ છે', 'लाइव ट्रैकिंग चालू है');
  String get trackingOfflineTitle =>
      pick('Tracking Offline', 'ટ્રેકિંગ બંધ છે', 'ट्रैकिंग बंद है');
  String tripIdBadge(String id) =>
      pick('Trip: $id', 'ટ્રિપ: $id', 'ट्रिप: $id');
  String get stopTrackingBtn =>
      pick('Stop Tracking', 'ટ્રેકિંગ બંધ કરો', 'ट्रैकिंग बंद करें');
  String get startTrackingBtn =>
      pick('Start Tracking', 'ટ્રેકિંગ શરૂ કરો', 'ट्रैकिंग शुरू करें');

  String get onTimeSnack => pick(
        'Set On-Time — all stop timings updated!',
        'સમયસર (On-Time) સેટ થયું — બધા સ્ટોપનો સમય અપડેટ થયો!',
        'समय पर (On-Time) सेट किया गया — सभी स्टॉप का समय अपडेट हो गया!',
      );
  String delayUpdatedSnack(int minutes) => pick(
        'Bus marked +${minutes}m late — all stop timings updated!',
        'બસ +$minutes મિનિટ મોડી સેટ થઈ — બધા સ્ટોપનો સમય અપડેટ થયો!',
        'बस +$minutes मिनट देरी से सेट — सभी स्टॉप का समय अपडेट हो गया!',
      );
  String errorSettingDelay(Object e) => pick(
        'Error setting delay: $e',
        'વિલંબ સેટ કરવામાં ભૂલ: $e',
        'देरी सेट करने में त्रुटि: $e',
      );
  String get tripStartedLiveSnack => pick(
        'Bus departed parking — Live Tracking Active!',
        'બસ પાર્કિંગમાંથી ઉપડી ગઈ — લાઇવ ટ્રેકિંગ ચાલુ!',
        'बस पार्किंग से रवाना हुई — लाइव ट्रैकिंग चालू!',
      );
  String errorUpdatingStatus(Object e) => pick(
        'Error updating status: $e',
        'સ્ટેટસ અપડેટ કરવામાં ભૂલ: $e',
        'स्थिति अपडेट करने में त्रुटि: $e',
      );
  String get completeTripConfirmTitle =>
      pick('Complete Trip?', 'ટ્રિપ પૂર્ણ કરવી છે?', 'ट्रिप पूरी करें?');
  String completeTripConfirmBody(String tripId) => pick(
        'Marking Trip $tripId completed stops live GPS and shows "Trip Completed" to passengers.',
        'ટ્રિપ $tripId પૂર્ણ થયેલી માર્ક કરવાથી લાઇવ GPS બંધ થશે અને પેસેન્જર્સને "ટ્રિપ પૂર્ણ" મેસેજ દેખાશે.',
        'ट्रिप $tripId को पूर्ण चिह्नित करने से लाइव GPS बंद हो जाएगा और यात्रियों को "ट्रिप पूरी हुई" संदेश दिखेगा।',
      );
  String get completeTripAction =>
      pick('Complete Trip', 'ટ્રિપ પૂર્ણ કરો', 'ट्रिप पूरी करें');
  String get tripCompletedSnack => pick(
        'Trip marked completed',
        'ટ્રિપ પૂર્ણ માર્ક થઈ ગઈ',
        'ट्रिप पूर्ण चिह्नित हो गई',
      );
  String genericError(Object e) => pick('Error: $e', 'ભૂલ: $e', 'त्रुटि: $e');

  String get statusScheduledLabel =>
      pick('At Parking (Scheduled)', 'પાર્કિંગમાં (Scheduled)', 'पार्किंग में (Scheduled)');
  String get statusLiveLabel =>
      pick('On Route (LIVE)', 'રસ્તા પર (LIVE)', 'रास्ते पर (LIVE)');
  String get statusCompletedLabel =>
      pick('Trip Completed', 'ટ્રિપ પૂર્ણ (Completed)', 'ट्रिप पूरी (Completed)');
  String activeDutyShift(String tripId) => pick(
        'Active Duty Shift • Trip $tripId',
        'ડ્યુટી શિફ્ટ • ટ્રિપ $tripId',
        'ड्यूटी शिफ्ट • ट्रिप $tripId',
      );
  String get activeAssignmentUpper =>
      pick('ACTIVE ASSIGNMENT', 'ચાલુ કામગીરી', 'सक्रिय ड्यूटी');
  String activeTripHeading(String id) =>
      pick('Active Trip: $id', 'ચાલુ ટ્રિપ: $id', 'सक्रिय ट्रिप: $id');
  String departureTimeWithDelay(String formatted, int delayMin) => pick(
        'Departure: $formatted (+${delayMin}m Late)',
        'ઉપડવાનો સમય: $formatted (+${delayMin}m મોડી)',
        'प्रस्थान समय: $formatted (+${delayMin}m देरी)',
      );
  String departureTimeNormal(String formatted) => pick(
        'Departure: $formatted',
        'ઉપડવાનો સમય: $formatted',
        'प्रस्थान समय: $formatted',
      );
  String get onTimeChip => pick('On Time', 'સમયસર', 'समय पर');
  String lateMinsChip(int m) => pick('+${m}m Late', '+${m}m મોડી', '+${m}m देरी');
  String get switchActiveTripLabel =>
      pick('Switch Active Trip', 'ટ્રિપ બદલો', 'सक्रिय ट्रिप बदलें');
  String get startTripBtn => pick(
        'Depart Parking (Start Trip)',
        'બસ પાર્કિંગમાંથી ઉપાડો (Start Trip)',
        'पार्किंग से निकलें (ट्रिप शुरू)',
      );
  String get completeTripBtn => pick(
        'End Journey (Complete Trip)',
        'ટ્રિપ પૂર્ણ કરો (Complete Trip)',
        'यात्रा पूरी करें (Complete Trip)',
      );
  String get onboardingAndManifestUpper => pick(
        'ONBOARDING & MANIFEST',
        'બોર્ડિંગ અને પેસેન્જર યાદી',
        'बोर्डिंग और यात्री सूची',
      );
  String get verifyBoardingTicketScan => pick(
        'Verify Boarding (Ticket Scan)',
        'બોર્ડિંગ ચકાસો (ટિકિટ સ્કેન)',
        'बोर्डिंग सत्यापित करें (टिकट स्कैन)',
      );
  String get digitalPassengerChart => pick(
        'Digital Passenger Chart',
        'ડિજિટલ પેસેન્જર ચાર્ટ',
        'डिजिटल यात्री चार्ट',
      );

  // Passenger Chart Screen
  String get digitalPassengerChartTitle => pick(
        'Digital Passenger Chart',
        'ડિજિટલ પેસેન્જર ચાર્ટ',
        'डिजिटल यात्री चार्ट',
      );
  String get noPassengersBookedTrip => pick(
        'No passengers booked for this trip.',
        'આ ટ્રિપ માટે કોઈ પેસેન્જર બુક થયેલ નથી.',
        'इस ट्रिप के लिए कोई यात्री बुक नहीं है।',
      );
  String get unknownStop => pick('Unknown', 'અજાણ્યું', 'अज्ञात');
  String get seatsBookedLabel =>
      pick('Seats Booked', 'બુક થયેલ સીટ', 'बुक सीटें');
  String get boardedLabel => pick('Boarded', 'બોર્ડ થયેલ', 'बोर्ड किए');
  String get pendingLabel => pick('Pending', 'બાકી', 'लंबित');
  String get boardingTabLabel => pick('Boarding', 'બેસવાનું સ્ટોપ', 'बोर्डिंग');
  String get dropTabLabel => pick('Drop', 'ઉતરવાનું સ્ટોપ', 'ड्रॉप');
  String passengersCountLabel(int n) =>
      pick('$n passengers', '$n પેસેન્જર', '$n यात्री');
  String phoneAndSeatRow(String phone, String seat) =>
      pick('$phone • Seat $seat', '$phone • સીટ $seat', '$phone • सीट $seat');

  // Driver Validator Screen
  String get boardingVerificationTitle =>
      pick('Boarding Verification', 'બોર્ડિંગ ચકાસણી', 'बोर्डिंग सत्यापन');
  String get checkedInBanner =>
      pick('Checked In!', 'ચેક-ઇન સફળ!', 'चेक-इन सफल!');
  String get invalidTicketError =>
      pick('Invalid Ticket!', 'ખોટી ટિકિટ!', 'अमान्य टिकट!');
  String get ticketAlreadyUsedError => pick(
        'Ticket Already Used!',
        'ટિકિટ ઓલરેડી વપરાયેલી છે!',
        'टिकट पहले ही उपयोग हो चुका है!',
      );
  String boardedCountTally(int scanned, int total) => pick(
        'Boarded: $scanned/$total',
        'બોર્ડિંગ થયેલ પેસેન્જર: $scanned/$total',
        'बोर्ड किए यात्री: $scanned/$total',
      );
  String passengerLabel(String name) =>
      pick('Passenger: $name', 'પેસેન્જર: $name', 'यात्री: $name');
  String seatNumberLabel(String seat) =>
      pick('Seat Number: $seat', 'સીટ નંબર: $seat', 'सीट नंबर: $seat');
  String get validatingTicket =>
      pick('Validating ticket...', 'ટિકિટ તપાસાઈ રહી છે...', 'टिकट की जांच हो रही है...');
  String get readyToVerifyTickets => pick(
        'Ready to verify tickets',
        'ટિકિટ સ્કેન કરવા તૈયાર',
        'टिकट सत्यापित करने के लिए तैयार',
      );
  String get driverScannerTestMode => pick(
        'Driver Validation Scanner (Test Mode)',
        'ડ્રાઇવર વેલિડેશન સ્કેનર (ટેસ્ટ મોડ)',
        'ड्राइवर सत्यापन स्कैनर (टेस्ट मोड)',
      );
  String get simulateValidScan =>
      pick('Simulate Valid Scan', 'માન્ય સ્કેન ટેસ્ટ', 'मान्य स्कैन टेस्ट');
  String get simulateWrongTrip =>
      pick('Simulate Wrong Trip', 'ખોટી ટ્રિપ ટેસ્ટ', 'गलत ट्रिप टेस्ट');
  String get simulateRecheck =>
      pick('Simulate Recheck', 'ફરી સ્કેન ટેસ્ટ', 'दोबारा स्कैन टेस्ट');
  String get simulateInvalid =>
      pick('Simulate Invalid', 'ખોટી ટિકિટ ટેસ્ટ', 'अमान्य टिकट टेस्ट');

  // Passenger Scan Screen
  String get scanQrTicketTitle =>
      pick('Scan QR Ticket', 'QR ટિકિટ સ્કેન કરો', 'QR टिकट स्कैन करें');
  String get verifyingTicket =>
      pick('Verifying Ticket...', 'ટિકિટ ચકાસાઈ રહી છે...', 'टिकट सत्यापित हो रहा है...');
  String get alignTicketQrBounds => pick(
        'Align ticket QR inside bounds',
        'ટિકિટનો QR કોડ બોક્સની અંદર રાખો',
        'टिकट का QR कोड बॉक्स के अंदर रखें',
      );
  String get enterTicketIdManuallyHint => pick(
        'Or enter Ticket ID manually...',
        'અથવા ટિકિટ ID જાતે દાખલ કરો...',
        'या टिकट ID मैन्युअल रूप से दर्ज करें...',
      );
  String get cameraViewTestingMode => pick(
        'Camera View (Testing Mode)',
        'કેમેરા વ્યૂ (ટેસ્ટિંગ મોડ)',
        'कैमरा व्यू (टेस्टिंग मोड)',
      );
  String get simulateScanTicket =>
      pick('Simulate Scan Ticket', 'ટિકિટ સ્કેન ટેસ્ટ કરો', 'टिकट स्कैन टेस्ट करें');
  String invalidQrTicketSnack(Object e) => pick(
        'Invalid QR Ticket: $e',
        'અમાન્ય QR ટિકિટ: $e',
        'अमान्य QR टिकट: $e',
      );
  String ticketNotFoundDb(String id) => pick(
        'Ticket "$id" not found in database',
        'ટિકિટ "$id" ડેટાબેઝમાં મળી નથી',
        'टिकट "$id" डेटाबेस में नहीं मिला',
      );
  String errorLocatingTicket(String msg) => pick(
        'Error locating ticket: $msg',
        'ટિકિટ શોધવામાં ભૂલ: $msg',
        'टिकट खोजने में त्रुटि: $msg',
      );

  // ---------------------------------------------------------------------------
  // Passenger Live Map Screen
  // ---------------------------------------------------------------------------
  String get calculatingEta =>
      pick('Calculating...', 'ગણતરી થઈ રહી છે...', 'गणना हो रही है...');
  String get etaCompleted => pick('Completed', 'પૂર્ણ થયું', 'पूर्ण हुआ');
  String get tripHasCompletedClock => pick(
        'Trip has been completed',
        'ટ્રિપ પૂર્ણ થઈ ગઈ છે',
        'ट्रिप पूरी हो गई है',
      );
  String get scheduledArrivalClock => pick(
        'Estimated Arrival (Scheduled)',
        'અંદાજિત પહોંચવાનો સમય (Scheduled)',
        'अनुमानित आगमन समय (निर्धारित)',
      );
  String get etaNotStarted =>
      pick('Not Started', 'શરૂ થઈ નથી', 'शुरू नहीं हुई');
  String get etaWaitingGps =>
      pick('Waiting GPS', 'GPS ની રાહ', 'GPS की प्रतीक्षा');
  String estClockLabel(String clock, {bool approx = false}) => pick(
        approx ? 'Est. ~$clock' : 'Est. $clock',
        approx ? 'અંદાજે ~$clock' : 'અંદાજે $clock',
        approx ? 'अनुमानित ~$clock' : 'अनुमानित $clock',
      );
  String get etaPassed => pick('Passed', 'પસાર થયું', 'निकल गई');
  String get yourStopPassed => pick(
        'Your stop has already passed',
        'તમારું સ્ટોપ પસાર થઈ ગયું છે',
        'आपका स्टॉप पहले ही निकल चुका है',
      );
  String get etaArrived => pick('Arrived', 'પહોંચી ગઈ', 'पहुँच गई');
  String get busAtThisStop => pick(
        'Bus is currently at this stop',
        'બસ હાલ આ સ્ટોપ પર છે',
        'बस अभी इसी स्टॉप पर है',
      );
  String noPhoneFor(String label) => pick(
        'No phone number for $label',
        '$label નો ફોન નંબર ઉપલબ્ધ નથી',
        '$label का फ़ोन नंबर उपलब्ध नहीं है',
      );
  String callFailed(String phone) => pick(
        'Call failed: $phone',
        'કોલ નિષ્ફળ: $phone',
        'कॉल विफल: $phone',
      );
  String shareLiveWhatsAppMsg(String drop, String eta, String url) => pick(
        '🚌 My bus is live right now!\nDrop: $drop\nETA: $eta\nTrack Live: $url',
        '🚌 મારી બસ હાલ લાઇવ ટ્રેક થઈ રહી છે!\nઉતરવાનું: $drop\nઅંદાજિત સમય: $eta\nલાઇવ જોવા: $url',
        '🚌 मेरी बस अभी लाइव ट्रैक हो रही है!\nउतरने का स्थान: $drop\nETA: $eta\nलाइव देखें: $url',
      );
  String get couldNotOpenWhatsApp => pick(
        'Could not open WhatsApp on this device',
        'આ ડિવાઇસ પર WhatsApp ખુલી શક્યું નહીં',
        'इस डिवाइस पर WhatsApp नहीं खुल सका',
      );
  String get stopPassedShort => pick('Passed', 'પસાર', 'गुजरी');
  String get stopCurrentShort => pick('Here Now', 'હાલ અહીં', 'अभी यहाँ');
  String get mapViewTesting =>
      pick('Map View (Testing)', 'મેપ વ્યૂ (ટેસ્ટિંગ)', 'मैप व्यू (टेस्टिंग)');
  String get followingBusTooltip =>
      pick('Following Bus', 'બસ ફોલો ચાલુ', 'बस फॉलो चालू');
  String get centerOnBusTooltip =>
      pick('Center on Bus', 'બસ પર કેન્દ્રિત કરો', 'बस पर केंद्रित करें');
  String get fullscreenMapTooltip =>
      pick('Full-Screen Map', 'ફુલ-સ્ક્રીન મેપ', 'फुल-स्क्रीन मैप');
  String get exitFullscreenMapTooltip =>
      pick('Exit Full Screen', 'ફુલ-સ્ક્રીન બંધ કરો', 'फुल-स्क्रीन बंद करें');
  String get badgeUpcoming => pick('UPCOMING', 'આગામી', 'आगामी');
  String get badgeScheduledDesc => pick(
        'Upcoming Trip (Scheduled)',
        'ભવિષ્યની ટ્રિપ (Scheduled)',
        'आगामी ट्रिप (निर्धारित)',
      );
  String get badgeAtParking => pick('AT PARKING', 'પાર્કિંગમાં', 'पार्किंग में');
  String get badgeAtParkingDesc => pick(
        'Bus is still at parking',
        'બસ હજી પાર્કિંગમાં છે',
        'बस अभी पार्किंग में है',
      );
  String get badgeCompleted => pick('COMPLETED', 'પૂર્ણ', 'पूर्ण');
  String get badgeCompletedDesc => pick(
        'Trip completed',
        'ટ્રિપ પૂર્ણ થઈ ગઈ છે',
        'ट्रिप पूरी हो गई है',
      );
  String get badgeGpsLost => pick('GPS LOST', 'GPS બંધ', 'GPS बंद');
  String get liveTrackingActiveDesc => pick(
        'Live Tracking Active',
        'લાઇવ ટ્રેકિંગ ચાલુ છે',
        'लाइव ट्रैकिंग चालू है',
      );
  String get badgeLive => pick('LIVE', 'લાઇવ', 'लाइव');
  String lateBadgeUpper(int m) =>
      pick('+${m}m LATE', '+${m}m મોડી', '+${m}m देरी');
  String delayBannerText(int delayMin, String sched, String eff) => pick(
        'Bus departed +$delayMin min late ($sched → $eff) — all stop ETAs updated accordingly.',
        'બસ +$delayMin મિનિટ મોડી ઉપડી ($sched → $eff) — બધા સ્ટોપનો અંદાજિત સમય તે મુજબ અપડેટ કરેલ છે.',
        'बस +$delayMin मिनट देरी से रवाना हुई ($sched → $eff) — सभी स्टॉप का ETA तदनुसार अपडेट किया गया है।',
      );
  String delayNoteWithTime(int delayMin, String sched, String eff) => pick(
        ' (+${delayMin}m Late: Scheduled $sched → Expected $eff)',
        ' (+${delayMin}m મોડી: સમય $sched → અંદાજિત $eff)',
        ' (+${delayMin}m देरी: निर्धारित $sched → अपेक्षित $eff)',
      );
  String departureNoteNormal(String start) => pick(
        ' (Departure: $start)',
        ' (ઉપડવાનો સમય: $start)',
        ' (प्रस्थान: $start)',
      );
  String get futureTripBannerTitle => pick(
        'This trip is for a future date',
        'આ ટ્રિપ ભવિષ્યની તારીખ માટે છે',
        'यह ट्रिप आने वाली तारीख के लिए है',
      );
  String futureTripBannerBody(String start, String note) => pick(
        'Your bus departs at $start.$note Live tracking starts when the bus leaves parking.',
        'તમારી બસ $start વાગ્યે ઉપડવાની છે.$note ટ્રિપના દિવસે બસ પાર્કિંગમાંથી ઉપડે એટલે લાઇવ ટ્રેકિંગ ચાલુ થશે.',
        'आपकी बस $start बजे रवाना होगी।$note ट्रिप के दिन बस पार्किंग से निकलते ही लाइव ट्रैकिंग शुरू हो जाएगी।',
      );
  String atParkingBannerTitle(int delayMin) => delayMin > 0
      ? pick(
          'Bus will depart +$delayMin min late',
          'બસ +$delayMin મિનિટ મોડી ઉપડશે',
          'बस +$delayMin मिनट देरी से रवाना होगी',
        )
      : pick(
          'Bus has not departed parking yet',
          'બસ હજી પાર્કિંગમાંથી ઉપડી નથી',
          'बस अभी पार्किंग से नहीं निकली है',
        );
  String atParkingBannerBody(String note) => pick(
        'Live location appears once driver starts the trip.$note Stop timings are adjusted accordingly.',
        'ડ્રાઇવર બસ ઉપાડીને ટ્રિપ LIVE કરશે એટલે લાઇવ લોકેશન દેખાશે.$note બધા સ્ટોપનો સમય તે મુજબ સેટ કરેલ છે.',
        'ड्राइवर द्वारा बस शुरू कर ट्रिप LIVE करते ही लाइव लोकेशन दिखेगी।$note सभी स्टॉप का समय उसी अनुसार सेट किया गया है।',
      );
  String get completedBannerTitle => pick(
        'This trip is completed',
        'આ ટ્રિપ પૂર્ણ થઈ ગઈ છે',
        'यह ट्रिप पूरी हो चुकी है',
      );
  String get completedBannerBody => pick(
        'Your journey is complete. For assistance, contact the driver or conductor below.',
        'તમારી મુસાફરી પૂરી થઈ ચૂકી છે. વધુ માહિતી માટે નીચે આપેલ ડ્રાઇવર/કંડક્ટર નંબર પર સંપર્ક કરી શકો છો.',
        'आपकी यात्रा पूरी हो चुकी है। अधिक जानकारी के लिए नीचे दिए गए ड्राइवर/कंडक्टर नंबर पर संपर्क करें।',
      );
  String get estimatedArrivalUpper =>
      pick('ESTIMATED ARRIVAL (ETA)', 'અંદાજિત પહોંચવાનો સમય (ETA)', 'अनुमानित आगमन समय (ETA)');
  String toDropPointLine(String dropPoint, String clockText) => pick(
        'to $dropPoint${clockText.isNotEmpty ? " • $clockText" : ""}',
        '$dropPoint સુધી${clockText.isNotEmpty ? " • $clockText" : ""}',
        '$dropPoint तक${clockText.isNotEmpty ? " • $clockText" : ""}',
      );
  String get speedUpper => pick('SPEED', 'ઝડપ', 'गति');
  String get routeTimelineLabel =>
      pick('Route Timeline', 'રૂટ ટાઇમલાઇન', 'रूट टाइमलाइन');
  String get busPhotosBtn =>
      pick('Bus Photos', 'બસના ફોટા', 'बस फोटो');
  String get shareLiveLinkBtn =>
      pick('Share Live Link', 'લાઇવ લિંક શેર કરો', 'लाइव लिंक शेयर करें');

  // ---------------------------------------------------------------------------
  // Sleeper / Seater Coach Layout
  // ---------------------------------------------------------------------------
  String get lowerBerth =>
      pick('Lower Berth', 'નીચલો માળ', 'निचला बर्थ');
  String get upperBerth =>
      pick('Upper Berth', 'ઉપલો માળ', 'ऊपरी बर्थ');
  String seaterCoachHeader(int free) => pick(
        '2x2 Push-Back Seater Coach ($free Free)',
        '2x2 પુશ-બેક સીટર કોચ ($free ખાલી)',
        '2x2 पुश-बैक सीटर कोच ($free खाली)',
      );
  String get availableSeatLegend =>
      pick('Available', 'ખાલી', 'उपलब्ध');
  String get selectedSeatLegend =>
      pick('Selected', 'પસંદ કરેલ', 'चयनित');
  String get bookedSeatLegend =>
      pick('Booked', 'બુક થયેલ', 'बुक');
  String deckFreeSummary(String title, int freeCount) => pick(
        '$title • $freeCount Free',
        '$title • $freeCount ખાલી',
        '$title • $freeCount खाली',
      );
  String deckAvailableTotal(int freeCount, int total) => pick(
        '$freeCount/$total available',
        '$freeCount/$total ખાલી',
        '$freeCount/$total उपलब्ध',
      );
  String seaterDeckCount(int n) =>
      pick('SEATER ($n)', 'સીટર ($n)', 'सीटर ($n)');
  String lowerDeckCount(int n) =>
      pick('LOWER ($n)', 'નીચલો માળ ($n)', 'निचला ($n)');
  String upperDeckCount(int n) =>
      pick('UPPER ($n)', 'ઉપલો માળ ($n)', 'ऊपरी ($n)');
  String get rearSeater22 => pick(
        'REAR OF BUS  •  2+2 SEATER COACH',
        'બસનો પાછળનો ભાગ  •  2+2 સીટર કોચ',
        'बस का पिछला भाग  •  2+2 सीटर कोच',
      );
  String get rearSleeper12 => pick(
        'REAR OF BUS  •  1+2 SLEEPER COACH',
        'બસનો પાછળનો ભાગ  •  1+2 સ્લીપર કોચ',
        'बस का पिछला भाग  •  1+2 स्लीपर कोच',
      );
  String get rearSleeper21 => pick(
        'REAR OF BUS  •  2+1 SLEEPER COACH',
        'બસનો પાછળનો ભાગ  •  2+1 સ્લીપર કોચ',
        'बस का पिछला भाग  •  2+1 स्लीपर कोच',
      );
  String get left2Seats =>
      pick('LEFT (2 SEATS)', 'ડાબી બાજુ (૨ સીટ)', 'बायां (2 सीट)');
  String get right2Seats =>
      pick('RIGHT (2 SEATS)', 'જમણી બાજુ (૨ સીટ)', 'दायां (2 सीट)');
  String get aisleLabel => pick('AISLE', 'રસ્તો', 'गली');
  String get singleWindowLabel =>
      pick('SINGLE (W)', 'સિંગલ (બારી)', 'सिंगल (खिड़की)');
  String get doubleCabinLabel =>
      pick('DOUBLE CABIN', 'ડબલ કેબિન', 'डबल केबिन');

  // ---------------------------------------------------------------------------
  // Agency Dashboard Shell & Navigation
  // ---------------------------------------------------------------------------
  String get navOverviewStats =>
      pick('Overview/Stats', 'ઓવરવ્યૂ / આંકડા', 'अवलोकन / आंकड़े');
  String get navLiveGpsFleet =>
      pick('Live GPS Fleet', 'લાઇવ GPS ફ્લીટ', 'लाइव GPS फ्लीट');
  String get navBuses => pick('Buses', 'બસો', 'बसें');
  String get navRoutes => pick('Routes', 'રૂટ્સ', 'रूट्स');
  String get navTrips => pick('Trips', 'ટ્રિપ્સ', 'ट्रिप्स');
  String get navBookTicketQr =>
      pick('Book Ticket / Generate QR', 'ટિકિટ બુક / QR બનાવો', 'टिकट बुक / QR बनाएं');
  String get navTripMemoBookings =>
      pick('Trip Memo / Bookings', 'ટ્રિપ મેમો / બુકિંગ', 'ट्रिप मेमो / बुकिंग');
  String get navAgencyProfile =>
      pick('Agency Profile', 'એજન્સી પ્રોફાઇલ', 'एजेंसी प्रोफ़ाइल');
  String get agencyPortalTitle =>
      pick('Agency Portal', 'એજન્સી પોર્ટલ', 'एजेंसी पोर्टल');
  String get agencyUserFallback =>
      pick('Agency User', 'એજન્સી યુઝર', 'एजेंसी यूज़र');
  String get agencyWelcomeSummary => pick(
        'Welcome back! Here is a summary of your agency metrics.',
        'સ્વાગત છે! અહીં તમારી એજન્સીની મુખ્ય વિગતો અને આંકડા છે.',
        'वापस स्वागत है! यहाँ आपकी एजेंसी के आंकड़ों का सारांश है।',
      );
  String get collapseSidebar =>
      pick('Collapse Sidebar', 'સાઇડબાર નાનું કરો', 'साइडबार छोटा करें');
  String get bookingAndFleetMgmt => pick(
        'Booking & Fleet Management',
        'બુકિંગ અને ફ્લીટ મેનેજમેન્ટ',
        'बुकिंग और फ्लीट प्रबंधन',
      );
  String get travelAgencyFallback =>
      pick('Travel Agency', 'ટ્રાવેલ એજન્સી', 'ट्रैवल एजेंसी');

  // Bus Fleet Management
  String get busFleetManagement =>
      pick('Bus Fleet Management', 'બસ ફ્લીટ મેનેજમેન્ટ', 'बस फ्लीट प्रबंधन');
  String totalCoachesBadge(int count) =>
      pick('$count Total Coaches', 'કુલ $count બસ', 'कुल $count बसें');
  String sleeperCountBadge(int count) =>
      pick('$count Sleeper', '$count સ્લીપર', '$count स्लीपर');
  String seaterCountBadge(int count) =>
      pick('$count Seater', '$count સીટર', '$count सीटर');
  String get addNewBus =>
      pick('Add New Bus', 'નવી બસ ઉમેરો', 'नई बस जोड़ें');
  String get noBusesAddedYet =>
      pick('No buses added yet', 'હજુ સુધી કોઈ બસ ઉમેરી નથી', 'अभी तक कोई बस नहीं जोड़ी गई');
  String get readyBadge => pick('READY', 'તૈયાર', 'तैयार');
  String get editBusTooltip =>
      pick('Edit Bus', 'બસ સુધારો', 'बस संपादित करें');
  String get deleteBusTooltip =>
      pick('Delete Bus', 'બસ કાઢો', 'बस हटाएं');
  String get deleteBusTitle =>
      pick('Delete Bus?', 'બસ કાઢી નાખવી છે?', 'बस हटाएं?');
  String deleteBusBody(String busNumber) => pick(
        'Delete $busNumber from fleet?',
        'શું $busNumber ને ફ્લીટમાંથી કાઢી નાખવી છે?',
        'क्या $busNumber को फ्लीट से हटाना है?',
      );
  String get addHdPhotosBtn =>
      pick('Add HD Photos', 'HD ફોટા ઉમેરો', 'HD फोटो जोड़ें');
  String hdPhotosCountBadge(int count) => pick(
        '$count HD Photo${count > 1 ? "s" : ""}',
        '$count HD ફોટો',
        '$count HD फोटो',
      );
  String seatsVerifiedCoach(int seats) => pick(
        '$seats seats • Verified Coach',
        '$seats સીટ • વેરિફાઇડ કોચ',
        '$seats सीट • सत्यापित कोच',
      );
  String fleetIdLabel(String id) =>
      pick('Fleet ID: $id', 'ફ્લીટ ID: $id', 'फ्लीट ID: $id');
  String get bookSeatArrow =>
      pick('Book Seat →', 'સીટ બુક કરો →', 'सीट बुक करें →');
  String get editBusHdTitle =>
      pick('Edit Bus & HD Photos', 'બસ અને HD ફોટા સુધારો', 'बस और HD फोटो संपादित करें');
  String get addBusHdTitle =>
      pick('Add New Bus & HD Photos', 'નવી બસ અને HD ફોટા ઉમેરો', 'नई बस और HD फोटो जोड़ें');
  String get busDialogSubtitle => pick(
        'Configure bus number, coach layout & HD photos',
        'બસ નંબર, કોચ લેઆઉટ અને HD ફોટા સેટ કરો',
        'बस नंबर, कोच लेआउट और HD फोटो सेट करें',
      );
  String get editCoachBadge =>
      pick('Edit Coach', 'બસ સુધારો', 'कोच संपादित करें');
  String get newCoachBadge =>
      pick('New Coach', 'નવી બસ', 'नया कोच');
  String get saveChangesBtn =>
      pick('Save Changes', 'ફેરફાર સાચવો', 'परिवर्तन सहेजें');
  String get saveBusBtn =>
      pick('Save Bus', 'બસ સાચવો', 'बस सहेजें');
  String get enterBusPlateError => pick(
        'Please enter bus number plate',
        'કૃપા કરીને બસનો નંબર પ્લેટ દાખલ કરો',
        'कृपया बस नंबर प्लेट दर्ज करें',
      );
  String failedSaveBus(Object e) => pick(
        'Failed to save bus: $e',
        'બસ સાચવવામાં નિષ્ફળ: $e',
        'बस सहेजने में विफल: $e',
      );
  String get vehicleIdentityLayoutSection => pick(
        'Vehicle Identity & Coach Layout',
        'વાહન ઓળખ અને કોચ લેઆઉટ',
        'वाहन पहचान और कोच लेआउट',
      );
  String get numberPlateLabel => pick(
        'Number Plate (GJ-05-XX-XXXX) *',
        'નંબર પ્લેટ (GJ-05-XX-XXXX) *',
        'नंबर प्लेट (GJ-05-XX-XXXX) *',
      );
  String get totalSleeperBerthsReq => pick(
        'Total Sleeper Berths (Even, Max 42) *',
        'કુલ સ્લીપર બર્થ (બેકી સંખ્યા, મહત્તમ ૪૨) *',
        'कुल स्लीपर बर्थ (सम संख्या, अधिकतम 42) *',
      );
  String get totalSeatsReq =>
      pick('Total Seats *', 'કુલ સીટ *', 'कुल सीटें *');
  String presetBerthsSeatsLabel(int n, bool isSleeper) => pick(
        '$n ${isSleeper ? "Berths" : "Seats"}',
        '$n ${isSleeper ? "બર્થ" : "સીટ"}',
        '$n ${isSleeper ? "बर्थ" : "सीट"}',
      );
  String sleeperDeckSummaryHint(int half, int total) => pick(
        'Lower Deck: $half + Upper Deck: $half = $total (Always even, Max 42)',
        'નીચલો માળ: $half + ઉપલો માળ: $half = $total (હંમેશા બેકી સંખ્યા, Max 42)',
        'निचला डेक: $half + ऊपरी डेक: $half = $total (हमेशा सम संख्या, अधिकतम 42)',
      );
  String get sleeperEvenNumberHint => pick(
        'Sleeper bus must always use an even number (36, 38, 40, 42 — Max 42).',
        'સ્લીપર બસમાં હંમેશા બેકી સંખ્યા (36, 38, 40, 42 — Max 42) જ નાખવી.',
        'स्लीपर बस में हमेशा सम संख्या (36, 38, 40, 42 — अधिकतम 42) ही डालें।',
      );

  // Routes Tab
  String get busRoutesAutoStops => pick(
        'Bus Routes & Auto-Detected Stops',
        'બસ રૂટ્સ અને ઓટો-ડિટેક્ટ સ્ટોપ્સ',
        'बस रूट्स और ऑटो-डिटेक्ट स्टॉप्स',
      );
  String get createRouteWithMap => pick(
        'Create Route with Map',
        'મેપ દ્વારા નવો રૂટ બનાવો',
        'मैप से नया रूट बनाएं',
      );
  String get routesTabDesc => pick(
        'Define routes for your buses (e.g. Surat → Dhari). Stops, highway path & stop-by-stop travel timings auto-detect from OpenStreetMap.',
        'તમારી બસો માટે રૂટ સેટ કરો (દા.ત. સુરત → ધારી). સ્ટોપ, હાઇવે માર્ગ અને દરેક સ્ટોપનો સમય OpenStreetMap પરથી આપમેળે આવી જશે.',
        'अपनी बसों के लिए रूट तय करें (जैसे Surat → Dhari)। स्टॉप, हाईवे मार्ग और समय OpenStreetMap से अपने आप पता चल जाएंगे।',
      );
  String get noRoutesDefinedYet => pick(
        'No routes defined yet. Tap "Create Route with Map" to add one.',
        'હજુ કોઈ રૂટ બનાવેલ નથી. ઉમેરવા માટે "મેપ દ્વારા નવો રૂટ બનાવો" પર ક્લિક કરો.',
        'अभी तक कोई रूट नहीं जोड़ा गया। जोड़ने के लिए "मैप से नया रूट बनाएं" पर टैप करें।',
      );
  String stopsUpDownBadge(int total, int boarding, int drop) => pick(
        '$total stops ($boarding↑ $drop↓)',
        '$total સ્ટોપ ($boarding↑ $drop↓)',
        '$total स्टॉप ($boarding↑ $drop↓)',
      );
  String get editRouteMapTooltip =>
      pick('Edit Route & Map Stops', 'રૂટ અને મેપ સ્ટોપ સુધારો', 'रूट और मैप स्टॉप संपादित करें');
  String get deleteRouteTooltip =>
      pick('Delete Route', 'રૂટ કાઢી નાખો', 'रूट हटाएं');
  String moreStopsCount(int n) =>
      pick('+$n more stops', '+$n વધુ સ્ટોપ', '+$n और स्टॉप');
  String routeSavedSnack(String name) =>
      pick('Route "$name" saved!', 'રૂટ "$name" સાચવાઈ ગયો!', 'रूट "$name" सहेजा गया!');

  // Trips Tab
  String get tripSchedulesCrewTitle => pick(
        'Trip Schedules & Crew Assignment',
        'ટ્રિપ શેડ્યૂલ અને ક્રૂ અસાઇનમેન્ટ',
        'ट्रिप शेड्यूल और क्रू असाइनमेंट',
      );
  String liveNowCountBadge(int n) =>
      pick('$n Live Now', '$n હાલ લાઇવ', '$n अभी लाइव');
  String scheduledCountBadge(int n) =>
      pick('$n Scheduled', '$n શેડ્યૂલ થયેલ', '$n निर्धारित');
  String get scheduleTripBtn =>
      pick('Schedule Trip', 'નવી ટ્રિપ શેડ્યૂલ કરો', 'ट्रिप शेड्यूल करें');
  String get noTripsScheduledYet =>
      pick('No trips scheduled yet', 'હજુ કોઈ ટ્રિપ શેડ્યૂલ થઈ નથી', 'अभी कोई ट्रिप शेड्यूल नहीं है');
  String get editTripTooltip =>
      pick('Edit Trip', 'ટ્રિપ સુધારો', 'ट्रिप संपादित करें');
  String get deleteTripTooltip =>
      pick('Delete Trip', 'ટ્રિપ કાઢો', 'ट्रिप हटाएं');
  String get deleteTripTitle =>
      pick('Delete Trip?', 'ટ્રિપ કાઢી નાખવી છે?', 'ट्रिप हटाएं?');
  String removeTripBody(String tripId, String busNum) => pick(
        'Remove Trip $tripId ($busNum)?',
        'શું ટ્રિપ $tripId ($busNum) કાઢી નાખવી છે?',
        'क्या ट्रिप $tripId ($busNum) को हटाना है?',
      );
  String get changeTripStatusTooltip =>
      pick('Change Trip Status', 'ટ્રિપ સ્ટેટસ બદલો', 'ट्रिप स्थिति बदलें');
  String failedUpdateStatus(Object e) => pick(
        'Failed to update status: $e',
        'સ્ટેટસ અપડેટ કરવામાં નિષ્ફળ: $e',
        'स्थिति अपडेट करने में विफल: $e',
      );
  String setTripStatusItem(String s) =>
      pick('Set ${s.toUpperCase()}', '${s.toUpperCase()} સેટ કરો', '${s.toUpperCase()} सेट करें');
  String busDotTripTitle(String busNum, String tripId) =>
      pick('$busNum • Trip $tripId', '$busNum • ટ્રિપ $tripId', '$busNum • ट्रिप $tripId');
  String get updateDelayTooltip => pick(
        'Update Delay / Departure Time',
        'વિલંબ / ઉપડવાનો સમય સુધારો',
        'देरी / प्रस्थान समय अपडेट करें',
      );
  String failedSetDelay(Object e) => pick(
        'Failed to set delay: $e',
        'વિલંબ સેટ કરવામાં નિષ્ફળ: $e',
        'देरी सेट करने में विफल: $e',
      );
  String get onTimeResetDelay =>
      pick('On Time (Reset Delay)', 'સમયસર (વિલંબ રીસેટ કરો)', 'समय पर (देरी रीसेट)');
  String plusMinsLateOption(int m) =>
      pick('+$m mins Late', '+$m મિનિટ મોડી', '+$m मिनट देरी');
  String get departureAndDelayUpper =>
      pick('DEPARTURE & DELAY', 'ઉપડવાનો સમય અને વિલંબ', 'प्रस्थान और देरी');
  String departedLateLabel(int min) => pick(
        'Departed +${min}m late',
        '+${min}m મોડી ઉપડી',
        '+${min}m देरी से निकली',
      );
  String get departedOnTimeLabel =>
      pick('Departed on time', 'સમયસર ઉપડી', 'समय पर निकली');
  String lateTapToEditLabel(int min) => pick(
        '+${min}m Late (Tap to edit)',
        '+${min}m મોડી (બદલવા ટેપ કરો)',
        '+${min}m देरी (बदलने के लिए टैप)',
      );
  String get onScheduleTapToDelayLabel => pick(
        'On Schedule (Tap to delay)',
        'સમયસર (વિલંબ માટે ટેપ કરો)',
        'समय पर (देरी के लिए टैप)',
      );
  String get assignedDriverUpper =>
      pick('ASSIGNED DRIVER', 'સોંપેલ ડ્રાઇવર', 'नियुक्त ड्राइवर');
  String conductorValue(String name) =>
      pick('Conductor: $name', 'કંડક્ટર: $name', 'कंडक्टर: $name');
  String get noConductorAssigned =>
      pick('No Conductor Assigned', 'કોઈ કંડક્ટર સોંપ્યો નથી', 'कोई कंडक्टर नहीं');
  String get tripMemoBtn =>
      pick('Trip Memo', 'ટ્રિપ મેમો', 'ट्रिप मेमो');
  String get trackLiveGpsBtn =>
      pick('Track Live GPS', 'લાઇવ GPS ટ્રેક', 'लाइव GPS ट्रैक');
  String get editTripCrewTitle =>
      pick('Edit Trip & Crew', 'ટ્રિપ અને ક્રૂ સુધારો', 'ट्रिप और क्रू संपादित करें');
  String get scheduleTripCrewTitle =>
      pick('Schedule Trip & Assign Crew', 'ટ્રિપ શેડ્યૂલ અને ક્રૂ સોંપો', 'ट्रिप शेड्यूल और क्रू असाइन करें');
  String get tripDialogSubtitle => pick(
        'Choose route, bus, driver and departure schedule',
        'રૂટ, બસ, ડ્રાઇવર અને ઉપડવાનો સમય નક્કી કરો',
        'रूट, बस, ड्राइवर और प्रस्थान समय तय करें',
      );
  String get editTripBadge =>
      pick('Edit Trip', 'ટ્રિપ સુધારો', 'ट्रिप संपादित करें');
  String get dispatchBadge => pick('Dispatch', 'ડિસ્પેચ', 'डिस्पैच');
  String get selectBusAndDriverFirst => pick(
        'Please add/select a Bus and Driver first',
        'કૃપા કરીને પહેલા બસ અને ડ્રાઇવર પસંદ કરો',
        'कृपया पहले बस और ड्राइवर चुनें',
      );
  String failedScheduleTrip(Object e) => pick(
        'Failed to schedule trip: $e',
        'ટ્રિપ શેડ્યૂલ કરવામાં નિષ્ફળ: $e',
        'ट्रिप शेड्यूल करने में विफल: $e',
      );
  String get routeAndCoachSection =>
      pick('Route & Coach', 'રૂટ અને બસ', 'रूट और कोच');
  String get selectRouteLabel =>
      pick('Select Route', 'રૂટ પસંદ કરો', 'रूट चुनें');
  String stopsEstArrivalSummary(int count, String formattedArrival) => pick(
        '$count stops • Est. Arrival: $formattedArrival',
        '$count સ્ટોપ • અંદાજિત પહોંચ: $formattedArrival',
        '$count स्टॉप • अनुमानित आगमन: $formattedArrival',
      );
  String get selectBusLabel =>
      pick('Select Bus', 'બસ પસંદ કરો', 'बस चुनें');
  String get crewAssignmentSection =>
      pick('Crew Assignment', 'ક્રૂ ફાળવણી', 'क्रू असाइनमेंट');
  String get assignDriverLabel =>
      pick('Assign Driver', 'ડ્રાઇવર પસંદ કરો', 'ड्राइवर चुनें');
  String get assignConductorOptLabel =>
      pick('Assign Conductor (Optional)', 'કંડક્ટર પસંદ કરો (વૈકલ્પિક)', 'कंडक्टर चुनें (वैकल्पिक)');
  String get noneOption => pick('None', 'કોઈ નહીં', 'कोई नहीं');
  String get departureTimeStatusSection =>
      pick('Departure Time & Status', 'ઉપડવાનો સમય અને સ્ટેટસ', 'प्रस्थान समय और स्थिति');
  String get statusScheduledChip =>
      pick('Scheduled', 'શેડ્યૂલ', 'निर्धारित');
  String get statusLiveChip => pick('Live', 'લાઇવ', 'लाइव');
  String get statusDoneChip => pick('Done', 'પૂર્ણ', 'पूर्ण');
  String get departureDateTimeLabel =>
      pick('Departure Date & Time', 'ઉપડવાની તારીખ અને સમય', 'प्रस्थान तिथि और समय');
  String get bookTicketQrBannerTitle =>
      pick('Generate Ticket / QR Code', 'ટિકિટ / QR કોડ બનાવો', 'टिकट / QR कोड बनाएं');
  String get bookTicketQrBannerSub => pick(
        'Book ticket with boarding/drop points and generate tracking QR.',
        'બોર્ડિંગ/ડ્રોપ પોઇન્ટ સાથે ટિકિટ બુક કરો અને ટ્રેકિંગ QR બનાવો.',
        'बोर्डिंग/ड्रॉप पॉइंट के साथ टिकट बुक करें और ट्रैकिंग QR बनाएं।',
      );

  // Agency Drivers & Crew Modal
  String get agencyDriverManagement =>
      pick('Agency Driver Management', 'એજન્સી ડ્રાઇવર મેનેજમેન્ટ', 'एजेंसी ड्राइवर प्रबंधन');
  String allCrewChip(int n) =>
      pick('All Crew ($n)', 'બધો ક્રૂ ($n)', 'सभी क्रू ($n)');
  String driversChip(int n) =>
      pick('Drivers ($n)', 'ડ્રાઇવરો ($n)', 'ड्राइवर ($n)');
  String conductorsChip(int n) =>
      pick('Conductors ($n)', 'કંડક્ટરો ($n)', 'कंडक्टर ($n)');
  String get addNewDriverBtn =>
      pick('Add New Driver', 'નવો ડ્રાઇવર ઉમેરો', 'नया ड्राइवर जोड़ें');
  String get noDriversAddedAgency => pick(
        'No drivers added yet for this agency',
        'આ એજન્સી માટે હજુ કોઈ ડ્રાઇવર ઉમેરેલ નથી',
        'इस एजेंसी के लिए अभी तक कोई ड्राइवर नहीं जोड़ा गया',
      );
  String get conductorUpper => pick('CONDUCTOR', 'કંડક્ટર', 'कंडक्टर');
  String get driverUpper => pick('DRIVER', 'ડ્રાઇવર', 'ड्राइवर');
  String get editCrewTooltip =>
      pick('Edit Crew', 'ક્રૂ સુધારો', 'क्रू संपादित करें');
  String get removeCrewTooltip =>
      pick('Remove Crew', 'ક્રૂ દૂર કરો', 'क्रू हटाएं');
  String get removeDriverTitle =>
      pick('Remove Driver?', 'ડ્રાઇવર દૂર કરવો છે?', 'ड्राइवर हटाएं?');
  String get removeDriverConfirmBody => pick(
        'Are you sure you want to remove this driver?',
        'શું તમે ખરેખર આ ડ્રાઇવરને દૂર કરવા માંગો છો?',
        'क्या आप वाकई इस ड्राइवर को हटाना चाहते हैं?',
      );
  String get mobileFieldLabel => pick('Mobile', 'મોબાઇલ', 'मोबाइल');
  String get vehicleFieldLabel => pick('Vehicle', 'વાહન', 'वाहन');
  String get licenseFieldLabel => pick('License', 'લાઇસન્સ', 'लाइसेंस');
  String get editCrewMemberTitle =>
      pick('Edit Crew Member', 'ક્રૂ મેમ્બર સુધારો', 'क्रू सदस्य संपादित करें');
  String addNewRoleTitle(bool isConductor) => pick(
        'Add New ${isConductor ? "Conductor" : "Driver"}',
        'નવો ${isConductor ? "કંડક્ટર" : "ડ્રાઇવર"} ઉમેરો',
        'नया ${isConductor ? "कंडक्टर" : "ड्राइवर"} जोड़ें',
      );
  String get editCrewSubtitle => pick(
        'Update crew member details',
        'ક્રૂ મેમ્બરની વિગતો અપડેટ કરો',
        'क्रू सदस्य का विवरण अपडेट करें',
      );
  String get addCrewSubtitle => pick(
        'Crew can log in directly using mobile number and PIN',
        'મોબાઈલ નંબર અને PIN થી સીધું ક્રૂ લોગિન થઈ શકશે',
        'मोबाइल नंबर और PIN से सीधे क्रू लॉगिन किया जा सकेगा',
      );
  String get editCrewBadge =>
      pick('Edit Crew', 'ક્રૂ સુધારો', 'क्रू संपादित');
  String get saveConductorBtn =>
      pick('Save Conductor', 'કંડક્ટર સાચવો', 'कंडक्टर सहेजें');
  String get saveDriverBtn =>
      pick('Save Driver', 'ડ્રાઇવર સાચવો', 'ड्राइवर सहेजें');
  String get crewRoleSection =>
      pick('Crew Role', 'ક્રૂ ભૂમિકા', 'क्रू भूमिका');
  String get profileLoginDetailsSection => pick(
        'Profile & Login Details',
        'પ્રોફાઇલ અને લોગિન વિગતો',
        'प्रोफ़ाइल और लॉगिन विवरण',
      );
  String get conductorNameReq =>
      pick('Conductor Name *', 'કંડક્ટર નામ *', 'कंडक्टर नाम *');
  String get driverNameReq =>
      pick('Driver Name *', 'ડ્રાઇવર નામ *', 'ड्राइवर नाम *');
  String get driverLicenseShortReq =>
      pick('Driver License No. *', 'ડ્રાઇવર લાઇસન્સ નં. *', 'ड्राइवर लाइसेंस नं. *');
  String get conductorBadgeIdOpt => pick(
        'Conductor Badge / ID (Optional)',
        'કંડક્ટર બેજ / ID (વૈકલ્પિક)',
        'कंडक्टर बैज / ID (वैकल्पिक)',
      );
  String get vehicleDetailsReqExample => pick(
        'Vehicle Details (GJ-05-AB-1234) *',
        'વાહન વિગત (GJ-05-AB-1234) *',
        'वाहन विवरण (GJ-05-AB-1234) *',
      );
  String get assignedBusRouteOpt => pick(
        'Assigned Bus / Route (Optional)',
        'ફાળવેલ બસ / રૂટ (વૈકલ્પિક)',
        'नियुक्त बस / रूट (वैकल्पिक)',
      );
  String get pinPasswordReq6 =>
      pick('PIN/Password (6+ chars) *', 'PIN / પાસવર્ડ (૬+ અંક) *', 'PIN/पासवर्ड (6+ अक्षर) *');

  // Agency Profile Tab
  String get profileSavedSnack => pick(
        'Profile and Theme Color saved successfully!',
        'પ્રોફાઇલ અને થીમ રંગ સફળતાપૂર્વક સાચવાઈ ગયા!',
        'प्रोफ़ाइल और थीम रंग सफलतापूर्वक सहेजे गए!',
      );
  String get agencyNameLabel =>
      pick('Agency Name', 'એજન્સીનું નામ', 'एजेंसी का नाम');
  String get ownerNameLabel =>
      pick('Owner Name', 'માલિકનું નામ', 'मालिक का नाम');
  String get contactPhoneLabel =>
      pick('Contact Phone Number', 'સંપર્ક ફોન નંબર', 'संपर्क फ़ोन नंबर');
  String get businessLicenseLabel =>
      pick('Business License Number', 'બિઝનેસ લાઇસન્સ નંબર', 'व्यवसाय लाइसेंस नंबर');
  String get agencyLogoUrlOptLabel => pick(
        'Agency Logo URL (Optional)',
        'એજન્સી લોગો URL (વૈકલ્પિક)',
        'एजेंसी लोगो URL (वैकल्पिक)',
      );
  String get saveProfileThemeBtn => pick(
        'Save Profile & Theme Color',
        'પ્રોફાઇલ અને થીમ રંગ સાચવો',
        'प्रोफ़ाइल और थीम रंग सहेजें',
      );
  String get businessIdentitySection =>
      pick('Business Identity', 'વ્યવસાય ઓળખ', 'व्यवसाय पहचान');
  String get brandingThemeColorSection =>
      pick('Branding & Theme Color', 'બ્રાન્ડિંગ અને થીમ રંગ', 'ब्रांडिंग और थीम रंग');
  String get livePassengerTicketPreviewUpper => pick(
        'LIVE PASSENGER TICKET PREVIEW',
        'લાઇવ પેસેન્જર ટિકિટ પ્રિવ્યૂ',
        'लाइव यात्री टिकट प्रीव्यू',
      );
  String get verifiedBadge => pick('VERIFIED', 'ચકાસાયેલ', 'सत्यापित');
  String get manageAgencyProfileTitle =>
      pick('Manage Agency Profile', 'એજન્સી પ્રોફાઇલ મેનેજ કરો', 'एजेंसी प्रोफ़ाइल प्रबंधित करें');
  String get manageAgencyProfileSub => pick(
        'Update your agency details and customize the live passenger branding theme.',
        'તમારી એજન્સીની વિગતો અપડેટ કરો અને પેસેન્જર બ્રાન્ડિંગ થીમ કસ્ટમાઇઝ કરો.',
        'अपनी एजेंसी का विवरण अपडेट करें और यात्री ब्रांडिंग थीम कस्टमाइज़ करें।',
      );
  String portalStatusBadge(String status) =>
      pick('${status.toUpperCase()} PORTAL', '${status.toUpperCase()} પોર્ટલ', '${status.toUpperCase()} पोर्टल');

  String themeColorLabel(String enName) {
    switch (enName) {
      case 'Indigo':
        return pick('Indigo', 'ઇન્ડિગો', 'इंडिगो');
      case 'Teal':
        return pick('Teal', 'ટીલ', 'टील');
      case 'Pink':
        return pick('Pink', 'ગુલાબી', 'गुलाबी');
      case 'Orange':
        return pick('Orange', 'કેસરી', 'नारंगी');
      case 'Green':
        return pick('Green', 'લીલો', 'हरा');
      case 'Blue':
        return pick('Blue', 'વાદળી', 'नीला');
      case 'Purple':
        return pick('Purple', 'જાંબલી', 'बैंगनी');
      default:
        return enName;
    }
  }

  // ---------------------------------------------------------------------------
  // Agency Overview Analytics Tab
  // ---------------------------------------------------------------------------
  String get directExpress =>
      pick('Direct Express', 'ડાયરેક્ટ એક્સપ્રેસ', 'डायरेक्ट एक्सप्रेस');
  String get avgSeatFareTitle =>
      pick('Avg Seat Fare (₹)', 'સરેરાશ સીટ ભાડું (₹)', 'औसत सीट किराया (₹)');
  String get selectAvgTicketPriceDesc => pick(
        'Select or enter avg ticket price per seat to compute live Income analytics:',
        'લાઇવ આવક વિશ્લેષણ ગણવા માટે પ્રતિ સીટ સરેરાશ ભાડું પસંદ કરો અથવા દાખલ કરો:',
        'लाइव आय विश्लेषण के लिए प्रति सीट औसत किराया चुनें या दर्ज करें:',
      );
  String get customFareLabel =>
      pick('Custom Fare (₹/seat)', 'કસ્ટમ ભાડું (₹/સીટ)', 'कस्टम किराया (₹/सीट)');
  String get applyBtn => pick('Apply', 'લાગુ કરો', 'लागू करें');
  String get todaysIncomeUpper =>
      pick("TODAY'S INCOME", 'આજની આવક', 'आज की आय');
  String get sevenDayIncomeUpper =>
      pick('7-DAY INCOME', '૭-દિવસની આવક', '7-दिन की आय');
  String get totalIncomeUpper => pick('TOTAL INCOME', 'કુલ આવક', 'कुल आय');
  String avgFarePerSeatBadge(int fare) =>
      pick('Avg ₹$fare/seat', 'સરેરાશ ₹$fare/સીટ', 'औसत ₹$fare/सीट');
  String heroStatsLine(int seats, int pct, int routes, int buses) => pick(
        '$seats seats • $pct% fleet fill • $routes routes • $buses buses',
        '$seats સીટ • $pct% ફ્લીટ ભરાઈ • $routes રૂટ • $buses બસ',
        '$seats सीट • $pct% फ्लीट भरी • $routes रूट • $buses बसें',
      );
  String get bookTicketBtn =>
      pick('Book Ticket', 'ટિકિટ બુક કરો', 'टिकट बुक करें');
  String get tripMemoQuickBtn =>
      pick('Trip Memo', 'ટ્રિપ મેમો', 'ट्रिप मेमो');
  String get liveGpsBtn => pick('Live GPS', 'લાઇવ GPS', 'लाइव GPS');
  String get performanceOverviewUpper =>
      pick('PERFORMANCE OVERVIEW', 'કામગીરી સારાંશ', 'प्रदर्शन अवलोकन');
  String get rangeToday => pick('Today', 'આજે', 'आज');
  String get range7Days => pick('7 Days', '૭ દિવસ', '7 दिन');
  String get rangeAllTime => pick('All Time', 'બધો સમય', 'सभी समय');
  String get totalIncomeCardTitle =>
      pick('Total Income', 'કુલ આવક', 'कुल आय');
  String seatsBillsSub(int seats, int bills) => pick(
        '$seats seats • $bills bills',
        '$seats સીટ • $bills બિલ',
        '$seats सीट • $bills बिल',
      );
  String get seatOccupancyCardTitle =>
      pick('Seat Occupancy', 'સીટ ભરાવો', 'सीट अधिभोग');
  String seatsFractionSub(int sold, String cap) =>
      pick('$sold / $cap seats', '$sold / $cap સીટ', '$sold / $cap सीट');
  String get activeFleetCardTitle =>
      pick('Active Fleet', 'સક્રિય ફ્લીટ', 'सक्रिय फ्लीट');
  String busesCountVal(int n) =>
      pick('$n Buses', '$n બસો', '$n बसें');
  String liveSchedSub(int live, int sched) => pick(
        '$live live • $sched sched',
        '$live લાઇવ • $sched શેડ્યૂલ',
        '$live लाइव • $sched निर्धारित',
      );
  String get routesCheckInCardTitle =>
      pick('Routes & Check-In', 'રૂટ્સ અને ચેક-ઇન', 'रूट्स और चेक-इन');
  String routesCountVal(int n) =>
      pick('$n Routes', '$n રૂટ્સ', '$n रूट्स');
  String boardedCrewSub(int pct, int crew) => pick(
        '$pct% boarded • $crew crew',
        '$pct% બોર્ડ • $crew ક્રૂ',
        '$pct% बोर्ड • $crew क्रू',
      );
  String get weeklyBookingRevenueTitle =>
      pick('Weekly Booking Revenue', 'સાપ્તાહિક બુકિંગ આવક', 'साप्ताहिक बुकिंग आय');
  String weekSummarySub(String income, int seats) => pick(
        '$income • $seats seats in last 7 days',
        'છેલ્લા ૭ દિવસમાં $income • $seats સીટ',
        'पिछले 7 दिनों में $income • $seats सीट',
      );
  String get areaToggle => pick('Area', 'એરિયા', 'एरिया');
  String get barsToggle => pick('Bars', 'બાર્સ', 'बार्स');
  String tooltipDayIncomeSeats(String label, String inr, int seats) => pick(
        '$label\n$inr ($seats seats)',
        '$label\n$inr ($seats સીટ)',
        '$label\n$inr ($seats सीट)',
      );
  String peakChip(String day, int seats) =>
      pick('Peak: $day ($seats seats)', 'ટોચ: $day ($seats સીટ)', 'शीर्ष: $day ($seats सीट)');
  String avgPerDayChip(String amt) =>
      pick('Avg: $amt/day', 'સરેરાશ: $amt/દિવસ', 'औसत: $amt/दिन');
  String get incomeSeatsByRouteTitle =>
      pick('Income & Seats by Route', 'રૂટ મુજબ આવક અને સીટ', 'रूट के अनुसार आय और सीटें');
  String get tapSliceRouteSplit => pick(
        'Tap any slice for route revenue split',
        'રૂટ મુજબ આવક જોવા કોઈપણ ભાગ પર ટેપ કરો',
        'रूट आय विभाजन देखने के लिए किसी भी हिस्से पर टैप करें',
      );
  String get bookTicketsForRouteSplit => pick(
        'Book tickets to see route revenue breakdown',
        'રૂટ મુજબ આવક જોવા ટિકિટ બુક કરો',
        'रूट आय विवरण देखने के लिए टिकट बुक करें',
      );
  String seatsShortCount(int n) =>
      pick('$n seats', '$n સીટ', '$n सीट');
  String get noBookingsPeriod => pick(
        'No bookings in selected period yet.',
        'પસંદ કરેલા સમયગાળામાં હજુ કોઈ બુકિંગ નથી.',
        'चयनित अवधि में अभी कोई बुकिंग नहीं है।',
      );
  String routeSliceShort(int seats, String amt) =>
      pick('${seats}s • $amt', '$seatsસી • $amt', '${seats}सी • $amt');
  String get boardingCheckInFleetTitle =>
      pick('Boarding Check-In & Fleet', 'બોર્ડિંગ ચેક-ઇન અને ફ્લીટ', 'बोर्डिंग चेक-इन और फ्लीट');
  String get qrVerifyCoachMixSub => pick(
        'QR boarding verify rate & coach mix',
        'QR બોર્ડિંગ ચકાસણી દર અને કોચ પ્રકાર',
        'QR बोर्डिंग सत्यापन दर और कोच मिश्रण',
      );
  String boardedCountChip(int n) =>
      pick('Boarded: $n', 'બોર્ડ: $n', 'बोर्ड: $n');
  String pendingCountChip(int n) =>
      pick('Pending: $n', 'બાકી: $n', 'लंबित: $n');
  String sleeperSeaterMixChip(int sl, int st) => pick(
        '$sl Sleeper • $st Seater',
        '$sl સ્લીપર • $st સીટર',
        '$sl स्लीपर • $st सीटर',
      );
  String get mainDepot => pick('Main Depot', 'મુખ્ય ડેપો', 'मुख्य डिपो');
  String get topPickupHotspotsTitle =>
      pick('Top Pickup Hotspots', 'મુખ્ય પિકઅપ સ્ટોપ્સ', 'प्रमुख पिकअप स्टॉप');
  String get noPickupActivityYet => pick(
        'No pickup activity in selected window yet.',
        'પસંદ કરેલા સમયમાં હજુ કોઈ પિકઅપ પ્રવૃત્તિ નથી.',
        'चयनित अवधि में अभी कोई पिकअप गतिविधि नहीं है।',
      );
  String seatsRevenueRow(int seats, String amt) => pick(
        '$seats seats • $amt',
        '$seats સીટ • $amt',
        '$seats सीट • $amt',
      );
  String get recentBookingsTitle =>
      pick('Recent Bookings', 'તાજેતરના બુકિંગ', 'हाल की बुकिंग');
  String get tripMemoArrow =>
      pick('Trip Memo →', 'ટ્રિપ મેમો →', 'ट्रिप मेमो →');
  String get noBookingsTapBookAbove => pick(
        'No bookings yet. Tap "Book Ticket" above to issue QR PDFs.',
        'હજુ કોઈ બુકિંગ નથી. QR PDF બનાવવા ઉપર "ટિકિટ બુક કરો" પર ટેપ કરો.',
        'अभी कोई बुकिंग नहीं है। QR PDF जारी करने के लिए ऊपर "टिकट बुक करें" पर टैप करें।',
      );
  String get confirmedStatus => pick('Confirmed', 'કન્ફર્મ', 'कन्फर्म');

  List<String> get weekdayShorts {
    switch (language) {
      case AppLanguage.en:
        return const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      case AppLanguage.gu:
        return const ['સોમ', 'મંગળ', 'બુધ', 'ગુરુ', 'શુક્ર', 'શનિ', 'રવિ'];
      case AppLanguage.hi:
        return const ['सोम', 'मंगल', 'बुध', 'गुरु', 'शुक्र', 'शनि', 'रवि'];
    }
  }

  // ---------------------------------------------------------------------------
  // Bus Photo Uploader
  // ---------------------------------------------------------------------------
  String photoSizeLimitError(int maxKb) => pick(
        'Photo size limit ($maxKb KB) exceeded — remove an old photo and retry.',
        'ફોટો સાઇઝ મર્યાદા ($maxKb KB) કરતાં વધી રહી છે — જૂનો ફોટો હટાવી ફરી પ્રયત્ન કરો.',
        'फ़ोटो आकार सीमा ($maxKb KB) से अधिक हो गई — पुराना फ़ोटो हटाकर पुनः प्रयास करें।',
      );
  String photoProcessError(Object err) => pick(
        'Error processing photo: $err',
        'ફોટો પ્રોસેસ કરવામાં ભૂલ: $err',
        'फ़ोटो प्रोसेस करने में त्रुटि: $err',
      );
  String photoUrlDialogTitle(String title) =>
      pick('$title URL', '$title URL', '$title URL');
  String get pasteHttpsImageSub => pick(
        'Paste direct HTTPS image link',
        'ડાયરેક્ટ HTTPS ઈમેજ લિંક પેસ્ટ કરો',
        'सीधा HTTPS इमेज लिंक पेस्ट करें',
      );
  String get applyUrlBtn =>
      pick('Apply URL', 'URL લાગુ કરો', 'URL लागू करें');
  String get imageUrlHttpsLabel =>
      pick('Image URL (https://...)', 'ઈમેજ URL (https://...)', 'इमेज URL (https://...)');
  String hdCompressedSize(int kb) =>
      pick('HD Compressed (~$kb KB)', 'HD કોમ્પ્રેસ્ડ (~$kb KB)', 'HD कंप्रेस्ड (~$kb KB)');
  String get removePhotoTooltip =>
      pick('Remove photo', 'ફોટો હટાવો', 'फ़ोटो हटाएं');
  String get changeBtn => pick('Change', 'બદલો', 'बदलें');
  String get galleryBtn => pick('Gallery', 'ગેલેરી', 'गैलरी');
  String get cameraBtn => pick('Camera', 'કેમેરા', 'कैमरा');
  String get urlBtn => 'URL';
  String get busHdPhotosHeader => pick(
        'Bus HD Photos (Auto-Compressed)',
        'બસ HD ફોટા (ઓટો-કોમ્પ્રેસ્ડ)',
        'बस HD फ़ोटो (ऑटो-कंप्रेस्ड)',
      );
  String get compressingHdImage => pick(
        'Compressing HD image...',
        'HD ઈમેજ કોમ્પ્રેસ થઈ રહી છે...',
        'HD इमेज कंप्रेस हो रही है...',
      );
  String get exteriorPhotoTitle => pick(
        'Exterior Photo',
        'બસનો બહારનો ફોટો (Exterior)',
        'बस का बाहरी फ़ोटो (Exterior)',
      );
  String get interiorSeatsPhotoTitle => pick(
        'Interior / Seats Photo',
        'અંદરનો ફોટો / સીટ (Interior)',
        'अंदर का फ़ोटो / सीटें (Interior)',
      );
  String get autoScaled1280Sub => pick(
        'Auto-scaled to 1280px HD JPEG',
        'આપમેળે 1280px HD JPEG માં સેટ થાય છે',
        'अपने आप 1280px HD JPEG में स्केल होता है',
      );
  String get berthSleeperPhotosOptional => pick(
        'Berth / Sleeper Photos (Optional, max 2)',
        'બર્થ / સ્લીપર ફોટા (વૈકલ્પિક, મહત્તમ ૨)',
        'बर्थ / स्लीपर फ़ोटो (वैकल्पिक, अधिकतम 2)',
      );
  String get addBtn => pick('Add', 'ઉમેરો', 'जोड़ें');
  String get berthCurtainChargingHint => pick(
        'Add photos of berth, curtains or charging ports.',
        'બર્થ / પડદા / ચાર્જિંગ પોઈન્ટનો ફોટો ઉમેરી શકો છો.',
        'आप बर्थ / पर्दे / चार्जिंग पॉइंट की फ़ोटो जोड़ सकते हैं।',
      );

  // ---------------------------------------------------------------------------
  // Live GPS Fleet Tab
  // ---------------------------------------------------------------------------
  String get noGpsPingYet =>
      pick('No GPS ping yet', 'હજુ GPS પિંગ મળ્યું નથી', 'अभी कोई GPS पिंग नहीं');
  String get justNow => pick('Just now', 'હમણાં જ', 'अभी-अभी');
  String secondsAgo(int s) =>
      pick('${s}s ago', '${s}સે પહેલા', '${s}से पहले');
  String minutesAgo(int m) =>
      pick('${m}m ago', '${m}મિ પહેલા', '${m}मि पहले');
  String hoursAgo(int h) =>
      pick('${h}h ago', '${h}ક પહેલા', '${h}घं पहले');
  String speedAndTripSub(String speedKmh, String tripId) => pick(
        'Speed: $speedKmh km/h • Trip $tripId',
        'ઝડપ: $speedKmh km/h • ટ્રિપ $tripId',
        'गति: $speedKmh km/h • ट्रिप $tripId',
      );
  String get noStopsConfiguredRoute => pick(
        'No stops configured on this route.',
        'આ રૂટ પર કોઈ સ્ટોપ સેટ નથી.',
        'इस रूट पर कोई स्टॉप सेट नहीं है।',
      );
  String get busHereNow =>
      pick('Bus Here Now', 'બસ હાલ અહીં છે', 'बस अभी यहाँ है');
  String get upcomingLabel => pick('Upcoming', 'આગામી', 'आगामी');
  String get liveGpsFleetMonitorTitle => pick(
        'Live GPS Fleet Monitor (Real-Time Tracking)',
        'લાઇવ GPS ફ્લીટ મોનિટર (રિયલ-ટાઇમ ટ્રેકિંગ)',
        'लाइव GPS फ्लीट मॉनिटर (रियल-टाइम ट्रैकिंग)',
      );
  String get refreshTripsRoutesTooltip =>
      pick('Refresh Trips & Routes', 'ટ્રિપ્સ અને રૂટ્સ રિફ્રેશ કરો', 'ट्रिप्स और रूट्स रीफ्रेश करें');
  String get movingStatPill => pick('Moving', 'ચાલુ બસ', 'चलती बसें');
  String get haltedStatPill => pick('Halted', 'થોભેલી', 'रुकी हुई');
  String get gpsAlertStatPill =>
      pick('GPS Alert', 'GPS એલર્ટ', 'GPS अलर्ट');
  String get filterAll => pick('All', 'બધી', 'सभी');
  String get filterParked => pick('Parked', 'પાર્કિંગ', 'पार्किंग');
  String get liveFleetMapTesting =>
      pick('Live Fleet Map (Testing)', 'લાઇવ ફ્લીટ મેપ (ટેસ્ટિંગ)', 'लाइव फ्लीट मैप (टेस्टिंग)');
  String routePrefix(String name) =>
      pick('Route: $name', 'રૂટ: $name', 'रूट: $name');
  String get noTripsMatchFilter => pick(
        'No trips match this filter yet.',
        'આ ફિલ્ટર મુજબ કોઈ ટ્રિપ મળી નથી.',
        'इस फ़िल्टर से मेल खाती कोई ट्रिप नहीं है।',
      );
  String get waitingGpsLost =>
      pick('Waiting / GPS Lost', 'રાહ / GPS બંધ', 'प्रतीक्षा / GPS बंद');
  String movingSpeedBadge(String speed) =>
      pick('Moving • $speed km/h', 'ચાલુ • $speed km/h', 'चल रही • $speed km/h');
  String get stoppedZeroSpeedBadge =>
      pick('Stopped • 0 km/h', 'થોભેલી • 0 km/h', 'रुकी • 0 km/h');
  String nearStopLabel(String stopName) =>
      pick('📍 Near: $stopName', '📍 પહોંચી / નજીક: $stopName', '📍 पास / पहुंची: $stopName');
  String nextStopLabel(String stopName, String distKm, String clock) => pick(
        '➡ Next: $stopName • $distKm km$clock',
        '➡ આગળ: $stopName • $distKm km$clock',
        '➡ अगला: $stopName • $distKm km$clock',
      );
  String gpsCoordsLabel(String lat, String lng) =>
      pick('GPS: $lat, $lng', 'GPS: $lat, $lng', 'GPS: $lat, $lng');
  String scheduledDepParkingLabel(String time, int delayMin) => pick(
        '🅿️ Scheduled Departure: $time${delayMin > 0 ? ' (+${delayMin}m Late)' : ''}',
        '🅿️ ઉપડવાનો સમય: $time${delayMin > 0 ? ' (+${delayMin}m મોડી)' : ''}',
        '🅿️ निर्धारित प्रस्थान: $time${delayMin > 0 ? ' (+${delayMin}m देरी)' : ''}',
      );
  String get driverStartedWaitingGps => pick(
        '⏳ Driver started trip — waiting for first GPS fix...',
        '⏳ ડ્રાઇવરે ટ્રિપ શરૂ કરી — પહેલા GPS સિગ્નલની રાહ છે...',
        '⏳ ड्राइवर ने ट्रिप शुरू की — पहले GPS सिग्नल की प्रतीक्षा...',
      );
  String get tripCompletedBanner => pick(
        '✅ Trip completed.',
        '✅ ટ્રિપ પૂર્ણ થઈ.',
        '✅ ट्रिप पूरी हुई।',
      );
  String driverAndPingRow(String driverName, String ping) => pick(
        'Driver: $driverName • Ping: $ping',
        'ડ્રાઇવર: $driverName • પિંગ: $ping',
        'ड्राइवर: $driverName • पिंग: $ping',
      );
  String get stopTimelineBtn =>
      pick('Stop Timeline', 'સ્ટોપ ટાઇમલાઇન', 'स्टॉप टाइमलाइन');

  // ---------------------------------------------------------------------------
  // Morning Memo Tab
  // ---------------------------------------------------------------------------
  String get noWhatsappPhonePassenger => pick(
        'No WhatsApp or phone number saved for this passenger.',
        'આ પેસેન્જરનો WhatsApp/ફોન નંબર ઉપલબ્ધ નથી.',
        'इस यात्री का WhatsApp या फ़ोन नंबर उपलब्ध नहीं है।',
      );
  String morningMemoWaMessage({
    required String passengerName,
    required String agencyName,
    required String busNum,
    required String seatNum,
    required String boarding,
    required String timeNote,
    required String trackingUrl,
  }) =>
      pick(
        'Hello $passengerName,\nYour bus ticket with $agencyName is confirmed:\nBus No: $busNum\nSeat: $seatNum\nBoarding: $boarding$timeNote\nLive Tracking: $trackingUrl',
        'નમસ્તે $passengerName,\nતમારી $agencyName ની બસ ટિકિટ કન્ફર્મ છે:\nબસ નં: $busNum\nસીટ: $seatNum\nબેસવાનું: $boarding$timeNote\nલાઇવ ટ્રેકિંગ: $trackingUrl',
        'नमस्ते $passengerName,\n$agencyName के साथ आपका बस टिकट कन्फर्म है:\nबस नं.: $busNum\nसीट: $seatNum\nबोर्डिंग: $boarding$timeNote\nलाइव ट्रैकिंग: $trackingUrl',
      );
  String get waPdfSentSnack => pick(
        'Ticket PDF sent to WhatsApp.',
        'WhatsApp પર ટિકિટ PDF શેર કરવા મોકલાયું.',
        'टिकट PDF WhatsApp पर भेजने के लिए तैयार है।',
      );
  String get pdfDownloadedOpenWaSnack => pick(
        'Ticket PDF downloaded — WhatsApp opened, attach the PDF.',
        'ટિકિટ PDF ડાઉનલોડ થઈ — WhatsApp ખુલ્યું છે, અટેચ કરો.',
        'टिकट PDF डाउनलोड हो गया — WhatsApp खुल गया है, संलग्न करें।',
      );
  String morningMemoPdfExportedSnack(String tripId) => pick(
        'Morning Memo PDF ($tripId) exported!',
        'મોર્નિંગ મેમો PDF ($tripId) એક્સપોર્ટ થઈ ગઈ!',
        'मॉर्निंग मेमो PDF ($tripId) एक्सपोर्ट हो गया!',
      );
  String get cancelTicketDialogTitle => pick(
        'Cancel Ticket & Free Seat?',
        'ટિકિટ રદ કરી સીટ ખાલી કરવી છે?',
        'टिकट रद्द कर सीट खाली करें?',
      );
  String cancelTicketDialogBody(String name, String seat, String ticketId) => pick(
        'Cancel ticket $ticketId for $name ($seat)? This seat will immediately become available.',
        '$name ($seat) ની ટિકિટ ($ticketId) રદ કરવી છે? આ સીટ તરત જ ખાલી થઈ જશે.',
        'क्या $name ($seat) का टिकट ($ticketId) रद्द करना है? यह सीट तुरंत खाली हो जाएगी।',
      );
  String get keepBtn => pick('Keep', 'રાખો', 'रखें');
  String get cancelTicketActionBtn =>
      pick('Cancel Ticket', 'ટિકિટ રદ કરો', 'टिकट रद्द करें');
  String ticketCancelledSnack(String id, String seat) => pick(
        '$id cancelled — Seat $seat is now free.',
        '$id રદ થઈ — સીટ $seat હવે ખાલી છે.',
        '$id रद्द हो गया — सीट $seat अब खाली है।',
      );
  String get morningTripMemoBookingsTitle => pick(
        'Morning Trip Memo & Bookings',
        'મોર્નિંગ ટ્રિપ મેમો અને બુકિંગ્સ',
        'मॉर्निंग ट्रिप मेमो और बुकिंग',
      );
  String get morningMemoSubtitle => pick(
        'Morning call sheet, pickup list & WhatsApp PDF memo',
        'સવારના કોલ, પિકઅપ લિસ્ટ અને WhatsApp PDF મેમો',
        'सुबह की कॉल लिस्ट, पिकअप सूची और WhatsApp PDF मेमो',
      );
  String ticketsCountChip(int n) =>
      pick('$n Tickets', '$n ટિકિટ', '$n टिकट');
  String seatsFractionChip(int occ, int? cap) => pick(
        cap != null ? '$occ/$cap Seats' : '$occ Seats',
        cap != null ? '$occ/$cap સીટ' : '$occ સીટ',
        cap != null ? '$occ/$cap सीट' : '$occ सीट',
      );
  String boardedCountChipShort(int n) =>
      pick('$n Boarded', '$n બોર્ડ', '$n बोर्ड');
  String get morningMemoPdfBtn =>
      pick('Morning Memo PDF', 'મોર્નિંગ મેમો PDF', 'मॉर्निंग मेमो PDF');
  String get refreshTtlBtn =>
      pick('Refresh (TTL)', 'રિફ્રેશ (TTL)', 'रीफ्रेश (TTL)');
  String get noTripsScheduledAddFirst => pick(
        'No trips scheduled. Please add a trip from the Trips tab first.',
        'કોઈ ટ્રીપ શેડ્યૂલ નથી. પહેલા Trips ટેબમાંથી ટ્રીપ ઉમેરો.',
        'कोई ट्रिप शेड्यूल नहीं है। कृपया पहले Trips टैब से ट्रिप जोड़ें।',
      );
  String get selectTripLabel =>
      pick('Select Trip', 'ટ્રિપ પસંદ કરો', 'ट्रिप चुनें');
  String get searchNamePhoneSeatHint => pick(
        'Search name, phone, seat, stop...',
        'નામ, ફોન, સીટ, સ્ટોપ શોધો...',
        'नाम, फ़ोन, सीट, स्टॉप खोजें...',
      );
  String get byBoardingPointTab =>
      pick('By Boarding Point', 'બોર્ડિંગ પોઇન્ટ મુજબ', 'बोर्डिंग पॉइंट के अनुसार');
  String get allBookedListTab =>
      pick('All Booked List', 'બધા બુકિંગની યાદી', 'सभी बुकिंग सूची');
  String bookingsSeatsSummaryChip(int filtered, int total, int seats) => pick(
        '$filtered of $total Bookings • $seats Seats',
        '$total માંથી $filtered બુકિંગ • $seats સીટ',
        '$total में से $filtered बुकिंग • $seats सीट',
      );
  String get noTicketsBookedTripYet => pick(
        'No tickets booked for this trip yet.',
        'આ ટ્રીપમાં હજી કોઈ ટિકિટ બુક થઈ નથી.',
        'इस ट्रिप में अभी कोई टिकट बुक नहीं हुआ है।',
      );
  String get noBookingsMatchSearch => pick(
        'No bookings match your search.',
        'તમારા સર્ચ મુજબ કોઈ બુકિંગ મળ્યું નથી.',
        'आपकी खोज से मेल खाने वाली कोई बुकिंग नहीं मिली।',
      );
  String get unspecifiedPickup =>
      pick('Unspecified Pickup', 'અનિશ્ચિત પિકઅપ', 'अनिर्दिष्ट पिकअप');
  String pickupApproxTime(String time) =>
      pick('Pickup ~$time', 'પિકઅપ ~$time', 'पिकअप ~$time');
  String paxCountBadge(int n) =>
      pick('$n Pax', '$n મુસાફર', '$n यात्री');
  String get callBtn => pick('Call', 'કોલ', 'कॉल');
  String get waPdfBtn => 'WA PDF';
  String get pdfBtn => 'PDF';

  // ---------------------------------------------------------------------------
  // Route Builder Sheet
  // ---------------------------------------------------------------------------
  String stopsCorridorKm(int stops, String corridor, String km) => pick(
        '$stops stops ($corridor) • $km km',
        '$stops સ્ટોપ ($corridor) • $km km',
        '$stops स्टॉप ($corridor) • $km km',
      );
  String get findingHighwayStopsMsg => pick(
        'Finding highway options & all intermediate villages...',
        'હાઇવે વિકલ્પો અને વચ્ચેના બધા ગામડા શોધાઈ રહ્યા છે...',
        'हाईवे विकल्प और बीच के सभी गाँव खोजे जा रहे हैं...',
      );
  String routingViaMsg(String viaNames) => pick(
        'Routing via $viaNames...',
        '$viaNames થઈને રૂટ શોધાઈ રહ્યો છે...',
        '$viaNames होकर रूट खोजा जा रहा है...',
      );
  String get selectValidCitiesError => pick(
        'Please select valid Origin & Destination cities first.',
        'કૃપા કરીને પહેલા માન્ય શરૂઆત અને અંતિમ શહેર પસંદ કરો.',
        'कृपया पहले वैध प्रारंभ और गंतव्य शहर चुनें।',
      );
  String couldNotDetectHighwayError(Object e) => pick(
        'Could not auto-detect highway route: $e',
        'હાઇવે રૂટ આપમેળે શોધી શકાયો નહીં: $e',
        'हाईवे रूट अपने आप नहीं मिल सका: $e',
      );
  String addedCustomStopMapSnack(String name) => pick(
        'Added custom stop "$name" from map!',
        'મેપ પરથી કસ્ટમ સ્ટોપ "$name" ઉમેરાયો!',
        'मैप से कस्टम स्टॉप "$name" जोड़ा गया!',
      );
  String get addOriginDestStopsError => pick(
        'Please auto-detect or add at least Origin and Destination stops.',
        'કૃપા કરીને ઓછામાં ઓછા શરૂઆત અને અંતિમ સ્ટોપ ઉમેરો અથવા શોધો.',
        'कृपया कम से कम प्रारंभ और गंतव्य स्टॉप जोड़ें या खोजें।',
      );
  String get needBoardingAndDropError => pick(
        'At least one Boarding point and one Drop point must be enabled.',
        'ઓછામાં ઓછો એક બોર્ડિંગ પોઇન્ટ અને એક ડ્રોપ પોઇન્ટ ચાલુ હોવો જોઈએ.',
        'कम से कम एक बोर्डिंग पॉइंट और एक ड्रॉप पॉइंट सक्षम होना चाहिए।',
      );
  String failedSaveRouteError(Object e) => pick(
        'Failed to save route: $e',
        'રૂટ સાચવવામાં નિષ્ફળ: $e',
        'रूट सहेजने में विफल: $e',
      );
  String get editBusRouteStopsTitle =>
      pick('Edit Bus Route & Stops', 'બસ રૂટ અને સ્ટોપ્સ સુધારો', 'बस रूट और स्टॉप संपादित करें');
  String get dynamicRouteBuilderTitle => pick(
        'Dynamic Bus Route & Stop Builder',
        'ડાયનેમિક બસ રૂટ અને સ્ટોપ બિલ્ડર',
        'डायनेमिक बस रूट और स्टॉप बिल्डर',
      );
  String get routeBuilderSubtitle => pick(
        'Search cities or tap map to auto-detect highway stops & arrival timings',
        'શહેરો શોધો અથવા મેપ પર ટેપ કરીને હાઇવે સ્ટોપ્સ અને સમય આપમેળે ઉમેરો',
        'शहर खोजें या मैप पर टैप कर हाईवे स्टॉप और समय अपने आप पता करें',
      );
  String get quickPresetsLabel =>
      pick('Quick Presets', 'ઝડપી પ્રીસેટ્સ', 'त्वरित प्रीसेट');
  String get routeNameHintLabel => pick(
        'Route Name (e.g. Surat - Dhari Express)',
        'રૂટનું નામ (દા.ત. સુરત - ધારી એક્સપ્રેસ)',
        'रूट का नाम (उदा. Surat - Dhari Express)',
      );
  String get originCityLabel => pick(
        'Origin City (Where bus departs)',
        'શરૂઆતનું શહેર (જ્યાંથી બસ ઉપડે)',
        'प्रारंभ शहर (जहाँ से बस निकलती है)',
      );
  String get destinationCityLabel => pick(
        'Destination City (Where bus arrives)',
        'અંતિમ શહેર (જ્યાં બસ પહોંચે)',
        'गंतव्य शहर (जहाँ बस पहुँचती है)',
      );
  String get findingHighwayAllStops => pick(
        'Finding Highway & All Stops...',
        'હાઇવે અને બધા ગામડા શોધાઈ રહ્યા છે...',
        'हाईवे और सभी स्टॉप खोजे जा रहे हैं...',
      );
  String get findRouteOptionsAllStops => pick(
        'Find Route Options & All Stops',
        'રૂટ વિકલ્પો અને બધા સ્ટોપ્સ શોધો',
        'रूट विकल्प और सभी स्टॉप खोजें',
      );
  String routingViaNPoints(int n) => pick(
        'Route via $n Via Point(s)',
        '$n વાયા પોઇન્ટ થઈને રૂટ શોધો',
        '$n वाया पॉइंट से रूट खोजें',
      );
  String get addCustomStopManualLabel => pick(
        'Add Custom Village / Stop manually (or tap Map)',
        'કસ્ટમ ગામ / સ્ટોપ જાતે ઉમેરો (અથવા મેપ પર ટેપ કરો)',
        'कस्टम गाँव / स्टॉप मैन्युअल जोड़ें (या मैप पर टैप करें)',
      );
  String addedStopSnack(String name) =>
      pick('Added stop "$name"', 'સ્ટોપ "$name" ઉમેરાયો', 'स्टॉप "$name" जोड़ा गया');
  String get cleanRedetectHint => pick(
        'Showing saved stops. Refresh to keep only clean on-highway stops.',
        'સાચવેલા સ્ટોપ્સ દેખાઈ રહ્યા છે. માત્ર હાઇવે પરના સ્ટોપ રાખવા રિફ્રેશ કરો.',
        'सहेजे गए स्टॉप दिख रहे हैं। केवल हाईवे स्टॉप रखने के लिए रीफ्रेश करें।',
      );
  String get cleanRedetectBtn =>
      pick('Clean & Re-detect', 'સાફ કરી ફરી શોધો', 'साफ कर पुनः खोजें');
  String routeStopsTimelineTitle(int n) => pick(
        'Route Stops Timeline ($n stops)',
        'રૂટ સ્ટોપ્સ ટાઇમલાઇન ($n સ્ટોપ)',
        'रूट स्टॉप टाइमलाइन ($n स्टॉप)',
      );
  String get toggleBoardingDropHint => pick(
        'Toggle Boarding or Drop for each village/stop.',
        'દરેક ગામ/સ્ટોપ માટે બેસવાનું (Boarding) કે ઉતરવાનું (Drop) ચાલુ-બંધ કરો.',
        'प्रत्येक गाँव/स्टॉप के लिए बोर्डिंग या ड्रॉप टॉगल करें।',
      );
  String get filterStopsHint => pick(
        'Filter villages/stops (e.g. Paliyad, Jasdan, Atkot...)',
        'ગામ/સ્ટોપ ફિલ્ટર કરો (દા.ત. Paliyad, Jasdan, Atkot...)',
        'गाँव/स्टॉप फ़िल्टर करें (जैसे Paliyad, Jasdan, Atkot...)',
      );
  String get viaPointsCorridorLabel => pick(
        'Via Points / Highway Corridor (Route path)',
        'વાયા પોઇન્ટ્સ / હાઇવે કોરિડોર (ક્યાં થઈને જશે?)',
        'वाया पॉइंट्स / हाईवे कॉरिडोर (कहाँ से जाएगी?)',
      );
  String get clearBtn => pick('Clear', 'સાફ કરો', 'साफ़ करें');
  String get addViaCityHint => pick(
        '+ Add Via City/Village (e.g. Limbdi, Ranpur, Dhasa, Jasdan)',
        '+ વાયા શહેર/ગામ ઉમેરો (દા.ત. Limbdi, Ranpur, Dhasa, Jasdan)',
        '+ वाया शहर/गाँव जोड़ें (उदा. Limbdi, Ranpur, Dhasa, Jasdan)',
      );
  String highwayOptionsFound(int n) => pick(
        'Highway Options Found ($n)',
        'મળેલા હાઇવે વિકલ્પો ($n)',
        'मिले हाईवे विकल्प ($n)',
      );
  String optionSummary(int idx, String km, String dur) =>
      pick('Option $idx: $km km • $dur', 'વિકલ્પ $idx: $km km • $dur', 'विकल्प $idx: $km km • $dur');
  String corridorStopsSummary(String corridor, int n) =>
      pick('$corridor ($n stops)', '$corridor ($n સ્ટોપ)', '$corridor ($n स्टॉप)');
  String get stopsDetailLabel =>
      pick('Stops Detail:', 'સ્ટોપ્સ વિગત:', 'स्टॉप विवरण:');
  String allStopsChip(int n) =>
      pick('All Gamda ($n)', 'બધા ગામડા ($n)', 'सभी गाँव ($n)');
  String majorTownsChip(int n) =>
      pick('Major Towns ($n)', 'મુખ્ય શહેરો ($n)', 'प्रमुख शहर ($n)');
  String noExactMatchPlaceMsg(String q) => pick(
        'No exact match found — try adding district name (e.g. "$q Gujarat") or tap Map',
        'ચોક્કસ પરિણામ મળ્યું નથી — જિલ્લાનું નામ ઉમેરો (દા.ત. "$q Gujarat") અથવા મેપ પર ટેપ કરો',
        'सटीक परिणाम नहीं मिला — जिले का नाम जोड़ें (जैसे "$q Gujarat") या मैप पर टैप करें',
      );
  String get sampleDeparturePreview => pick(
        'Sample Departure Preview:',
        'ઉપડવાનો નમૂના સમય પ્રિવ્યૂ:',
        'प्रस्थान समय पूर्वावलोकन:',
      );
  String get moveUpTooltip => pick('Move up', 'ઉપર ખસેડો', 'ऊपर ले जाएं');
  String get moveDownTooltip =>
      pick('Move down', 'નીચે ખસેડો', 'नीचे ले जाएं');
  String get removeStopTooltip =>
      pick('Remove stop', 'સ્ટોપ હટાવો', 'स्टॉप हटाएं');
  String get boardingToggleLabel =>
      pick('Boarding', 'બેસવાનું (ઉપડે)', 'बोर्डिंग (चढ़ना)');
  String get dropHaltToggleLabel =>
      pick('Drop / Halt', 'ઉતરવાનું (ઉભી રહે)', 'ड्रॉप / हॉल्ट');
  String get detectingTappedPlace => pick(
        'Detecting tapped place...',
        'ટેપ કરેલું સ્થળ શોધાઈ રહ્યું છે...',
        'टैप किया स्थान खोजा जा रहा है...',
      );
  String get tapMapAddVia => pick(
        'Tap map to add VIA point & re-route',
        'VIA પોઇન્ટ ઉમેરવા અને નવો રૂટ જોવા મેપ પર ટેપ કરો',
        'VIA पॉइंट जोड़ने व री-रूट करने के लिए मैप पर टैप करें',
      );
  String get tapMapAddStop => pick(
        'Tap map to add Pickup/Drop stop',
        'પિકઅપ/ડ્રોપ સ્ટોપ ઉમેરવા મેપ પર ટેપ કરો',
        'पिकअप/ड्रॉप स्टॉप जोड़ने के लिए मैप पर टैप करें',
      );
  String get modePlusViaPoint =>
      pick('Mode: + Via Point', 'મોડ: + વાયા પોઇન્ટ', 'मोड: + वाया पॉइंट');
  String get modePlusStop =>
      pick('Mode: + Stop', 'મોડ: + સ્ટોપ', 'मोड: + स्टॉप');
  String get savingRouteBtn =>
      pick('Saving Route...', 'રૂટ સાચવાઈ રહ્યો છે...', 'रूट सहेजा जा रहा है...');
  String get saveRouteBtn =>
      pick('Save Route', 'રૂટ સાચવો', 'रूट सहेजें');

  // ---------------------------------------------------------------------------
  // Ticket Booking Form & Seat Selector
  // ---------------------------------------------------------------------------
  String get searchStopHint => pick(
        'Search village, city or district...',
        'ગામ, શહેર કે જિલ્લો શોધો...',
        'गाँव, शहर या जिला खोजें...',
      );
  String get noMatchingStopRoute => pick(
        'No matching stop on this route',
        'આ રૂટ પર મેળ ખાતું સ્ટોપ મળ્યું નથી',
        'इस रूट पर कोई मेल खाने वाला स्टॉप नहीं',
      );
  String get pleaseSelectTripSnack =>
      pick('Please select a trip', 'કૃપા કરીને ટ્રિપ પસંદ કરો', 'कृपया एक ट्रिप चुनें');
  String get pleaseSelectSeatSnack => pick(
        'Please select at least one sleeper seat',
        'કૃપા કરીને ઓછામાં ઓછી એક સીટ/બર્થ પસંદ કરો',
        'कृपया कम से कम एक सीट/बर्थ चुनें',
      );
  String get pleaseSelectBoardingSnack => pick(
        'Please select boarding point',
        'કૃપા કરીને બેસવાનું સ્ટોપ પસંદ કરો',
        'कृपया बोर्डिंग पॉइंट चुनें',
      );
  String get pleaseSelectDropSnack => pick(
        'Please select drop point',
        'કૃપા કરીને ઉતરવાનું સ્ટોપ પસંદ કરો',
        'कृपया ड्रॉप पॉइंट चुनें',
      );
  String seatsAlreadyBookedSnack(String seats) => pick(
        'Seat(s) $seats already booked — please pick another berth.',
        'સીટ $seats પહેલેથી બુક થયેલ છે — કૃપા કરીને બીજી સીટ પસંદ કરો.',
        'सीट $seats पहले से बुक है — कृपया दूसरी बर्थ चुनें।',
      );
  String failedBookTicketSnack(Object e) => pick(
        'Failed to book ticket: $e',
        'ટિકિટ બુક કરવામાં નિષ્ફળ: $e',
        'टिकट बुक करने में विफल: $e',
      );
  String get ticketBookedSuccessTitle => pick(
        'Ticket Booked Successfully!',
        'ટિકિટ સફળતાપૂર્વક બુક થઈ ગઈ!',
        'टिकट सफलतापूर्वक बुक हो गया!',
      );
  String ticketPassReadyBadge(String id) => pick(
        '$id • E-Pass & PDF Ready',
        '$id • ઈ-પાસ અને PDF તૈયાર',
        '$id • ई-पास और PDF तैयार',
      );
  String get seatDetailKey => pick('Seat', 'સીટ', 'सीट');
  String get busNoDetailKey => pick('Bus No', 'બસ નં.', 'बस नं.');
  String get departureDetailKey => pick('Departure', 'ઉપડવાનો સમય', 'प्रस्थान');
  String get tripDetailKey => pick('Trip', 'ટ્રિપ', 'ट्रिप');
  String get whatsappSendNumberLabel => pick(
        'WhatsApp Send Number (Mobile / Alternate WA)',
        'WhatsApp મોકલવાનો નંબર (મોબાઈલ / અલગ WA)',
        'WhatsApp भेजने का नंबर (मोबाइल / वैकल्पिक WA)',
      );
  String get resetBtn => pick('Reset', 'રીસેટ', 'रीसेट');
  String get enterDiffWhatsappHint => pick(
        'Enter WhatsApp number (if different)',
        'અલગ WhatsApp નંબર દાખલ કરો (જો અલગ હોય)',
        'WhatsApp नंबर दर्ज करें (यदि अलग हो)',
      );
  String get downloadSharePdfBtn =>
      pick('Download / Share PDF', 'PDF ડાઉનલોડ / શેર', 'PDF डाउनलोड / शेयर');
  String get printTicketBtn =>
      pick('Print Ticket', 'ટિકિટ પ્રિન્ટ કરો', 'टिकट प्रिंट करें');
  String get shareToWaBtn =>
      pick('Share to WA', 'WhatsApp માં શેર કરો', 'WhatsApp पर शेयर करें');
  String whatsappTicketMemoMsg({
    required String ticketId,
    required String busInfo,
    required String seatNo,
    required String tripId,
    required String boarding,
    required String timeInfo,
    required String drop,
    required String trackingUrl,
  }) =>
      pick(
        'Hello! Your digital bus ticket is ready.\nTicket ID: $ticketId$busInfo\nSeat No: $seatNo | Trip: $tripId\nBoarding: $boarding$timeInfo\nDrop: $drop\nTrack your live bus here: $trackingUrl',
        'નમસ્કાર! તમારો ડિજિટલ ટિકિટ મેમો તૈયાર છે.\nટિકિટ ID: $ticketId$busInfo\nસીટ નંબર: $seatNo | ટ્રિપ: $tripId\nબેસવાનું: $boarding$timeInfo\nઉતરવાનું: $drop\nલાઇવ બસ ટ્રેક કરવા અહીં ક્લિક કરો: $trackingUrl',
        'नमस्ते! आपका डिजिटल बस टिकट तैयार है।\nटिकट ID: $ticketId$busInfo\nसीट नंबर: $seatNo | ट्रिप: $tripId\nबोर्डिंग: $boarding$timeInfo\nड्रॉप: $drop\nलाइव बस ट्रैक करने के लिए यहाँ क्लिक करें: $trackingUrl',
      );
  String get pdfDownloadedAttachWaSnack => pick(
        'Ticket PDF downloaded — attach the PDF in the opened WhatsApp chat.',
        'ટિકિટ PDF ડાઉનલોડ થઈ ગઈ છે — ખુલેલી WhatsApp ચેટમાં PDF અટેચ કરો.',
        'टिकट PDF डाउनलोड हो गया है — खुले हुए WhatsApp चैट में PDF संलग्न करें।',
      );
  String get couldNotOpenWaPdfSnack => pick(
        'Could not open WhatsApp — use "Download / Share PDF" to share.',
        'WhatsApp ખોલી શકાયું નહીં — "PDF ડાઉનલોડ / શેર" બટન વાપરી PDF શેર કરો.',
        'WhatsApp नहीं खुल सका — शेयर करने के लिए "PDF डाउनलोड / शेयर" बटन उपयोग करें।',
      );
  String get selectScheduledTripRouteLabel => pick(
        'Select Scheduled Trip Route',
        'શેડ્યૂલ ટ્રિપ અને રૂટ પસંદ કરો',
        'निर्धारित ट्रिप रूट चुनें',
      );
  String get chooseBoardingStopHint => pick(
        'Choose boarding stop',
        'બેસવાનું સ્ટોપ પસંદ કરો',
        'बोर्डिंग स्टॉप चुनें',
      );
  String get selectTripRouteAboveFirstHint => pick(
        'Select trip route above first',
        'પહેલા ઉપરથી ટ્રિપ રૂટ પસંદ કરો',
        'पहले ऊपर से ट्रिप रूट चुनें',
      );
  String get boardingPointLabel =>
      pick('Boarding Point', 'બેસવાનું સ્ટોપ', 'बोर्डिंग पॉइंट');
  String searchStopsCountBtn(int n) =>
      pick('Search ($n stops)', 'શોધો ($n સ્ટોપ)', 'खोजें ($n स्टॉप)');
  String get searchBoardingStopTitle => pick(
        'Search Boarding Stop',
        'બેસવાનું સ્ટોપ શોધો',
        'बोर्डिंग स्टॉप खोजें',
      );
  String get chooseDropStopHint => pick(
        'Choose drop stop',
        'ઉતરવાનું સ્ટોપ પસંદ કરો',
        'ड्रॉप स्टॉप चुनें',
      );
  String stopsAfterHint(String safeBoarding) => pick(
        'Stops after $safeBoarding',
        '$safeBoarding પછીના સ્ટોપ્સ',
        '$safeBoarding के बाद के स्टॉप',
      );
  String get dropPointLabel =>
      pick('Drop Point', 'ઉતરવાનું ગામ / સ્ટોપ', 'ड्रॉप पॉइंट');
  String get searchDropStopTitle => pick(
        'Search Drop Stop',
        'ઉતરવાનું ગામ શોધો',
        'ड्रॉप स्टॉप खोजें',
      );
  String get passengerNameLabel =>
      pick('Passenger Name', 'પેસેન્જરનું નામ', 'यात्री का नाम');
  String get enterPassengerNameError => pick(
        'Please enter passenger name',
        'કૃપા કરીને પેસેન્જરનું નામ દાખલ કરો',
        'कृपया यात्री का नाम दर्ज करें',
      );
  String get phoneNumberLabel =>
      pick('Phone Number', 'મોબાઇલ નંબર', 'फ़ोन नंबर');
  String get enterPhoneNumberError => pick(
        'Please enter phone number',
        'કૃપા કરીને ફોન નંબર દાખલ કરો',
        'कृपया फ़ोन नंबर दर्ज करें',
      );
  String get enterValidPhoneError => pick(
        'Enter a valid phone number',
        'માન્ય ફોન નંબર દાખલ કરો',
        'मान्य फ़ोन नंबर दर्ज करें',
      );
  String get confirmSeatBookTicketBtn => pick(
        'Confirm Seat & Book Ticket',
        'સીટ કન્ફર્મ કરી ટિકિટ બુક કરો',
        'सीट कन्फर्म कर टिकट बुक करें',
      );
  String get selectSeatFrom2x2Seater => pick(
        'Select Seat from 2x2 Seater Coach',
        '2x2 સીટર કોચમાંથી સીટ પસંદ કરો',
        '2x2 सीटर कोच से सीट चुनें',
      );
  String get selectSeatFrom2x1Sleeper => pick(
        'Select Seat from Layout Berth (2x1 Sleeper)',
        '2x1 સ્લીપર કોચમાંથી બર્થ પસંદ કરો',
        '2x1 स्लीपर लेआउट से बर्थ चुनें',
      );
  String seatsFreeBanner(String? busNum, int rem, int total) => pick(
        busNum != null ? '$busNum • $rem/$total Seats Free' : '$rem/$total Seats Free',
        busNum != null ? '$busNum • $rem/$total સીટ ખાલી' : '$rem/$total સીટ ખાલી',
        busNum != null ? '$busNum • $rem/$total सीटें खाली' : '$rem/$total सीटें खाली',
      );
  String get noneSelected =>
      pick('None Selected', 'કોઈ પસંદ નથી', 'कोई चयनित नहीं');
  String selectedSeatsCount(int n, String joined) => pick(
        '$n Seat${n > 1 ? "s" : ""}: $joined',
        '$n સીટ: $joined',
        '$n सीट: $joined',
      );
  String get clearAllBtn =>
      pick('Clear all', 'બધી સાફ કરો', 'सभी हटाएं');
  String get tripAndRouteSection =>
      pick('Trip & Route', 'ટ્રિપ અને રૂટ', 'ट्रिप और रूट');
  String get selectRouteAboveInfo => pick(
        'First select Bus & Scheduled Trip Route above — Boarding and Drop stops will open for that route.',
        'પહેલા ઉપરથી Bus અને Scheduled Trip Route પસંદ કરો — તે રૂટ મુજબ જ Boarding અને Drop સ્ટોપ ખુલશે.',
        'पहले ऊपर से बस और निर्धारित ट्रिप रूट चुनें — उसी रूट के अनुसार बोर्डिंग और ड्रॉप स्टॉप खुलेंगे।',
      );
  String stopsKmSummary(int boardingCount, int dropCount, String distPart, String durPart) => pick(
        '• $boardingCount Boarding / $dropCount Drop stops$distPart$durPart',
        '• $boardingCount બોર્ડિંગ / $dropCount ડ્રોપ સ્ટોપ$distPart$durPart',
        '• $boardingCount बोर्डिंग / $dropCount ड्रॉप स्टॉप$distPart$durPart',
      );
  String busLateBookingBanner(int mins, String sched, String actual) => pick(
        'Bus is +$mins min late (Scheduled: $sched → Actual: $actual) — all stop timings updated.',
        'બસ +$mins મિનિટ મોડી છે (સમય: $sched → હાલ: $actual) — બધા સ્ટોપનો સમય અપડેટ કરેલ છે.',
        'बस +$mins मिनट देरी से है (निर्धारित: $sched → वास्तविक: $actual) — सभी स्टॉप का समय अपडेट किया गया है।',
      );
  String journeyDistanceSummary(String from, String to, String kmPart, String durPart) => pick(
        'Journey: $from → $to$kmPart$durPart',
        'મુસાફરી: $from → $to$kmPart$durPart',
        'यात्रा: $from → $to$kmPart$durPart',
      );
  String get differentWhatsappQuestion => pick(
        'Different WhatsApp Number? (Add alternate number if calling number is not on WA)',
        'અલગ WhatsApp નંબર? (કોલિંગ નંબર WhatsApp માં ન હોય તો અલગ નંબર નાખો)',
        'अलग WhatsApp नंबर? (यदि कॉलिंग नंबर WhatsApp पर नहीं है तो अलग नंबर डालें)',
      );
  String get alternateWhatsappLabel => pick(
        'Alternate WhatsApp Number',
        'અલગ WhatsApp નંબર',
        'वैकल्पिक WhatsApp नंबर',
      );
  String get enterAlternateWhatsappError => pick(
        'Enter alternate WhatsApp number',
        'અલગ WhatsApp નંબર દાખલ કરો',
        'वैकल्पिक WhatsApp नंबर दर्ज करें',
      );
  String get enterValidWhatsappError => pick(
        'Enter a valid WhatsApp number',
        'માન્ય WhatsApp નંબર દાખલ કરો',
        'मान्य WhatsApp नंबर दर्ज करें',
      );

  // Auth / Login / Service Errors & Notifications
  String get hubBackBtn => pick('Hub', 'હબ', 'हब');
  String get crewOperationsUpper =>
      pick('CREW OPERATIONS', 'ક્રૂ કામગીરી', 'क्रू संचालन');
  String get agencyWorkspaceUpper =>
      pick('AGENCY WORKSPACE', 'એજન્સી વર્કસ્પેસ', 'एजेंसी वर्कस्पेस');
  String get platformOwnerUpper =>
      pick('PLATFORM OWNER', 'પ્લેટફોર્મ માલિક', 'प्लेटफ़ॉर्म मालिक');
  String get newRegistrationHeading =>
      pick('New Registration', 'નવી નોંધણી', 'नया पंजीकरण');
  String get fillDetailsToCreateAccount => pick(
        'Please fill in your details to create an account',
        'કૃપા કરીને ખાતું બનાવવા માટે માહિતી ભરો',
        'खाता बनाने के लिए कृपया विवरण भरें',
      );
  String get securedMultiTenantAccess => pick(
        'Secured Multi-Tenant SaaS Access',
        'સુરક્ષિત મલ્ટી-ટેનન્ટ SaaS એક્સેસ',
        'सुरक्षित मल्टी-टेनेंट SaaS एक्सेस',
      );
  String get invalidCredentialsOrRole => pick(
        'Incorrect mobile number, PIN, or role mismatch',
        'ખોટો મોબાઇલ નંબર અથવા PIN / રોલ મેળ ખાતો નથી',
        'गलत मोबाइल नंबर, पिन या भूमिका मेल नहीं खाती',
      );
  String loginNotForRole(String role) => pick(
        'This login is not authorized for $role',
        'આ લોગિન $role માટે નથી',
        'यह लॉगिन $role के लिए नहीं है',
      );
  String get phoneAlreadyRegisteredErr => pick(
        'This phone number is already registered',
        'આ મોબાઈલ નંબર પહેલેથી રજીસ્ટર થયેલ છે',
        'यह मोबाइल नंबर पहले से पंजीकृत है',
      );
  String get weakPasswordErr => pick(
        'Password must be at least 6 characters',
        'પાસવર્ડ ઓછામાં ઓછો ૬ અંકનો હોવો જોઈએ',
        'पासवर्ड कम से कम 6 अक्षरों का होना चाहिए',
      );
  String authErrorMsg(Object msg) =>
      pick('Auth error: $msg', 'લોગિન ભૂલ: $msg', 'लॉगिन त्रुटि: $msg');
  String get incorrectPhoneOrPassword => pick(
        'Incorrect phone number or password',
        'મોબાઈલ નંબર અથવા પાસવર્ડ ખોટો છે',
        'मोबाइल नंबर या पासवर्ड गलत है',
      );
  String get staffProfileNotFound => pick(
        'Staff account profile not found',
        'સ્ટાફ એકાઉન્ટ માહિતી મળી નથી',
        'स्टाफ़ खाता प्रोफ़ाइल नहीं मिली',
      );
  String get agencyPendingApprovalErr => pick(
        'Your agency is pending Super Admin approval',
        'તમારી એજન્સી મંજૂરી માટે બાકી છે',
        'आपकी एजेंसी अनुमोदन के लिए लंबित है',
      );
  String get agencyBlockedErr => pick(
        'Your agency has been blocked',
        'તમારી એજન્સી બ્લોક કરેલી છે',
        'आपकी एजेंसी ब्लॉक कर दी गई है',
      );
  String get notifBusTrackingTitle => pick(
        'Yatra Pulse Live Tracking',
        'તમારી બસ ટ્રેક થઈ રહી છે',
        'आपकी बस लाइव ट्रैक हो रही है',
      );
  String get notifWaitingTripStart => pick(
        'Waiting for trip to start...',
        'ટ્રિપ શરૂ થવાની રાહ જોવાઈ રહી છે...',
        'ट्रिप शुरू होने की प्रतीक्षा है...',
      );
  String notifTripActiveContent(String tripId) => pick(
        'Live GPS active for Trip $tripId.',
        'ટ્રિપ $tripId નું લાઇવ લોકેશન ચાલુ છે.',
        'ट्रिप $tripId की लाइव लोकेशन चालू है।',
      );
  String get gpsDisabledTitle =>
      pick('GPS Disabled', 'જીપીએસ બંધ છે', 'GPS बंद है');
  String get gpsDisabledMsg => pick(
        'Please enable GPS (Location Services) on your phone to stream live bus location.',
        'તમારી બસનું લાઇવ લોકેશન ટ્રેક કરવા માટે કૃપા કરીને તમારા મોબાઇલ પર જીપીએસ ચાલુ કરો.',
        'लाइव बस लोकेशन ट्रैक करने के लिए कृपया अपने फ़ोन पर GPS (लोकेशन) चालू करें।',
      );
  String get permDeniedTitle =>
      pick('Permission Denied', 'પરમિશન નામંજૂર', 'अनुमति अस्वीकृत');
  String get permDeniedMsg => pick(
        'Location permission is required for live GPS tracking.',
        'લાઇવ ટ્રેકિંગ માટે લોકેશન પરમિશન આપવી ફરજિયાત છે.',
        'लाइव ट्रैकिंग के लिए लोकेशन अनुमति आवश्यक है।',
      );
  String get permBlockedTitle =>
      pick('Permission Blocked', 'પરમિશન બ્લોક છે', 'अनुमति ब्लॉक है');
  String get permBlockedMsg => pick(
        'Location permission is permanently denied. Please grant it manually in Phone Settings.',
        'લોકેશન પરમિશન હંમેશા માટે બ્લોક કરેલ છે. કૃપા કરીને ફોન સેટિંગ્સમાં જઈ પરમિશન આપો.',
        'लोकेशन अनुमति स्थायी रूप से ब्लॉक है। कृपया फ़ोन सेटिंग्स में जाकर अनुमति दें।',
      );
  String get gotItOk => pick('OK', 'સમજાઈ ગયું', 'ठीक है');

  // ---------------------------------------------------------------------------
  // Ticket Lifecycle: Cancel / Refund / Seat Change / Reschedule / Policy
  // ---------------------------------------------------------------------------
  String get perSeatFareLabel => pick(
        'Fare per Seat (₹)',
        'પ્રતિ સીટ ભાડું (₹)',
        'प्रति सीट किराया (₹)',
      );
  String totalFarePill(double total) => pick(
        'Total: ₹${total.toStringAsFixed(0)}',
        'કુલ: ₹${total.toStringAsFixed(0)}',
        'कुल: ₹${total.toStringAsFixed(0)}',
      );
  String get manageTicketBtn => pick('Manage', 'મેનેજ', 'मैनेज');
  String manageTicketTitle(String id) =>
      pick('Manage Ticket • $id', 'ટિકિટ મેનેજ • $id', 'टिकट मैनेज • $id');
  String get tabSeatStop =>
      pick('Seat / Stop', 'સીટ / સ્ટોપ', 'सीट / स्टॉप');
  String get tabReschedule =>
      pick('Date / Bus', 'તારીખ / બસ', 'तारीख / बस');
  String get tabCancelRefund =>
      pick('Cancel & Refund', 'કેન્સલ / રિફંડ', 'कैंसल / रिफंड');
  String get tabHistory => pick('History', 'હિસ્ટ્રી', 'इतिहास');

  String get currentBookingSummary =>
      pick('Current Booking', 'હાલનું બુકિંગ', 'वर्तमान बुकिंग');
  String get chooseNewSeatsLabel => pick(
        'Tap seats below to assign new seat(s)',
        'નવી સીટ આપવા નીચેની સીટ પર ટૅપ કરો',
        'नई सीट चुनने के लिए नीचे सीट पर टैप करें',
      );
  String get updatedTotalFareLabel => pick(
        'Updated Total Fare (₹)',
        'નવું કુલ ભાડું (₹)',
        'नया कुल किराया (₹)',
      );
  String get changeNoteHint => pick(
        'Optional note (e.g. Window seat request)',
        'નોંધ (દા.ત. બારીની સીટ વિનંતી)',
        'नोट (जैसे खिड़की वाली सीट अनुरोध)',
      );
  String get saveSeatStopChangesBtn => pick(
        'Save Seat & Stop Changes',
        'સીટ અને સ્ટોપ ફેરફાર સેવ કરો',
        'सीट और स्टॉप बदलाव सहेजें',
      );
  String seatStopUpdatedSnack(String id, String seats) => pick(
        'Ticket $id updated — Seat $seats saved.',
        'ટિકિટ $id અપડેટ થઈ — સીટ $seats સેવ થઈ.',
        'टिकट $id अपडेट हुआ — सीट $seats सहेजी गई।',
      );
  String get selectAtLeastOneSeatErr => pick(
        'Select at least one seat.',
        'ઓછામાં ઓછી એક સીટ પસંદ કરો.',
        'कम से कम एक सीट चुनें।',
      );

  String get targetTripRouteLabel => pick(
        'Move to Trip / Date',
        'નવી ટ્રિપ / તારીખ પસંદ કરો',
        'नई ट्रिप / तारीख चुनें',
      );
  String get selectTargetTripSeatHint => pick(
        'Pick seats on the target trip below',
        'નીચે નવી ટ્રિપમાંથી ખાલી સીટ પસંદ કરો',
        'नीचे नई ट्रिप में से खाली सीट चुनें',
      );
  String get rescheduleFeeInputLabel => pick(
        'Reschedule Charge (₹)',
        'રિશેડ્યૂલ ચાર્જ (₹)',
        'पुनर्निर्धारण शुल्क (₹)',
      );
  String get waiveFeeToggle => pick(
        'Free / Waive Reschedule Charge',
        'ફ્રી / રિશેડ્યૂલ ચાર્જ માફ કરો',
        'मुफ़्त / पुनर्निर्धारण शुल्क माफ़ करें',
      );
  String netAdjustmentLabel(double diff) => diff > 0
      ? pick(
          'Collect Extra: ₹${diff.toStringAsFixed(0)}',
          'વધુ લેવાના: ₹${diff.toStringAsFixed(0)}',
          'अतिरिक्त शुल्क: ₹${diff.toStringAsFixed(0)}',
        )
      : (diff < 0
          ? pick(
              'Adjust / Return: ₹${diff.abs().toStringAsFixed(0)}',
              'પરત / એડજસ્ટ: ₹${diff.abs().toStringAsFixed(0)}',
              'वापसी / समायोजन: ₹${diff.abs().toStringAsFixed(0)}',
            )
          : pick('No Extra Charge (₹0)', 'કોઈ વધારાનો ચાર્જ નહીં (₹0)', 'कोई अतिरिक्त शुल्क नहीं (₹0)'));
  String get confirmRescheduleBtn => pick(
        'Confirm Date / Trip Shift',
        'નવી ટ્રિપ / તારીખ કન્ફર્મ કરો',
        'तारीख / ट्रिप बदलाव कन्फर्म करें',
      );
  String ticketRescheduledSnack(String id, String tripId, String seats) => pick(
        'Ticket $id moved to $tripId ($seats)!',
        'ટિકિટ $id ટ્રિપ $tripId ($seats) માં શિફ્ટ થઈ!',
        'टिकट $id को ट्रिप $tripId ($seats) में शिफ्ट किया गया!',
      );

  String get cancellationScopeTitle =>
      pick('Cancellation Scope', 'કેન્સલેશન પ્રકાર', 'रद्दीकरण प्रकार');
  String get fullTicketCancelOpt =>
      pick('Cancel Full Ticket', 'આખી ટિકિટ રદ કરો', 'पूरा टिकट रद्द करें');
  String get partialSeatsCancelOpt =>
      pick('Partial (Selected Seats)', 'અમુક સીટ રદ કરો', 'आंशिक (चुनी हुई सीटें)');
  String get busCancelledFullRefundToggle => pick(
        'Trip Cancelled by Agency (100% Full Refund)',
        'એજન્સી દ્વારા ટ્રિપ રદ (૧૦૦% પૂરું રિફંડ)',
        'एजेंसी द्वारा बस रद्द (100% पूरा रिफंड)',
      );
  String get indianPolicyCalcTitle => pick(
        'Indian Policy Refund Breakdown',
        'ભારતીય નિયમ મુજબ રિફંડ ગણતરી',
        'भारतीय नीति के अनुसार रिफंड विवरण',
      );
  String slabTierLabel(String tierName, double hoursLeft) => switch (tierName) {
        'busCancelled' => pick(
            'Agency Trip Cancelled • 0% deduction',
            'એજન્સી ટ્રિપ રદ • ૦% કપાત',
            'एजेंसी ट्रिप रद्द • 0% कटौती',
          ),
        'alreadyBoarded' => pick(
            'Already Boarded (QR Scanned) • Not eligible',
            'બોર્ડિંગ થઈ ગયું (QR સ્કેન) • રિફંડ નહીં',
            'बोर्डिंग हो चुकी (QR स्कैन) • रिफंड नहीं',
          ),
        'hours24Plus' => pick(
            '24+ hrs before departure (${hoursLeft.toStringAsFixed(0)}h left)',
            '૨૪+ કલાક પહેલાં (${hoursLeft.toStringAsFixed(0)} કલાક બાકી)',
            'प्रस्थान से 24+ घंटे पहले (${hoursLeft.toStringAsFixed(0)} घंटे बाकी)',
          ),
        'hours12To24' => pick(
            '12–24 hrs before departure (${hoursLeft.toStringAsFixed(1)}h left)',
            '૧૨–૨૪ કલાક પહેલાં (${hoursLeft.toStringAsFixed(1)} કલાક બાકી)',
            'प्रस्थान से 12–24 घंटे पहले (${hoursLeft.toStringAsFixed(1)} घंटे बाकी)',
          ),
        'hours4To12' => pick(
            '4–12 hrs before departure (${hoursLeft.toStringAsFixed(1)}h left)',
            '૪–૧૨ કલાક પહેલાં (${hoursLeft.toStringAsFixed(1)} કલાક બાકી)',
            'प्रस्थान से 4–12 घंटे पहले (${hoursLeft.toStringAsFixed(1)} घंटे बाकी)',
          ),
        _ => pick(
            'Under 4 hrs / Departed (${hoursLeft < 0 ? 0 : hoursLeft.toStringAsFixed(1)}h left)',
            '૪ કલાકથી ઓછો સમય / ઉપડી ગઈ',
            '4 घंटे से कम / बस रवाना',
          ),
      };
  String get sliceFareLabel =>
      pick('Seat(s) Fare', 'સીટનું ભાડું', 'सीट किराया');
  String cancellationFeePctLabel(int pct) => pick(
        'Cancellation Charge ($pct%)',
        'કેન્સલેશન ચાર્જ ($pct%)',
        'रद्दीकरण शुल्क ($pct%)',
      );
  String get refundAmountLabel =>
      pick('Refundable Amount', 'પરત મળતી રકમ', 'वापसी योग्य राशि');
  String get overrideRefundLabel => pick(
        'Custom Refund Override (₹)',
        'કસ્ટમ રિફંડ રકમ (₹)',
        'कस्टम रिफंड राशि (₹)',
      );
  String get refundMethodFieldLabel =>
      pick('Refund Mode', 'રિફંડ મોડ', 'रिफंड माध्यम');
  String get refundCashOpt => pick('Cash', 'કેશ', 'नकद (Cash)');
  String get refundUpiOpt => pick('UPI', 'UPI', 'UPI');
  String get refundBankOpt => pick('Bank / Online', 'બેંક / ઓનલાઇન', 'बैंक / ऑनलाइन');
  String get markRefundedNowOpt => pick(
        'Mark Refund Paid Immediately',
        'રિફંડ ચૂકવાઈ ગયું તરીકે તરત માર્ક કરો',
        'रिफंड तुरंत भुगतान चिह्नित करें',
      );
  String get cancellationReasonFieldLabel => pick(
        'Reason (optional)',
        'કારણ (વૈકલ્પિક)',
        'कारण (वैकल्पिक)',
      );
  String get confirmCancelTicketBtn => pick(
        'Confirm Cancellation & Free Seat',
        'ટિકિટ રદ કરો અને સીટ ખાલી કરો',
        'टिकट रद्द करें और सीट खाली करें',
      );
  String ticketCancelledRefundSnack(String id, String seats, double refund) =>
      pick(
        'Ticket $id ($seats) cancelled • Seat freed • Refund ₹${refund.toStringAsFixed(0)}',
        'ટિકિટ $id ($seats) રદ થઈ • સીટ ખાલી થઈ • રિફંડ ₹${refund.toStringAsFixed(0)}',
        'टिकट $id ($seats) रद्द • सीट खाली हुई • रिफंड ₹${refund.toStringAsFixed(0)}',
      );

  String get filterActiveBookings =>
      pick('Active Bookings', 'સક્રિય બુકિંગ', 'सक्रिय बुकिंग');
  String get filterCancelledRefunds =>
      pick('Cancelled & Refunds', 'રદ અને રિફંડ', 'रद्द और रिफंड');
  String get filterPassengerRequests =>
      pick('Passenger Requests', 'પેસેન્જર વિનંતીઓ', 'यात्री अनुरोध');
  String get refundPendingChip =>
      pick('REFUND PENDING', 'રિફંડ બાકી', 'रिफंड लंबित');
  String refundPaidChip(String method) => pick(
        'REFUNDED${method.isNotEmpty ? " ($method)" : ""}',
        'રિફંડ ચૂકવાયું${method.isNotEmpty ? " ($method)" : ""}',
        'रिफंड हो गया${method.isNotEmpty ? " ($method)" : ""}',
      );
  String get markRefundPaidBtn =>
      pick('Mark Refund Paid', 'રિફંડ ચૂકવ્યું માર્ક કરો', 'रिफंड भुगतान दर्ज करें');
  String get sendWaUpdateBtn =>
      pick('WA Update', 'WA અપડેટ', 'WA अपडेट');
  String get noCancelledTicketsYet => pick(
        'No cancelled tickets on this trip',
        'આ ટ્રિપમાં કોઈ ટિકિટ રદ થયેલી નથી',
        'इस ट्रिप में कोई रद्द टिकट नहीं है',
      );
  String get noPassengerRequestsYet => pick(
        'No passenger change or cancel requests',
        'પેસેન્જર તરફથી કોઈ ફેરફાર કે કેન્સલ વિનંતી નથી',
        'यात्री की ओर से कोई बदलाव या रद्दीकरण अनुरोध नहीं है',
      );
  String get approveManageBtn =>
      pick('Review & Apply', 'તપાસી લાગુ કરો', 'समीक्षा कर लागू करें');
  String get rejectReqBtn => pick('Reject', 'નામંજૂર', 'अस्वीकार करें');

  String get cancellationPolicySectionTitle => pick(
        'CANCELLATION & RESCHEDULE POLICY',
        'કેન્સલેશન અને રિશેડ્યૂલ નિયમો',
        'रद्दीकरण और पुनर्निर्धारण नीति',
      );
  String get tier24PlusFieldLabel =>
      pick('24+ hrs Fee %', '૨૪+ કલાક ચાર્જ %', '24+ घंटे शुल्क %');
  String get tier12To24FieldLabel =>
      pick('12–24 hrs Fee %', '૧૨–૨૪ કલાક ચાર્જ %', '12–24 घंटे शुल्क %');
  String get tier4To12FieldLabel =>
      pick('4–12 hrs Fee %', '૪–૧૨ કલાક ચાર્જ %', '4–12 घंटे शुल्क %');
  String get tierUnder4FieldLabel =>
      pick('< 4 hrs Fee %', '< ૪ કલાક ચાર્જ %', '< 4 घंटे शुल्क %');
  String get policyRescheduleFeeLabel =>
      pick('Reschedule Fee (₹)', 'રિશેડ્યૂલ ફી (₹)', 'पुनर्निर्धारण शुल्क (₹)');
  String get policyMinHoursLabel =>
      pick('Min Hours to Shift', 'શિફ્ટ માટે ઓછામાં ઓછા કલાક', 'शिफ्ट हेतु न्यूनतम घंटे');
  String get allowPassengerRequestsToggle => pick(
        'Allow Passenger Change / Cancel Requests',
        'પેસેન્જરને ટ્રેકિંગ પેજ પરથી ફેરફાર/રદ વિનંતી મોકલવા દો',
        'यात्रियों को ट्रैकिंग पेज से बदलाव/रद्द अनुरोध की अनुमति दें',
      );
  String get savePolicyBtn =>
      pick('Save Policy', 'નિયમો સેવ કરો', 'नीति सहेजें');
  String get policySavedSnack => pick(
        'Indian cancellation & reschedule policy saved!',
        'કેન્સલેશન અને રિશેડ્યૂલ નિયમો સેવ થઈ ગયા!',
        'रद्दीकरण और पुनर्निर्धारण नीति सहेजी गई!',
      );

  // Passenger Side & Driver Validator Cancellation/Request Copy
  String get cancelOrModifyBtn =>
      pick('Modify / Cancel', 'ફેરફાર / કેન્સલ', 'बदलाव / रद्द');
  String get ticketCancelledBannerTitle =>
      pick('TICKET CANCELLED', 'આ ટિકિટ રદ થયેલી છે', 'टिकट रद्द कर दिया गया है');
  String ticketCancelledBannerDesc(double fee, double refund, String statusLabel) => pick(
        'This ticket was cancelled ($statusLabel • Fee ₹${fee.toStringAsFixed(0)}, Refund ₹${refund.toStringAsFixed(0)}).',
        'આ ટિકિટ કેન્સલ થઈ ગઈ છે ($statusLabel • કપાત ₹${fee.toStringAsFixed(0)}, રિફંડ ₹${refund.toStringAsFixed(0)}).',
        'यह टिकट रद्द हो चुका है ($statusLabel • शुल्क ₹${fee.toStringAsFixed(0)}, रिफंड ₹${refund.toStringAsFixed(0)})।',
      );
  String get requestModifyCancelTitle => pick(
        'Modify or Cancel Ticket',
        'ટિકિટ ફેરફાર / કેન્સલ વિનંતી',
        'टिकट बदलाव / रद्दीकरण अनुरोध',
      );
  String get requestTypeLabel =>
      pick('What would you like to do?', 'તમે શું કરવા માંગો છો?', 'आप क्या करना चाहते हैं?');
  String get reqCancelOpt =>
      pick('Cancel Ticket', 'ટિકિટ રદ કરવી છે', 'टिकट रद्द करें');
  String get reqSeatChangeOpt =>
      pick('Change Seat', 'સીટ બદલવી છે', 'सीट बदलनी है');
  String get reqRescheduleOpt =>
      pick('Change Date / Bus', 'તારીખ / બસ બદલવી છે', 'तारीख / बस बदलनी है');
  String get preferredSeatsFieldLabel => pick(
        'Preferred Seat(s) / Stop (e.g. U2 or Kamrej)',
        'પસંદગીની સીટ / સ્ટોપ (દા.ત. U2 કે કામરેજ)',
        'पसंदीदा सीट / स्टॉप (जैसे U2 या कामरेज)',
      );
  String get preferredDateTripFieldLabel => pick(
        'Preferred New Date / Timing (e.g. Tomorrow 8 PM)',
        'નવી તારીખ / સમય (દા.ત. આવતીકાલે ૮ વાગ્યે)',
        'नई तारीख / समय (जैसे कल रात 8 बजे)',
      );
  String get passengerReasonFieldLabel => pick(
        'Reason / Message for Agency',
        'ટ્રાવેલ્સ માટે કારણ / સંદેશ',
        'एजेंसी के लिए कारण / संदेश',
      );
  String get submitRequestToAgencyBtn => pick(
        'Submit Request to Agency',
        'એજન્સીને વિનંતી મોકલો',
        'एजेंसी को अनुरोध भेजें',
      );
  String get requestSentSuccessSnack => pick(
        'Request sent to the travel agency! They will confirm shortly.',
        'તમારી વિનંતી ટ્રાવેલ એજન્સીને મોકલાઈ ગઈ છે!',
        'आपका अनुरोध ट्रैवल एजेंसी को भेज दिया गया है!',
      );
  String formatRequestType(String type) => switch (type.trim()) {
        'seatChange' => reqSeatChangeOpt,
        'reschedule' => reqRescheduleOpt,
        _ => pick('Cancel', 'રદ કરો', 'रद्द करें'),
      };

  String requestStatusLine(String type, String status) => pick(
        'Latest Request (${formatRequestType(type)}): $status',
        'તાજેતરની વિનંતી (${formatRequestType(type)}): $status',
        'नवीनतम अनुरोध (${formatRequestType(type)}): $status',
      );
  String get ticketCancelledScanTitle =>
      pick('Ticket Cancelled!', 'ટિકિટ કેન્સલ થયેલ છે!', 'टिकट रद्द किया जा चुका है!');
  String get ticketCancelledScanSub => pick(
        'This QR ticket was cancelled and is no longer valid for boarding.',
        'આ QR ટિકિટ રદ થઈ ગઈ છે અને મુસાફરી માટે માન્ય નથી.',
        'यह QR टिकट रद्द हो चुका है और यात्रा के लिए मान्य नहीं है।',
      );
  String get noHistoryYet =>
      pick('No modifications recorded yet.', 'હજુ સુધી કોઈ ફેરફાર નોંધાયો નથી.', 'अभी तक कोई बदलाव दर्ज नहीं हुआ।');

  String waCancellationReceiptText({
    required String passengerName,
    required String agencyName,
    required String ticketId,
    required String seats,
    required double fee,
    required double refund,
    required String refundStatus,
  }) =>
      pick(
        'Hello $passengerName,\nYour ticket $ticketId with $agencyName (Seat: $seats) has been CANCELLED.\nCancellation Fee: ₹${fee.toStringAsFixed(0)}\nRefund Amount: ₹${refund.toStringAsFixed(0)} ($refundStatus)',
        'નમસ્તે $passengerName,\nતમારી $agencyName ની ટિકિટ $ticketId (સીટ: $seats) રદ (CANCELLED) કરવામાં આવી છે.\nકેન્સલેશન ચાર્જ: ₹${fee.toStringAsFixed(0)}\nરિફંડ રકમ: ₹${refund.toStringAsFixed(0)} ($refundStatus)',
        'नमस्ते $passengerName,\n$agencyName के साथ आपका टिकट $ticketId (सीट: $seats) रद्द (CANCELLED) कर दिया गया है।\nरद्दीकरण शुल्क: ₹${fee.toStringAsFixed(0)}\nरिफंड राशि: ₹${refund.toStringAsFixed(0)} ($refundStatus)',
      );

  String waTicketModifiedText({
    required String passengerName,
    required String agencyName,
    required String ticketId,
    required String seats,
    required String boarding,
    required String drop,
    required String trackingUrl,
  }) =>
      pick(
        'Hello $passengerName,\nYour $agencyName ticket $ticketId is UPDATED:\nSeat: $seats\nRoute: $boarding → $drop\nLive Tracking: $trackingUrl',
        'નમસ્તે $passengerName,\nતમારી $agencyName ની ટિકિટ $ticketId અપડેટ થઈ છે:\nનવી સીટ: $seats\nસ્ટોપ: $boarding → $drop\nલાઇવ ટ્રેકિંગ: $trackingUrl',
        'नमस्ते $passengerName,\n$agencyName का आपका टिकट $ticketId अपडेट हो गया है:\nसीट: $seats\nरूट: $boarding → $drop\nलाइव ट्रैकिंग: $trackingUrl',
      );

  String get subAdminRole => pick('Sub-Admin', 'સબ-એડમિન', 'सब-एडमिन');
  String get subAdminsTab => pick('Sub-Admins', 'સબ-એડમિન', 'सब-एडमिन');
  String get subAdminsManagement =>
      pick('Sub-Admin Management', 'સબ-એડમિન મેનેજમેન્ટ', 'सब-एडमिन प्रबंधन');
  String get addSubAdmin => pick('Add Sub-Admin', 'નવો સબ-એડમિન ઉમેરો', 'नया सब-एडमिन जोड़ें');
  String get subAdminDialogTitle =>
      pick('Create Sub-Admin', 'નવો સબ-એડમિન બનાવો', 'नया सब-एडमिन बनाएं');
  String get subAdminDialogSubtitle => pick(
        'Can register & manage agencies, drivers and conductors across the platform.',
        'પ્લેટફોર્મ પર એજન્સીઓ, ડ્રાઇવર અને કંડક્ટર રજીસ્ટર તથા મેનેજ કરી શકે છે.',
        'प्लेटफ़ॉर्म पर एजेंसियाँ, ड्राइवर और कंडक्टर रजिस्टर व मैनेज कर सकते हैं।',
      );
  String get noSubAdminsFound =>
      pick('No sub-admins created yet.', 'હજુ સુધી કોઈ સબ-એડમિન બનાવ્યો નથી.', 'अभी तक कोई सब-एडमिन नहीं बनाया गया है।');
  String get subAdminCreatedSnack =>
      pick('Sub-Admin created successfully.', 'સબ-એડમિન સફળતાપૂર્વક બનાવાયો.', 'सब-एडमिन सफलतापूर्वक बनाया गया।');
  String get adminManagedNotice => pick(
        'Accounts are provisioned by your Agency or App Owner',
        'એકાઉન્ટ માત્ર તમારી એજન્સી અથવા એપ ઓનર દ્વારા જ બનાવવામાં આવે છે',
        'खाते केवल आपकी एजेंसी या ऐप ओनर द्वारा बनाए जाते हैं',
      );

  // ---------------------------------------------------------------------------
  // Subscription Plans & Bus Quota Enforcement
  // ---------------------------------------------------------------------------
  String get plansTab => pick('Plans', 'પ્લાન્સ', 'प्लान');
  String get plansManagement =>
      pick('Subscription Plans', 'સબ્સ્ક્રિપ્શન પ્લાન્સ', 'सब्सक्रिप्शन प्लान');
  String get addPlan => pick('Add Plan', 'નવો પ્લાન ઉમેરો', 'नया प्लान जोड़ें');
  String get editPlan => pick('Edit Plan', 'પ્લાન સુધારો', 'प्लान संपादित करें');
  String get createPlanTitle =>
      pick('Create Subscription Plan', 'નવો પ્લાન બનાવો', 'नया प्लान बनाएं');
  String get editPlanTitle =>
      pick('Edit Subscription Plan', 'પ્લાન એડિટ કરો', 'प्लान संपादित करें');
  String get customPlanLabel => pick('Custom Plan', 'કસ્ટમ પ્લાન', 'कस्टम प्लान');
  String get unlimitedBuses => pick('Unlimited Buses', 'અનલિમિટેડ બસ', 'अनलिमिटेड बसें');
  String get unlimitedCrew =>
      pick('Unlimited Drivers & Conductors', 'અનલિમિટેડ ડ્રાઇવર અને કંડક્ટર', 'अनलिमिटेड ड्राइवर व कंडक्टर');
  String maxBusesCount(int count) => count <= 0
      ? unlimitedBuses
      : pick(
          count == 1 ? 'Up to 1 Bus' : 'Up to $count Buses',
          'મહત્તમ $count બસ',
          'अधिकतम $count बसें',
        );
  String get assignSubscriptionPlanSection =>
      pick('SUBSCRIPTION & BUS LIMIT', 'સબ્સ્ક્રિપ્શન અને બસ લિમિટ', 'सब्सक्रिप्शन व बस लिमिट');
  String get changePlanBtn =>
      pick('Assign / Custom Plan', 'પ્લાન બદલો / Custom', 'प्लान बदलें / Custom');
  String get noPlansFound =>
      pick('No plans configured yet.', 'હજુ સુધી કોઈ પ્લાન નથી.', 'अभी तक कोई प्लान नहीं है।');
  String get planExpiredBadge =>
      pick('Plan Expired', 'પ્લાન પૂરો થયો', 'प्लान समाप्त');
  String get busLimitReachedTitle =>
      pick('Bus Limit Reached', 'બસ લિમિટ પૂરી થઈ', 'बस सीमा पूरी हो गई');
  String busLimitReachedMsg(int current, int max, String planName) => pick(
        'Your "$planName" plan allows up to $max buses ($current/$max used). Contact App Owner to upgrade or switch to a Custom Plan.',
        'તમારા "$planName" પ્લાનમાં મહત્તમ $max બસની લિમિટ છે ($current/$max વપરાઈ ગઈ છે). વધુ બસ ઉમેરવા એપ ઓનર પાસે પ્લાન અપગ્રેડ કે Custom Plan કરાવો.',
        'आपके "$planName" प्लान में अधिकतम $max बसों की सीमा है ($current/$max उपयोग)। अधिक बसों के लिए ऐप ओनर से प्लान अपग्रेड कराएं।',
      );

  // ---------------------------------------------------------------------------
  // Per-Seat Boarding/Drop Overrides & Local Crew Stop Proximity Alerts
  // ---------------------------------------------------------------------------
  String get differentStopsPerSeatQuestion => pick(
        'Different pickup/drop stop per seat?',
        'દરેક સીટ માટે અલગ પિકઅપ/ડ્રોપ સ્ટોપ છે?',
        'प्रत्येक सीट के लिए अलग पिकअप/ड्रॉप स्टॉप है?',
      );
  String perSeatStopsTitle(String seat) => pick(
        'Seat $seat Stops',
        'સીટ $seat ના સ્ટોપ',
        'सीट $seat के स्टॉप',
      );
  String get markPickedBtn => pick('Mark Picked', 'બેસાડ્યા ✓', 'पिकअप ✓');
  String get pickedLabel => pick('Picked', 'બેઠા', 'पिकअप हुआ');
  String get markDroppedBtn => pick('Mark Dropped', 'ઉતાર્યા ✓', 'ड्रॉप ✓');
  String get droppedLabel => pick('Dropped', 'ઉતર્યા', 'ड्रॉप हुआ');
  String get nextPickupBadge => pick('NEXT PICKUP', 'આગળ પિકઅપ', 'अगला पिकअप');
  String get nextDropBadge => pick('NEXT DROP', 'આગળ ડ્રોપ', 'अगला ड्रॉप');
  String get openMemoBtn => pick('Open Memo', 'મેમો ખોલો', 'मेमो खोलें');
  String get dismissBtn => pick('Dismiss', 'બંધ કરો', 'बंद करें');
  String get callPassengerTooltip =>
      pick('Call Passenger', 'યાત્રીને કોલ કરો', 'यात्री को कॉल करें');
  String pickupAlertTitle(String stopName) => pick(
        'Next Pickup: $stopName',
        'આગળ પિકઅપ: $stopName',
        'अगला पिकअप: $stopName',
      );
  String dropAlertTitle(String stopName) => pick(
        'Next Drop: $stopName',
        'આગળ ડ્રોપ: $stopName',
        'अगला ड्रॉप: $stopName',
      );
  String pickupAlertSummary(int count, String passengerList) => pick(
        '$count pending to board • $passengerList',
        '$count યાત્રી બેસાડવાના બાકી • $passengerList',
        '$count यात्री बैठाने बाकी • $passengerList',
      );
  String dropAlertSummary(int count, String passengerList) => pick(
        '$count to drop here • $passengerList',
        '$count યાત્રી અહીં ઉતારવાના છે • $passengerList',
        '$count यात्री यहाँ उतारने हैं • $passengerList',
      );
  String seatAndNameChip(String seat, String name) => pick(
        'Seat $seat — $name',
        'સીટ/સોફા $seat — $name',
        'सीट $seat — $name',
      );
  String get previewStopAlertBtn =>
      pick('Test Stop Alert', 'ટેસ્ટ એલર્ટ', 'टेस्ट अलर्ट');

  // ---------------------------------------------------------------------------
  // Highway SOS / 24x7 Night Emergency Alerts & Watch Mode
  // ---------------------------------------------------------------------------
  String get busLabel => pick('Bus', 'બસ', 'बस');
  String get routeLabel => pick('Route', 'રૂટ', 'रूट');
  String get sosAlarmHeader => pick(
        'URGENT BUS SOS ALERT',
        'તાત્કાલિક બસ SOS અલાર્મ',
        'तत्काल बस SOS अलार्म',
      );
  String sosNotificationTitle(String bus, String type) => pick(
        '🚨 SOS: $bus — $type',
        '🚨 SOS: $bus — $type',
        '🚨 SOS: $bus — $type',
      );
  String sosTypeLabel(String type) => switch (type.toLowerCase()) {
        'accident' => pick('Highway Accident', 'હાઇવે એક્સિડેન્ટ', 'हाईवे दुर्घटना'),
        'medical' => pick('Medical Emergency', 'મેડિકલ ઇમરજન્સી', 'मेडिकल इमरजेंसी'),
        'traffic' => pick('Highway Block / Traffic', 'હાઇવે ટ્રાફિક બ્લોક', 'हाईवे ट्रैफिक ब्लॉक'),
        _ => pick('Bus Breakdown / Puncture', 'બસ બ્રેકડાઉન / પંચર', 'बस ब्रेकडाउन / पंचर'),
      };
  String sosPublicUpdateTitle(String type) => switch (type.toLowerCase()) {
        'traffic' => pick('Highway Traffic Update', 'હાઇવે ટ્રાફિક અપડેટ', 'हाईवे ट्रैफिक अपडेट'),
        'medical' => pick('Medical Stop Update', 'મેડિકલ સહાય સ્ટોપ', 'मेडिकल सहायता स्टॉप'),
        _ => pick('Bus Service Update', 'બસ સર્વિસ અપડેટ', 'बस सेवा अपडेट'),
      };
  String sosPublicCalmMessage(String type, int delayMinutes) => switch (type.toLowerCase()) {
        'traffic' => pick(
            'Heavy highway traffic ahead. Expected delay ~$delayMinutes min. Crew is monitoring live.',
            'આગળ હાઇવે પર ટ્રાફિક છે. અંદાજે $delayMinutes મિનિટ મોડું થઈ શકે છે. બસ સ્ટાફ લાઇવ અપડેટ રાખી રહ્યો છે.',
            'आगे हाईवे पर ट्रैफिक है। लगभग $delayMinutes मिनट देरी हो सकती है। बस स्टाफ अपडेट कर रहा है।',
          ),
        'medical' => pick(
            'Brief halt for passenger medical assistance (~$delayMinutes min delay). Agency team is coordinating.',
            'યાત્રીની મેડિકલ સહાય માટે બસ રોકાયેલ છે (~$delayMinutes મિનિટ મોડું). એજન્સી ટીમ મદદમાં છે.',
            'यात्री की मेडिकल सहायता के लिए बस रुकी है (~$delayMinutes मिनट देरी). एजेंसी टीम मदद कर रही है।',
          ),
        _ => pick(
            'Technical assistance underway. Estimated delay ~$delayMinutes min; backup arrangements active if needed.',
            'ટેકનિકલ સહાય ચાલુ છે. અંદાજે $delayMinutes મિનિટ મોડું થઈ શકે છે; જરૂર પડ્યે બેકઅપ બસની વ્યવસ્થા થઈ રહી છે.',
            'तकनीकी सहायता जारी है। अनुमानित देरी ~$delayMinutes मिनट; आवश्यकता पड़ने पर बैकअप बस की व्यवस्था की जा रही है।',
          ),
      };
  String get sosButtonLabel => pick('SOS / Help', 'SOS / ઇમરજન્સી', 'SOS / आपातकाल');
  String get sosSheetTitle => pick(
        'Highway Emergency SOS',
        'હાઇવે ઇમરજન્સી SOS',
        'हाईवे आपातकालीन SOS',
      );
  String get sosSheetSubtitle => pick(
        '1-tap alarm to agency 24x7 with live GPS pin & direct calls',
        'લાઇવ GPS પિન સાથે એજન્સીને ૧-ટેપ ૨૪x૭ અલાર્મ અને સીધો કોલ',
        'लाइव GPS पिन के साथ एजेंसी को 1-टैप 24x7 अलार्म और सीधी कॉल',
      );
  String sosLocationCaptured(double lat, double lng) => pick(
        'Live GPS Ready: ${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}',
        'લાઇવ GPS તૈયાર: ${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}',
        'लाइव GPS तैयार: ${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}',
      );
  String get sosLocationPending => pick(
        'Capturing live GPS coordinates...',
        'લાઇવ GPS લોકેશન મેળવી રહ્યા છીએ...',
        'लाइव GPS लोकेशन प्राप्त हो रही है...',
      );
  String get sosLocationUnavailable => pick(
        'GPS unavailable (call agency directly)',
        'GPS ઉપલબ્ધ નથી (સીધો એજન્સીને કોલ કરો)',
        'GPS उपलब्ध नहीं (एजेंसी को सीधे कॉल करें)',
      );
  String get sosNoteLabel => pick('Quick Note (Optional)', 'ટૂંકી વિગત (વૈકલ્પિક)', 'संक्षिप्त विवरण (वैकल्पिक)');
  String get sosNoteHint => pick(
        'e.g. Rear tyre puncture near toll plaza',
        'દા.ત. ટોલ પ્લાઝા પાસે ટાયર પંચર થયું છે',
        'जैसे टोल प्लाजा के पास टायर पंचर',
      );
  String get sosPresetTyre => pick('Tyre puncture', 'ટાયર પંચર', 'टायर पंचर');
  String get sosPresetEngine => pick('Engine issue', 'એન્જિન ખામી', 'इंजन समस्या');
  String get sosPresetTraffic => pick('Highway jam', 'હાઇવે ટ્રાફિક જામ', 'हाईवे जाम');
  String get sosPresetMedical => pick('Medical help', 'મેડિકલ મદદ', 'मेडिकल मदद');
  String get sosSendBtn => pick('Send Live SOS Alarm', 'લાઇવ SOS અલાર્મ મોકલો', 'लाइव SOS अलार्म भेजें');
  String get sosSentTitle => pick(
        'SOS Alarm Active — Agency Alerted!',
        'SOS અલાર્મ ચાલુ — એજન્સીને જાણ થઈ ગઈ!',
        'SOS अलार्म सक्रिय — एजेंसी को अलर्ट भेजा गया!',
      );
  String get sosCallNightHelpline => pick(
        'Call Night / 24x7 Helpline',
        'રાત્રિ / ૨૪x૭ હેલ્પલાઇન કોલ',
        'रात्रि / 24x7 हेल्पलाइन कॉल',
      );
  String get sosCallBackupHelpline => pick(
        'Call Backup Helpline',
        'બેકઅપ હેલ્પલાઇન કોલ',
        'बैकअप हेल्पलाइन कॉल',
      );
  String get sosShareWhatsAppBtn => pick(
        'WhatsApp Live Pin',
        'WhatsApp લાઇવ પિન',
        'WhatsApp लाइव पिन',
      );
  String get sosShareSmsBtn => pick(
        'SMS Pin (Low Net)',
        'SMS પિન (ઓછું નેટ)',
        'SMS पिन (कम नेटवर्क)',
      );
  String get sosCallPolice112 => pick('Call 112 Police', '૧૧૨ પોલીસ', '112 पुलिस');
  String get sosCallAmbulance108 => pick('Call 108 Medical', '૧૦૮ એમ્બ્યુલન્સ', '108 एम्बुलेंस');
  String get sosResolveBtn => pick('Mark Resolved', 'સમસ્યા ઉકેલાઈ', 'समस्या हल हुई');
  String get sosResolvedSnack => pick(
        'SOS alert marked resolved.',
        'SOS અલાર્મ પૂર્ણ/ઉકેલાયેલ જાહેર થયો.',
        'SOS अलार्म हल किया गया।',
      );
  String get sosAcknowledgeBtn => pick('Acknowledge', 'સ્વીકારો', 'स्वीकार करें');
  String get sosMuteAlarmBtn => pick('Mute Ring', 'અવાજ બંધ', 'आवाज़ बंद');
  String get sosOpenMapPinBtn => pick('Open Map Pin', 'મેપ પિન ખોલો', 'मैप पिन खोलें');
  String get sosCallDriverBtn => pick('Call Driver', 'ડ્રાઇવરને કોલ', 'ड्राइवर को कॉल');
  String get sosActiveBadge => pick('LIVE SOS', 'લાઇવ SOS', 'लाइव SOS');
  String get sosAcknowledgedBadge => pick('ACKNOWLEDGED', 'સ્વીકારેલ', 'स्वीकृत');
  String get nightWatchToggleLabel => pick('Night SOS Watch', 'નાઇટ SOS વોચ', 'नाइट SOS वॉच');
  String get nightWatchOnSnack => pick(
        'Night SOS Watch ON — high-priority push & red alarm ring active.',
        'નાઇટ SOS વોચ ચાલુ — ૨૪x૭ લાલ અલાર્મ અને પુશ એલર્ટ સક્રિય.',
        'नाइट SOS वॉच चालू — 24x7 लाल अलार्म और पुश अलर्ट सक्रिय।',
      );
  String get nightWatchOffSnack => pick(
        'Night SOS Watch turned off.',
        'નાઇટ SOS વોચ બંધ કરાયું.',
        'नाइट SOS वॉच बंद किया गया।',
      );
  String get nightEmergencySectionTitle => pick(
        '24x7 NIGHT EMERGENCY & SOS HELPLINE',
        '૨૪x૭ રાત્રિ ઇમરજન્સી અને SOS હેલ્પલાઇન',
        '24x7 रात्रि आपातकालीन व SOS हेल्पलाइन',
      );
  String get nightEmergencyPhoneLabel => pick(
        'Night / 24x7 Emergency Phone',
        'રાત્રિ / ૨૪x૭ ઇમરજન્સી ફોન',
        'रात्रि / 24x7 आपातकालीन फ़ोन',
      );
  String get nightEmergencyPhoneHint => pick(
        'e.g. 9876543210 (fallback: Agency Phone)',
        'દા.ત. 9876543210 (ન હોય તો એજન્સી ફોન)',
        'उदा. 9876543210 (न हो तो एजेंसी फ़ोन)',
      );
  String get backupHelplinePhoneLabel => pick(
        'Backup / Garage Helpline (Optional)',
        'બેકઅપ / ગેરેજ હેલ્પલાઇન (વૈકલ્પિક)',
        'बैकअप / गैरेज हेल्पलाइन (वैकल्पिक)',
      );
  String get nightEmergencyHintBanner => pick(
        'When your office is closed at night, Crew SOS sends high-priority push alerts, rings Night Watch devices, and opens 1-tap Call + WhatsApp GPS Pin to this number.',
        'રાત્રે ઓફિસ બંધ હોય ત્યારે ડ્રાઇવર SOS દબાવતાં જ આ નંબર પર સીધો કોલ, WhatsApp GPS પિન, Night Watch રિંગ અને પુશ નોટિફિકેશન જશે.',
        'रात में ऑफिस बंद होने पर क्रू SOS दबाने से इस नंबर पर सीधी कॉल, WhatsApp GPS पिन, नाइट वॉच रिंग और पुश नोटिफिकेशन जाएगा।',
      );
  String get sosLivePinLabel => pick('Live GPS Pin', 'લાઇવ GPS પિન', 'लाइव GPS पिन');
  String get sosNoAgencyPhoneErr => pick(
        'Emergency helpline phone not configured in Agency Profile.',
        'એજન્સી પ્રોફાઇલમાં ઇમરજન્સી ફોન નંબર સેટ નથી.',
        'एजेंसी प्रोफ़ाइल में आपातकालीन फ़ोन सेट नहीं है।',
      );

  // ---------------------------------------------------------------------------
  // Two-Way Owner <-> Agency Notices & Strict Agency Block Lockdown
  // ---------------------------------------------------------------------------
  String get noticesTabLabel => pick('Notices', 'સૂચનાઓ', 'सूचनाएं');
  String get ownerToAgencyTitle => pick(
        'Broadcast Bulletin & Alerts',
        'એજન્સી બુલેટિન અને જાહેરાત',
        'एजेंसी बुलेटिन व घोषणाएं',
      );
  String get agencyToOwnerTitle => pick(
        'Priority Helpdesk & Support',
        'પ્રાયોરિટી હેલ્પડેસ્ક અને સપોર્ટ',
        'प्रायोरिटी हेल्पडेस्क व सपोर्ट',
      );
  String get allAgenciesTarget => pick('All Active Agencies', 'બધી એજન્સીઓ', 'सभी एजेंसियां');
  String get selectTargetAgencyLabel => pick('Recipient Agency', 'કઈ એજન્સીને મોકલવું છે', 'लक्षित एजेंसी');
  String get noticeCategoryLabel => pick('Category', 'પ્રકાર', 'श्रेणी');
  String noticeCategoryText(String cat) => switch (cat) {
        'billing' => pick('Billing / Plan', 'બિલિંગ / પ્લાન', 'बिलिंग / प्लान'),
        'maintenance' => pick('Maintenance', 'મેન્ટેનન્સ', 'रखरखाव'),
        'urgent' => pick('Urgent Alert', 'તાત્કાલિક અલાર્મ', 'तत्काल अलर्ट'),
        'bug' => pick('Technical / Bug', 'ટેકનિકલ ખામી', 'तकनीकी समस्या'),
        'support' => pick('Help / Support', 'મદદ / સપોર્ટ', 'सहायता / सपोर्ट'),
        _ => pick('Announcement', 'જાહેરાત', 'घोषणा'),
      };
  String get noticeTitleLabel => pick('Subject / Title', 'વિષય / શીર્ષક', 'विषय / शीर्षक');
  String get noticeMessageLabel => pick('Message / Details', 'વિગતવાર સંદેશ', 'विस्तृत संदेश');
  String get sendNoticeBtn => pick('Send Notification', 'નોટિફિકેશન મોકલો', 'सूचना भेजें');
  String get noticeSentSnack => pick(
        'Notification sent successfully.',
        'નોટિફિકેશન સફળતાપૂર્વક મોકલાઈ ગયું.',
        'सूचना सफलतापूर्वक भेज दी गई।',
      );
  String get incomingIssuesTitle => pick(
        'Partner Helpdesk Tickets',
        'પાર્ટનર હેલ્પડેસ્ક ટિકિટ્સ',
        'पार्टनर हेल्पडेस्क टिकट्स',
      );
  String get ownerNoticesTitle => pick(
        'Platform Announcements & Updates',
        'પ્લેટફોર્મ અપડેટ્સ અને સૂચનાઓ',
        'प्लेटफ़ॉर्म अपडेट्स व सूचनाएं',
      );
  String get sentNoticesHistoryTitle => pick(
        'Sent History',
        'મોકલેલા મેસેજ',
        'भेजे गए संदेश',
      );
  String get noNoticesYet => pick(
        'No notices or support messages yet.',
        'હજી સુધી કોઈ સૂચના કે મેસેજ નથી.',
        'अभी तक कोई सूचना या संदेश नहीं है।',
      );
  String get markReadBtn => pick('Mark Read', 'વાંચેલું ગણો', 'पढ़ा हुआ मानें');
  String get resolvedBadge => pick('RESOLVED', 'ઉકેલાયેલ', 'हल किया गया');
  String get resolveIssueBtn => pick('Resolve', 'ઉકેલાયું', 'हल करें');
  String get agencyBlockedLockTitle => pick(
        'Agency Account Suspended',
        'એજન્સી એકાઉન્ટ બ્લોક / સસ્પેન્ડ છે',
        'एजेंसी खाता अस्थायी रूप से बंद है',
      );
  String get agencyBlockedLockBody => pick(
        'All drivers, conductors, bookings, and live ticket tracking for this agency have been disabled by the Platform Administrator. Access will automatically resume once unblocked.',
        'એપ ઓનર દ્વારા આ એજન્સી બ્લોક કરવામાં આવી હોવાથી તેના બધા ડ્રાઇવર, કંડક્ટર, બુકિંગ અને ટિકિટ ટ્રેકિંગ બંધ થઈ ગયા છે. ફરીથી અનબ્લોક થતાં જ બધું આપમેળે ચાલુ થઈ જશે.',
        'ऐप ओनर द्वारा इस एजेंसी को ब्लॉक करने के कारण इसके सभी ड्राइवर, कंडक्टर, बुकिंग और लाइव टिकट ट्रैकिंग बंद कर दिए गए हैं। अनब्लॉक होते ही सब कुछ फिर से चालू हो जाएगा।',
      );
  String get ticketAgencySuspendedTitle => pick(
        'Bus Service Temporarily Paused',
        'બસ સર્વિસ હાલ બંધ કરવામાં આવી છે',
        'बस सेवा अस्थायी रूप से बंद है',
      );
  String get ticketAgencySuspendedBody => pick(
        'Live tracking & ticket verification for this agency are currently disabled because the agency is suspended. Please contact your travel agency or support.',
        'આ ટિકિટની એજન્સી હાલ બ્લોક / સસ્પેન્ડ હોવાથી લાઇવ ટ્રેકિંગ અને ટિકિટ વેરિફિકેશન બંધ છે. કૃપા કરીને તમારી ટ્રાવેલ એજન્સીનો સંપર્ક કરો.',
        'इस टिकट की एजेंसी वर्तमान में ब्लॉक होने के कारण लाइव ट्रैकिंग और टिकट सत्यापन बंद है। कृपया अपनी ट्रैवल एजेंसी से संपर्क करें।',
      );

  // Mobile Navigation & Notices Studio Polish
  String get moreTabLabel => pick('More', 'વધુ', 'अधिक');
  String get quickMenuTitle => pick('Quick Menu & Controls', 'મેનુ અને કંટ્રોલ્સ', 'मेनू और नियंत्रण');
  String get composeNoticeTab => pick('Compose', 'નવો મેસેજ', 'नया संदेश');
  String get inboxNoticeTab => pick('Messages', 'સંદેશ બોક્સ', 'संदेश');
  String get adminOwnerRoleLabel => pick('Platform Owner', 'એપ ઓનર', 'प्लेटफ़ॉर्म ओनर');
  String get subAdminRoleLabel => pick('Sub-Admin', 'સબ-એડમિન', 'सब-एडमिन');

  // Notice History Cleanup & Automatic Trip Z-Report Save
  String get deleteNoticeTooltip => pick('Remove notification', 'નોટિફિકેશન દૂર કરો', 'सूचना हटाएं');
  String get clearReadNoticesBtn => pick('Clear Read', 'વાંચેલા સાફ કરો', 'पढ़े गए हटाएं');
  String get clearAllNoticesBtn => pick('Clear All', 'બધા સાફ કરો', 'सभी साफ करें');
  String get noticesClearedSnack => pick(
        'Notification history cleaned up.',
        'નોટિફિકેશન હિસ્ટ્રી સાફ કરી દીધી.',
        'सूचना इतिहास साफ कर दिया गया।',
      );
  String get zReportSectionTitle => pick(
        'AUTO TRIP Z-REPORT PDF & SAVE FOLDER',
        'ઓટો ટ્રિપ Z-રિપોર્ટ PDF અને સેવ ફોલ્ડર',
        'ऑटो ट्रिप Z-रिपोर्ट PDF व सेव फ़ोल्डर',
      );
  String get zReportAutoSaveToggle => pick(
        'Auto-save Z-Report PDF when trip ends',
        'ટ્રિપ પૂરી થાય એટલે આપોઆપ Z-Report PDF સેવ કરો',
        'ट्रिप पूरी होते ही Z-रिपोर्ट PDF अपने आप सेव करें',
      );
  String get zReportFolderPathLabel => pick(
        'Save Folder / Path (PC / Device)',
        'સેવ કરવાનું ફોલ્ડર / પાથ (PC / મોબાઇલ)',
        'सेव फ़ोल्डर / पथ (PC / मोबाइल)',
      );
  String get zReportFolderPathHint => pick(
        'Choose folder on PC/Mobile (Web downloads automatically)',
        'PC/ફોનનું ફોલ્ડર પસંદ કરો (Web પર આપોઆપ ડાઉનલોડ થશે)',
        'PC/मोबाइल फ़ोल्डर चुनें (Web पर स्वतः डाउनलोड होगा)',
      );
  String get browseFolderBtn => pick('Browse Folder', 'ફોલ્ડર પસંદ કરો', 'फ़ोल्डर चुनें');
  String get zReportInfoNote => pick(
        'As soon as a driver or office marks a bus trip Completed, a full financial & manifest Z-Report PDF is saved directly into your selected folder.',
        'જેવો ડ્રાઇવર કે ઓફિસ બસની ટ્રિપ Completed કરશે કે તરત જ હિસાબ અને પેસેન્જર વિગતોનો સંપૂર્ણ Z-Report PDF પસંદ કરેલા ફોલ્ડરમાં આપોઆપ સેવ થઈ જશે.',
        'जैसे ही ड्राइवर या ऑफिस बस ट्रिप Completed करेंगे, पूरा वित्तीय और यात्री Z-रिपोर्ट PDF आपके चुने गए फ़ोल्डर में अपने आप सेव हो जाएगा।',
      );
  String get zReportBtn => pick('Z-Report PDF', 'Z-રિપોર્ટ PDF', 'Z-रिपोर्ट PDF');
  String zReportSavedSnack(String location) => pick(
        'Trip Z-Report saved: $location',
        'ટ્રિપ Z-રિપોર્ટ સેવ થઈ ગયો: $location',
        'ट्रिप Z-रिपोर्ट सेव हुई: $location',
      );

  // Deposit Paid / Balance Due + Trip-Day Bus Assignment (TBA) + Live Tracking
  String get depositPaidFieldLabel => pick(
        'Deposit / Paid (₹)',
        'જમા / ડિપોઝિટ (₹)',
        'जमा / एडवांस (₹)',
      );
  String get balanceDueTitle => pick(
        'Balance Due',
        'બાકી રકમ',
        'बकाया राशि',
      );
  String get fullPaidPresetBtn => pick('Full Paid', 'પૂરા જમા', 'पूरा जमा');
  String get payLaterPresetBtn => pick('₹0 Due (Bus Pay)', '₹0 જમા (બાકી)', '₹0 जमा (बकाया)');
  String balanceDuePill(double due) => due <= 0
      ? pick('Paid Full', 'પૂરેપૂરું જમા', 'पूरा भुगतान')
      : pick(
          'Due: ₹${due.toStringAsFixed(0)}',
          'બાકી: ₹${due.toStringAsFixed(0)}',
          'बकाया: ₹${due.toStringAsFixed(0)}',
        );
  String paidVsDueSummary(double total, double paid, double due) => pick(
        'Total ₹${total.toStringAsFixed(0)} • Paid ₹${paid.toStringAsFixed(0)} • Due ₹${due.toStringAsFixed(0)}',
        'કુલ ₹${total.toStringAsFixed(0)} • જમા ₹${paid.toStringAsFixed(0)} • બાકી ₹${due.toStringAsFixed(0)}',
        'कुल ₹${total.toStringAsFixed(0)} • जमा ₹${paid.toStringAsFixed(0)} • बकाया ₹${due.toStringAsFixed(0)}',
      );
  String get paidBadgeWord => pick('PAID FULL', 'પૂરું જમા', 'पूर्ण भुगतान');
  String dueBadgeAmount(double due) => pick(
        'DUE ₹${due.toStringAsFixed(0)}',
        'બાકી ₹${due.toStringAsFixed(0)}',
        'बकाया ₹${due.toStringAsFixed(0)}',
      );
  String get collectBalanceBtn => pick('Collect Due', 'બાકી લો', 'बकाया लें');
  String collectBalanceTitle(String name) => pick(
        'Collect Balance — $name',
        'બાકી રકમ જમા લો — $name',
        'बकाया राशि जमा करें — $name',
      );
  String balanceCollectedSnack(double amount) => pick(
        'Collected ₹${amount.toStringAsFixed(0)} and updated balance.',
        '₹${amount.toStringAsFixed(0)} જમા કર્યા અને બેલેન્સ અપડેટ થયું.',
        '₹${amount.toStringAsFixed(0)} जमा किए गए और बकाया अपडेट हुआ।',
      );
  String get waConfirmBtn => pick('WA Confirm', 'WA કન્ફર્મ', 'WA कन्फर्म');
  String get assignBusTbaSleeperOpt => pick(
        'TBA — Assign on Trip Day (36 Sleeper)',
        'ટ્રિપના દિવસે નક્કી થશે (36 સ્લીપર)',
        'यात्रा के दिन बस तय होगी (36 स्लीपर)',
      );
  String get assignBusTbaSeaterOpt => pick(
        'TBA — Assign on Trip Day (40 Seater)',
        'ટ્રિપના દિવસે નક્કી થશે (40 સીટર)',
        'यात्रा के दिन बस तय होगी (40 सीटर)',
      );
  String get assignBusQuickBtn => pick('Assign Bus', 'બસ નંબર આપો', 'बस चुनें');
  String get busPendingTripDayBadge => pick(
        'Bus Pending (Assign on Trip Day)',
        'બસ નંબર ટ્રિપના દિવસે અપાશે',
        'बस नंबर यात्रा के दिन मिलेगा',
      );
  String busAssignedSnack(String busNo) => pick(
        'Bus $busNo assigned & synced to live passenger tracking.',
        'બસ $busNo સેટ થઈ ગઈ અને પેસેન્જર લાઇવ ટ્રેકિંગમાં અપડેટ થઈ ગઈ.',
        'बस $busNo असाइन हो गई और यात्री लाइव ट्रैकिंग में अपडेट हो गई।',
      );
  String waMorningConfirmMessage({
    required String passengerName,
    required String agencyName,
    required String busNum,
    required String seatNum,
    required String boarding,
    required String timeNote,
    required String paymentNote,
    required String trackingUrl,
  }) =>
      pick(
        'Namaste $passengerName! Ticket Confirmation from $agencyName:\n🚌 Bus: $busNum\n💺 Seat: $seatNum\n📍 Pickup: $boarding$timeNote\n$paymentNote\n📍 Live Tracking: $trackingUrl',
        'નમસ્તે $passengerName! $agencyName તરફથી ટિકિટ કન્ફર્મેશન:\n🚌 બસ નંબર: $busNum\n💺 સીટ નંબર: $seatNum\n📍 બેસવાનું સ્થળ: $boarding$timeNote\n$paymentNote\n📍 લાઇવ બસ ટ્રેકિંગ: $trackingUrl',
        'नमस्ते $passengerName! $agencyName की ओर से टिकट कन्फर्मेशन:\n🚌 बस नंबर: $busNum\n💺 सीट नंबर: $seatNum\n📍 बोर्डिंग: $boarding$timeNote\n$paymentNote\n📍 लाइव बस ट्रैकिंग: $trackingUrl',
      );

  // Admin Per-Agency Data Retention & Immediate Cleanup
  String get dataRetentionBtn => pick('Data Retention', 'ડેટા રીટેન્શન', 'डेटा अवधि');
  String retentionSummaryChip(int dataDays, int noticeDays) => pick(
        'Auto-TTL: ${dataDays}d Trips/Tickets • ${noticeDays}d Notices',
        'ઓટો-TTL: $dataDaysદિ ટ્રિપ/ટિકિટ • $noticeDaysદિ નોટિસ',
        'ऑटो-TTL: $dataDaysदि ट्रिप/टिकट • $noticeDaysदि नोटिस',
      );
  String retentionDialogTitle(String agencyName) => pick(
        'Data Retention & Cleanup — $agencyName',
        'ડેટા રીટેન્શન અને સફાઈ — $agencyName',
        'डेटा अवधि व सफ़ाई — $agencyName',
      );
  String get retentionDialogSub => pick(
        'Native Firestore TTL automatically deletes old records at 0 Function cost. You can also purge existing old data immediately.',
        'Firebase Native TTL 0 ફંક્શન ખર્ચે જૂનો ડેટા આપમેળે સાફ કરે છે. તમે અહીંથી જૂનો ડેટા તરત જ ડિલીટ પણ કરી શકો છો.',
        'Firebase Native TTL बिना किसी फ़ंक्शन खर्च के पुराना डेटा अपने आप साफ करता है। आप पुराना डेटा तुरंत भी हटा सकते हैं।',
      );
  String get tripsTicketsDaysLabel => pick(
        'Keep Trips & Tickets (Days)',
        'ટ્રિપ અને ટિકિટ કેટલા દિવસ રાખવી (દિવસ)',
        'ट्रिप व टिकट कितने दिन रखें (दिन)',
      );
  String get noticesAlertsDaysLabel => pick(
        'Keep Notices, SOS & Requests (Days)',
        'નોટિસ, SOS અને વિનંતી કેટલા દિવસ રાખવી (દિવસ)',
        'नोटिस, SOS व अनुरोध कितने दिन रखें (दिन)',
      );
  String get saveRetentionOnlyBtn => pick(
        'Save Auto-TTL Policy',
        'ફક્ત નીતિ સેવ કરો',
        'केवल नीति सेव करें',
      );
  String get saveAndCleanNowBtn => pick(
        'Save & Clean Old Data Now',
        'સેવ કરો અને જૂનો ડેટા તરત સાફ કરો',
        'सेव करें और पुराना डेटा अभी साफ करें',
      );
  String retentionSavedSnack(String agencyName, int dataDays, int noticeDays) =>
      pick(
        'Saved retention for $agencyName: ${dataDays}d trips/tickets, ${noticeDays}d notices.',
        '$agencyName માટે નીતિ સેવ થઈ: $dataDays દિવસ ટ્રિપ/ટિકિટ, $noticeDays દિવસ નોટિસ.',
        '$agencyName की अवधि सेव हुई: $dataDays दिन ट्रिप/टिकट, $noticeDays दिन नोटिस।',
      );
  String retentionPurgeResultSnack(
    String agencyName, {
    required int trips,
    required int tickets,
    required int notices,
    required int requests,
    required int alerts,
  }) =>
      pick(
        'Cleaned $agencyName: $trips trips, $tickets tickets, $notices notices, $requests requests, $alerts SOS deleted.',
        '$agencyName સાફ થયું: $trips ટ્રિપ, $tickets ટિકિટ, $notices નોટિસ, $requests વિનંતી, $alerts SOS ડિલીટ થયા.',
        '$agencyName साफ: $trips ट्रिप, $tickets टिकट, $notices नोटिस, $requests अनुरोध, $alerts SOS हटे।',
      );

  // Passenger Ticket Discount (Flat Amount or Percentage)
  String get discountFieldLabel => pick('Discount', 'ડિસ્કાઉન્ટ / છૂટ', 'डिस्काउंट / छूट');
  String get flatDiscountChip => pick('₹ Flat', '₹ ફ્લેટ', '₹ फ्लैट');
  String get percentDiscountChip => pick('% Off', '% ટકા', '% प्रतिशत');
  String discountSummaryPill(double amt, String lbl) => pick(
        'Disc: -₹${amt.toStringAsFixed(0)}${lbl.isNotEmpty ? " ($lbl)" : ""}',
        'છૂટ: -₹${amt.toStringAsFixed(0)}${lbl.isNotEmpty ? " ($lbl)" : ""}',
        'छूट: -₹${amt.toStringAsFixed(0)}${lbl.isNotEmpty ? " ($lbl)" : ""}',
      );
  String netFarePill(double net) => pick(
        'Net Total: ₹${net.toStringAsFixed(0)}',
        'નેટ કુલ: ₹${net.toStringAsFixed(0)}',
        'नेट कुल: ₹${net.toStringAsFixed(0)}',
      );
  String discountBadgeText(double amt, String lbl) => pick(
        'Disc -₹${amt.toStringAsFixed(0)}${lbl.isNotEmpty ? " ($lbl)" : ""}',
        'છૂટ -₹${amt.toStringAsFixed(0)}${lbl.isNotEmpty ? " ($lbl)" : ""}',
        'छूट -₹${amt.toStringAsFixed(0)}${lbl.isNotEmpty ? " ($lbl)" : ""}',
      );

  // Anti-Spam Guards for Passenger Modification/Cancellation Requests
  String get rejectAndLockBtn => pick(
        'Reject & Lock',
        'રદ કરી લૉક કરો',
        'अस्वीकार कर लॉक करें',
      );
  String get unlockRequestsBtn => pick(
        'Unlock Requests',
        'રિક્વેસ્ટ અનલૉક કરો',
        'अनुरोध अनलॉक करें',
      );
  String get requestsLockedBadge => pick('LOCKED', 'લૉક છે', 'लॉक है');
  String requestAttemptsChip(int count, int max) => pick(
        'Attempt $count/$max',
        'પ્રયાસ $count/$max',
        'प्रयास $count/$max',
      );
  String get passengerReqLockedMsg => pick(
        'Further requests are locked by the travel agency. Please call the agency directly.',
        'ટ્રાવેલ એજન્સીએ આ ટિકિટ પર વધુ વિનંતીઓ બંધ કરી છે. કૃપા કરીને સીધો એજન્સીને કૉલ કરો.',
        'ट्रैवल एजेंसी ने इस टिकट पर आगे के अनुरोध बंद कर दिए हैं। कृपया एजेंसी को कॉल करें।',
      );
  String get passengerReqLimitReachedMsg => pick(
        'Maximum 3 requests limit reached for this ticket. Please contact the travel agency.',
        'આ ટિકિટ માટે વધુમાં વધુ 3 વિનંતીઓની લિમિટ પૂરી થઈ ગઈ છે. કૃપા કરીને એજન્સીનો સંપર્ક કરો.',
        'इस टिकट के लिए अधिकतम 3 अनुरोधों की सीमा पूरी हो चुकी है। कृपया एजेंसी से संपर्क करें।',
      );
  String passengerReqCooldownMsg(int mins, int secs) => pick(
        'Please wait ${mins}m ${secs}s before sending another request.',
        'નવી વિનંતી મોકલતા પહેલાં કૃપા કરીને $mins મિનિટ $secs સેકન્ડ રાહ જુઓ.',
        'नया अनुरोध भेजने से पहले कृपया $mins मिनट $secs सेकंड प्रतीक्षा करें।',
      );

  // Double Sofa Lock, Pricing, Hold, Payment Modes, Agent Commission & GST
  String get doubleSofaLockLabel => pick(
        'Double Sofa Lock (Full Sofa)',
        'ડબલ સોફા લૉક (આખો સોફો)',
        'डबल सोफा लॉक (पूरा सोफा)',
      );
  String get doubleSofaTag =>
      pick('SOFA PAIR', 'ડબલ સોફા', 'डबल सोफा');
  String get holdLegendLabel =>
      pick('On Hold', 'હોલ્ડ પર', 'होल्ड पर');
  String get doubleSofaRateLabel => pick(
        'Full Double Sofa Fare (₹)',
        'આખા ડબલ સોફાનું ભાડું (₹)',
        'पूरे डबल सोफा का किराया (₹)',
      );
  String get paymentModeLabel => pick(
        'Payment Mode',
        'પેમેન્ટ મોડ',
        'भुगतान मोड',
      );
  String get modeCash => pick('Cash', 'રોકડ', 'नकद');
  String get modeUpi => pick('UPI / GPay', 'UPI / GPay', 'UPI / GPay');
  String get modeCard => pick('Card', 'કાર્ડ', 'कार्ड');
  String get modeCredit => pick('Credit / Due', 'બાકી / ઉધાર', 'उधार / बाकी');
  String get bookingAgentFieldLabel => pick(
        'Booking Agent / Counter (Optional)',
        'બુકિંગ એજન્ટ / કાઉન્ટર (વૈકલ્પિક)',
        'बुकिंग एजेंट / काउंटर (वैकल्पिक)',
      );
  String get agentCommissionLabel => pick(
        'Agent Commission (₹)',
        'એજન્ટ કમિશન (₹)',
        'एजेंट कमीशन (₹)',
      );
  String get includeGst5Label => pick(
        'Add 5% GST Invoice',
        '5% GST બિલ ઉમેરો',
        '5% GST बिल जोड़ें',
      );
  String get holdSeats15mBtn => pick(
        'Hold 15m (Phone Enquiry)',
        '15 મિનિટ હોલ્ડ (ફોન પૂછપરછ)',
        '15 मिनट होल्ड (फोन पूछताछ)',
      );
  String get releaseHoldsBtn => pick(
        'Release Seat Holds',
        'હોલ્ડ ખાલી કરો',
        'होल्ड हटाएं',
      );
  String seatsHeldSnack(int count) => pick(
        'Held $count seat(s) for 15 minutes.',
        '$count સીટ 15 મિનિટ માટે હોલ્ડ પર રાખી છે.',
        '$count सीट 15 मिनट के लिए होल्ड की गईं।',
      );

  // Trip Expenses, P&L, Parcel / Cargo Dispatch
  String get tripExpensesBtn =>
      pick('Expenses & P&L', 'ખર્ચ અને નફો', 'खर्च और लाभ');
  String get addExpenseBtn =>
      pick('Add Expense', 'ખર્ચ ઉમેરો', 'खर्च जोड़ें');
  String get expenseCategoryLabel =>
      pick('Category', 'કેટેગરી', 'श्रेणी');
  String get catDiesel => pick('Diesel / Fuel', 'ડીઝલ / ફ્યુઅલ', 'डीज़ल / ईंधन');
  String get catToll => pick('Toll / Tax', 'ટોલ / ટેક્સ', 'टोल / टैक्स');
  String get catBhatta =>
      pick('Crew Bhatta', 'ડ્રાઇવર-કંડક્ટર ભથ્થું', 'क्रू भत्ता');
  String get catMaintenance =>
      pick('Repair / Tyre', 'રિપેર / ટાયર', 'मरम्मत / टायर');
  String get catOther => pick('Other', 'અન્ય', 'अन्य');
  String get expenseNoteLabel =>
      pick('Expense Note', 'ખર્ચની નોંધ', 'खर्च नोट');
  String get totalExpensesLabel =>
      pick('Total Expenses', 'કુલ ખર્ચ', 'कुल खर्च');
  String get netProfitLabel =>
      pick('Net Trip Profit', 'ચોખ્ખો ટ્રિપ નફો', 'शुद्ध ट्रिप लाभ');
  String get tripParcelsBtn =>
      pick('Parcels / Cargo', 'પાર્સલ / સામાન', 'पार्सल / सामान');
  String get addParcelBtn =>
      pick('Book Parcel / LR', 'પાર્સલ / LR ઉમેરો', 'पार्सल / LR जोड़ें');
  String get parcelLrLabel =>
      pick('LR / Receipt No.', 'LR / રસીદ નં.', 'LR / रसीद नं.');
  String get parcelSenderLabel =>
      pick('Sender Name & Phone', 'મોકલનાર નામ અને ફોન', 'भेजने वाले का नाम व फोन');
  String get parcelReceiverLabel =>
      pick('Receiver Name & Phone', 'લેનાર નામ અને ફોન', 'प्राप्तकर्ता नाम व फोन');
  String get parcelDescLabel =>
      pick('Parcel Items / Qty', 'સામાનની વિગત / નંગ', 'सामान विवरण / संख्या');
  String get parcelFreightLabel =>
      pick('Freight Charge (₹)', 'પાર્સલ ભાડું (₹)', 'पार्सल भाड़ा (₹)');
  String get parcelDeliveredBadge =>
      pick('DELIVERED', 'અપાઈ ગયું', 'डिलीवर हुआ');
  String get parcelMarkDelivered =>
      pick('Mark Delivered', 'ડિલિવરી પૂર્ણ કરો', 'डिलीवर चिह्नित करें');
  String get parcelPendingBadge =>
      pick('IN TRANSIT', 'રસ્તામાં છે', 'रास्ते में');
  String get parcelsToUnloadTitle => pick(
        'Parcels / Luggage to Unload',
        'ઉતારવાના પાર્સલ / સામાન',
        'उतारने वाले पार्सल / सामान',
      );

  // Recurring & Return Trip Scheduling
  String get repeatTripLabel =>
      pick('Auto-Schedule Repeat', 'રોજિંદી ટ્રિપ રિપીટ કરો', 'दैनिक ट्रिप दोहराएं');
  String get repeatSingle =>
      pick('Single Trip Only', 'ફક્ત 1 ટ્રિપ', 'केवल 1 ट्रिप');
  String get repeat7Days =>
      pick('Next 7 Days', 'આગલા 7 દિવસ', 'अगले 7 दिन');
  String get repeat15Days =>
      pick('Next 15 Days', 'આગલા 15 દિવસ', 'अगले 15 दिन');
  String get repeat30Days =>
      pick('Next 30 Days', 'આગલા 30 દિવસ', 'अगले 30 दिन');
  String get alsoCreateReturnTrip => pick(
        'Also create Return Trip (reverse route if found)',
        'વળતી ટ્રિપ (Return Trip) પણ સાથે બનાવો',
        'वापसी ट्रिप (Return Trip) भी साथ बनाएं',
      );

  // Fleet Compliance, Subscription Warnings, Ledger CSV & Pickup Navigation
  String get complianceDocsTitle => pick(
        'Vehicle Document Expiry (Optional)',
        'વાહનના દસ્તાવેજ એક્સપાયરી (વૈકલ્પિક)',
        'वाहन दस्तावेज़ समाप्ति (वैकल्पिक)',
      );
  String get insuranceExpiryLabel =>
      pick('Insurance Expiry', 'વીમા (Insurance) એક્સપાયરી', 'बीमा समाप्ति');
  String get pucExpiryLabel =>
      pick('PUC Expiry', 'PUC એક્સપાયરી', 'PUC समाप्ति');
  String get fitnessExpiryLabel =>
      pick('Fitness Expiry', 'ફિટનેસ એક્સપાયરી', 'फिटनेस समाप्ति');
  String get permitExpiryLabel =>
      pick('Permit Expiry', 'પરમિટ એક્સપાયરી', 'परमिट समाप्ति');
  String get driverLicenseExpiryLabel => pick(
        'License Expiry Date (Optional)',
        'લાયસન્સ એક્સપાયરી તારીખ (વૈકલ્પિક)',
        'लाइसेंस समाप्ति तिथि (वैकल्पिक)',
      );
  String get docExpiringSoonBadge =>
      pick('EXPIRING SOON', 'જલ્દી એક્સપાયર', 'जल्द समाप्त');
  String get docExpiredBadge =>
      pick('DOC EXPIRED', 'દસ્તાવેજ એક્સપાયર', 'दस्तावेज़ समाप्त');
  String planExpiringWarning(int days) => pick(
        'Subscription expires in $days day(s). Reach out via Helpdesk to renew and avoid booking lock.',
        'તમારો પ્લાન $days દિવસમાં પૂરો થશે. બુકિંગ બંધ ન થાય તે માટે સમયસર રિન્યુ કરાવો.',
        'आपका प्लान $days दिन में समाप्त होगा। बुकिंग लॉक से बचने के लिए नवीनीकरण कराएं।',
      );
  String get subscriptionLockedTitle => pick(
        'Plan Expired — Booking Locked',
        'પ્લાન પૂરો થઈ ગયો છે — નવું બુકિંગ બંધ',
        'प्लान समाप्त — नई बुकिंग लॉक',
      );
  String get subscriptionLockedDesc => pick(
        'Your grace period has ended. Existing trips can finish, but new bookings/buses are locked until renewed by the App Owner.',
        'ગ્રેસ પિરિયડ પૂરો થયો છે. ચાલુ ટ્રિપ્સ પૂરી થઈ શકશે, પરંતુ નવી ટિકિટ/ટ્રિપ/બસ ઉમેરવાનું રિન્યુઅલ સુધી બંધ છે.',
        'ग्रेस अवधि समाप्त हो गई है। चल रही ट्रिप्स पूरी हो सकती हैं, पर नई बुकिंग नवीनीकरण तक बंद हैं।',
      );
  String get exportCsvBtn =>
      pick('Export Excel (CSV)', 'Excel (CSV) ડાઉનલોડ', 'Excel (CSV) डाउनलोड');
  String get csvExportedSnack => pick(
        'Ledger CSV exported cleanly.',
        'હિસાબની Excel (CSV) ફાઇલ સેવ થઈ ગઈ.',
        'लेजर Excel (CSV) फ़ाइल सेव हो गई।',
      );
  String get dueCollectionTitle =>
      pick('Pending Due Collections', 'બાકી ઉઘરાણી (Due List)', 'बकाया राशि संग्रह');
  String get navigateToPickupBtn => pick(
        'Directions to Pickup Stop',
        'પિકઅપ સ્ટોપ રસ્તો (Maps)',
        'पिकअप स्टॉप रास्ता (Maps)',
      );

  // ── 0-Quota Logical Filters & Search Hints ──
  String get searchAgenciesHint => pick(
        'Search agency, ID, owner, phone or plan...',
        'એજન્સી, ID, માલિક, ફોન અથવા પ્લાન શોધો...',
        'एजेंसी, ID, मालिक, फ़ोन या प्लान खोजें...',
      );
  String get searchDriversCrewHint => pick(
        'Search name, phone, bus no. or license...',
        'નામ, ફોન, બસ નંબર અથવા લાયસન્સ શોધો...',
        'नाम, फ़ोन, बस नं. या लाइसेंस खोजें...',
      );
  String get searchSubAdminsHint => pick(
        'Search sub-admin name, phone or email...',
        'સબ-એડમિન નામ, ફોન કે ઈમેલ શોધો...',
        'सब-एडमिन नाम, फ़ोन या ईमेल खोजें...',
      );
  String get searchPlansHint => pick(
        'Search plan name or badge...',
        'પ્લાનનું નામ અથવા બેજ શોધો...',
        'प्लान का नाम या बैज खोजें...',
      );
  String get searchBusesHint => pick(
        'Search bus number, coach type or fleet ID...',
        'બસ નંબર, કોચ પ્રકાર કે ફ્લીટ ID શોધો...',
        'बस नंबर, कोच प्रकार या फ़्लीट ID खोजें...',
      );
  String get searchRoutesHint => pick(
        'Search route, origin, destination or any stop...',
        'રૂટ, શહેર કે વચ્ચેનું કોઈપણ સ્ટોપ શોધો...',
        'रूट, शहर या कोई भी स्टॉप खोजें...',
      );
  String get searchTripsHint => pick(
        'Search trip ID, route, bus or driver/conductor...',
        'ટ્રિપ ID, રૂટ, બસ કે ડ્રાઇવર/કંડક્ટર શોધો...',
        'ट्रिप ID, रूट, बस या ड्राइवर/कंडक्टर खोजें...',
      );
  String get searchFleetHint => pick(
        'Search live bus, route, stop, driver or trip ID...',
        'લાઇવ બસ, રૂટ, સ્ટોપ, ડ્રાઇવર કે ટ્રિપ ID શોધો...',
        'लाइव बस, रूट, स्टॉप, ड्राइवर या ट्रिप ID खोजें...',
      );
  String get searchNoticesHint => pick(
        'Search title, message or agency...',
        'શીર્ષક, સંદેશ અથવા એજન્સી શોધો...',
        'शीर्षक, संदेश या एजेंसी खोजें...',
      );
  String get searchPassengersChartHint => pick(
        'Search passenger, phone, seat or stop...',
        'મુસાફર, ફોન, સીટ કે સ્ટોપ શોધો...',
        'यात्री, फ़ोन, सीट या स्टॉप खोजें...',
      );
  String get filterActivePlanChip =>
      pick('Active Plan', 'ચાલુ પ્લાન', 'सक्रिय प्लान');
  String get filterExpiringPlanChip =>
      pick('Expiring / Expired', 'પૂરો થતો / એક્સપાયર', 'समाप्त / जल्द समाप्त');
  String get filterLicenseIssueChip =>
      pick('License Expiring', 'લાયસન્સ એક્સપાયર', 'लाइसेंस समाप्त');
  String get filterExpiringDocsChip =>
      pick('Expiring Docs', 'દસ્તાવેજ એક્સપાયર', 'दस्तावेज़ अलर्ट');
  String get filterActiveChip => pick('Active', 'ચાલુ', 'सक्रिय');
  String get filterBlockedChip => pick('Blocked', 'બ્લોક', 'ब्लॉक');
  String get filterInactiveChip => pick('Inactive', 'બંધ', 'निष्क्रिय');
  String get filterSleeperChip => pick('Sleeper', 'સ્લીપર', 'स्लीपर');
  String get filterSeaterChip => pick('Seater', 'સીટર', 'सीटर');
  String get filterShortRoutesChip =>
      pick('Short (<150 km)', 'નાના (<150 km)', 'छोटे (<150 km)');
  String get filterLongRoutesChip =>
      pick('Long (150+ km)', 'લાંબા (150+ km)', 'लंबे (150+ km)');
  String get filterAllDatesChip =>
      pick('All Dates', 'બધી તારીખ', 'सभी तिथियां');
  String get filterTodayChip => pick('Today', 'આજે', 'आज');
  String get filterUpcomingChip => pick('Upcoming', 'આવનારી', 'आगामी');
  String get filterPastChip => pick('Past', 'જૂની', 'पिछली');
  String get filterBusPendingChip =>
      pick('Bus Pending', 'બસ બાકી', 'बस बाकी');
  String get filterDelayedChip => pick('Delayed', 'મોડી બસ', 'विलंबित');
  String get filterPaidFullChip => pick('Paid Full', 'પૂરું પેમેન્ટ', 'पूर्ण भुगतान');
  String get filterBalanceDueChip => pick('Due / Partial', 'બાકી પેમેન્ટ', 'बकाया राशि');
  String get filterAllStopsChip => pick('All Stops', 'બધા સ્ટોપ', 'सभी स्टॉप');
  String get filterRefundPendingChip =>
      pick('Refund Pending', 'રિફંડ બાકી', 'रिफंड बाकी');
  String get filterRefundedChip =>
      pick('Refunded', 'રિફંડ થયેલ', 'रिफंड किया');
  String get filterPendingChip => pick('Pending', 'પેન્ડિંગ', 'पेंडिंग');
  String get filterApprovedChip => pick('Approved', 'મંજૂર', 'मंजूर');
  String get filterRejectedChip => pick('Rejected', 'નામંજૂર', 'अस्वीकृत');
  String get filterLockedChip => pick('Locked', 'લોક્ડ', 'लॉक');
  String get filterUnreadChip => pick('Unread', 'ન વાંચેલા', 'अपठित');
  String get filterUrgentChip => pick('Urgent', 'અર્જન્ટ', 'अर्जेंट');
  String get filterIssuesChip => pick('Issues', 'સમસ્યાઓ', 'समस्याएं');
  String get filterResolvedChip => pick('Resolved', 'ઉકેલાયેલ', 'समाधानित');
  String get filterPendingPickupChip =>
      pick('Pending Pickup', 'બેસવાના બાકી', 'पिकअप बाकी');
  String get filterPickedUpChip => pick('Picked Up', 'બેસી ગયા', 'बोर्डेड');
  String get filterDroppedChip => pick('Dropped', 'ઉતરી ગયા', 'उतरे हुए');
  String get filterActiveTripsOnlyChip =>
      pick('Live & Upcoming Only', 'ફક્ત ચાલુ / આવનારી ટ્રિપ્સ', 'केवल लाइव व आगामी ट्रिप्स');
  String get clearFiltersBtn =>
      pick('Clear Filters', 'ફિલ્ટર હટાવો', 'फ़िल्टर हटाएं');
  String get noItemsMatchFilter => pick(
        'No items match your active filters.',
        'તમારા ફિલ્ટર મુજબ કોઈ ડેટા મળ્યો નથી.',
        'फ़िल्टर के अनुसार कोई डेटा नहीं मिला।',
      );
  String get uploadLogoBtn =>
      pick('Upload Logo', 'લોગો અપલોડ', 'लोगो अपलोड');
  String get logoUploadHintZeroQuota => pick(
        'Upload your square agency logo (auto-optimized) — displayed on passenger tickets & live tracking.',
        'તમારી ટ્રાવેલ્સનો લોગો અપલોડ કરો — મુસાફરોની ટિકિટ અને લાઇવ ટ્રેકિંગ પેજ પર દેખાશે.',
        'अपनी ट्रैवल्स का लोगो अपलोड करें — यात्रियों के टिकट और लाइव ट्रैकिंग पर दिखाई देगा।',
      );
  String get invalidLogoUrlError => pick(
        'Enter a valid https:// image URL or upload an image file.',
        'માન્ય https:// ઇમેજ URL નાખો અથવા ફોટો અપલોડ કરો.',
        'मान्य https:// इमेज URL दर्ज करें या फ़ोटो अपलोड करें।',
      );

  // ── Multi-Branch / Peta Office System ──
  String get branchOfficeRole =>
      pick('Branch / Counter', 'પેટા ઓફિસ / બ્રાન્ચ', 'शाखा / काउंटर');
  String get branchLoginTitle => pick(
        'Branch / Sub-Office Login',
        'પેટા ઓફિસ / બ્રાન્ચ લોગિન',
        'शाखा / सब-ऑफिस लॉगिन',
      );
  String get branchLoginSubtitle => pick(
        'Sub-office counter — book seats, WhatsApp QR pass & track trips',
        'પેટા ઓફિસ કાઉન્ટર — સીટ બુક કરો, WhatsApp QR પાસ અને લાઇવ ટ્રેકિંગ',
        'सब-ऑफिस काउंटर — सीट बुक करें, WhatsApp QR पास व लाइव ट्रैकिंग',
      );
  String get branchWorkspaceUpper => pick(
        'BRANCH COUNTER WORKSPACE',
        'પેટા ઓફિસ કાઉન્ટર',
        'शाखा काउंटर कार्यक्षेत्र',
      );
  String get branchCounterTitle => pick(
        'Branch / Peta Office',
        'પેટા ઓફિસ / બ્રાન્ચ કાઉન્ટર',
        'शाखा / सब-ऑफिस काउंटर',
      );
  String get branchCounterSubtitle => pick(
        'Counter seat booking, QR pass & live tracking',
        'સીટ બુકિંગ, WhatsApp પાસ અને લાઇવ બસ ટ્રેકિંગ',
        'सीट बुकिंग, QR पास व लाइव बस ट्रैकिंग',
      );
  String get branchBadge => pick('BRANCH', 'બ્રાન્ચ', 'शाखा');
  String get navBranch => pick('Branch', 'બ્રાન્ચ', 'शाखा');
  String get mainOfficeLabel =>
      pick('Main Office', 'મેઇન ઓફિસ', 'मुख्य कार्यालय');
  String get branchesTab =>
      pick('Branches', 'પેટા ઓફિસો', 'शाखाएं');
  String get agencyBranchesManagement => pick(
        'Branches & Peta Offices',
        'પેટા ઓફિસો (બ્રાન્ચ લોગિન)',
        'शाखा और सब-ऑफिस प्रबंधन',
      );
  String get addNewBranchBtn =>
      pick('Add Peta Office', 'પેટા ઓફિસ ઉમેરો', 'शाखा जोड़ें');
  String get newBranchTitle => pick(
        'Add New Peta Office (Branch)',
        'નવી પેટા ઓફિસ (બ્રાન્ચ) ઉમેરો',
        'नई शाखा (सब-ऑफिस) जोड़ें',
      );
  String get editBranchTitle => pick(
        'Edit Peta Office',
        'પેટા ઓફિસ વિગત સુધારો',
        'शाखा विवरण संपादित करें',
      );
  String get newBranchSubtitle => pick(
        'Create a counter login for your sub-office — auto-tags every ticket booked there.',
        'પેટા ઓફિસ માટે અલગ લોગિન બનાવો — અહીંથી બુક થતી દરેક ટિકિટ પર ઓફિસનું નામ ઓટો-ટેગ થશે.',
        'सब-ऑफिस के लिए अलग लॉगिन बनाएं — यहाँ से बुक हर टिकट पर शाखा स्वतः टैग होगी।',
      );
  String get newBranchBadge =>
      pick('NEW BRANCH', 'નવી બ્રાન્ચ', 'नई शाखा');
  String get editBranchBadge =>
      pick('EDIT BRANCH', 'સુધારો', 'संपादित');
  String get saveBranchBtn =>
      pick('Save Peta Office', 'પેટા ઓફિસ સેવ કરો', 'शाखा सेव करें');
  String get branchOfficeNameReq => pick(
        'Branch / Office Name (e.g. Varachha Office) *',
        'પેટા ઓફિસનું નામ (દા.ત. વરાછા ઓફિસ) *',
        'शाखा / ऑफिस का नाम (जैसे वराछा ऑफिस) *',
      );
  String get branchCityReq => pick(
        'City / Area (e.g. Surat) *',
        'શહેર / વિસ્તાર (દા.ત. સુરત) *',
        'शहर / क्षेत्र (जैसे सूरत) *',
      );
  String get branchManagerNameOpt => pick(
        'Counter Manager / Contact Name (Optional)',
        'કાઉન્ટર સંચાલકનું નામ (વૈકલ્પિક)',
        'काउंटर प्रबंधक का नाम (वैकल्पिक)',
      );
  String get noBranchesAddedAgency => pick(
        'No sub-offices (Peta Offices) added yet. Add a branch counter so each office can book seats under its own login.',
        'હજુ કોઈ પેટા ઓફિસ (બ્રાન્ચ લોગિન) ઉમેરી નથી. દરેક ઓફિસ પોતાના લોગિનથી ટિકિટ બુક કરી શકે તે માટે અહીંથી ઉમેરો.',
        'अभी कोई सब-ऑफिस (शाखा लॉगिन) नहीं जोड़ा गया है। प्रत्येक कार्यालय अपने लॉगिन से सीट बुक कर सके इसके लिए जोड़ें।',
      );
  String get searchBranchesHint => pick(
        'Search office name, city, manager or phone...',
        'ઓફિસ નામ, શહેર, સંચાલક કે ફોન શોધો...',
        'ऑफिस नाम, शहर, प्रबंधक या फ़ोन खोजें...',
      );
  String get allOfficesChip =>
      pick('All Offices', 'બધી ઓફિસો', 'सभी ऑफिस');
  String get myOfficeOnlyChip =>
      pick('My Branch Only', 'ફક્ત મારી ઓફિસ', 'केवल मेरी शाखा');
  String get branchOfficeUpper =>
      pick('BRANCH', 'પેટા ઓફિસ', 'शाखा');
  String autoTaggedBranchBadge(String office) => pick(
        'Auto-tagged Office: $office',
        'ઓટો-ટેગ ઓફિસ: $office',
        'ऑटो-टैग ऑफिस: $office',
      );
  String get branchCollectionBreakdownTitle => pick(
        'Branch / Peta Office Collection',
        'ઓફિસ મુજબ કલેક્શન (પેટા ઓફિસ)',
        'शाखा अनुसार कलेक्शन',
      );
  String branchRestrictedBadge(String office) => pick(
        'Branch Counter • $office',
        'પેટા ઓફિસ • $office',
        'शाखा काउंटर • $office',
      );
  String deleteBranchTitle(String office) => pick(
        'Remove $office?',
        '$office હટાવવી છે?',
        '$office हटाएं?',
      );
  String get officeIdentitySection => pick(
        'OFFICE IDENTITY & LOCATION',
        'ઓફિસની ઓળખ અને સરનામું',
        'शाखा की पहचान व स्थान',
      );
  String get counterCredentialsSection => pick(
        'COUNTER LOGIN CREDENTIALS',
        'કાઉન્ટર લોગિન વિગતો',
        'काउंटर लॉगिन विवरण',
      );
  String get liveBranchPreviewUpper => pick(
        'LIVE PETA OFFICE COUNTER PREVIEW',
        'લાઇવ પેટા ઓફિસ કાઉન્ટર પ્રીવ્યુ',
        'लाइव शाखा काउंटर प्रीव्यू',
      );
  String get branchAccessScopeTitle => pick(
        'Counter Permissions & Security Scope',
        'કાઉન્ટર પરમિશન અને સુરક્ષા નિયમો',
        'काउंटर अनुमति और सुरक्षा नियम',
      );
  String get branchPermBooking => pick(
        'Book Seats, WhatsApp QR Pass & PDF',
        'સીટ બુકિંગ, WhatsApp QR પાસ અને PDF',
        'सीट बुकिंग, WhatsApp QR पास व PDF',
      );
  String get branchPermMemo => pick(
        'View Trip Memo & Collect Balance Due',
        'ટ્રિપ મેમો અને બાકી રકમ ઉઘરાણી',
        'ट्रिप मेमो और बकाया राशि संग्रह',
      );
  String get branchPermRadar => pick(
        'Live Highway GPS Bus Radar',
        'લાઇવ હાઇવે GPS બસ ટ્રેકિંગ',
        'लाइव हाईवे GPS बस ट्रैकिंग',
      );
  String get branchPermLocked => pick(
        'Locked: Fleet Edit, Bus Delete & Agency Settings',
        'લોક્ડ: બસ/રૂટ/ટ્રિપ એડિટ અને ટિકિટ ડિલીટ બંધ',
        'लॉक: बस/रूट/ट्रिप एडिट व टिकट डिलीट बंद',
      );
  String get branchFeatureSharedTitle => pick(
        'Shared Live Seat Inventory',
        'લાઇવ શેર્ડ સીટ મેપ',
        'शेयर्ड लाइव सीट मैप',
      );
  String get branchFeatureSharedDesc => pick(
        'Every branch sees instant seat locks across Main & Sub-Offices — zero double-bookings, 0 extra quota.',
        'દરેક પેટા ઓફિસ એક જ લાઇવ બસ સીટ ચાર્ટ જુએ — ડબલ બુકિંગ ક્યારેય નહીં અને 0 વધારાનો ક્વોટા.',
        'हर शाखा लाइव सीट चार्ट देखती है — जीरो डबल बुकिंग, कोई अतिरिक्त कोटा नहीं।',
      );
  String get branchFeatureGuardTitle => pick(
        'Protected Counter Access',
        'સુરક્ષિત કાઉન્ટર એક્સેસ',
        'सुरक्षित काउंटर एक्सेस',
      );
  String get branchFeatureGuardDesc => pick(
        'Branches book & manage passes safely while buses, routes, drivers & ticket deletes stay locked to Main Office.',
        'બ્રાન્ચ ટિકિટ બુક કરી શકશે પણ બસ, રૂટ, ટ્રિપ કે ટિકિટ ડિલીટ ફક્ત મેઇન ઓફિસ પાસે રહેશે.',
        'शाखा बुकिंग कर सकती है जबकि बस, रूट, ट्रिप और डिलीट मुख्य कार्यालय के पास सुरक्षित रहते हैं।',
      );
  String get branchFeatureLedgerTitle => pick(
        'Auto-Tag & Collection Split',
        'ઓટો-ટેગ અને ઓફિસ હિસાબ',
        'ऑटो-टैग और शाखा कलेक्शन',
      );
  String get branchFeatureLedgerDesc => pick(
        'Tickets auto-stamp the booking office name for instant Trip Memo filters, CSV ledgers & Overview analytics.',
        'દરેક ટિકિટ પર ઓફિસનું નામ ઓટો-ટેગ થશે જેથી મેમો, CSV અને ઓફિસ-વાઇઝ હિસાબ તરત મળે.',
        'हर टिकट पर ऑफिस का नाम ऑटो-टैग होता है — मेमो फ़िल्टर व कलेक्शन रिपोर्ट तुरंत मिलें।',
      );
  String get branchManagerShort =>
      pick('Manager', 'સંચાલક', 'प्रबंधक');
  String get branchBookingsShort =>
      pick('Bookings', 'ટિકિટો', 'बुकिंग');
  String branchesHeroStats(int count, int tickets, String revenue) => pick(
        '$count Active Branch(es) • $tickets Branch Tickets ($revenue)',
        '$count ચાલુ પેટા ઓફિસ • $tickets બ્રાન્ચ ટિકિટો ($revenue)',
        '$count सक्रिय शाखाएं • $tickets शाखा टिकट ($revenue)',
      );
  String get branchCommissionPctLabel => pick(
        'Branch Commission % (Main Office Sets)',
        'બ્રાન્ચ કમિશન % (મેઇન ઓફિસ નક્કી કરે)',
        'शाखा कमीशन % (मुख्य कार्यालय द्वारा तय)',
      );
  String get tripPricingSection => pick(
        'FARES & BRANCH LOCK (OPTIONAL)',
        'ભાડું અને બ્રાન્ચ રેટ લોક (વૈકલ્પિક)',
        'किराया व शाखा दर लॉक (वैकल्पिक)',
      );
  String get tripSeatFareLabel => pick(
        'Fixed Seat Fare (₹)',
        'ટ્રિપનું નિશ્ચિત સીટ ભાડું (₹)',
        'निश्चित सीट किराया (₹)',
      );
  String get tripSofaFareLabel => pick(
        'Fixed Double Sofa Fare (₹)',
        'ડબલ સોફા નિશ્ચિત ભાડું (₹)',
        'डबल सोफा निश्चित किराया (₹)',
      );
  String get mainOfficeLockedBadge => pick(
        'Fare & Policy Locked by Main Office',
        'ભાડું અને નિયમો મેઇન ઓફિસ દ્વારા લોક્ડ',
        'किराया व नियम मुख्य कार्यालय द्वारा लॉक',
      );
  String get branchRateLockedHint => pick(
        'Per-seat fare, agency discount & commission rate are controlled by the Main Office. For known customers, you may waive up to your own commission as a discount.',
        'સીટ ભાડું, એજન્સી ડિસ્કાઉન્ટ અને કમિશન રેટ મેઇન ઓફિસ નક્કી કરે છે. જાણીતા કસ્ટમર માટે તમે ફક્ત તમારા પોતાના કમિશનમાંથી જ ડિસ્કાઉન્ટ આપી શકો.',
        'सीट किराया, छूट व कमीशन दर मुख्य कार्यालय तय करता है। परिचित ग्राहक के लिए आप केवल अपने कमीशन से छूट दे सकते हैं।',
      );
  String get branchCommSplitTitle => pick(
        'Known Customer Discount (From My Commission)',
        'જાણીતા કસ્ટમર માટે ડિસ્કાઉન્ટ (મારા કમિશનમાંથી)',
        'परिचित ग्राहक छूट (मेरे कमीशन से)',
      );
  String get waiveCommAsDiscountLabel => pick(
        'Give from My Commission (₹)',
        'મારા કમિશનમાંથી ડિસ્કાઉન્ટ આપો (₹)',
        'मेरे कमीशन से छूट दें (₹)',
      );
  String get keepAllCommChip => pick('Keep Full', 'પૂરું કમિશન', 'पूरा कमीशन');
  String get halfCommChip => pick('Half Comm.', 'અડધું કમિશન', 'आधा कमीशन');
  String get fullCommDiscountChip => pick('Waive Full (0 Comm.)', 'પૂરું ડિસ્કાઉન્ટ (0 કમિ.)', 'पूरी छूट (0 कमी.)');
  String branchCommMaxPill(double maxComm, double pct) => pick(
        'Max Comm (${pct.toStringAsFixed(pct == pct.roundToDouble() ? 0 : 1)}%): ₹${maxComm.toStringAsFixed(0)}',
        'મળતું કમિશન (${pct.toStringAsFixed(pct == pct.roundToDouble() ? 0 : 1)}%): ₹${maxComm.toStringAsFixed(0)}',
        'कुल कमीशन (${pct.toStringAsFixed(pct == pct.roundToDouble() ? 0 : 1)}%): ₹${maxComm.toStringAsFixed(0)}',
      );
  String branchKeptCommPill(double earned) => pick(
        'Your Comm: ₹${earned.toStringAsFixed(0)}',
        'તમારું કમિશન: ₹${earned.toStringAsFixed(0)}',
        'आपका कमीशन: ₹${earned.toStringAsFixed(0)}',
      );
  String mainOfficePayablePill(double payable) => pick(
        'Main Office Share: ₹${payable.toStringAsFixed(0)}',
        'મેઇન ઓફિસ જમા: ₹${payable.toStringAsFixed(0)}',
        'मुख्य ऑफिस हिस्सा: ₹${payable.toStringAsFixed(0)}',
      );
  String get branchNoCommDiscountHint => pick(
        'Main Office has set 0% commission for this branch; custom discounts are disabled.',
        'મેઇન ઓફિસે આ બ્રાન્ચ માટે 0% કમિશન રાખ્યું છે; ડિસ્કાઉન્ટ બંધ છે.',
        'मुख्य कार्यालय ने इस शाखा के लिए 0% कमीशन रखा है; छूट बंद है।',
      );
  String get branchPermNoFareChange => pick(
        'Locked: Base Fare, Discounts, Commission & Fleet Edits',
        'લોક્ડ: સીટ ભાડું, ડિસ્કાઉન્ટ, કમિશન અને ફ્લીટ એડિટ બંધ',
        'लॉक: किराया, छूट, कमीशन और फ़्लीट एडिट बंद',
      );
  String get earnedCommShort =>
      pick('Branch Comm.', 'બ્રાન્ચ કમિશન', 'शाखा कमीशन');
  String depositExceedsFareErr(double maxFare) => pick(
        'Deposit cannot exceed total fare (₹${maxFare.toStringAsFixed(0)}).',
        'જમા રકમ (Deposit) કુલ ભાડા ₹${maxFare.toStringAsFixed(0)} કરતાં વધારે ન હોઈ શકે.',
        'जमा राशि कुल किराए (₹${maxFare.toStringAsFixed(0)}) से अधिक नहीं हो सकती।',
      );
  String get depositNegativeErr => pick(
        'Deposit amount cannot be negative.',
        'જમા રકમ 0 કરતાં ઓછી ન હોઈ શકે.',
        'जमा राशि 0 से कम नहीं हो सकती।',
      );
  String collectExceedsDueErr(double maxDue) => pick(
        'Amount cannot exceed balance due (₹${maxDue.toStringAsFixed(0)}).',
        'ઉઘરાણી રકમ બાકી રહેલા ₹${maxDue.toStringAsFixed(0)} કરતાં વધારે ન હોઈ શકે.',
        'संग्रह राशि बकाया ₹${maxDue.toStringAsFixed(0)} से अधिक नहीं हो सकती।',
      );
  String get branchTourCommPctLabel => pick(
        'Tour / Full Bus Comm. %',
        'ટૂર / ફૂલ બસ કમિશન %',
        'टूर / फुल बस कमीशन %',
      );
  String get tourCommShort =>
      pick('Tour Comm.', 'ટૂર કમિ.', 'टूर कमी.');
  String get navTourCharter => pick(
        'Full Bus Tour / Charter',
        'ફૂલ બસ ટૂર બુકિંગ',
        'फुल बस टूर बुकिंग',
      );
  String get tourCharterBannerTitle => pick(
        'Full Bus Charter & Tour Bookings',
        'ફૂલ બસ ચાર્ટર અને ટૂર બુકિંગ',
        'फुल बस चार्टर और टूर बुकिंग',
      );
  String get tourCharterBannerSub => pick(
        'Book an entire bus for tours, weddings or group yatras — auto-locks seats for those dates.',
        'ટૂર, લગ્ન કે યાત્રા માટે આખી બસ બુક કરો — તે તારીખો પર સિંગલ સીટ બુકિંગ આપોઆપ બંધ રહેશે.',
        'टूर, शादी या यात्रा के लिए पूरी बस बुक करें — उन तिथियों पर सिंगल सीट बुकिंग स्वतः बंद रहेगी।',
      );
  String get tourCallAgencyTitle => pick(
        'Mandatory: Confirm with Main Agency Before Booking',
        'ફરજિયાત સૂચના: બુકિંગ કરતા પહેલા મેઇન એજન્સી સાથે વાત કરો',
        'अनिवार्य निर्देश: बुकिंग से पहले मुख्य एजेंसी से बात करें',
      );
  String get tourCallAgencyBody => pick(
        'Full-bus availability, tour fare, driver allowance & route timings must be confirmed on a phone call with the Main Agency before confirming any Tour / Charter.',
        'કોઈપણ ટૂર/પ્રવાસ માટે આખી બસ બુક કરતા પહેલા મેઇન એજન્સી સાથે ફોન પર વાત કરીને બસ ખાલી હોવાની, તારીખ અને ભાડાની ખાતરી અવશ્ય કરી લેવી.',
        'किसी भी टूर के लिए पूरी बस बुक करने से पहले मुख्य एजेंसी से कॉल पर बात करके बस, तारीख और किराया कन्फर्म करना आवश्यक है।',
      );
  String get callMainAgencyBtn => pick(
        'Call Main Agency',
        'મેઇન એજન્સીને કૉલ કરો',
        'मुख्य एजेंसी को कॉल करें',
      );
  String get tourConfirmAgencyCheckbox => pick(
        'I have spoken with the Main Agency and confirmed this bus, tour dates, and total fare.',
        'મેં મેઇન એજન્સી સાથે વાત કરીને આ બસ, તારીખ અને કુલ ભાડું કન્ફર્મ કરી લીધું છે.',
        'मैंने मुख्य एजेंसी से बात करके बस, तिथियां और कुल किराया कन्फर्म कर लिया है।',
      );
  String get tourConfirmAgencyRequiredErr => pick(
        'Please call Main Agency and tick the confirmation box before booking.',
        'બુકિંગ કરતા પહેલા કૃપા કરીને મેઇન એજન્સી સાથે વાત કરીને ઉપરનું બોક્સ ટિક કરો.',
        'कृपया पहले मुख्य एजेंसी से बात करें और ऊपर दिया गया कन्फर्मेशन बॉक्स टिक करें।',
      );
  String get tourFormSectionTitle => pick(
        'New Full Bus Charter',
        'નવું ફૂલ બસ ટૂર બુકિંગ',
        'नई फुल बस चार्टर बुकिंग',
      );
  String get tourSelectBusLabel =>
      pick('Select Bus *', 'બસ પસંદ કરો *', 'बस चुनें *');
  String get tourStartDateLabel =>
      pick('Tour Start Date *', 'ટૂર શરૂ તારીખ *', 'टूर शुरू तिथि *');
  String get tourEndDateLabel =>
      pick('Tour End Date *', 'ટૂર પૂર્ણ તારીખ *', 'टूर समाप्ति तिथि *');
  String get tourDestinationLabel => pick(
        'Tour Destination / Route *',
        'ટૂર સ્થળ / રૂટની વિગત *',
        'टूर गंतव्य / विवरण *',
      );
  String get tourNotesOptLabel => pick(
        'Pickup Place / Special Notes (Optional)',
        'ઉપડવાનું સ્થળ / ખાસ નોંધ (વૈકલ્પિક)',
        'पिकअप स्थान / विशेष नोट्स (वैकल्पिक)',
      );
  String get tourTotalFareLabel => pick(
        'Total Tour Fare (₹) *',
        'કુલ ટૂર ભાડું (₹) *',
        'कुल टूर किराया (₹) *',
      );
  String get tourAdvancePaidLabel => pick(
        'Advance Deposit Received (₹)',
        'મળેલ એડવાન્સ જમા (₹)',
        'मिला अग्रिम जमा (₹)',
      );
  String get tourCommissionRateLabel => pick(
        'Branch Tour Comm. %',
        'બ્રાન્ચ ટૂર કમિશન %',
        'शाखा टूर कमीशन %',
      );
  String get tourConfirmBookingBtn => pick(
        'Lock Bus & Confirm Tour',
        'બસ લોક કરી ટૂર કન્ફર્મ કરો',
        'बस लॉक करें और टूर कन्फर्म करें',
      );
  String get tourNoBusesHint => pick(
        'No buses in fleet yet. Main Agency must add a bus first.',
        'હજી કોઈ બસ ઉમેરેલ નથી. પહેલા મેઇન એજન્સીએ બસ ઉમેરવી પડશે.',
        'अभी कोई बस नहीं है। पहले मुख्य एजेंसी को बस जोड़नी होगी।',
      );
  String get tourEndBeforeStartErr => pick(
        'End date cannot be earlier than start date.',
        'ટૂર પૂર્ણ તારીખ શરૂ તારીખ કરતા પહેલાં ન હોઈ શકે.',
        'समाप्ति तिथि प्रारंभ तिथि से पहले नहीं हो सकती।',
      );
  String get tourInvalidFareErr => pick(
        'Please enter a valid total tour fare greater than ₹0.',
        'કૃપા કરીને ₹0 કરતાં વધુ માન્ય ટૂર ભાડું દાખલ કરો.',
        'कृपया ₹0 से अधिक मान्य कुल टूर किराया दर्ज करें।',
      );
  String get tourBookingSuccessSnack => pick(
        'Bus locked for Full Tour! Individual seat booking on these dates is now disabled.',
        'ફૂલ બસ ટૂર બુક થઈ ગઈ! આ તારીખોમાં સિંગલ સીટ બુકિંગ લોક થઈ ગયું છે.',
        'फुल बस टूर बुक हो गया! इन तिथियों पर सिंगल सीट बुकिंग लॉक हो गई है।',
      );
  String tourBookedDatesWarn(String dest, String dates) => pick(
        'Bus booked on $dates for $dest',
        'આ બસ $dates ના રોજ $dest ટૂરમાં બુક છે',
        'यह बस $dates को $dest टूर में बुक है',
      );
  String get tourLockedBannerTitle => pick(
        'Individual Seat Booking Locked — Full Tour Charter',
        'સિંગલ સીટ બુકિંગ બંધ — આખી બસ ટૂરમાં બુક છે',
        'सिंगल सीट बुकिंग लॉक — पूरी बस टूर में बुक है',
      );
  String tourLockedBannerBody(String bus, String dest, String dates) => pick(
        '$bus is reserved for a Full Tour Charter ($dest) on $dates. No individual seats can be sold for this trip date.',
        'બસ $bus તા. $dates દરમિયાન "$dest" ટૂર માટે ફૂલ બુક થયેલી છે. આ તારીખે કોઈ અલગ સીટ બુક થઈ શકશે નહીં.',
        'बस $bus दिनांक $dates को "$dest" टूर के लिए फुल बुक है। इस तारीख को कोई सिंगल सीट बुक नहीं की जा सकती।',
      );
  String tourSeatBookingLockedErr(String bus, String dest) => pick(
        'Cannot book seats: $bus is locked for Full Tour ($dest) on this date.',
        'સીટ બુક ન થઈ શકે: આ તારીખે $bus ફૂલ ટૂર ($dest) માં બુક છે.',
        'सीट बुक नहीं हो सकती: इस तिथि को $bus फुल टूर ($dest) में बुक है।',
      );
  String get tourListTitle => pick(
        'Booked Full-Bus Tours',
        'બુક થયેલ ફૂલ-બસ ટૂર',
        'बुक किए गए फुल-बस टूर',
      );
  String get tourFilterAll => pick('All Tours', 'બધી ટૂર', 'सभी टूर');
  String get tourFilterActive =>
      pick('Confirmed', 'કન્ફર્મ ટૂર', 'कन्फर्म टूर');
  String get tourFilterCancelled =>
      pick('Cancelled', 'રદ થયેલ', 'रद्द');
  String get tourSearchHint => pick(
        'Search customer, phone, destination or bus...',
        'કસ્ટમર, ફોન, ટૂર સ્થળ કે બસ શોધો...',
        'ग्राहक, फ़ोन, गंतव्य या बस खोजें...',
      );
  String get tourNoToursEmpty => pick(
        'No tour charters booked yet.',
        'હજી સુધી કોઈ ફૂલ-બસ ટૂર બુક થઈ નથી.',
        'अभी तक कोई फुल-बस टूर बुक नहीं हुआ है।',
      );
  String tourDaysCount(int days) => pick(
        days == 1 ? '1 Day' : '$days Days',
        '$days દિવસ',
        '$days दिन',
      );
  String get tourBalanceCollectBtn =>
      pick('Collect Balance', 'બાકી રકમ જમા કરો', 'बकाया जमा करें');
  String get tourCancelCharterBtn =>
      pick('Cancel Charter', 'ટૂર રદ કરો', 'टूर रद्द करें');
  String tourCancelConfirmBody(String bus, String dest) => pick(
        'Cancel full-bus charter for $bus ($dest)? Seat bookings for those dates will reopen.',
        '$bus ની "$dest" ટૂર રદ કરવી છે? તે પછી આ તારીખોમાં સીટ બુકિંગ ફરી ચાલુ થઈ જશે.',
        'क्या $bus का "$dest" टूर रद्द करना है? इसके बाद उन तिथियों की सीट बुकिंग फिर खुल जाएगी।',
      );
  String get tourOriginLabel => pick(
        'Start City / Pickup *',
        'શરૂઆતનું સ્થળ (Origin) *',
        'प्रारंभ स्थान (Origin) *',
      );
  String get tourEndPlaceLabel => pick(
        'Destination City *',
        'જવાનું સ્થળ (Destination) *',
        'गंतव्य स्थान (Destination) *',
      );
  String get tourOptionalViaLabel => pick(
        'Optional Via City (e.g. Somnath, Ambaji)',
        'વૈકલ્પિક Via (વાયા) શહેર ઉમેરો',
        'वैकल्पिक Via (वाया) शहर जोड़ें',
      );
  String get tourFindRoadsBtn => pick(
        'Find Possible Roads (KM)',
        'શક્ય રસ્તા અને કિલોમીટર શોધો',
        'संभावित रास्ते और किलोमीटर खोजें',
      );
  String get tourPossibleRoadsTitle => pick(
        'Choose Best Road (No Village Stops)',
        'બેસ્ટ રોડ પસંદ કરો (વચ્ચેના ગામડાં વગર)',
        'बेस्ट रोड चुनें (बिना बीच के गाँव)',
      );
  String get tourFindingRoads => pick(
        'Finding best highway options & kilometers...',
        'શક્ય રસ્તા અને કિલોમીટર શોધી રહ્યા છીએ...',
        'संभावित हाईवे और किलोमीटर खोज रहे हैं...',
      );
  String get tourNoViaHint => pick(
        'Direct / No Via added (Optional)',
        'સીધો રસ્તો — કોઈ Via ઉમેરેલ નથી (વૈકલ્પિક)',
        'सीधा मार्ग — कोई Via नहीं (वैकल्पिक)',
      );
  String get tourRoadFindFailed => pick(
        'Could not fetch road suggestions; you can still enter details manually.',
        'રોડ સજેશન ન મળ્યા; તમે જાતે વિગત ભરીને બુક કરી શકો છો.',
        'रोड सुझाव नहीं मिले; आप स्वयं विवरण भरकर बुक कर सकते हैं।',
      );
  String get tourPerKmCalcHint => pick(
        'Rate ₹/km (Optional Calc)',
        'પ્રતિ કિ.મી. ભાવ ₹ (ગણતરી માટે)',
        'प्रति कि.मी. दर ₹ (गणना के लिए)',
      );
  String get tourEditCharterBtn => pick(
        'Edit / Change Route',
        'રૂટ / ટૂર બદલો',
        'रूट / टूर बदलें',
      );
  String get tourEditCharterTitle => pick(
        'Edit Tour Charter & Route (Main Agency)',
        'ટૂર અને રૂટ સુધારો (મેઇન એજન્સી)',
        'टूर और रूट बदलें (मुख्य एजेंसी)',
      );
  String get tourUpdatedSnack => pick(
        'Tour charter & route updated successfully.',
        'ટૂર બુકિંગ અને રૂટ અપડેટ થઈ ગયો છે.',
        'टूर बुकिंग और रूट अपडेट हो गया है।',
      );
  String get tourDepartureTimeLabel => pick(
        'Departure Time *',
        'ઉપડવાનો સમય *',
        'प्रस्थान समय *',
      );
  String get tourOneWayChip => pick(
        'One-Way',
        'ફક્ત એક તરફ (One-Way)',
        'एक तरफ़ (One-Way)',
      );
  String get tourRoundTripChip => pick(
        'Round Trip (Return Back)',
        'જઈને પાછા આવવાનું (Round Trip / જાન)',
        'राउंड ट्रिप (वापसी सहित)',
      );
  String get tourRoundTripBadge => pick(
        'Round Trip (2× KM)',
        'આવવા-જવા (2× KM)',
        'राउंड ट्रिप (2× KM)',
      );
  String tourPickupTimeBadge(String time) => pick(
        'Pickup: $time',
        'ઉપડશે: $time',
        'पिकअप: $time',
      );
  String get searchTripRouteHint => pick(
        'Search trip, route, stop or district...',
        'ટ્રિપ, રૂટ, ગામ કે જિલ્લો શોધો...',
        'ट्रिप, रूट, स्टॉप या जिला खोजें...',
      );
  String get tourScheduleSection => pick(
        '1. Bus & Tour Schedule',
        '૧. બસ અને ટૂર સમયપત્રક',
        '1. बस और टूर समय-सारणी',
      );
  String get tourRouteSection => pick(
        '2. Route, Optional Via & Road (KM)',
        '૨. રૂટ, વૈકલ્પિક Via અને રોડ (KM)',
        '2. रूट, वैकल्पिक Via और रोड (KM)',
      );
  String get tourBillingSection => pick(
        '3. Customer & Fare Settlement',
        '૩. કસ્ટમર અને ભાડાની ગણતરી',
        '3. ग्राहक और किराया हिसाब',
      );
}

extension BuildContextL10n on BuildContext {
  AppL10n get l10n => AppL10n.of(this);
}
