import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:warqatek/screens/barcode_scanner_screen.dart';

void main() {
  testWidgets(
    'Arabic HID scanner preserves zeros and repeated scans across resize',
    (tester) async {
      final scans = <String>[];
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: BarcodeScannerScreen(
            continuousMode: true,
            onContinuousScan: scans.add,
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final width in [720.0, 1440.0]) {
        tester.view.physicalSize = Size(width, 600);
        await tester.pump();
        expect(
          Directionality.of(tester.element(find.byType(TextField))),
          TextDirection.rtl,
        );
        await tester.enterText(find.byType(TextField), '00125');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
      expect(scans, ['00125', '00125']);
    },
  );
}
