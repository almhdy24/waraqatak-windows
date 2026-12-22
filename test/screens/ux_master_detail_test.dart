import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:warqatek/screens/main_shell.dart';
import 'package:warqatek/screens/products_screen.dart';
import 'package:warqatek/services/access/user_session_scope.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:warqatek/database/database_helper.dart';
import 'package:warqatek/localization/app_localizations.dart';
import 'package:warqatek/models/business.dart';
import 'package:warqatek/models/contact.dart';
import 'package:warqatek/screens/customer_detail_screen.dart';
import 'package:warqatek/screens/customers_screen.dart';
import 'package:warqatek/screens/document_detail_screen.dart';
import 'package:warqatek/screens/documents_screen.dart';
import 'package:warqatek/services/access/session_manager.dart';
import 'package:warqatek/services/document_service.dart';

/// UX-1 D-02: list + detail side by side from 840 dp.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late String number;

  setUpAll(() async {
    if (Platform.environment.containsKey('DESKTOP_CAPTURE')) {
      final arabic = FontLoader('Tajawal')
        ..addFont(rootBundle.load('assets/fonts/Tajawal-Regular.ttf'))
        ..addFont(rootBundle.load('assets/fonts/Tajawal-Bold.ttf'));
      await arabic.load();
      try {
        await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      } catch (_) {
        // Some test bundles omit icon fonts.
      }
    }
    SharedPreferences.setMockInitialValues({
      'analytics_first_run_notice_shown': true,
    });
    FlutterSecureStorage.setMockInitialValues({});
    SessionManager.instance.setMultiUserEnabledForTesting(false);
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDir = Directory.systemTemp.createTempSync('ux_master_detail_');
    await databaseFactory.setDatabasesPath(tempDir.path);
    await DatabaseHelper.instance.closeDatabase();
    final db = DatabaseHelper.instance;
    await db.database;
    await db.setSetting('journal_switch_prompt_done', 'true');
    await db.insertBusiness(
      const Business(
        name: 'متجر',
        ownerName: 'أحمد',
        phone: '1',
        address: 'الخرطوم',
        currencyCode: 'SDG',
      ),
    );
    final id = await DocumentService.createDocument(
      type: 'invoice',
      business: (await db.getFirstBusiness())!,
      items: const [
        DocumentItemInput(description: 'S', quantity: 1, price: 100),
      ],
      paid: 0,
    );
    number = (await db.getDocumentById(id))!.documentNumber;
    await db.insertContact(
      const Contact(name: 'Customer Pane', phone: '0911', type: 'customer'),
    );
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.closeDatabase();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  Future<void> settle(WidgetTester tester, [int n = 8]) async {
    for (var i = 0; i < n; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(
    WidgetTester tester,
    double width, [
    Widget home = const DocumentsScreen(),
    double height = 1000,
  ]) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      LanguageProvider(
        langCode: 'ar',
        onChangeLanguage: (_) async {},
        child: MaterialApp(
          theme:ThemeData(fontFamily:'Tajawal'),
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (_, child) => RepaintBoundary(
            key: const ValueKey('capture_root'),
            child: UserSessionScope(
              notifier: SessionManager.instance,
              child: child!,
            ),
          ),
          home: home,
        ),
      ),
    );
    await settle(tester);
  }

  final pane = find.byKey(const ValueKey('master_detail_pane'));

  testWidgets('1200 dp: tapping a document fills the pane, no new route', (
    tester,
  ) async {
    await open(tester, 1200);
    expect(pane, findsOneWidget);
    expect(
      find.text(AppLocalizations('ar').selectDocumentToView),
      findsOneWidget,
    );
    await tester.tap(find.textContaining(number).first);
    await settle(tester);
    expect(
      find.descendant(of: pane, matching: find.byType(DocumentDetailScreen)),
      findsOneWidget,
    );
    // Still one route: the list stays visible beside the detail.
    expect(find.byType(DocumentsScreen), findsOneWidget);
  });

  testWidgets('600 dp: a phone-style push, no pane', (tester) async {
    await open(tester, 600);
    expect(pane, findsNothing);
    await tester.tap(find.textContaining(number).first);
    await settle(tester);
    expect(find.byType(DocumentDetailScreen), findsOneWidget);
    expect(pane, findsNothing);
  });

  testWidgets('customers at 1200 dp: detail beside the list', (tester) async {
    await open(tester, 1200, const CustomersScreen());
    expect(
      find.text(AppLocalizations('ar').selectContactToView),
      findsOneWidget,
    );
    await tester.tap(find.text('Customer Pane').first);
    await settle(tester);
    expect(
      find.descendant(of: pane, matching: find.byType(CustomerDetailScreen)),
      findsOneWidget,
    );
    expect(find.byType(CustomersScreen), findsOneWidget);
  });

  testWidgets('customers at 600 dp: detail pushed', (tester) async {
    await open(tester, 600, const CustomersScreen());
    expect(pane, findsNothing);
    await tester.tap(find.text('Customer Pane').first);
    await settle(tester);
    expect(find.byType(CustomerDetailScreen), findsOneWidget);
    expect(pane, findsNothing);
  });

  Future<void> capture(WidgetTester tester, String name) async {
    if (!Platform.environment.containsKey('DESKTOP_CAPTURE')) return;
    final root = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('capture_root')),
    );
    await tester.runAsync(() async {
      try {
        final image = await root.toImage().timeout(const Duration(seconds: 8));
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        if (bytes != null) {
          final dir = Directory('build/ux')..createSync(recursive: true);
          File(
            '${dir.path}/$name.png',
          ).writeAsBytesSync(bytes.buffer.asUint8List());
        }
      } catch (error) {
        debugPrint(
          'Optional desktop capture unavailable: ${error.runtimeType}',
        );
      }
    });
  }

  for (final size in [const Size(1024, 600), const Size(1366, 768)]) {
    testWidgets(
      'RTL workspace, shortcuts, document picker and lists at $size',
      (tester) async {
        await open(tester, size.width, const MainShell(), size.height);
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('side_nav')), findsOneWidget);
        expect(find.byType(NavigationRail), findsNothing);
        expect(find.byType(NavigationBar), findsNothing);
        expect(find.byIcon(Icons.notifications_outlined), findsOneWidget);
        expect(find.textContaining('Ctrl+N'), findsOneWidget);
        await capture(tester, 'home-${size.width.toInt()}');
        await tester.sendKeyEvent(LogicalKeyboardKey.f1);
        await settle(tester);
        final l = AppLocalizations('ar');
        expect(find.text(l.desktopKeys), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await settle(tester);
        await tester.tap(find.byKey(const ValueKey('top_new_menu')));
        await settle(tester);
        expect(find.byKey(const ValueKey('new_doc_invoice')), findsOneWidget);
        expect(
          tester.getRect(find.byKey(const ValueKey('new_doc_invoice'))).right,
          lessThanOrEqualTo(size.width),
        );
        await capture(tester, 'new-document-${size.width.toInt()}');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await settle(tester);
        expect(find.byKey(const ValueKey('new_doc_invoice')), findsNothing);
        for (final (id, type) in [
          ('documents', DocumentsScreen),
          ('customers', CustomersScreen),
          ('products', ProductsScreen),
        ]) {
          await tester.tap(find.byKey(ValueKey('nav_$id')));
          await settle(tester);
          expect(find.byType(type), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
        await tester.pumpWidget(const SizedBox());
        await settle(tester);
      },
    );
  }
}
