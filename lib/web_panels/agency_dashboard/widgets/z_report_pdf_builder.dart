import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/ticket_pdf_builder.dart';

/// Builds a comprehensive executive A4 Trip Closing Z-Report PDF combining
/// operational trip timing, passenger check-in summary, and financial settlement.
class ZReportPdfBuilder {
  ZReportPdfBuilder._();

  static const PdfColor _obsidian = PdfColor.fromInt(0xFF0A1224);
  static const PdfColor _indigo = PdfColor.fromInt(0xFF4338CA);
  static const PdfColor _emerald = PdfColor.fromInt(0xFF047857);
  static const PdfColor _border = PdfColor.fromInt(0xFFDCE3EF);
  static const PdfColor _surface = PdfColor.fromInt(0xFFF4F7FC);
  static const PdfColor _ink = PdfColor.fromInt(0xFF0F172A);
  static const PdfColor _muted = PdfColor.fromInt(0xFF5B6B82);

  static String _fmtDateTime(DateTime dt) {
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '$dd-$mm-${dt.year} $h12:$m $ampm';
  }

  static Future<Uint8List> buildZReportPdf({
    required String agencyName,
    required Trip trip,
    Bus? bus,
    BusRoute? route,
    UserStaff? driver,
    UserStaff? conductor,
    required List<Ticket> tickets,
  }) async {
    final safeAgency = TicketPdfBuilder.pdfSafe(
      agencyName.trim().isEmpty ? 'TRAVEL AGENCY' : agencyName,
    ).toUpperCase();
    final safeBus = TicketPdfBuilder.pdfSafe(bus?.busNumber ?? trip.busId);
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

    final activeTickets = tickets.where((t) => !t.isCancelled).toList();
    final cancelledTickets = tickets.where((t) => t.isCancelled).toList();

    int totalActiveSeats = 0;
    int boardedSeats = 0;
    double activeFareTotal = 0;
    double adjustmentTotal = 0;
    double discountGivenTotal = 0;
    double depositCollectedTotal = 0;
    double balancePendingTotal = 0;
    double cashCollectedTotal = 0;
    double digitalCollectedTotal = 0;
    double agentCommissionTotal = 0;
    double gstTotal = 0;
    for (final t in activeTickets) {
      final seats = t.seatList;
      totalActiveSeats += seats.length;
      boardedSeats += seats.where(t.isSeatPicked).length;
      activeFareTotal += t.fareAmount;
      adjustmentTotal += t.adjustmentAmount;
      discountGivenTotal += t.discountAmount;
      depositCollectedTotal += t.paidAmount;
      balancePendingTotal += t.balanceDue;
      agentCommissionTotal += t.agentCommission;
      gstTotal += t.gstAmount;
      if (t.paymentMode == 'upi' || t.paymentMode == 'card') {
        digitalCollectedTotal += t.paidAmount;
      } else {
        cashCollectedTotal += t.paidAmount;
      }
    }

    double cancelledOriginalFare = 0;
    double cancellationFeesKept = 0;
    double refundsIssued = 0;
    for (final t in cancelledTickets) {
      cancelledOriginalFare += t.fareAmount;
      cancellationFeesKept += t.cancellationFee;
      refundsIssued += t.refundAmount;
    }

    final expensesTotal = trip.totalExpenses;
    final parcelFreightTotal = trip.totalParcelFreight;
    final parcelCollectedTotal = trip.totalParcelCollected;
    final netRevenue =
        activeFareTotal + adjustmentTotal + cancellationFeesKept;
    final netProfit =
        netRevenue + parcelFreightTotal - refundsIssued - agentCommissionTotal - expensesTotal;
    final capacity = bus?.totalSeats ?? 0;
    final generatedAt = DateTime.now();

    final sorted = List<Ticket>.from(tickets)
      ..sort((a, b) => a.seatNumber.compareTo(b.seatNumber));

    final pdf = pw.Document(
      title: 'Z-Report ${trip.id}',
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
                          'TRIP CLOSING Z-REPORT & FINANCIAL RECONCILIATION',
                          style: const pw.TextStyle(
                            color: PdfColor.fromInt(0xFF6EE7B7),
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
                      color: _emerald,
                      borderRadius: pw.BorderRadius.all(pw.Radius.circular(6)),
                    ),
                    child: pw.Text(
                      'Z-REPORT | ${TicketPdfBuilder.pdfSafe(trip.id)}',
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 10),
          ],
        ),
        footer: (context) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'Yatra Pulse Automated Z-Report | Generated ${_fmtDateTime(generatedAt)}',
              style: const pw.TextStyle(fontSize: 8, color: _muted),
            ),
            pw.Text(
              'Page ${context.pageNumber} of ${context.pagesCount}',
              style: const pw.TextStyle(fontSize: 8, color: _muted),
            ),
          ],
        ),
        build: (context) => [
          // Trip Info Grid
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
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
                    _kvCell('Route', safeRoute, flex: 3),
                    _kvCell('Bus Number', safeBus, flex: 2),
                    _kvCell(
                      'Occupancy',
                      capacity > 0 ? '$totalActiveSeats / $capacity' : '$totalActiveSeats Seats',
                      flex: 2,
                    ),
                  ],
                ),
                pw.SizedBox(height: 6),
                pw.Row(
                  children: [
                    _kvCell('Driver', safeDriver, flex: 3),
                    _kvCell('Conductor', safeConductor, flex: 2),
                    _kvCell('Completed At', _fmtDateTime(trip.completedAt ?? generatedAt), flex: 2),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 12),

          // Financial Summary Boxes
          pw.Row(
            children: [
              _kpiBox('Active Bookings', '${activeTickets.length} ($totalActiveSeats seats)', _indigo),
              pw.SizedBox(width: 8),
              _kpiBox('Boarded / Scanned', '$boardedSeats / $totalActiveSeats', _emerald),
              pw.SizedBox(width: 8),
              _kpiBox('Cancelled Tickets', '${cancelledTickets.length}', const PdfColor.fromInt(0xFFB45309)),
              pw.SizedBox(width: 8),
              _kpiBox('Net Closing Total', 'INR ${netRevenue.toStringAsFixed(0)}', _obsidian),
            ],
          ),
          pw.SizedBox(height: 12),

          // Detailed Financial Breakdown
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
              border: pw.Border.all(color: _border),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'FINANCIAL RECONCILIATION',
                  style: pw.TextStyle(
                    fontSize: 9.5,
                    fontWeight: pw.FontWeight.bold,
                    color: _ink,
                    letterSpacing: 0.6,
                  ),
                ),
                pw.Divider(color: _border, height: 12),
                _ledgerRow('Active Ticket Net Fares (${activeTickets.length} tickets)', 'INR ${activeFareTotal.toStringAsFixed(2)}'),
                _ledgerRow('Passenger Discounts Granted (-)', 'INR ${discountGivenTotal.toStringAsFixed(2)}'),
                if (gstTotal > 0)
                  _ledgerRow('5% GST Included in Tickets', 'INR ${gstTotal.toStringAsFixed(2)}'),
                _ledgerRow('Ticket Modifications / Adjustments', 'INR ${adjustmentTotal.toStringAsFixed(2)}'),
                _ledgerRow('Deposits Collected (Cash vs UPI/Card)', 'INR ${depositCollectedTotal.toStringAsFixed(2)} (Cash ${cashCollectedTotal.toStringAsFixed(0)} | UPI/Card ${digitalCollectedTotal.toStringAsFixed(0)})'),
                _ledgerRow('Remaining Balance Due from Passengers', 'INR ${balancePendingTotal.toStringAsFixed(2)}'),
                _ledgerRow('Cancelled Gross Fare (${cancelledTickets.length} tickets)', 'INR ${cancelledOriginalFare.toStringAsFixed(2)}'),
                _ledgerRow('Cancellation Fees Retained (+)', 'INR ${cancellationFeesKept.toStringAsFixed(2)}'),
                _ledgerRow('Passenger Refunds Total (-)', 'INR ${refundsIssued.toStringAsFixed(2)}'),
                if (parcelFreightTotal > 0 || trip.parcels.isNotEmpty)
                  _ledgerRow('Parcel / Cargo Freight (+${trip.parcels.length} LR)', 'INR ${parcelFreightTotal.toStringAsFixed(2)} (Paid ${parcelCollectedTotal.toStringAsFixed(0)})'),
                if (agentCommissionTotal > 0)
                  _ledgerRow('Booking Agent Commission (-)', 'INR ${agentCommissionTotal.toStringAsFixed(2)}'),
                if (expensesTotal > 0 || trip.expenses.isNotEmpty)
                  _ledgerRow('Trip Road Expenses (-${trip.expenses.length} items)', 'INR ${expensesTotal.toStringAsFixed(2)}'),
                pw.Divider(color: _border, height: 12),
                _ledgerRow(
                  'NET TRIP CLOSING REVENUE (Z-TOTAL)',
                  'INR ${netRevenue.toStringAsFixed(2)}',
                  bold: true,
                ),
                _ledgerRow(
                  'NET TRIP PROFIT AFTER EXPENSES & PARCELS',
                  'INR ${netProfit.toStringAsFixed(2)}',
                  bold: true,
                ),
              ],
            ),
          ),
          if (trip.expenses.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text(
              'TRIP EXPENSES (${trip.expenses.length})',
              style: pw.TextStyle(
                fontSize: 9.5,
                fontWeight: pw.FontWeight.bold,
                color: _ink,
                letterSpacing: 0.6,
              ),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: _obsidian),
              cellStyle: const pw.TextStyle(fontSize: 7.8, color: _ink),
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              border: pw.TableBorder.all(color: _border, width: 0.6),
              headers: const ['Category', 'Note', 'Amount (INR)'],
              data: trip.expenses
                  .map((e) => [
                        TicketPdfBuilder.pdfSafe(e.category.toUpperCase()),
                        TicketPdfBuilder.pdfSafe(e.note.isEmpty ? '-' : e.note),
                        e.amount.toStringAsFixed(0),
                      ])
                  .toList(),
            ),
          ],
          if (trip.parcels.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text(
              'PARCEL / CARGO DISPATCH (${trip.parcels.length})',
              style: pw.TextStyle(
                fontSize: 9.5,
                fontWeight: pw.FontWeight.bold,
                color: _ink,
                letterSpacing: 0.6,
              ),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: _obsidian),
              cellStyle: const pw.TextStyle(fontSize: 7.8, color: _ink),
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              border: pw.TableBorder.all(color: _border, width: 0.6),
              headers: const ['LR No.', 'Route & Receiver', 'Freight (INR)', 'Status'],
              data: trip.parcels
                  .map((p) => [
                        TicketPdfBuilder.pdfSafe(p.lrNumber),
                        '${TicketPdfBuilder.pdfSafe(p.fromStop)} -> ${TicketPdfBuilder.pdfSafe(p.toStop)} (${TicketPdfBuilder.pdfSafe(p.receiverName)})',
                        p.freightAmount.toStringAsFixed(0),
                        p.isDelivered ? 'DELIVERED' : 'IN TRANSIT',
                      ])
                  .toList(),
            ),
          ],
          pw.SizedBox(height: 14),

          pw.Text(
            'PASSENGER LEDGER (${sorted.length} RECORDS)',
            style: pw.TextStyle(
              fontSize: 9.5,
              fontWeight: pw.FontWeight.bold,
              color: _ink,
              letterSpacing: 0.6,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(
              fontSize: 8,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(color: _obsidian),
            cellStyle: const pw.TextStyle(fontSize: 7.8, color: _ink),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            border: pw.TableBorder.all(color: _border, width: 0.6),
            headers: const [
              'Ticket ID',
              'Passenger',
              'Seats',
              'Route Segment',
              'Status',
              'Fare (INR)',
            ],
            data: sorted.map((t) {
              final statusStr = t.isCancelled
                  ? 'CANCELLED (Fee ${t.cancellationFee.toStringAsFixed(0)})'
                  : (t.isFullyPaid
                      ? (t.isFullyPicked ? 'BOARDED (PAID)' : 'PAID')
                      : 'DUE INR ${t.balanceDue.toStringAsFixed(0)}');
              return [
                TicketPdfBuilder.pdfSafe(t.id),
                '${TicketPdfBuilder.pdfSafe(t.passengerName)}\n${TicketPdfBuilder.pdfSafe(t.passengerPhone)}',
                TicketPdfBuilder.pdfSafe(t.seatNumber),
                '${TicketPdfBuilder.pdfSafe(t.boardingPoint)} -> ${TicketPdfBuilder.pdfSafe(t.dropPoint)}',
                statusStr,
                t.fareAmount.toStringAsFixed(0),
              ];
            }).toList(),
          ),
        ],
      ),
    );

    return pdf.save();
  }

  static pw.Widget _kvCell(String label, String val, {int flex = 1}) {
    return pw.Expanded(
      flex: flex,
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            label.toUpperCase(),
            style: const pw.TextStyle(fontSize: 7.5, color: _muted),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            val,
            style: pw.TextStyle(
              fontSize: 9.5,
              fontWeight: pw.FontWeight.bold,
              color: _ink,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _kpiBox(String label, String val, PdfColor accent) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
          border: pw.Border.all(color: accent, width: 0.9),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              label,
              style: const pw.TextStyle(fontSize: 7.5, color: _muted),
            ),
            pw.SizedBox(height: 3),
            pw.Text(
              val,
              style: pw.TextStyle(
                fontSize: 10.5,
                fontWeight: pw.FontWeight.bold,
                color: accent,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static pw.Widget _ledgerRow(String label, String val, {bool bold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: bold ? 9.5 : 8.5,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              color: _ink,
            ),
          ),
          pw.Text(
            val,
            style: pw.TextStyle(
              fontSize: bold ? 10 : 8.8,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              color: bold ? _emerald : _ink,
            ),
          ),
        ],
      ),
    );
  }
}
