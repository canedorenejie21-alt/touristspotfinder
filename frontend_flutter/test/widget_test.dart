import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tourism_guide_ph_flutter/src/app.dart';

void main() {
  testWidgets('renders Tourism Guide PH shell', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    GoogleFonts.config.allowRuntimeFetching = false;
    tester.view.physicalSize = const Size(1600, 2200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const TourismGuideApp(enableBoot: false, enableRemoteTiles: false),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Tourism Guide PH'), findsWidgets);
    expect(find.text('Hybrid authentication'), findsOneWidget);
  });
}
