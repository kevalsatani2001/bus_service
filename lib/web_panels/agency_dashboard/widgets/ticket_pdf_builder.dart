import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:bus_service/web_panels/agency_dashboard/widgets/ticket_print_data.dart';

/// Generates a pro A5 mobile-ready Digital Boarding Pass / Trip Memo PDF
/// containing an embedded QR code AND a clickable `pw.UrlLink` tracking button.
class TicketPdfBuilder {
  TicketPdfBuilder._();

  static const PdfColor _obsidian = PdfColor.fromInt(0xFF0A1224);
  static const PdfColor _obsidianMid = PdfColor.fromInt(0xFF15223D);
  static const PdfColor _indigo = PdfColor.fromInt(0xFF4338CA);
  static const PdfColor _emerald = PdfColor.fromInt(0xFF059669);
  static const PdfColor _emeraldSoft = PdfColor.fromInt(0xFFECFDF5);
  static const PdfColor _surfaceSubtle = PdfColor.fromInt(0xFFF4F7FC);
  static const PdfColor _border = PdfColor.fromInt(0xFFDCE3EF);
  static const PdfColor _ink = PdfColor.fromInt(0xFF0F172A);
  static const PdfColor _inkMuted = PdfColor.fromInt(0xFF5B6B82);

  static Future<Uint8List> buildPdf(TicketPrintData data) async {
    final pdf = pw.Document(
      title: 'Bus Ticket ${data.ticketId}',
      author: _pdfSafe(data.agencyName.isEmpty ? 'Travel Agency' : data.agencyName),
    );

    final qrPayload = data.qrData.isNotEmpty ? data.qrData : data.trackingUrl;
    final safeAgency = _pdfSafe(data.agencyName.isEmpty ? 'TRAVEL AGENCY' : data.agencyName).toUpperCase();
    final safePassenger = _pdfSafe(data.passengerName.isEmpty ? 'Passenger' : data.passengerName);
    final safePhone = _pdfSafe(data.passengerPhone);
    final safeWa = _pdfSafe(data.whatsappPhone);
    final safeSeat = _pdfSafe(data.seatNumber.isEmpty ? '-' : data.seatNumber);
    final rawBus = data.busNumber.trim();
    final safeBus = _pdfSafe(
      rawBus.isEmpty || rawBus.startsWith('__TBA_')
          ? 'TBA (Assigned on Trip Day)'
          : rawBus,
    );
    final safeRoute = _pdfSafe(data.routeName);
    final safeBranch = _pdfSafe(data.branchName);
    final safeBoarding = _pdfSafe(data.boardingPoint);
    final safeDrop = _pdfSafe(data.dropPoint);
    final safeDepTime = _pdfSafe(data.departureTimeLabel);
    final safePickupTime = _pdfSafe(data.boardingTimeLabel);
    final trackUrl = data.trackingUrl.trim();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5,
        margin: const pw.EdgeInsets.all(18),
        build: (context) => pw.Container(
          decoration: pw.BoxDecoration(
            color: PdfColors.white,
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(14)),
            border: pw.Border.all(color: _border, width: 1.2),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              // 1. Dark Obsidian Brand Header
              pw.Container(
                padding: const pw.EdgeInsets.fromLTRB(16, 14, 16, 14),
                decoration: const pw.BoxDecoration(
                  color: _obsidian,
                  borderRadius: pw.BorderRadius.vertical(top: pw.Radius.circular(13)),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            safeAgency,
                            style: pw.TextStyle(
                              color: PdfColors.white,
                              fontSize: 14,
                              fontWeight: pw.FontWeight.bold,
                              letterSpacing: 0.6,
                            ),
                          ),
                          pw.SizedBox(height: 3),
                          pw.Text(
                            safeBranch.isNotEmpty
                                ? 'E-BOARDING PASS • $safeBranch'
                                : 'E-BOARDING PASS & MORNING TRIP MEMO',
                            style: const pw.TextStyle(
                              color: PdfColor.fromInt(0xFF94A3B8),
                              fontSize: 8,
                              letterSpacing: 0.9,
                            ),
                          ),
                        ],
                      ),
                    ),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: pw.BoxDecoration(
                        color: _emerald,
                        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(20)),
                      ),
                      child: pw.Text(
                        _pdfSafe(data.ticketId),
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // 2. Route & Boarding Timing Spotlight
              pw.Container(
                padding: const pw.EdgeInsets.all(14),
                decoration: const pw.BoxDecoration(
                  color: _surfaceSubtle,
                  border: pw.Border(bottom: pw.BorderSide(color: _border)),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    if (safeRoute.isNotEmpty) ...[
                      pw.Text(
                        'ROUTE: $safeRoute',
                        style: pw.TextStyle(
                          color: _indigo,
                          fontSize: 8.5,
                          fontWeight: pw.FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                      pw.SizedBox(height: 8),
                    ],
                    pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Expanded(
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text(
                                'BOARDING POINT',
                                style: const pw.TextStyle(color: _inkMuted, fontSize: 7.5),
                              ),
                              pw.SizedBox(height: 2),
                              pw.Text(
                                safeBoarding,
                                style: pw.TextStyle(
                                  color: _ink,
                                  fontSize: 13,
                                  fontWeight: pw.FontWeight.bold,
                                ),
                              ),
                              if (safePickupTime.isNotEmpty) ...[
                                pw.SizedBox(height: 2),
                                pw.Text(
                                  'Pickup: $safePickupTime',
                                  style: pw.TextStyle(
                                    color: _emerald,
                                    fontSize: 8.5,
                                    fontWeight: pw.FontWeight.bold,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                          child: pw.Text(
                            '--->',
                            style: pw.TextStyle(
                              color: _indigo,
                              fontSize: 12,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                        ),
                        pw.Expanded(
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.end,
                            children: [
                              pw.Text(
                                'DROP POINT',
                                style: const pw.TextStyle(color: _inkMuted, fontSize: 7.5),
                              ),
                              pw.SizedBox(height: 2),
                              pw.Text(
                                safeDrop,
                                textAlign: pw.TextAlign.right,
                                style: pw.TextStyle(
                                  color: _ink,
                                  fontSize: 13,
                                  fontWeight: pw.FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // 3. Key Memo Fields: Bus No, Seat No, Departure Time & Passenger
              pw.Padding(
                padding: const pw.EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: pw.Column(
                  children: [
                    pw.Row(
                      children: [
                        pw.Expanded(
                          child: _infoTile('BUS NUMBER', safeBus),
                        ),
                        pw.SizedBox(width: 8),
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: const pw.BoxDecoration(
                            color: _obsidianMid,
                            borderRadius: pw.BorderRadius.all(pw.Radius.circular(10)),
                          ),
                          child: pw.Column(
                            children: [
                              pw.Text(
                                'SEAT NO.',
                                style: const pw.TextStyle(
                                  color: PdfColor.fromInt(0xFFCBD5E1),
                                  fontSize: 7.5,
                                ),
                              ),
                              pw.SizedBox(height: 2),
                              pw.Text(
                                safeSeat,
                                style: pw.TextStyle(
                                  color: PdfColors.white,
                                  fontSize: 15,
                                  fontWeight: pw.FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    pw.SizedBox(height: 8),
                    pw.Row(
                      children: [
                        pw.Expanded(
                          child: _infoTile('PASSENGER NAME', safePassenger),
                        ),
                        pw.SizedBox(width: 8),
                        pw.Expanded(
                          child: _infoTile(
                            'DEPARTURE / TRIP',
                            safeDepTime.isNotEmpty
                                ? '$safeDepTime (${_pdfSafe(data.tripId)})'
                                : _pdfSafe(data.tripId),
                          ),
                        ),
                      ],
                    ),
                    pw.SizedBox(height: 8),
                    pw.Row(
                      children: [
                        pw.Expanded(
                          child: _infoTile('CALLING PHONE', safePhone),
                        ),
                        if (safeWa.isNotEmpty && safeWa != safePhone) ...[
                          pw.SizedBox(width: 8),
                          pw.Expanded(
                            child: _infoTile('WHATSAPP PHONE', safeWa),
                          ),
                        ],
                      ],
                    ),
                    if (data.fareAmount > 0 || data.discountAmount > 0) ...[
                      pw.SizedBox(height: 8),
                      pw.Row(
                        children: [
                          if (data.discountAmount > 0) ...[
                            pw.Expanded(
                              child: _infoTile(
                                'DISCOUNT${data.discountLabel.isNotEmpty ? " (${_pdfSafe(data.discountLabel)})" : ""}',
                                '-INR ${data.discountAmount.toStringAsFixed(0)}',
                              ),
                            ),
                            pw.SizedBox(width: 8),
                          ],
                          pw.Expanded(
                            child: _infoTile(
                              data.gstAmount > 0
                                  ? 'TOTAL (incl. 5% GST)'
                                  : (data.discountAmount > 0
                                      ? 'NET FARE'
                                      : 'TOTAL FARE'),
                              'INR ${data.fareAmount.toStringAsFixed(0)}${data.gstAmount > 0 ? " (GST ${data.gstAmount.toStringAsFixed(0)})" : ""}',
                            ),
                          ),
                          pw.SizedBox(width: 8),
                          pw.Expanded(
                            child: _infoTile(
                              'PAID (${_pdfSafe(data.paymentMode).toUpperCase()})',
                              'INR ${data.paidAmount.toStringAsFixed(0)}',
                            ),
                          ),
                          pw.SizedBox(width: 8),
                          pw.Expanded(
                            child: _infoTile(
                              'BALANCE DUE',
                              data.balanceDue <= 0
                                  ? 'PAID FULL (INR 0)'
                                  : 'INR ${data.balanceDue.toStringAsFixed(0)}',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),

              // 4. Dashed Ticket Tear Divider
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 12),
                child: pw.Divider(color: _border, borderStyle: pw.BorderStyle.dashed),
              ),

              // 5. QR Code + Clickable Live Tracking Button (pw.UrlLink)
              pw.Padding(
                padding: const pw.EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.all(6),
                      decoration: pw.BoxDecoration(
                        color: PdfColors.white,
                        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
                        border: pw.Border.all(color: _border),
                      ),
                      child: pw.BarcodeWidget(
                        barcode: pw.Barcode.qrCode(),
                        data: qrPayload,
                        width: 102,
                        height: 102,
                      ),
                    ),
                    pw.SizedBox(width: 14),
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Container(
                            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: const pw.BoxDecoration(
                              color: _emeraldSoft,
                              borderRadius: pw.BorderRadius.all(pw.Radius.circular(12)),
                            ),
                            child: pw.Text(
                              'LIVE GPS TRACKING ENABLED',
                              style: pw.TextStyle(
                                color: _emerald,
                                fontSize: 7.5,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                          ),
                          pw.SizedBox(height: 6),
                          pw.Text(
                            'Check live bus location, speed & stop ETA directly:',
                            style: const pw.TextStyle(color: _inkMuted, fontSize: 8.5),
                          ),
                          pw.SizedBox(height: 8),
                          if (trackUrl.isNotEmpty) ...[
                            pw.UrlLink(
                              destination: trackUrl,
                              child: pw.Container(
                                width: double.infinity,
                                padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                                decoration: const pw.BoxDecoration(
                                  color: _emerald,
                                  borderRadius: pw.BorderRadius.all(pw.Radius.circular(8)),
                                ),
                                child: pw.Center(
                                  child: pw.Text(
                                    'TAP TO TRACK LIVE BUS ->',
                                    style: pw.TextStyle(
                                      color: PdfColors.white,
                                      fontSize: 9.5,
                                      fontWeight: pw.FontWeight.bold,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            pw.SizedBox(height: 5),
                            pw.UrlLink(
                              destination: trackUrl,
                              child: pw.Text(
                                trackUrl,
                                style: const pw.TextStyle(
                                  color: _indigo,
                                  fontSize: 7,
                                  decoration: pw.TextDecoration.underline,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              pw.Spacer(),

              // 6. Footer Note
              pw.Container(
                width: double.infinity,
                decoration: const pw.BoxDecoration(
                  color: _surfaceSubtle,
                  borderRadius: pw.BorderRadius.vertical(bottom: pw.Radius.circular(13)),
                ),
                child: pw.Column(
                  children: [
                    pw.Container(height: 1, color: _border),
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                      child: pw.Text(
                        'Please arrive at your boarding point 10 minutes early. Tap the green button or scan QR anytime to track your bus live.',
                        textAlign: pw.TextAlign.center,
                        style: const pw.TextStyle(color: _inkMuted, fontSize: 7.5),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return pdf.save();
  }

  static pw.Widget _infoTile(String label, String value) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: pw.BoxDecoration(
        color: _surfaceSubtle,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
        border: pw.Border.all(color: _border),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            label,
            style: const pw.TextStyle(color: _inkMuted, fontSize: 7),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            value,
            style: pw.TextStyle(
              color: _ink,
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  /// Ensures built-in PDF fonts never emit missing-glyph boxes (`▯`) when names
  /// contain Gujarati Unicode syllables or non-WinAnsi symbols.
  static String _pdfSafe(String input) => pdfSafe(input);

  static String pdfSafe(String input) {
    var out = input
        .replaceAll('₹', 'Rs.')
        .replaceAll('→', '->')
        .replaceAll('•', '|')
        .replaceAll('–', '-')
        .replaceAll('—', '-');

    const knownGuj = {
      'વરાછા': 'Varachha',
      'બારડોલી': 'Bardoli',
      'વ્યારા': 'Vyara',
      'મહુવા': 'Mahuva',
      'સુરત': 'Surat',
      'ધારી': 'Dhari',
      'અમરેલી': 'Amreli',
      'રાજકોટ': 'Rajkot',
      'કામરેજ': 'Kamrej',
    };
    knownGuj.forEach((k, v) {
      out = out.replaceAll(k, v);
    });

    if (out.runes.any((r) => r >= 0x0A80 && r <= 0x0AFF)) {
      out = _transliterateGujarati(out);
    }

    final clean = StringBuffer();
    for (final r in out.runes) {
      if (r >= 32 && r <= 126) {
        clean.writeCharCode(r);
      } else if (r == 10 || r == 13) {
        clean.write(' ');
      }
    }
    return clean.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static String _transliterateGujarati(String text) {
    const map = <int, String>{
      0x0A85: 'a', 0x0A86: 'aa', 0x0A87: 'i', 0x0A88: 'ee', 0x0A89: 'u',
      0x0A8A: 'oo', 0x0A8F: 'e', 0x0A90: 'ai', 0x0A93: 'o', 0x0A94: 'au',
      0x0A95: 'k', 0x0A96: 'kh', 0x0A97: 'g', 0x0A98: 'gh',
      0x0A9A: 'ch', 0x0A9B: 'chh', 0x0A9C: 'j', 0x0A9D: 'jh',
      0x0A9F: 't', 0x0AA0: 'th', 0x0AA1: 'd', 0x0AA2: 'dh', 0x0AA3: 'n',
      0x0AA4: 't', 0x0AA5: 'th', 0x0AA6: 'd', 0x0AA7: 'dh', 0x0AA8: 'n',
      0x0AAA: 'p', 0x0AAB: 'ph', 0x0AAC: 'b', 0x0AAD: 'bh', 0x0AAE: 'm',
      0x0AAF: 'y', 0x0AB0: 'r', 0x0AB2: 'l', 0x0AB3: 'l', 0x0AB5: 'v',
      0x0AB6: 'sh', 0x0AB7: 'sh', 0x0AB8: 's', 0x0AB9: 'h',
      0x0ABE: 'a', 0x0ABF: 'i', 0x0AC0: 'i', 0x0AC1: 'u', 0x0AC2: 'u',
      0x0AC7: 'e', 0x0AC8: 'ai', 0x0ACB: 'o', 0x0ACC: 'au', 0x0A82: 'n',
      0x0AE6: '0', 0x0AE7: '1', 0x0AE8: '2', 0x0AE9: '3', 0x0AEA: '4',
      0x0AEB: '5', 0x0AEC: '6', 0x0AED: '7', 0x0AEE: '8', 0x0AEF: '9',
    };
    final runes = text.runes.toList();
    final sb = StringBuffer();
    for (var i = 0; i < runes.length; i++) {
      final r = runes[i];
      if (r == 0x0ACD) continue; // halant
      final mapped = map[r];
      if (mapped != null) {
        sb.write(mapped);
        final isConsonant = r >= 0x0A95 && r <= 0x0AB9;
        final next = i + 1 < runes.length ? runes[i + 1] : 0;
        final nextIsVowelSignOrHalant =
            (next >= 0x0ABE && next <= 0x0ACD) || next == 0x0A82;
        if (isConsonant && !nextIsVowelSignOrHalant && next >= 0x0A95 && next <= 0x0AB9) {
          sb.write('a');
        }
      } else {
        sb.writeCharCode(r);
      }
    }
    return sb.toString();
  }
}
