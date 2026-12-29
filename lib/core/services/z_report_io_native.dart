import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';

Future<String?> resolveDefaultZReportDirectory() async {
  try {
    final docs = await getApplicationDocumentsDirectory();
    return '${docs.path}${Platform.pathSeparator}YatraPulse_ZReports';
  } catch (_) {
    return null;
  }
}

Future<String> saveZReportBytes({
  required Uint8List bytes,
  required String filename,
  required String preferredDirectory,
}) async {
  String targetDir = preferredDirectory.trim();
  if (targetDir.isEmpty) {
    targetDir = (await resolveDefaultZReportDirectory()) ?? Directory.systemTemp.path;
  }

  final sep = Platform.pathSeparator;
  final dir = Directory(targetDir);
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  final cleanDir = targetDir.endsWith(sep)
      ? targetDir.substring(0, targetDir.length - 1)
      : targetDir;
  final fullPath = '$cleanDir$sep$filename';
  final file = File(fullPath);
  await file.writeAsBytes(bytes, flush: true);
  return fullPath;
}
