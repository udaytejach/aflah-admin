import 'dart:convert';
import 'dart:io';

import 'package:aflah_admin/main.dart';
import 'package:aflah_admin/data/feedback_repository.dart';
import 'package:aflah_admin/models/feedback.dart';
import 'package:aflah_admin/state/feedback_store.dart';
import 'package:aflah_admin/services/download.dart';
import 'package:aflah_admin/data/repositories.dart';
import 'package:aflah_admin/data/seed_orders.dart';
import 'package:aflah_admin/models/new_order.dart';
import 'package:aflah_admin/models/order.dart';
import 'package:aflah_admin/state/order_store.dart';
import 'package:aflah_admin/state/settings_store.dart';
import 'package:aflah_admin/state/purchase_store.dart';
import 'package:aflah_admin/state/profit_report.dart';
import 'package:aflah_admin/data/purchase_repository.dart';
import 'package:aflah_admin/models/purchase.dart';
import 'package:aflah_admin/theme/app_theme.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:aflah_admin/data/user_repository.dart';
import 'package:aflah_admin/models/category.dart';
import 'package:aflah_admin/models/product.dart';
import 'package:aflah_admin/state/catalog_store.dart';
import 'package:aflah_admin/models/app_user.dart';
import 'package:aflah_admin/state/auth_store.dart';
import 'package:aflah_admin/state/user_store.dart';
import 'package:aflah_admin/widgets/shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

/// End-to-end admin flows at phone, tablet and desktop sizes.
/// Any layout overflow or exception fails the test.
const sizes = {
  'mobile': Size(390, 844),
  'tablet': Size(820, 1100),
  'desktop': Size(1440, 900),
};

