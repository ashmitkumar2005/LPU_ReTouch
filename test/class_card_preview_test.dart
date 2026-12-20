import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_touch/core/theme/design_tokens.dart';
import 'package:lpu_touch/widgets/timetable_class_card.dart';

/// Golden previews of the class card. Run with:
///   flutter test --update-goldens test/class_card_preview_test.dart
/// Output: test/goldens/class_card_preview.png

Future<void> _loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final p in paths) {
    loader.addFont(rootBundle.load(p));
  }
  await loader.load();
}

void main() {
  setUpAll(() async {
    await _loadFont('SF Pro Display', const [
      'assets/fonts/sf_pro/SF-Pro-Display-Regular.otf',
      'assets/fonts/sf_pro/SF-Pro-Display-Medium.otf',
      'assets/fonts/sf_pro/SF-Pro-Display-Semibold.otf',
      'assets/fonts/sf_pro/SF-Pro-Display-Bold.otf',
    ]);
    // MaterialIcons is not in the test bundle; load it from the SDK so icon
    // glyphs render instead of tofu boxes.
    final icons = FontLoader('MaterialIcons')
      ..addFont(File(
        '/home/riveror/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ).readAsBytes().then((b) => ByteData.view(Uint8List.fromList(b).buffer)));
    await icons.load();

    await _loadFont('SF Pro Text', const [
      'assets/fonts/sf_pro/SF-Pro-Text-Regular.otf',
      'assets/fonts/sf_pro/SF-Pro-Text-Medium.otf',
      'assets/fonts/sf_pro/SF-Pro-Text-Semibold.otf',
      'assets/fonts/sf_pro/SF-Pro-Text-Bold.otf',
    ]);
  });

  testWidgets('class card preview', (tester) async {
    // Widget tests disable shadows by default (they render as solid shapes),
    // which makes any shadow preview a lie. Must be restored before the body
    // ends — the framework asserts painting debug vars are unset.
    debugDisableShadows = false;
    tester.view.physicalSize = const Size(720, 520);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    const cards = [
      ('CSE202', '26-505', '09:00 AM - 10:00 AM', ClassAttendanceStatus.present),
      ('CSE205', '34-602', '11:00 AM - 12:00 PM', ClassAttendanceStatus.absent),
      ('CSE276', '26-505', '02:00 PM - 03:00 PM', ClassAttendanceStatus.notMarked),
      ('CSE301', '34-604', '03:00 PM - 04:00 PM', ClassAttendanceStatus.upcoming),
    ];

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'SF Pro Display'),
        home: Scaffold(
          backgroundColor: const Color(0xFFF2F2F2),
          body: Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 20,
              runSpacing: 20,
              children: [
                for (final c in cards)
                  SizedBox(
                    width: 146, // true half-width on a 360dp phone
                    height: 96,
                    child: TimetableClassCard(
                      code: c.$1,
                      room: c.$2,
                      time: c.$3,
                      status: c.$4,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/class_card_preview.png'),
    );
    debugDisableShadows = true;
  });
}