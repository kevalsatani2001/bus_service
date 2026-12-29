import 'dart:typed_data';
import 'package:universal_html/html.dart' as html;

Future<String> saveZReportBytes({
  required Uint8List bytes,
  required String filename,
  required String preferredDirectory,
}) async {
  final blob = html.Blob([bytes], 'application/pdf');
  final url = html.Url.createObjectUrlFromBlob(blob);
  final anchor = html.AnchorElement(href: url)
    ..setAttribute('download', filename)
    ..style.display = 'none';
  html.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  html.Url.revokeObjectUrl(url);
  return 'Downloads/$filename';
}

Future<String?> resolveDefaultZReportDirectory() async => 'Browser Downloads';
