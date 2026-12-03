import 'dart:typed_data';
import 'package:bus_service/web_panels/agency_dashboard/widgets/ticket_print_data.dart';

Future<void> printTicketImpl(TicketPrintData? data) async {}

Future<void> downloadTicketPdfImpl(TicketPrintData data) async {}

Future<void> shareTicketPdfImpl(TicketPrintData data) async {}

Future<void> exportPdfBytesImpl(Uint8List bytes, String filename) async {}

Future<bool> sharePdfToWhatsAppImpl(
  TicketPrintData data, {
  required String targetPhone,
  required String message,
}) async =>
    false;
