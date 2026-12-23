import 'dart:typed_data';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:warqatek/database/database_helper.dart';
import 'package:warqatek/localization/app_localizations.dart';
import 'package:warqatek/models/business.dart';
import 'package:warqatek/models/contact.dart';
import 'package:warqatek/models/product.dart';
import 'package:warqatek/services/access/session_manager.dart';
import 'package:warqatek/services/access/user_session_scope.dart';
import 'package:warqatek/services/document_service.dart';
import 'package:warqatek/desktop/desktop_density.dart';
import 'package:warqatek/desktop/desktop_theme.dart';
import 'package:warqatek/desktop/display_settings.dart';
import 'package:warqatek/desktop/desktop_tokens.dart';
import 'package:warqatek/desktop/shell/desktop_shell.dart';
import 'package:warqatek/desktop/shell/side_nav.dart';
import 'package:warqatek/theme.dart';

/// Window sizes and text scales every main screen must survive (UX-2,
/// extended in UX-3 to 1366x768 at 150% and 125%: 911x512, 1092x614).
const uxSizes = [
  Size(911, 512),
  Size(1092, 614),
  Size(1280, 720),
  Size(1366, 768),
  Size(1920, 1080),
];
const uxScales = [1.0, 1.25, 1.5];

/// Generated, anonymised fixture: customers, items, invoices across dates.
class UxFixture {
  late Directory dir;
  final products = <int>[];
  final customers = <int>[];
  final invoices = <int>[];

  Future<void> open() async {
    await loadUxFonts();
    SharedPreferences.setMockInitialValues({
      'analytics_first_run_notice_shown': true,
    });
    FlutterSecureStorage.setMockInitialValues({});
    SessionManager.instance.setMultiUserEnabledForTesting(false);
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = Directory.systemTemp.createTempSync('ux2_');
    await databaseFactory.setDatabasesPath(dir.path);
    await DatabaseHelper.instance.closeDatabase();
    final db = DatabaseHelper.instance;
    await db.database;
    await db.setSetting('journal_switch_prompt_done', 'true');
    await db.insertBusiness(
      const Business(
        name: 'متجر التجربة',
        ownerName: 'مالك',
        phone: '0900000000',
        address: 'الخرطوم',
        currencyCode: 'SDG',
      ),
    );
    final business = (await db.getFirstBusiness())!;
    for (var i = 0; i < 6; i++) {
      products.add(
        await db.insertProduct(
          Product(
            name: 'صنف ${i + 1}',
            code: 'P${i + 1}',
            salePrice: 100.0 + i * 25,
            purchasePrice: 60.0 + i * 10,
            stockQuantity: 500,
            category: i.isEven ? 'أغذية' : 'منظفات',
          ),
        ),
      );
    }
    for (var i = 0; i < 4; i++) {
      customers.add(
        await db.insertContact(
          Contact(name: 'عميل ${i + 1}', phone: '09111$i', type: 'customer'),
        ),
      );
    }
    final now = DateTime.now();
    for (var i = 0; i < 12; i++) {
      final contact = await db.getContactById(customers[i % customers.length]);
      final pid = products[i % products.length];
      final p = await db.getProductById(pid);
      invoices.add(
        await DocumentService.createDocument(
          type: 'invoice',
          business: business,
          contact: contact,
          date: now.subtract(Duration(days: i * 9)),
          strictStock: false,
          items: [
            DocumentItemInput(
              description: p!.name,
              productId: pid,
              quantity: 1.0 + i % 3,
              price: p.salePrice,
            ),
          ],
          paid: i.isEven ? 0 : p.salePrice,
        ),
      );
    }
  }

  Future<void> close() async {
    await DatabaseHelper.instance.closeDatabase();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  }
}

bool _fontsLoaded = false;

Future<void> loadUxFonts() async {
  if (_fontsLoaded) return;
  _fontsLoaded = true;
  final arabic = FontLoader('Tajawal')
    ..addFont(rootBundle.load('assets/fonts/Tajawal-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Tajawal-Medium.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Tajawal-Bold.ttf'));
  await arabic.load();
  final root = Platform.environment['FLUTTER_ROOT'];
  final candidates = [
    if (root != null)
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ];
  for (final c in candidates) {
    final f = File(c);
    if (f.existsSync()) {
      final icons = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
      await icons.load();
      break;
    }
  }
}

/// The widgets (creator chains) of every overflowing flex, for CI logs.
String overflowing(WidgetTester tester) => [
  for (final r in tester.allRenderObjects.whereType<RenderFlex>())
    if (r.toStringShort().contains('OVERFLOWING'))
      '${r.toStringShort()} <- ${r.debugCreator}',
].take(3).join('\n');

/// Real I/O completes, then frames render.
Future<void> settle(WidgetTester tester, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> pumpUx(
  WidgetTester tester,
  Widget home, {
  Size size = const Size(1366, 768),
  double scale = 1.0,
  double dpr = 1.0,
}) async {
  // [size] is logical; a laptop at 150% scaling has dpr 1.5.
  tester.view.physicalSize = size * dpr;
  tester.view.devicePixelRatio = dpr;
  addTearDown(tester.view.reset);
  // Each case starts from a fresh workspace (no remembered section).
  SharedPreferences.setMockInitialValues({
    'analytics_first_run_notice_shown': true,
  });
  // ...and the automatic sidebar and density (no state pinned by an
  // earlier test).
  DesktopNavigation.collapsed.value = null;
  SideNavPrefs.folded.value = {};
  SideNavPrefs.width.value = DesktopTokens.sideNavWide;
  DesktopDensity.debugReset();
  DisplaySettings.debugReset();
  await tester.pumpWidget(
    LanguageProvider(
      langCode: 'ar',
      onChangeLanguage: (_) async {},
      child: MaterialApp(
        navigatorKey: SessionManager.navigatorKey,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: RepaintBoundary(
            key: const ValueKey('capture_root'),
            child: DesktopFrame(
              child: UserSessionScope(
                notifier: SessionManager.instance,
                child: child!,
              ),
            ),
          ),
        ),
        home: home,
      ),
    ),
  );
  await settle(tester);
}

/// Saves a PNG of the app to build/ux when DESKTOP_CAPTURE is set (CI
/// uploads them as the screenshot artifact).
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
      debugPrint('Capture unavailable: ${error.runtimeType}');
    }
  });
}

String sizeTag(Size s) => '${s.width.toInt()}x${s.height.toInt()}';

AppLocalizations get ar => AppLocalizations('ar');
