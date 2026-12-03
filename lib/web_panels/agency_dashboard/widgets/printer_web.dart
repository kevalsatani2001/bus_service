import 'dart:typed_data';
import 'package:universal_html/html.dart' as html;
import 'package:bus_service/web_panels/agency_dashboard/widgets/ticket_pdf_builder.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/ticket_print_data.dart';

Future<void> printTicketImpl(TicketPrintData? data) async {
  if (data == null) {
    html.window.print();
    return;
  }

  final printDiv = html.DivElement()
    ..style.position = 'fixed'
    ..style.left = '-9999px'
    ..innerHtml = '''
<div style="font-family:Arial,sans-serif;width:320px;padding:18px;border:1px solid #d1d5db;border-radius:12px;">
  <div style="background:#0a1224;color:#fff;padding:12px;border-radius:8px;margin-bottom:12px;">
    <div style="font-size:14px;font-weight:bold;">${data.agencyName}</div>
    <div style="font-size:10px;opacity:0.8;">Ticket ID: ${data.ticketId} • Trip: ${data.tripId}</div>
  </div>
  <div><b>Passenger:</b> ${data.passengerName}</div>
  <div><b>Phone:</b> ${data.passengerPhone}</div>
  ${data.busNumber.isNotEmpty ? '<div><b>Bus No:</b> ${data.busNumber}</div>' : ''}
  ${data.departureTimeLabel.isNotEmpty ? '<div><b>Departure:</b> ${data.departureTimeLabel}</div>' : ''}
  <div><b>Seat No:</b> ${data.seatNumber}</div>
  <div><b>Boarding:</b> ${data.boardingPoint}${data.boardingTimeLabel.isNotEmpty ? ' (${data.boardingTimeLabel})' : ''}</div>
  <div><b>Drop:</b> ${data.dropPoint}</div>
  <div style="text-align:center;margin:12px 0;">
    <img src="https://api.qrserver.com/v1/create-qr-code/?size=140x140&data=${Uri.encodeComponent(data.qrData)}" width="140"/>
  </div>
  <div style="text-align:center;font-size:10px;color:#059669;font-weight:bold;border-top:2px dashed #cbd5e1;padding-top:8px;">
    Live Track: ${data.trackingUrl}
  </div>
</div>
''';

  html.document.body?.append(printDiv);
  html.window.print();
  printDiv.remove();
}

Future<void> downloadTicketPdfImpl(TicketPrintData data) async {
  final pdfBytes = await TicketPdfBuilder.buildPdf(data);
  await exportPdfBytesImpl(pdfBytes, 'Ticket_${data.ticketId}.pdf');
}

Future<void> exportPdfBytesImpl(Uint8List pdfBytes, String filename) async {
  final blob = html.Blob([pdfBytes], 'application/pdf');
  final url = html.Url.createObjectUrlFromBlob(blob);
  final anchor = html.AnchorElement(href: url)
    ..setAttribute('download', filename)
    ..style.display = 'none';
  html.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  html.Url.revokeObjectUrl(url);
}

Future<void> shareTicketPdfImpl(TicketPrintData data) => downloadTicketPdfImpl(data);

/// On web, browsers cannot programmatically attach a local PDF into WhatsApp Web URLs,
/// so we download the PDF immediately and return `false` so the caller also opens `wa.me`.
Future<bool> sharePdfToWhatsAppImpl(
  TicketPrintData data, {
  required String targetPhone,
  required String message,
}) async {
  await downloadTicketPdfImpl(data);
  return false;
}
