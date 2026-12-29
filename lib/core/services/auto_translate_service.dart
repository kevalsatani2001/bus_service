import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/route_stop.dart';

/// Zero-cost multilingual translation engine for dynamic user-entered
/// and database-stored strings across English (`en`), Gujarati (`gu`), and Hindi (`hi`).
///
/// Strategy:
/// 1. Script guard (0ms, 0 network): skip if already in target script or purely numeric/ID.
/// 2. Instant offline Gujarati <-> Devanagari Unicode transliterator (0ms, 0 network) for Indian stop/city names.
/// 3. Offline Transit SaaS Phrasebook (0ms, 0 network) for built-in plan tiers, badges & ops notes.
/// 4. Persistent `SharedPreferences` + in-memory cache + free `translate.googleapis.com` (`client=gtx`, ₹0 cost, CORS enabled).
class AutoTranslateService {
  AutoTranslateService._();
  static final AutoTranslateService instance = AutoTranslateService._();

  static const String _prefsKey = 'yp_auto_tx_cache_v1';
  static const int _maxCachedEntries = 500;

  final Map<String, String> _memCache = {};
  final Map<String, Future<String>> _inFlight = {};
  bool _prefsLoaded = false;

  bool get _isTesting =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  @visibleForTesting
  void clearMemoryCacheForTest() {
    _memCache.clear();
    _inFlight.clear();
  }

  static final RegExp _gujRegex = RegExp(r'[\u0A80-\u0AFF]');
  static final RegExp _devRegex = RegExp(r'[\u0900-\u097F]');
  static final RegExp _latinRegex = RegExp(r'[A-Za-z]');
  static final RegExp _nonTranslatableIdRegex =
      RegExp(r'^[A-Za-z]{0,4}[-_ ]?\d[\dA-Za-z\-/:., ]*$');

  static bool containsGujarati(String s) => _gujRegex.hasMatch(s);
  static bool containsDevanagari(String s) => _devRegex.hasMatch(s);
  static bool containsIndic(String s) =>
      containsGujarati(s) || containsDevanagari(s);

  static bool _isLikelyNonTranslatable(String s) {
    final t = s.trim();
    if (t.length <= 1) return true;
    if (t.startsWith('http://') || t.startsWith('https://')) return true;
    if (_nonTranslatableIdRegex.hasMatch(t) && !t.contains(' ')) return true;
    // Purely numbers, phone numbers, dates, currency amounts
    if (!RegExp(r'[A-Za-z\u0A80-\u0AFF\u0900-\u097F]').hasMatch(t)) return true;
    return false;
  }

  /// Offline Unicode block transliterator between Gujarati (`0A80..0AFF`)
  /// and Devanagari (`0900..097F`). Gives instant Hindi/Gujarati script parity
  /// for city/stop/person names with zero network cost.
  static String gujaratiToDevanagari(String input) {
    if (!containsGujarati(input)) return input;
    final sb = StringBuffer();
    for (final rune in input.runes) {
      if (rune >= 0x0A80 && rune <= 0x0AFF) {
        sb.writeCharCode(rune - 0x0180);
      } else {
        sb.writeCharCode(rune);
      }
    }
    return sb.toString();
  }

  static String devanagariToGujarati(String input) {
    if (!containsDevanagari(input)) return input;
    final sb = StringBuffer();
    for (final rune in input.runes) {
      if (rune >= 0x0900 && rune <= 0x097F) {
        sb.writeCharCode(rune + 0x0180);
      } else {
        sb.writeCharCode(rune);
      }
    }
    return sb.toString();
  }

