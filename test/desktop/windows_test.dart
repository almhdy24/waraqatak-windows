import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:warqatek/screens/main_shell.dart';
import 'package:warqatek/widgets/app_search_bar.dart';
import 'package:warqatek/services/backup_encryption_service.dart';
import 'package:warqatek/services/license_service.dart';

void main() {
  test('machine UUID is stable and never contains the registry value', () {
    const guid = '01234567-89ab-cdef-0123-456789abcdef';
    final id = LicenseService.machineId(guid);
    expect(id, isNotNull);
    expect(id, isNot(guid));
    expect(LicenseService.machineId('  ${guid.toUpperCase()} '), id);
    expect(LicenseService.machineId(guid.replaceFirst('0', '9')), isNot(id));
    expect(LicenseService.machineId(null), isNull);
  });

  test(
    'Android format encrypted backup preserves identifiers and paths',
    () async {
      const payload =
          r'{"app":"warqatek","backup_version":6,"database_version":66,"data":{"products":[{"barcode":"00125","image":"images/a.png"}]}}';
      const password = 'Sample-Backup-2026';
      final bytes = await BackupEncryptionService.encryptJson(
        jsonStr: payload,
        password: password,
        iterations: BackupEncryptionService.minIterations,
      );
      expect(BackupEncryptionService.isEncrypted(bytes), isTrue);
      expect(
        await BackupEncryptionService.decryptJson(
          encryptedBytes: bytes,
          password: password,
        ),
        payload,
      );
    },
  );

  testWidgets('Enter submits the pending desktop search exactly once', (
    tester,
  ) async {
    final queries = <String>[];
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppSearchBar(
            hintText: 'Search',
            onSearch: queries.add,
            focusNode: node,
          ),
        ),
      ),
    );
    node.requestFocus();
    await tester.pump();
    expect(node.hasFocus, isTrue);
    await tester.enterText(find.byType(TextField), ' 00125 ');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    expect(queries, ['00125']);
    await tester.pump(const Duration(milliseconds: 400));
    expect(queries, ['00125']);
  });

  testWidgets('RTL sidebar replaces the bottom bar and rail at every width', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    var selected = 0;
    for (final width in [911.0, 1000.0, 1366.0, 1920.0]) {
      tester.view.physicalSize = Size(width, 700);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: DesktopNavigation(
            index: 0,
            onSelect: (value) => selected = value,
            onSale: () {},
            pages: const SizedBox.expand(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('side_nav')), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
      expect(find.byType(NavigationBar), findsNothing);
      // The sidebar sits on the start (right) edge in Arabic.
      expect(
        tester.getTopRight(find.byKey(const ValueKey('side_nav'))).dx,
        width,
      );
      selected = 0;
      await tester.tap(find.byKey(const ValueKey('nav_products')));
      await tester.pumpAndSettle();
      expect(selected, 3);
      expect(tester.takeException(), isNull);
    }
  });
}
