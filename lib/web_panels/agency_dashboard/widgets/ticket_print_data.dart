/// Rich ticket & trip memo payload passed to the PDF generator & print/share layers.
class TicketPrintData {
  final String ticketId;
  final String passengerName;
  final String passengerPhone;
  final String whatsappPhone;
  final String seatNumber;
  final String tripId;
  final String boardingPoint;
  final String dropPoint;
  final String trackingUrl;
  final String qrData;
  final String agencyName;
  final String busNumber;
  final String routeName;
  final String departureTimeLabel;
  final String boardingTimeLabel;
  final double fareAmount;
  final double paidAmount;
  final double discountAmount;
  final String discountLabel;
  final String paymentMode;
  final double gstAmount;
  final String branchName;

  const TicketPrintData({
    required this.ticketId,
    required this.passengerName,
    required this.passengerPhone,
    this.whatsappPhone = '',
    required this.seatNumber,
    required this.tripId,
    required this.boardingPoint,
    required this.dropPoint,
    required this.trackingUrl,
    required this.qrData,
    this.agencyName = 'Travel Agency',
    this.busNumber = '',
    this.routeName = '',
    this.departureTimeLabel = '',
    this.boardingTimeLabel = '',
    this.fareAmount = 0.0,
    this.paidAmount = 0.0,
    this.discountAmount = 0.0,
    this.discountLabel = '',
    this.paymentMode = 'cash',
    this.gstAmount = 0.0,
    this.branchName = '',
  });

  double get grossFare => fareAmount + discountAmount;

  double get balanceDue {
    final due = fareAmount - paidAmount;
    return due < 0 ? 0.0 : due;
  }

  String get effectiveWhatsappPhone =>
      whatsappPhone.trim().isNotEmpty ? whatsappPhone.trim() : passengerPhone.trim();
}
