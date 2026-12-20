import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_touch/widgets/neumorphic_surface.dart';

/// Golden preview of the Quick Access card + tiles on the app surface.
///   flutter test --update-goldens test/quick_access_preview_test.dart

Future<void> _loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final p in paths) {
    loader.addFont(rootBundle.load(p));
  }
  await loader.load();
}

Widget _tile(IconData icon) => SizedBox(
      width: 52,
      height: 52,
      child: NeumorphicSurface(
        lighting: NeumorphicLighting.appLight,
        child: Center(
          child: Icon(icon, size: 22, color: const Color(0xFF0F172A)),
        ),
      ),
    );

void main() {
  setUpAll(() async {
    await _loadFont('SF Pro Display', const [
      'assets/fonts/sf_pro/SF-Pro-Display-Regular.otf',
      'assets/fonts/sf_pro/SF-Pro-Display-Semibold.otf',
      'assets/fonts/sf_pro/SF-Pro-Display-Bold.otf',
    ]);
    await _loadFont('SF Pro Text', const [
      'assets/fonts/sf_pro/SF-Pro-Text-Regular.otf',
      'assets/fonts/sf_pro/SF-Pro-Text-Medium.otf',
      'assets/fonts/sf_pro/SF-Pro-Text-Semibold.otf',
    ]);
    final icons = FontLoader('MaterialIcons')
      ..addFont(File(
        '/home/riveror/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ).readAsBytes().then((b) => ByteData.view(Uint8List.fromList(b).buffer)));
    await icons.load();
  });

  testWidgets('quick access preview', (tester) async {
    debugDisableShadows = false;
    tester.view.physicalSize = const Size(720, 560);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'SF Pro Display'),
        home: Scaffold(
          backgroundColor: const Color(0xFFF2F2F2),
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: NeumorphicSurface(
              padding: const EdgeInsets.all(12),
              lighting: NeumorphicLighting.appLight,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: const [
                      Text('Quick Access',
                          style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.3)),
                      Icon(Icons.bolt_rounded,
                          size: 20, color: Color(0xFF2050E4)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _tile(Icons.how_to_reg_outlined),
                      _tile(Icons.calendar_month_outlined),
                      _tile(Icons.bar_chart_outlined),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/quick_access_preview.png'),
    );
    debugDisableShadows = true;
  });
}
