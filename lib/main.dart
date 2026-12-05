import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'data/repositories.dart';
import 'screens/categories_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/invoices_screen.dart';
import 'screens/login_screen.dart';
import 'screens/not_found_screen.dart';
import 'screens/order_detail_screen.dart';
import 'screens/orders_screen.dart';
import 'screens/product_form_screen.dart';
import 'screens/products_screen.dart';
import 'screens/reports_screen.dart';
import 'state/auth_store.dart';
import 'state/catalog_store.dart';
import 'state/order_store.dart';
import 'theme/app_theme.dart';
import 'widgets/shell.dart';

void main() {
  usePathUrlStrategy();
  runApp(const AflahAdminApp());
}

class AflahAdminApp extends StatefulWidget {
  const AflahAdminApp({super.key});

  @override
  State<AflahAdminApp> createState() => _AflahAdminAppState();
}

class _AflahAdminAppState extends State<AflahAdminApp> {
  // Swap these for Firestore-backed repositories after client approval.
  late final _catalog = CatalogStore(MockCatalogRepository())..loadSeed();
  late final _orders = OrderStore(MockOrderRepository())
    ..loadSeed(_catalog.products);
  final _auth = AuthStore();
  late final GoRouter _router = _buildRouter();

  GoRouter _buildRouter() {
    Page<void> page(GoRouterState s, Widget child) =>
        NoTransitionPage(key: s.pageKey, child: child);
    return GoRouter(
      refreshListenable: _auth,
      redirect: (context, state) {
        final atLogin = state.matchedLocation == '/login';
        if (!_auth.isSignedIn) return atLogin ? null : '/login';
        if (atLogin) return '/';
        return null;
      },
      onException: (context, state, router) => router.go('/not-found'),
      routes: [
        GoRoute(
          path: '/login',
          pageBuilder: (c, s) => page(s, const LoginScreen()),
        ),
        ShellRoute(
          builder: (context, state, child) => AdminShell(child: child),
          routes: [
            GoRoute(
              path: '/',
              pageBuilder: (c, s) => page(s, const DashboardScreen()),
            ),
            GoRoute(
              path: '/orders',
              pageBuilder: (c, s) => page(
                s,
                OrdersScreen(initialStatus: s.uri.queryParameters['status']),
              ),
            ),
            GoRoute(
              path: '/orders/:id',
              pageBuilder: (c, s) =>
                  page(s, OrderDetailScreen(orderId: s.pathParameters['id']!)),
            ),
            GoRoute(
              path: '/products',
              pageBuilder: (c, s) => page(
                s,
                ProductsScreen(
                  initialStock: s.uri.queryParameters['stock'],
                  initialCategory: s.uri.queryParameters['category'],
                ),
              ),
            ),
            GoRoute(
              path: '/products/new',
              pageBuilder: (c, s) => page(s, const ProductFormScreen()),
            ),
            GoRoute(
              path: '/products/:id',
              pageBuilder: (c, s) => page(
                s,
                ProductFormScreen(
                  key: ValueKey(s.pathParameters['id']),
                  productId: s.pathParameters['id'],
                ),
              ),
            ),
            GoRoute(
              path: '/categories',
              pageBuilder: (c, s) => page(s, const CategoriesScreen()),
            ),
            GoRoute(
              path: '/invoices',
              pageBuilder: (c, s) => page(s, const InvoicesScreen()),
            ),
            GoRoute(
              path: '/reports',
              pageBuilder: (c, s) => page(s, const ReportsScreen()),
            ),
            GoRoute(
              path: '/not-found',
              pageBuilder: (c, s) => page(s, const NotFoundScreen()),
            ),
          ],
        ),
      ],
    );
  }

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: _auth),
        ChangeNotifierProvider.value(value: _catalog),
        ChangeNotifierProvider.value(value: _orders),
      ],
      child: MaterialApp.router(
        title: 'AFLAH Admin',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        routerConfig: _router,
      ),
    );
  }
}
