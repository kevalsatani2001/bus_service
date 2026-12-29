import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/ticket_pdf_builder.dart';

/// Generates an A4 Morning Trip Memo / Passenger Manifest PDF for driver,
/// conductor, and agency booking-office confirmation calls.
class MorningMemoPdfBuilder {
  MorningMemoPdfBuilder._();

  static const PdfColor _obsidian = PdfColor.fromInt(0xFF0A1224);
  static const PdfColor _indigo = PdfColor.fromInt(0xFF4338CA);
  static const PdfColor _border = PdfColor.fromInt(0xFFDCE3EF);
  static const PdfColor _surface = PdfColor.fromInt(0xFFF4F7FC);
  static const PdfColor _ink = PdfColor.fromInt(0xFF0F172A);
  static const PdfColor _muted = PdfColor.fromInt(0xFF5B6B82);

  static String _fmtTime(DateTime dt) {
    final h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '$h12:$m $period';
  }

  static String _fmtDate(DateTime dt) {
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    return '$dd-$mm-${dt.year}';
  }

  static Future<Uint8List> buildMemoPdf({
    required String agencyName,
    required Trip trip,
    Bus? bus,
    BusRoute? route,
    UserStaff? driver,
    UserStaff? conductor,
    required List<Ticket> tickets,
  }) async {
    final dep = trip.effectiveDepartureTime();
    final safeAgency = TicketPdfBuilder.pdfSafe(
      agencyName.trim().isEmpty ? 'TRAVEL AGENCY' : agencyName,
    ).toUpperCase();
    final safeBus = TicketPdfBuilder.pdfSafe(
      trip.isBusPendingAssign ? 'TBA (Assign on Trip Day)' : (bus?.busNumber ?? trip.busId),
    );
    final safeRoute = TicketPdfBuilder.pdfSafe(
      route != null ? '${route.origin} -> ${route.destination}' : trip.routeId,
    );
    final safeDriver = TicketPdfBuilder.pdfSafe(
      driver != null ? '${driver.name} (${driver.phone})' : trip.driverId,
    );
    final safeConductor = TicketPdfBuilder.pdfSafe(
      conductor != null
          ? '${conductor.name} (${conductor.phone})'
          : (trip.conductorId.isEmpty ? 'Not Assigned' : trip.conductorId),
    );

    final sorted = List<Ticket>.from(tickets)
      ..sort((a, b) => a.seatNumber.compareTo(b.seatNumber));

    final totalSeatsCount = sorted.fold<int>(
      0,
      (sum, t) =>
          sum +
          t.seatNumber
              .split(',')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .length,
    );
    final boardedCount = sorted.where((t) => t.isScanned).length;
    final capacity = bus?.totalSeats ?? 0;

    final pdf = pw.Document(
      title: 'Morning Memo ${trip.id}',
      author: safeAgency,
    );

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        header: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Container(
              padding: const pw.EdgeInsets.fromLTRB(16, 12, 16, 12),
              decoration: const pw.BoxDecoration(
                color: _obsidian,
                borderRadius: pw.BorderRadius.all(pw.Radius.circular(10)),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          safeAgency,
                          style: pw.TextStyle(
                            color: PdfColors.white,
                            fontSize: 15,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          'MORNING TRIP MEMO & PASSENGER CALL SHEET',
                          style: const pw.TextStyle(
                            color: PdfColor.fromInt(0xFFA5B4FC),
                            fontSize: 9,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: const pw.BoxDecoration(
                      color: _indigo,
                      borderRadius: pw.BorderRadius.all(pw.Radius.circular(6)),
                    ),
                    child: pw.Text(
                      'TRIP ${TicketPdfBuilder.pdfSafe(trip.id)}',
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 10),
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                color: _surface,
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                border: pw.Border.all(color: _border),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Row(
                    children: [
                      pw.Expanded(
                        child: _metaCell('BUS NO', safeBus),
                      ),
                      pw.Expanded(
                        flex: 2,
                        child: _metaCell('ROUTE', safeRoute),
                      ),
                      pw.Expanded(
                        child: _metaCell(
                          'DEPARTURE',
                          '${_fmtDate(dep)} ${_fmtTime(dep)}',
                        ),
                      ),
                    ],
                  ),
                  pw.SizedBox(height: 6),
                  pw.Row(
                    children: [
                      pw.Expanded(
                        child: _metaCell('DRIVER', safeDriver),
                      ),
                      pw.Expanded(
                        child: _metaCell('CONDUCTOR', safeConductor),
                      ),
                      pw.Expanded(
                        child: _metaCell(
                          'SEATS / TICKETS',
                          capacity > 0
                              ? '$totalSeatsCount/$capacity Seats (${sorted.length} Tickets, $boardedCount Boarded)'
                              : '$totalSeatsCount Seats (${sorted.length} Tickets)',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 10),
          ],
        ),
        footer: (context) => pw.Container(
          padding: const pw.EdgeInsets.only(top: 8),
          decoration: const pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: _border)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Generated ${_fmtDate(DateTime.now())} ${_fmtTime(DateTime.now())}',
                style: const pw.TextStyle(color: _muted, fontSize: 8.5),
              ),
              pw.Text(
                'Page ${context.pageNumber} of ${context.pagesCount}',
                style: const pw.TextStyle(color: _muted, fontSize: 8.5),
              ),
            ],
          ),
        ),
        build: (context) {
          if (sorted.isEmpty) {
            return [
              pw.Container(
                padding: const pw.EdgeInsets.all(24),
                alignment: pw.Alignment.center,
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: _border),
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                ),
                child: pw.Text(
                  'No passenger bookings yet for this trip.',
                  style: const pw.TextStyle(color: _muted, fontSize: 11),
                ),
              ),
            ];
          }

          return [
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                color: PdfColors.white,
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
              ),
              headerDecoration: const pw.BoxDecoration(color: _obsidian),
              cellStyle: const pw.TextStyle(color: _ink, fontSize: 8.5),
              oddRowDecoration: const pw.BoxDecoration(color: _surface),
              border: pw.TableBorder.all(color: _border, width: 0.6),
              cellPadding: const pw.EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 5,
              ),
              columnWidths: {
                0: const pw.FixedColumnWidth(20),
                1: const pw.FixedColumnWidth(46),
                2: const pw.FlexColumnWidth(1.4),
                3: const pw.FixedColumnWidth(66),
                4: const pw.FlexColumnWidth(1.2),
                5: const pw.FlexColumnWidth(1.0),
                6: const pw.FixedColumnWidth(72),
              },
              headers: const [
                '#',
                'Seat',
                'Passenger',
                'Phone',
                'Boarding',
                'Drop',
                'Pay / Status',
              ],
              data: [
                for (var i = 0; i < sorted.length; i++)
                  [
                    '${i + 1}',
                    TicketPdfBuilder.pdfSafe(sorted[i].seatNumber),
                    TicketPdfBuilder.pdfSafe(sorted[i].passengerName),
                    TicketPdfBuilder.pdfSafe(sorted[i].passengerPhone),
                    TicketPdfBuilder.pdfSafe(sorted[i].boardingPoint),
                    TicketPdfBuilder.pdfSafe(sorted[i].dropPoint),
                    sorted[i].effectiveTotalFare > 0
                        ? (sorted[i].isFullyPaid
                            ? 'Paid ${sorted[i].paidAmount.toStringAsFixed(0)}'
                            : 'Due ${sorted[i].balanceDue.toStringAsFixed(0)}')
                        : (sorted[i].isScanned
                            ? 'Boarded'
                            : TicketPdfBuilder.pdfSafe(sorted[i].id)),
                  ],
              ],
            ),
          ];
        },
      ),
    );

    return pdf.save();
  }

  static pw.Widget _metaCell(String label, String value) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(
            color: _muted,
            fontSize: 7.5,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 1),
        pw.Text(
          value,
          style: pw.TextStyle(
            color: _ink,
            fontSize: 9.5,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
      ],
    );
  }
}
