import 'dart:io';

import 'package:aflah_admin/main.dart';
import 'package:aflah_admin/services/download.dart';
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

Future<void> pumpApp(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const AflahAdminApp());
  await tester.pumpAndSettle();
  // Demo credentials are pre-filled.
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
      expect(find.textContaining('Thank you for shopping with AFLAH'), findsOneWidget);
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
        find.widgetWithText(TextFormField, 'Full description'),
        'Made from Khalas dates.',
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

      // Delete it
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
      await tapVisible(tester, find.text('Add category'));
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
      expect(find.textContaining('Thank you for shopping with AFLAH'), findsOneWidget);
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
}