  /// Instant offline phrasebook for common SaaS plans, badges & crew operational phrases.
  static const Map<String, ({String en, String gu, String hi})> _phrasebook = {
    'free demo': (
      en: 'Free Demo',
      gu: 'ફ્રી ડેમો',
      hi: 'फ्री डेमो',
    ),
    '7-day trial': (
      en: '7-DAY TRIAL',
      gu: '૭-દિવસ ટ્રાયલ',
      hi: '7-दिन ट्रायल',
    ),
    'starter': (
      en: 'Starter',
      gu: 'સ્ટાર્ટર',
      hi: 'स्टार्टर',
    ),
    'growth': (
      en: 'Growth',
      gu: 'ગ્રોથ',
      hi: 'ग्रोथ',
    ),
    'fleet pro': (
      en: 'Fleet Pro',
      gu: 'ફ્લીટ પ્રો',
      hi: 'फ्लीट प्रो',
    ),
    'free setup': (
      en: 'FREE SETUP',
      gu: 'ફ્રી સેટઅપ',
      hi: 'फ्री सेटअप',
    ),
    'most popular': (
      en: 'MOST POPULAR',
      gu: 'સૌથી લોકપ્રિય',
      hi: 'सबसे लोकप्रिय',
    ),
    'best value': (
      en: 'BEST VALUE',
      gu: 'બેસ્ટ વેલ્યુ',
      hi: 'बेस्ट वैल्यू',
    ),
    '1 bus • unlimited drivers/conductors • full live gps & qr pass trial': (
      en: '1 Bus • Unlimited Drivers/Conductors • Full Live GPS & QR Pass trial',
      gu: '૧ બસ • અનલિમિટેડ ડ્રાઇવર/કંડક્ટર • લાઇવ GPS અને QR પાસ ટ્રાયલ',
      hi: '1 बस • अनलिमिटेड ड्राइवर/कंडक्टर • लाइव GPS और QR पास ट्रायल',
    ),
    'up to 3 buses • unlimited drivers/conductors • qr + whatsapp pdf • live gps': (
      en: 'Up to 3 Buses • Unlimited Drivers/Conductors • QR + WhatsApp PDF • Live GPS',
      gu: 'મહત્તમ ૩ બસ • અનલિમિટેડ ડ્રાઇવર/કંડક્ટર • QR + WhatsApp PDF • લાઇવ GPS',
      hi: 'अधिकतम 3 बसें • अनलिमिटेड ड्राइवर/कंडक्टर • QR + WhatsApp PDF • लाइव GPS',
    ),
    'up to 8 buses • unlimited crew • priority live gps & morning memo pdf': (
      en: 'Up to 8 Buses • Unlimited Crew • Priority Live GPS & Morning Memo PDF',
      gu: 'મહત્તમ ૮ બસ • અનલિમિટેડ સ્ટાફ • પ્રાયોરિટી લાઇવ GPS અને મોર્નિંગ મેમો PDF',
      hi: 'अधिकतम 8 बसें • अनलिमिटेड स्टाफ • प्रायोरिटी लाइव GPS व मॉर्निंग मेमो PDF',
    ),
    'up to 25 buses • unlimited crew • multi-branch analytics & custom branding': (
      en: 'Up to 25 Buses • Unlimited Crew • Multi-Branch Analytics & Custom Branding',
      gu: 'મહત્તમ ૨૫ બસ • અનલિમિટેડ સ્ટાફ • મલ્ટી-બ્રાન્ચ એનાલિટિક્સ અને કસ્ટમ બ્રાન્ડિંગ',
      hi: 'अधिकतम 25 बसें • अनलिमिटेड स्टाफ • मल्टी-ब्रांच एनालिटिक्स व कस्टम ब्रांडिंग',
    ),
    'declined by agency': (
      en: 'Declined by agency',
      gu: 'એજન્સી દ્વારા અસ્વીકૃત',
      hi: 'एजेंसी द्वारा अस्वीकृत',
    ),
    'all active agencies': (
      en: 'All Active Agencies',
      gu: 'બધી એજન્સીઓ',
      hi: 'सभी एजेंसियां',
    ),
    'tyre puncture': (
      en: 'Tyre puncture',
      gu: 'ટાયર પંચર',
      hi: 'टायर पंचर',
    ),
    'engine issue': (
      en: 'Engine issue',
      gu: 'એન્જિન ખામી',
      hi: 'इंजन समस्या',
    ),
    'highway jam': (
      en: 'Highway jam',
      gu: 'હાઇવે ટ્રાફિક જામ',
      hi: 'हाईवे जाम',
    ),
    'medical help': (
      en: 'Medical help',
      gu: 'મેડિકલ મદદ',
      hi: 'मेडिकल मदद',
    ),
  };

  static String _cacheKey(AppLanguage target, String text) =>
      '${target.code}|${text.trim()}';

  Future<void> _ensurePrefsLoaded() async {
    if (_prefsLoaded || _isTesting) {
      _prefsLoaded = true;
      return;
    }
    _prefsLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            if (k is String && v is String && v.isNotEmpty) {
              _memCache[k] = v;
            }
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _persistPrefs() async {
    if (_isTesting) return;
    try {
      while (_memCache.length > _maxCachedEntries) {
        _memCache.remove(_memCache.keys.first);
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(_memCache));
    } catch (_) {}
  }

  static bool _matchesTargetScript(String text, AppLanguage target) {
    switch (target) {
      case AppLanguage.gu:
        return containsGujarati(text) && !_latinRegex.hasMatch(text);
      case AppLanguage.hi:
        return containsDevanagari(text) && !_latinRegex.hasMatch(text);
      case AppLanguage.en:
        return !containsIndic(text);
    }
  }

  /// Resolves instant zero-latency local translation (phrasebook, target-script guard,
  /// persistent/memory cache). Returns `null` only if async free translation is needed.
  String? getCachedOrLocal(String text, AppLanguage target) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _isLikelyNonTranslatable(trimmed)) return text;

