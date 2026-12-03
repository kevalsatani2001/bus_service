import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:bus_service/core/models/bus.dart';
import 'package:bus_service/core/services/bus_image_service.dart';
import 'package:bus_service/core/widgets/bus_photo_image.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('BusImageService compresses high-res 2400x1600 photo to HD <= 125 KB JPEG data URL',
      () async {
    final large = img.Image(width: 2400, height: 1600);
    for (var y = 0; y < large.height; y += 8) {
      for (var x = 0; x < large.width; x += 8) {
        large.setPixelRgb(x, y, (x * 7) % 255, (y * 5) % 255, 180);
      }
    }
    final rawPng = Uint8List.fromList(img.encodePng(large));

    final result = await BusImageService.compressBytesToHdDataUrl(rawPng);

    expect(result.dataUrl.startsWith('data:image/jpeg;base64,'), isTrue);
    expect(result.width, lessThanOrEqualTo(BusImageService.mainPhotoMaxDim));
    expect(result.width, greaterThanOrEqualTo(920));
    expect(result.compressedBytes, lessThanOrEqualTo(BusImageService.mainPhotoTargetBytes));

    final b64 = result.dataUrl.split(',').last;
    final decodedBytes = base64Decode(b64);
    expect(decodedBytes.length, equals(result.compressedBytes));
    expect(decodedBytes[0], equals(0xFF));
    expect(decodedBytes[1], equals(0xD8));
  });

  testWidgets('BusPhotoImage renders base64 HD data URI and gallery sheet opens cleanly',
      (WidgetTester tester) async {
    final tiny = img.Image(width: 120, height: 80);
    img.fill(tiny, color: img.ColorRgb8(24, 90, 210));
    final compressed = await BusImageService.compressBytesToHdDataUrl(
      Uint8List.fromList(img.encodePng(tiny)),
    );

    final bus = Bus(
      id: 'B_IMG_1',
      busNumber: 'GJ-05-BT-7777',
      tenantId: 'T1',
      totalSeats: 36,
      layoutType: BusLayoutType.sleeper,
      exteriorPhotoUrl: compressed.dataUrl,
      interiorPhotoUrl: compressed.dataUrl,
      berthPhotoUrls: [compressed.dataUrl],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Column(
              children: [
                BusPhotoImage(
                  imageUrl: bus.exteriorPhotoUrl,
                  width: 240,
                  height: 120,
                ),
                ElevatedButton(
                  onPressed: () => showBusPhotoGallerySheet(ctx, bus),
                  child: const Text('Open Gallery'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Image), findsOneWidget);

    await tester.tap(find.text('Open Gallery'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Bus Gallery (બસ ફોટો)'), findsOneWidget);
    expect(find.textContaining('Exterior'), findsOneWidget);
    expect(find.textContaining('Interior'), findsOneWidget);
  });
}
