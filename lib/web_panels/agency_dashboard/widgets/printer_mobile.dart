import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/ticket_pdf_builder.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/ticket_print_data.dart';

const MethodChannel _waPdfChannel = MethodChannel('com.smarttravel.saas/whatsapp_pdf');

Future<void> printTicketImpl(TicketPrintData? data) async {
  if (data == null) return;
  final pdfBytes = await TicketPdfBuilder.buildPdf(data);
  if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) return;
  await Printing.layoutPdf(
    name: 'Ticket_${data.ticketId}.pdf',
    onLayout: (_) async => pdfBytes,
  );
}

Future<void> downloadTicketPdfImpl(TicketPrintData data) async {
  final pdfBytes = await TicketPdfBuilder.buildPdf(data);
  await exportPdfBytesImpl(pdfBytes, 'Ticket_${data.ticketId}.pdf');
}

Future<void> exportPdfBytesImpl(Uint8List pdfBytes, String filename) async {
  if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) return;
  await Printing.sharePdf(
    bytes: pdfBytes,
    filename: filename,
  );
}

Future<void> shareTicketPdfImpl(TicketPrintData data) => downloadTicketPdfImpl(data);

Future<bool> sharePdfToWhatsAppImpl(
  TicketPrintData data, {
  required String targetPhone,
  required String message,
}) async {
  final pdfBytes = await TicketPdfBuilder.buildPdf(data);
  if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) return true;

  var digits = targetPhone.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.startsWith('0') && digits.length == 11) {
    digits = digits.substring(1);
  }
  if (digits.length == 10) {
    digits = '91$digits';
  }

  if (!kIsWeb && Platform.isAndroid) {
    try {
      final launched = await _waPdfChannel.invokeMethod<bool>('sharePdfToWhatsApp', {
        'bytes': pdfBytes,
        'filename': 'Ticket_${data.ticketId}.pdf',
        'phone': digits,
        'message': message,
      });
      if (launched == true) return true;
    } catch (_) {
      // Fall back to system share sheet below
    }
  }

  await Printing.sharePdf(
    bytes: pdfBytes,
    filename: 'Ticket_${data.ticketId}.pdf',
  );
  return true;
}
