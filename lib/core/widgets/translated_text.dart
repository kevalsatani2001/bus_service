import 'package:flutter/material.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/services/auto_translate_service.dart';

/// Drop-in Text widget that automatically translates dynamic user/DB strings
/// into the active UI language (`en`, `gu`, `hi`) at ₹0 cost using
/// [AutoTranslateService] with instant cache + offline fallback.
class TranslatedText extends StatefulWidget {
  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;
  final bool? softWrap;
  final String Function(String translated)? formatter;

  const TranslatedText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
    this.softWrap,
    this.formatter,
  });

  @override
  State<TranslatedText> createState() => _TranslatedTextState();
}

class _TranslatedTextState extends State<TranslatedText> {
  String _resolved = '';
  AppLanguage? _lastLang;
  String? _lastSource;
  int _requestToken = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTranslation();
  }

  @override
  void didUpdateWidget(covariant TranslatedText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _syncTranslation();
    }
  }

  void _syncTranslation() {
    final target = AppL10n.of(context).language;
    final src = widget.text;
    if (_lastLang == target && _lastSource == src) return;

    _lastLang = target;
    _lastSource = src;

    final sync = AutoTranslateService.instance.getCachedOrLocal(src, target);
    if (sync != null) {
      _resolved = sync;
      return;
    }

    _resolved = src;
    final token = ++_requestToken;
    AutoTranslateService.instance.translate(src, to: target).then((result) {
      if (!mounted || token != _requestToken) return;
      if (result != _resolved) {
        setState(() => _resolved = result);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final target = AppL10n.of(context).language;
    if (_lastLang != target || _lastSource != widget.text) {
      _syncTranslation();
    }
    final display =
        widget.formatter != null ? widget.formatter!(_resolved) : _resolved;
    return Text(
      display,
      style: widget.style,
      maxLines: widget.maxLines,
      overflow: widget.overflow,
      textAlign: widget.textAlign,
      softWrap: widget.softWrap,
    );
  }
}