    final phrase = _phrasebook[trimmed.toLowerCase()];
    if (phrase != null) {
      return switch (target) {
        AppLanguage.en => phrase.en,
        AppLanguage.gu => phrase.gu,
        AppLanguage.hi => phrase.hi,
      };
    }

    if (_matchesTargetScript(trimmed, target)) {
      return trimmed;
    }

    final cached = _memCache[_cacheKey(target, trimmed)];
    if (cached != null && cached.isNotEmpty) {
      return cached;
    }

    // Pure Gujarati <-> Devanagari transliteration for names/stops without English words
    if (target == AppLanguage.hi &&
        containsGujarati(trimmed) &&
        !_latinRegex.hasMatch(trimmed)) {
      return gujaratiToDevanagari(trimmed);
    }
    if (target == AppLanguage.gu &&
        containsDevanagari(trimmed) &&
        !_latinRegex.hasMatch(trimmed)) {
      return devanagariToGujarati(trimmed);
    }

    return null;
  }

  /// Returns an instant display string for a [RouteStop] in [target] language.
  static String stopLabelSync(RouteStop stop, AppLanguage target) {
    final en = stop.name.trim();
    final gu = stop.nameGuj.trim();
    if (target == AppLanguage.gu) {
      if (gu.isNotEmpty) return gu;
      if (containsDevanagari(en)) return devanagariToGujarati(en);
      return en;
    }
    if (target == AppLanguage.hi) {
      if (gu.isNotEmpty && containsGujarati(gu)) {
        return gujaratiToDevanagari(gu);
      }
      if (containsGujarati(en)) return gujaratiToDevanagari(en);
      return en.isNotEmpty ? en : gu;
    }
    return en.isNotEmpty ? en : gu;
  }

  /// Translates [text] into [to] (defaults to active [AppL10n.currentLanguage])
  /// at ₹0 cost, caching permanently across sessions.
  Future<String> translate(
    String text, {
    AppLanguage? to,
    Duration timeout = const Duration(seconds: 4),
  }) async {
    final target = to ?? AppL10n.currentLanguage;
    final trimmed = text.trim();
    if (trimmed.isEmpty) return text;

    final sync = getCachedOrLocal(trimmed, target);
    if (sync != null) return sync;

    await _ensurePrefsLoaded();
    final afterPrefs = _memCache[_cacheKey(target, trimmed)];
    if (afterPrefs != null && afterPrefs.isNotEmpty) {
      return afterPrefs;
    }

    if (_isTesting) {
      return trimmed;
    }

    final key = _cacheKey(target, trimmed);
    final pending = _inFlight[key];
    if (pending != null) return pending;

    final future = _fetchFreeGoogleTranslate(trimmed, target, timeout: timeout)
        .then((translated) async {
      _inFlight.remove(key);
      if (translated != null && translated.isNotEmpty && translated != trimmed) {
        _memCache[key] = translated;
        await _persistPrefs();
        return translated;
      }
      return trimmed;
    }).catchError((_) {
      _inFlight.remove(key);
      return trimmed;
    });

    _inFlight[key] = future;
    return future;
  }

  Future<String?> _fetchFreeGoogleTranslate(
    String text,
    AppLanguage target, {
    required Duration timeout,
  }) async {
    try {
      final uri = Uri.https(
        'translate.googleapis.com',
        '/translate_a/single',
        {
          'client': 'gtx',
          'sl': 'auto',
          'tl': target.code,
          'dt': 't',
          'q': text,
        },
      );
      final resp = await http.get(uri).timeout(timeout);
      if (resp.statusCode != 200) return null;

      final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
      if (decoded is! List || decoded.isEmpty) return null;
      final segments = decoded[0];
      if (segments is! List) return null;

      final sb = StringBuffer();
      for (final seg in segments) {
        if (seg is List && seg.isNotEmpty && seg[0] is String) {
          sb.write(seg[0]);
        }
      }
      final result = sb.toString().trim();
      return result.isEmpty ? null : result;
    } catch (_) {
      return null;
    }
  }
}
