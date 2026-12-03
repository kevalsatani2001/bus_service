import 'dart:typed_data';
import 'ticket_print_data.dart';
import 'printer_impl_stub.dart'
    if (dart.library.html) 'printer_web.dart'
    if (dart.library.io) 'printer_mobile.dart' as impl;

export 'ticket_print_data.dart';

Future<void> printTicket([TicketPrintData? data]) => impl.printTicketImpl(data);

Future<void> downloadTicketPdf(TicketPrintData data) => impl.downloadTicketPdfImpl(data);

Future<void> shareTicketPdf(TicketPrintData data) => impl.shareTicketPdfImpl(data);

Future<void> exportPdfBytes(Uint8List bytes, String filename) =>
    impl.exportPdfBytesImpl(bytes, filename);

Future<bool> sharePdfToWhatsApp(
  TicketPrintData data, {
  required String targetPhone,
  required String message,
}) =>
    impl.sharePdfToWhatsAppImpl(data, targetPhone: targetPhone, message: message);