/// The real product list (tool/catalog_seed.json), with a little stock
/// trouble so the alert screens have something to show.
Future<CatalogStore> testCatalog() async {
  final json = jsonDecode(
    File('tool/catalog_seed.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final cats = [
    for (final c in json['categories'] as List)
      Category.fromMap(c['id'] as String, Map<String, dynamic>.from(c as Map)),
  ];
  final products = [
    for (final p in json['products'] as List)
      Product.fromMap(p['id'] as String, Map<String, dynamic>.from(p as Map)),
  ];
  products[0].variants.first.stock = 0;
  products[1].variants.first.stock = 4;
  final store = CatalogStore(
    MemoryCatalogRepository(categories: cats, products: products),
  );
  await store.start();
  return store;
}

late CatalogStore _catalog;
late MemorySettingsRepository _settingsRepo;
late MemoryOrderRepository _orderRepo;
late MemoryFeedbackRepository _feedbackRepo;

AflahAdminApp testApp() {
  final auth = AuthStore(MemoryAuthBackend());
  final users = UserStore(
    MemoryUserRepository([
      AppUser(
        uid: 'c1',
        role: UserRole.customer,
        name: 'Mariam Al-Kuwari',
        email: 'mariam@example.com',
        phone: '+974 5512 3344',
        createdAt: DateTime(2026, 11, 2),
      ),
    ]),
    auth,
  );
  _orderRepo = MemoryOrderRepository(
    seedOrders(_catalog.products),
    clock: () => referenceNow,
    savedAddresses: {
      'c1': [
        const DeliveryAddress(
          label: 'Home',
          name: 'Mariam Al-Kuwari',
          phone: '+974 5512 3344',
          line1: 'Villa 12, Street 340',
          area: 'Al Waab',
          zone: '55',
        ),
      ],
    },
  );
  final p = _catalog.products.firstWhere((p) => p.totalStock > 0);
  final soldOut = _catalog.products.firstWhere((p) => p.totalStock == 0);
  _feedbackRepo = MemoryFeedbackRepository(
    reviews: [
      AdminReview(
        uid: 'c1',
        productId: p.id,
        productName: p.name,
        name: 'Mariam',
        rating: 4,
        text: 'Fresh and fragrant',
        status: ReviewStatus.pending,
        createdAt: DateTime(2026, 12, 6, 10),
      ),
    ],
    alerts: [
      for (final email in ['a@x.qa', 'b@x.qa'])
        StockAlert(
          id: email,
          productId: p.id,
          productName: p.name,
          email: email,
          status: AlertStatus.waiting,
          createdAt: DateTime(2026, 12, 6, 11),
        ),
      StockAlert(
        id: 'c@x.qa',
        productId: soldOut.id,
        productName: soldOut.name,
        email: 'c@x.qa',
        status: AlertStatus.waiting,
        createdAt: DateTime(2026, 12, 6, 9),
      ),
    ],
  );
  return AflahAdminApp(
    auth: auth,
    users: users,
    catalog: _catalog,
    // Sample orders on a fixed date, so date filters are predictable.
    orders: OrderStore(_orderRepo, auth, clock: () => referenceNow),
    settings: _settings,
    feedback: FeedbackStore(_feedbackRepo, auth),
    purchases: PurchaseStore(_purchaseRepo, auth),
  );
}

late SettingsStore _settings;
late MemoryPurchaseRepository _purchaseRepo;

Future<void> pumpApp(WidgetTester tester, Size size) async {
  _catalog = await testCatalog();
  _settingsRepo = MemorySettingsRepository();
  // Purchases move stock in the in-memory catalog, as Firestore would.
  _purchaseRepo = MemoryPurchaseRepository(
    onStock: (items, sign) {
      for (final i in items) {
        final v = _catalog.products
            .firstWhere((p) => p.id == i.productId)
            .variants
            .firstWhere((v) => v.label == i.variant);
        v.stock += sign * i.quantity;
      }
    },
  );
  _settings = SettingsStore(_settingsRepo);
  await _settings.start();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(testApp());
  await tester.pumpAndSettle();
  // The login starts empty: the panel is public.
  expect(find.text(AuthStore.placeholderPassword), findsNothing);
  await tester.enterText(
    find.byType(TextField).first,
    AuthStore.placeholderEmail,
  );
  await tester.enterText(
    find.byType(TextField).last,
    AuthStore.placeholderPassword,
  );
  await tester.tap(find.text('Sign in'));
  await tester.pumpAndSettle();
}

Future<void> go(WidgetTester tester, String location) async {
  GoRouter.of(tester.element(find.byType(AdminShell))).go(location);
  await tester.pumpAndSettle();
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  // A focused text field would scroll itself back into view.
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Runs an export and waits for the generated file.
Future<({String name, Uint8List bytes})> expectDownload(
  WidgetTester tester,
  Future<void> Function() action,
  String extension,
) async {
  final before = recordedDownloads.length;
  await action();
  for (var i = 0; i < 50 && recordedDownloads.length == before; i++) {
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
  expect(
    recordedDownloads.length,
    before + 1,
    reason: 'no $extension downloaded',
  );
  final f = recordedDownloads.last;
  expect(f.name, endsWith(extension));
  if (extension == '.pdf') {
    expect(String.fromCharCodes(f.bytes.take(5)), '%PDF-');
  } else {
    expect(String.fromCharCodes(f.bytes.take(2)), 'PK'); // xlsx = zip
  }
  return f;
}

Future<void> exportVia(
  WidgetTester tester,
  String button,
  String choice,
  String ext,
) async {
  await expectDownload(tester, () async {
    await tapVisible(tester, find.text(button).first);
    await tester.tap(find.text(choice).last);
    await tester.pump();
  }, ext);
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    Future<void> register(String file, String family) async {
      final bytes = File('test/fonts/$file').readAsBytesSync();
      final names = <String>[
        family,
        '${family}_regular',
        '${family}_italic',
        for (var w = 100; w <= 900; w += 100) ...[
          '${family}_$w',
          '${family}_${w}italic',
        ],
      ];
      for (final n in names) {
        final loader = FontLoader(n)
          ..addFont(Future.value(ByteData.view(bytes.buffer)));
        await loader.load();
      }
    }

    await register('PlusJakartaSans.ttf', 'PlusJakartaSans');
    await register('Fraunces.ttf', 'Fraunces');
  });

  for (final entry in sizes.entries) {
    final size = entry.value;

    testWidgets('${entry.key}: login, dashboard, orders and status updates', (
      tester,
    ) async {
      await pumpApp(tester, size);
      expect(find.text('Dashboard'), findsWidgets);
      expect(find.text('Revenue, last 30 days'), findsOneWidget);

      // Orders list: filter + export
      await go(tester, '/orders?status=packed');
      expect(find.text('Orders'), findsWidgets);
      await exportVia(tester, 'Export', 'Download Excel (.xlsx)', '.xlsx');
      await exportVia(tester, 'Export', 'Download PDF', '.pdf');

      // Order detail: advance the status, then cancel via dropdown
      await go(tester, '/orders/AFLAH-84920');
      expect(find.text('Order AFLAH-84920'), findsOneWidget);
      await tapVisible(tester, find.text('Mark as Out for Delivery'));
      expect(find.text('Out for Delivery'), findsWidgets);
      await tapVisible(tester, find.text('Mark as Delivered'));
      expect(find.text('Delivered'), findsWidgets);

      // Invoice + packing slip PDFs, invoice preview
      await expectDownload(
        tester,
        () => tapVisible(tester, find.text('Invoice PDF')),
        '.pdf',
      );
      await expectDownload(
        tester,
        () => tapVisible(tester, find.text('Packing slip')),
        '.pdf',
      );
      await tapVisible(tester, find.text('View invoice'));
      expect(
        find.textContaining('Thank you for shopping with AFLAH'),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      // Bulk status update from the list
      await go(tester, '/orders?status=placed');
      final checkboxes = find.byType(Checkbox);
      if (size.width >= 600) {
        await tester.tap(checkboxes.at(1));
      } else {
        await tester.longPress(find.textContaining('AFLAH-').first);
      }
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);
      await tapVisible(tester, find.text('Update status'));
      await tester.tap(find.text('Quality & Lab Check').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Update').last);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('marked as Quality & Lab Check'),
        findsOneWidget,
      );
    });

    testWidgets('${entry.key}: products and categories CRUD', (tester) async {
      await pumpApp(tester, size);

      // Add a product
      await go(tester, '/products/new');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Product name'),
        'Test Dates Syrup',
      );
      await tester.enterText(
        find.widgetWithText(
          TextFormField,
          'Short description (shown on cards)',
        ),
        'Pure date syrup',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Full description (optional)'),
        'Made from Khalas dates.',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Brand'),
        'Aflah',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Price (QAR)'),
        '24.5',
      );
      await tester.enterText(find.widgetWithText(TextFormField, 'Stock'), '40');
      await tapVisible(tester, find.text('Create product').last);
      expect(find.text('"Test Dates Syrup" added'), findsOneWidget);

      // Edit it
      await go(tester, '/products/test-dates-syrup');
      expect(find.text('Edit product'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Product name'),
        'Test Date Syrup',
      );
      await tapVisible(tester, find.text('Save changes').last);
      expect(find.text('Changes saved'), findsOneWidget);

      // Delete is refused while it has stock: a warning shows the stock
      await go(tester, '/products/test-dates-syrup');
      await tapVisible(tester, find.text('Delete').first);
      expect(find.text("Can't delete: stock remaining"), findsOneWidget);
      expect(find.text('40 in stock'), findsOneWidget);
      await tester.tap(find.widgetWithText(ElevatedButton, 'OK'));
      await tester.pumpAndSettle();
      expect(find.text('Product deleted'), findsNothing);
      // The list's delete button (wide table) refuses too: the newest
      // product, ours with 40 in stock, is the first row
      await go(tester, '/products');
      if (find.byTooltip('Delete').evaluate().isNotEmpty) {
        await tapVisible(tester, find.byTooltip('Delete').first);
        expect(find.text("Can't delete: stock remaining"), findsOneWidget);
        expect(find.text('40 in stock'), findsOneWidget);
        await tester.tap(find.widgetWithText(ElevatedButton, 'OK'));
        await tester.pumpAndSettle();
        expect(find.text('Test Date Syrup'), findsWidgets);
      }

      // At 0 stock it can be deleted
      await go(tester, '/products/test-dates-syrup');
      await tester.enterText(find.widgetWithText(TextFormField, 'Stock'), '0');
      await tapVisible(tester, find.text('Save changes').last);
      await go(tester, '/products/test-dates-syrup');
      await tapVisible(tester, find.text('Delete').first);
      await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Product deleted'), findsOneWidget);

      // Product list filters + exports
      await go(tester, '/products?stock=alerts');
      await exportVia(tester, 'Export', 'Download Excel (.xlsx)', '.xlsx');
      await exportVia(tester, 'Export', 'Download PDF', '.pdf');

      // Categories: add, edit, delete (moving products)
      await go(tester, '/categories');
      expect(
        find.textContaining('General Grocery'),
        findsWidgets,
      ); // Pulses, Flours

      // Sub-categories are ticked from the standard list; one in use by
      // products can't be removed.
      await tapVisible(tester, find.text('Pulses').first);
      await tester.tap(
        find.widgetWithText(CheckboxListTile, 'General Grocery'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
      await tester.pumpAndSettle();
      expect(
        find.text('3 products use "General Grocery". Move them first.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await tapVisible(tester, find.text('Add category'));
      for (final sub in ['Organic', 'General Grocery']) {
        await tester.tap(find.widgetWithText(CheckboxListTile, sub));
        await tester.pumpAndSettle();
      }
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Name'),
        'Dates & Dry Fruits',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Description'),
        'Khalas, Sukkari and more.',
      );
      await tester.tap(find.widgetWithText(ElevatedButton, 'Add'));
      await tester.pumpAndSettle();
      expect(find.text('Tick at least one sub-category'), findsOneWidget);
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Organic'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Add'));
      await tester.pumpAndSettle();
      expect(find.text('Category "Dates & Dry Fruits" added'), findsOneWidget);

      await tapVisible(tester, find.text('Dates & Dry Fruits').first);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Short name (menus)'),
        'Dates',
      );
      await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
      await tester.pumpAndSettle();
      expect(find.text('Category updated'), findsOneWidget);

      await go(tester, '/categories');
      final deleteButtons = find.byTooltip('Delete');
      await tapVisible(tester, deleteButtons.first);
      expect(
        find.textContaining('What should happen to them?'),
        findsOneWidget,
      );
      await tester.tap(find.text('Delete category'));
      await tester.pumpAndSettle();
      expect(find.textContaining('products moved to'), findsOneWidget);

      await exportVia(tester, 'Export', 'Download Excel (.xlsx)', '.xlsx');
      await exportVia(tester, 'Export', 'Download PDF', '.pdf');
    });

    testWidgets('${entry.key}: invoices, reports and navigation', (
      tester,
    ) async {
      await pumpApp(tester, size);

      await go(tester, '/invoices');
      expect(find.text('Invoices'), findsWidgets);
      await exportVia(
        tester,
        'Export register',
        'Download Excel (.xlsx)',
        '.xlsx',
      );
      await exportVia(tester, 'Export register', 'Download PDF', '.pdf');
      await tapVisible(
        tester,
        find.byTooltip('Preview').evaluate().isEmpty
            ? find.textContaining('INV-2026').first
            : find.byTooltip('Preview').first,
      );
      expect(
        find.textContaining('Thank you for shopping with AFLAH'),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      await go(tester, '/reports');
      expect(find.text('Sales by category'), findsOneWidget);
      for (final preset in [
        'Last 7 days',
        'This month',
        'Last month',
        'All time',
      ]) {
        await tapVisible(tester, find.text(preset));
      }
      await expectDownload(
        tester,
        () => tapVisible(tester, find.text('PDF report')),
        '.pdf',
      );
      await expectDownload(
        tester,
        () => tapVisible(tester, find.text('Excel report')),
        '.xlsx',
      );

      // Sidebar / drawer navigation
      if (size.width <= 1024) {
        shellScaffoldKey.currentState!.openDrawer();
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Categories').last);
      await tester.pumpAndSettle();
      expect(find.text('Add category'), findsOneWidget);

      // Unknown pages
      await go(tester, '/orders/AFLAH-00000');
      expect(find.text('Page not found'), findsOneWidget);

      // Sign out returns to login
      await tester.tap(find.byTooltip('Account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(find.text('Admin Panel'), findsOneWidget);
    });
  }

  testWidgets('wrong password shows an error and stays on login', (
    tester,
  ) async {
    _catalog = await testCatalog();
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).first,
      AuthStore.placeholderEmail,
    );
    await tester.enterText(find.byType(TextField).last, 'nope');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Incorrect email or password.'), findsOneWidget);
    expect(find.text('Admin Panel'), findsOneWidget);
  });

  for (final entry in sizes.entries) {
    testWidgets('${entry.key}: users list, add business owner, disable', (
      tester,
    ) async {
      await pumpApp(tester, entry.value);
      await go(tester, '/users');
      expect(find.text('Mariam Al-Kuwari'), findsOneWidget);
      expect(find.text('1 customers · 0 business owners'), findsOneWidget);

      await tapVisible(tester, find.text('Add business owner'));
      Future<void> fill(String label, String v) =>
          tester.enterText(find.widgetWithText(TextFormField, label), v);
      await fill('Business name', 'Pearl Bakery');
      await fill('Owner name', 'Khalid Saeed');
      await fill('Email (their login)', 'khalid@pearl.qa');
      await fill('Mobile number', '+974 5000 1111');
      await tapVisible(tester, find.text('Create login'));
      expect(find.text('Login created'), findsOneWidget);
      expect(find.text('khalid@pearl.qa'), findsWidgets);
      await tapVisible(tester, find.text('Done'));

      expect(find.text('1 customers · 1 business owners'), findsOneWidget);
      expect(find.textContaining('Pearl Bakery'), findsOneWidget);

      // Same email twice is refused
      await tapVisible(tester, find.text('Add business owner'));
      await fill('Business name', 'Other');
      await fill('Owner name', 'Other');
      await fill('Email (their login)', 'khalid@pearl.qa');
      await fill('Mobile number', '1');
      await tapVisible(tester, find.text('Create login'));
      expect(
        find.text('An account with this email already exists.'),
        findsOneWidget,
      );
      await tapVisible(tester, find.text('Cancel'));

      // Business owners can be sent a password reset email
      await tapVisible(
        tester,
        find.byTooltip('Send password reset email').first,
      );
      await tapVisible(tester, find.text('Send email'));
      expect(
        find.text('Password reset email sent to khalid@pearl.qa'),
        findsOneWidget,
      );

      // Disable after confirming
      await tapVisible(tester, find.byType(Switch).first);
      await tapVisible(tester, find.text('Disable'));
      expect(find.textContaining('is disabled'), findsOneWidget);
    });
  }

  testWidgets('settings: admin changes the delivery charges', (tester) async {
    await pumpApp(tester, const Size(1440, 900));
    await go(tester, '/settings');
    expect(find.text('Delivery charges'), findsWidgets);
    final fee = find.widgetWithText(TextFormField, 'Delivery charge (QAR)');
    final free = find.widgetWithText(TextFormField, 'Free delivery from (QAR)');
    expect(find.descendant(of: fee, matching: find.text('20')), findsOneWidget);
    expect(
      find.descendant(of: free, matching: find.text('100')),
      findsOneWidget,
    );

    await tester.enterText(fee, '');
    await tapVisible(tester, find.text('Save delivery charges'));
    expect(find.text('Required'), findsOneWidget);
    expect(_settingsRepo.value!.fee, 20);

    await tester.enterText(fee, '25');
    await tester.enterText(free, '150');
    await tapVisible(tester, find.text('Save delivery charges'));
    expect(find.textContaining('New orders use them'), findsOneWidget);
    expect(_settingsRepo.value!.fee, 25);
    expect(_settingsRepo.value!.freeAbove, 150);
  });

  testWidgets('reviews and stock alerts', (tester) async {
    await pumpApp(tester, sizes['desktop']!);

    // A pending review is approved, then deleted after confirming
    await go(tester, '/reviews');
    expect(find.text('Fresh and fragrant'), findsOneWidget);
    expect(find.textContaining('1 waiting for approval'), findsOneWidget);
    await tapVisible(tester, find.text('Approve'));
    expect(find.text('Review published'), findsOneWidget);
    expect(_feedbackRepo.reviews.single.status, ReviewStatus.approved);
    expect(find.text('Nothing to approve'), findsOneWidget);
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All reviews').last);
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Delete').first);
    await tapVisible(tester, find.text('Delete').last);
    expect(_feedbackRepo.reviews, isEmpty);

    // Two customers wait for one product; mark them notified
    await go(tester, '/stock-alerts');
    expect(find.textContaining('2 customers'), findsWidgets);
    expect(find.text('a@x.qa, b@x.qa'), findsOneWidget);
    // Back in stock: email them from the email app, then mark them.
    // The sold-out product's button waits until it is restocked.
    final inStock = _catalog.products.firstWhere((p) => p.totalStock > 0);
    final emailButtons = find.ancestor(
      of: find.text('Email customers'),
      matching: find.bySubtype<ButtonStyleButton>(),
    );
    expect(emailButtons, findsNWidgets(2));
    expect(
      tester.widget<ButtonStyleButton>(emailButtons.last).onPressed,
      isNull,
    );
    await tapVisible(tester, find.text('Email customers').first);
    expect(find.text('Done'), findsOneWidget); // nothing emailed yet
    await tapVisible(
      tester,
      find.widgetWithText(ElevatedButton, 'Email').first,
    );
    var mail = Uri.decodeComponent(openedMailLinks.last);
    expect(mail, startsWith('mailto:a@x.qa?subject='));
    expect(mail, contains('${inStock.name} is back in stock'));
    expect(mail, contains('The AFLAH Team'));
    expect(mail, contains('info@aflah.qa'));
    expect(mail, isNot(contains('http'))); // no product link
    expect(mail, isNot(contains('b@x.qa')));
    await tapVisible(
      tester,
      find.widgetWithText(ElevatedButton, 'Email').first,
    );
    mail = Uri.decodeComponent(openedMailLinks.last);
    expect(mail, startsWith('mailto:b@x.qa?subject='));
    await tapVisible(tester, find.text('Done: mark 2 as notified'));
    expect(find.text('2 marked as notified'), findsOneWidget);
    expect(
      _feedbackRepo.alerts.where((a) => a.status == AlertStatus.notified),
      hasLength(2),
    );
    expect(find.text('c@x.qa'), findsOneWidget); // still waiting
  });

  test('approving and removing reviews keeps the rating right', () {
    var r = ratingAfter(sum: 0, count: 0, rating: 4, delta: 1);
    expect((r.count, r.average), (1, 4.0));
    r = ratingAfter(sum: r.sum, count: r.count, rating: 5, delta: 1);
    expect((r.count, r.average), (2, 4.5));
    r = ratingAfter(sum: r.sum, count: r.count, rating: 4, delta: -1);
    expect((r.count, r.average), (1, 5.0));
    r = ratingAfter(sum: r.sum, count: r.count, rating: 5, delta: -1);
    expect((r.count, r.average, r.sum), (0, 0.0, 0));
  });

  test('a storefront order document maps into the admin', () {
    final o = Order.fromMap('POB_000003', {
      'uid': 'b1',
      'series': 'POB',
      'seq': 3,
      'customer': {
        'name': 'Khalid',
        'email': 'demo@business.com',
        'phone': '',
        'type': 'business',
        'businessName': 'Pearl Bakery',
      },
      'address': {
        'name': 'Khalid',
        'phone': '55551234',
        'line1': 'Villa 3',
        'line2': '',
        'area': 'Al Sadd',
        'zone': '38',
        'city': 'Doha',
      },
      'lines': [
        {
          'productId': 'rice',
          'name': 'Rice',
          'variant': '1 kg',
          'sku': '123',
          'quantity': 2,
          'unitPrice': 40,
          'imageUrl': '',
        },
      ],
      'subtotal': 80,
      'deliveryFee': 20,
      'freeDeliveryAbove': 100,
      'shipping': 20,
      'total': 100,
      'deliveryMethod': 'Delivery',
      'paymentMethod': 'Cash on Delivery',
      'paymentStatus': 'pending',
      'status': 'placed',
      'history': [
        {'status': 'placed', 'at': Timestamp.fromDate(DateTime(2026, 12, 8))},
      ],
      'createdAt': Timestamp.fromDate(DateTime(2026, 12, 8)),
    });
    expect(o.invoiceNo, 'POB_000003');
    expect(o.customer.isBusiness, isTrue);
    expect(o.customer.businessName, 'Pearl Bakery');
    expect(o.customer.phone, '55551234'); // falls back to delivery contact
    expect(o.subtotal, 80);
    expect(o.shipping, 20);
    expect(o.total, 100);
    expect(o.status, OrderStatus.placed);
    expect(o.paymentStatus, PaymentStatus.pending);

    o.status = OrderStatus.packed;
    o.history.add(StatusEvent(OrderStatus.packed, DateTime(2026, 12, 9)));
    final m = o.fulfilmentMap();
    expect(m.keys, {'status', 'paymentStatus', 'history', 'internalNote'});
    expect(m['status'], 'packed');
    expect((m['history'] as List).length, 2);
  });

  for (final entry in {
    'mobile': sizes['mobile']!,
    'desktop': sizes['desktop']!,
  }.entries) {
    testWidgets('${entry.key}: a purchase adds stock and counts in P&L', (
      tester,
    ) async {
      await pumpApp(tester, entry.value);
      final coffee = _catalog.products[1]; // one size, 4 in stock
      expect(coffee.variants.single.stock, 4);
      await go(tester, '/purchases');
      expect(find.text('No purchases yet'), findsOneWidget);
      await tapVisible(tester, find.text('New purchase'));
      expect(find.text('Products bought'), findsOneWidget);

      Finder field(String label) => find.widgetWithText(TextFormField, label);
      await tester.enterText(field('Supplier *'), 'Doha Wholesale Foods');

      // Product: search, pick from the list; its only size is chosen.
      await tester.enterText(field('Product'), 'filter coffee');
      await tester.pumpAndSettle();
      await tester.tap(find.text(coffee.name).last);
      await tester.pumpAndSettle();
      expect(find.text('Sells at ${qar(19)}'), findsOneWidget);
      await tester.enterText(field('Qty'), '10');
      await tester.enterText(field('Unit cost (QAR)'), '12.50');

      // Other costs: Logistics is there; Customs from the quick-add list.
      final amounts = find.widgetWithText(TextFormField, 'Amount (QAR)');
      await tester.enterText(amounts.at(0), '20');
      await tapVisible(tester, find.text('Customs & duties'));
      await tester.enterText(amounts.at(1), '5.50');
      await tester.pumpAndSettle();
      expect(find.text(qar(125)), findsWidgets); // products
      expect(find.text(qar(150.5)), findsOneWidget); // total

      // A wrong invoice total blocks the submit.
      await tester.enterText(field('Invoice total (QAR) *'), '150');
      await tester.pumpAndSettle();
      expect(find.textContaining('Differs by ${qar(0.5)}'), findsOneWidget);
      await tapVisible(tester, find.text('Submit purchase'));
      expect(find.text('Submit this purchase?'), findsNothing);
      expect(_purchaseRepo.items, isEmpty);

      await tester.enterText(field('Invoice total (QAR) *'), '150.50');
      await tester.pumpAndSettle();
      expect(find.text('Matches the total'), findsOneWidget);
      await tapVisible(tester, find.text('Submit purchase'));
      expect(
        find.textContaining('10 units will be added to stock'),
        findsOneWidget,
      );
      await tapVisible(tester, find.text('Submit'));
      expect(find.text('PUR_000001'), findsOneWidget);
      expect(coffee.variants.single.stock, 14);
      final saved = _purchaseRepo.items.single;
      expect(saved.total, 150.5);
      expect(saved.items.single.quantity, 10);
      expect(saved.lines.map((l) => l.label), [
        'Logistics',
        'Customs & duties',
      ]);

      // Profit & loss: products count as Goods.
      await go(tester, '/profit');
      expect(find.text(qar(150.5)), findsWidgets);
      expect(find.text('Goods'), findsOneWidget);

      // Deleting takes the units back out of stock.
      await go(tester, '/purchases');
      await tapVisible(tester, find.text('PUR_000001'));
      expect(find.textContaining('10 × ${qar(12.5)}'), findsOneWidget);
      await tapVisible(tester, find.text('Delete'));
      expect(
        find.textContaining('10 units will be taken back'),
        findsOneWidget,
      );
      await tapVisible(tester, find.text('Delete').last);
      expect(_purchaseRepo.items, isEmpty);
      expect(coffee.variants.single.stock, 4);
    });
  }

  test('profit & loss: delivered revenue minus purchases', () {
    Order order(String id, double price, String status, DateTime at) =>
        Order.fromMap(id, {
          'status': status,
          'shipping': 20,
          'lines': [
            {'productId': 'p', 'quantity': 2, 'unitPrice': price},
          ],
          'createdAt': Timestamp.fromDate(at),
          'history': [
            {'status': 'placed', 'at': Timestamp.fromDate(at)},
            if (status == 'delivered')
              {
                'status': 'delivered',
                'at': Timestamp.fromDate(at.add(const Duration(days: 3))),
              },
          ],
        });
    Purchase buy(String id, DateTime date, List<CostLine> lines) =>
        Purchase.fromNew(
          id,
          NewPurchase(
            supplier: 'S',
            date: date,
            lines: lines,
            total: sumOf(lines),
          ),
        );
    final orders = [
      order('POU_1', 100, 'delivered', DateTime(2026, 11, 10)), // 220
      // Placed in November, delivered 1 Dec: counts in December.
      order('POU_2', 50, 'delivered', DateTime(2026, 11, 28)), // 120
      order('POU_3', 40, 'packed', DateTime(2026, 12, 2)), // open, 100
      order('POU_4', 40, 'cancelled', DateTime(2026, 12, 2)),
    ];
    final purchases = [
      // Products bought count under "Goods".
      Purchase.fromNew(
        'PUR_1',
        NewPurchase(
          supplier: 'S',
          date: DateTime(2026, 11, 5),
          items: const [
            PurchaseItem(
              productId: 'p',
              name: 'Rice',
              variant: '1 kg',
              sku: '',
              quantity: 10,
              unitCost: 15,
            ),
          ],
          lines: const [CostLine('Logistics', 30)],
          total: 180,
        ),
      ),
      buy('PUR_2', DateTime(2026, 12, 1), const [
        CostLine('goods ', 200),
        CostLine('Logistics', 20),
      ]),
    ];
    final r = ProfitReport(
      orders: orders,
      purchases: purchases,
      from: DateTime(2026, 11, 1),
      to: DateTime(2026, 12, 8),
    );
    expect(r.revenue, 340);
    expect(r.deliveryCharges, 40);
    expect(r.cost, 400);
    expect(r.profit, -60);
    expect(r.isLoss, isTrue);
    expect(r.open.single.id, 'POU_3');
    expect(r.openValue, 100);
    expect(r.byHeader.map((h) => (h.label, h.amount)), [
      ('Goods', 350.0), // "goods " counted with "Goods"
      ('Logistics', 50.0),
    ]);
    final months = r.byMonth;
    expect(months.map((m) => (m.revenue, m.cost)), [
      (220.0, 180.0), // November
      (120.0, 220.0), // December
    ]);

    final dec = ProfitReport(
      orders: orders,
      purchases: purchases,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 8),
    );
    expect(dec.revenue, 120);
    expect(dec.cost, 220);
    expect(dec.margin, closeTo(-100 / 120, 1e-9));
  });

  test('a new purchase must match its cost headers', () {
    const lines = [CostLine('Goods', 0.1), CostLine('Logistics', 0.2)];
    expect(sumOf(lines), 0.3);
    expect(
      NewPurchase(
        supplier: 'S',
        date: DateTime(2026),
        lines: lines,
        total: 0.3,
      ).totalMatches,
      isTrue,
    );
    expect(
      NewPurchase(
        supplier: 'S',
        date: DateTime(2026),
        lines: lines,
        total: 0.31,
      ).totalMatches,
      isFalse,
    );
    expect(purchaseNumber(12), 'PUR_000012');
    final withItems = NewPurchase(
      supplier: 'S',
      date: DateTime(2026),
      items: const [
        PurchaseItem(
          productId: 'p',
          name: 'Rice',
          variant: '1 kg',
          sku: '',
          quantity: 3,
          unitCost: 0.35,
        ),
      ],
      lines: const [CostLine('Logistics', 1)],
      total: 2.05,
    );
    expect(withItems.computedTotal, 2.05);
    expect(withItems.totalMatches, isTrue);
  });

  for (final entry in {
    'mobile': sizes['mobile']!,
    'desktop': sizes['desktop']!,
  }.entries) {
    testWidgets('${entry.key}: admin creates an order and discounts it', (
      tester,
    ) async {
      await pumpApp(tester, entry.value);
      // A product with a size that has at least 2 in stock
      final product = _catalog.products.firstWhere(
        (p) =>
            p.isActive &&
            p.variants.first.stock >= 2 &&
            _catalog.products.where((x) => x.name == p.name).length == 1,
      );
      final size = product.variants.first;

      await go(tester, '/orders');
      await tapVisible(tester, find.text('New order'));
      expect(find.text('Create order'), findsOneWidget);
      expect(find.text('Choose a customer'), findsOneWidget);

      // Customer: search, pick; their saved address is chosen
      await tester.enterText(
        find.widgetWithText(TextField, 'Search customer or business'),
        'mariam',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mariam Al-Kuwari').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('Villa 12, Street 340'), findsOneWidget);

      // Product: search, size, quantity 2
      await tester.enterText(
        find.widgetWithText(TextField, 'Add a product'),
        product.name,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(product.name).last);
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Qty'), '2');
      await tapVisible(tester, find.text('Add to order'));
      final gross = size.price * 2;
      expect(find.text(qar(gross)), findsWidgets);

      // More than the stock is refused
      await tester.enterText(
        find.widgetWithText(TextField, 'Add a product'),
        product.name,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(product.name).last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Qty'),
        '${size.stock}',
      );
      await tapVisible(tester, find.text('Add to order'));
      expect(find.textContaining('left in stock'), findsOneWidget);

      await tapVisible(tester, find.text('Create order'));
      final created = _orderRepo.orders.first;
      expect(created.id, 'POU_000001');
      expect(created.createdBy, 'admin');
      expect(created.customer.name, 'Mariam Al-Kuwari');
      expect(created.address.line1, 'Villa 12, Street 340');
      expect(created.lines.single.quantity, 2);
      expect(created.paymentMethod, 'Cash on Delivery');
      expect(find.text('Order POU_000001'), findsOneWidget);

      // A 10% discount on the line
      await tapVisible(tester, find.text('Add discount'));
      await tester.enterText(
        find.widgetWithText(TextField, 'Discount (%)'),
        '10',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Apply'));
      await tester.pumpAndSettle();
      final lineOff = roundQar(gross * 0.1);
      expect(find.text('Discount 10%: -${qar(lineOff)}'), findsOneWidget);

      // QAR 5 off the whole order
      await tapVisible(tester, find.text('Add order discount'));
      await tester.tap(find.text('Amount (QAR)'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Discount (QAR)'),
        '5',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Apply'));
      await tester.pumpAndSettle();

      final shipping = gross >= 100 ? 0.0 : 20.0;
      final o = _orderRepo.orders.first;
      expect(o.discountTotal, roundQar(lineOff + 5));
      expect(o.total, closeTo(gross - lineOff - 5 + shipping, 1e-9));
      expect(_orderRepo.discountsSaved, contains('POU_000001'));
      expect(find.text('Item discounts'), findsOneWidget);
      expect(find.text('Order discount (QAR 5.00)'), findsOneWidget);
      expect(find.text('Total discount'), findsOneWidget);
      expect(find.text('-${qar(o.discountTotal)}'), findsOneWidget);
      expect(find.text(qar(o.total)), findsWidgets);

      // Once paid, discounts are locked
      await tapVisible(tester, find.text('Mark as paid'));
      expect(find.text('Add order discount'), findsNothing);
      expect(find.text('Edit discount'), findsNothing);
      expect(find.text('Total discount'), findsOneWidget);
    });
  }

  for (final entry in {
    'mobile': sizes['mobile']!,
    'desktop': sizes['desktop']!,
  }.entries) {
    testWidgets('${entry.key}: credit order, settlements, statement, alerts', (
      tester,
    ) async {
      await pumpApp(tester, entry.value);
      final product = _catalog.products.firstWhere(
        (p) =>
            p.isActive &&
            p.variants.first.stock >= 1 &&
            _catalog.products.where((x) => x.name == p.name).length == 1,
      );
      final price = product.variants.first.price;

      // A credit order for Mariam, on 30 days
      await go(tester, '/orders/new');
      await tester.enterText(
        find.widgetWithText(TextField, 'Search customer or business'),
        'mariam',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mariam Al-Kuwari').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Add a product'),
        product.name,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(product.name).last);
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Add to order'));
      await tapVisible(tester, find.text('Credit'));
      expect(find.text('30 days'), findsOneWidget);
      await tapVisible(tester, find.text('Create order'));

      final o = _orderRepo.orders.first;
      expect(o.isCredit, isTrue);
      expect(o.credit, const CreditTerms.days(30));
      expect(o.paymentMethod, 'Credit');
      expect(find.text('Credit · 30 days'), findsOneWidget);
      expect(find.text('Due 30 days after delivery'), findsOneWidget);

      // Delivered without taking payment first
      for (final s in OrderStatus.pipeline.skip(1)) {
        await tapVisible(tester, find.text('Mark as ${s.label}'));
      }
      expect(o.status, OrderStatus.delivered);
      expect(o.paymentStatus, PaymentStatus.pending);
      expect(o.outstanding, o.total);
      expect(o.creditDue, isNotNull);

      // A partial payment by bank transfer
      await tapVisible(tester, find.text('Record payment'));
      await tester.enterText(
        find.widgetWithText(TextField, 'Amount received (QAR)'),
        '10',
      );
      await tester.tap(find.text('Bank Transfer'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Transfer reference (optional)'),
        'QNB-778',
      );
      await tester.tap(
        find.widgetWithText(ElevatedButton, 'Record payment').last,
      );
      await tester.pumpAndSettle();
      expect(o.paid, 10);
      expect(o.paymentLabel, 'Partly paid');
      expect(o.settlements.single.mode, SettlementMode.bankTransfer);
      expect(find.text('Settlements'), findsOneWidget);
      expect(find.textContaining('QNB-778'), findsOneWidget);
      final left = roundQar(price - 10 + o.shipping);
      expect(o.outstanding, left);

      // Outstanding by account
      await go(tester, '/outstanding');
      expect(find.text('Mariam Al-Kuwari'), findsWidgets);
      expect(find.text(qar(left)), findsWidgets);

      // Credit alerts tab
      await go(tester, '/alerts?tab=credit');
      expect(find.text('Credit alerts'), findsOneWidget);
      expect(find.textContaining(o.id), findsOneWidget);
      // Stock alerts are the first tab
      await go(tester, '/stock-alerts');
      expect(find.text('Stock alerts'), findsWidgets);

      // Statement of account
      await go(tester, '/statements?account=c1');
      expect(find.text('Statement of account'), findsWidgets);
      expect(find.textContaining(o.id), findsWidgets);
      expect(find.text('Overall outstanding'), findsOneWidget);
      expect(find.textContaining('Bank Transfer · QNB-778'), findsOneWidget);
      await exportVia(tester, 'Export', 'Download PDF', '.pdf');
      await exportVia(tester, 'Export', 'Download Excel (.xlsx)', '.xlsx');

      // Settle the rest in cash
      await go(tester, '/orders/${o.id}');
      await tapVisible(tester, find.text('Record payment'));
      await tester.tap(
        find.widgetWithText(ElevatedButton, 'Record payment').last,
      );
      await tester.pumpAndSettle();
      expect(o.outstanding, 0);
      expect(o.paymentStatus, PaymentStatus.paid);
      expect(find.text('Record payment'), findsNothing);
    });
  }
}
