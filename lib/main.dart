import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'firebase_options.dart';
import 'services/image_storage.dart';
import 'data/content_repository.dart';
import 'data/repositories.dart';
import 'data/user_repository.dart';
import 'screens/categories_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/deleted_orders_screen.dart';
import 'screens/returns_screen.dart';
import 'screens/stock_screen.dart';
import 'screens/warehouses_screen.dart';
import 'screens/invoices_screen.dart';
import 'screens/login_screen.dart';
import 'screens/new_order_screen.dart';
import 'screens/not_found_screen.dart';
import 'screens/outstanding_screen.dart';
import 'screens/quick_alerts_screen.dart';
import 'screens/statement_screen.dart';
import 'screens/order_detail_screen.dart';
import 'screens/orders_screen.dart';
import 'screens/product_form_screen.dart';
import 'screens/products_screen.dart';
import 'screens/reports_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/users_screen.dart';
import 'state/auth_store.dart';
import 'state/catalog_store.dart';
import 'state/content_store.dart';
import 'state/order_store.dart';
import 'state/notification_store.dart';
import 'state/settings_store.dart';
import 'state/user_store.dart';
import 'theme/app_theme.dart';
import 'data/feedback_repository.dart';
import 'screens/reviews_screen.dart';
import 'state/feedback_store.dart';
import 'state/purchase_store.dart';
import 'data/purchase_repository.dart';
import 'screens/purchases_screen.dart';
import 'screens/purchase_form_screen.dart';
import 'screens/profit_screen.dart';
import 'screens/promotions_screen.dart';
import 'widgets/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Wait for a saved session to load, so a refresh doesn't flash the login.
  await FirebaseAuth.instance.authStateChanges().first;
  final backend = FirebaseAuthBackend();
  await backend.dropNonAdminSession();
  final auth = AuthStore(backend);
  // The catalog is public, so it loads before sign-in.
  final catalog = CatalogStore(FirestoreCatalogRepository());
  await catalog.start();
  // Delivery charges are public too.
  final settings = SettingsStore(FirestoreSettingsRepository());
  await settings.start();
  runApp(
    AflahAdminApp(
      auth: auth,
      users: UserStore(FirestoreUserRepository(), auth),
      catalog: catalog,
      orders: OrderStore(FirestoreOrderRepository(), auth),
      settings: settings,
      feedback: FeedbackStore(FirestoreFeedbackRepository(), auth),
      purchases: PurchaseStore(FirestorePurchaseRepository(), auth),
      content: ContentStore(FirestoreContentRepository(), auth),
      notifications: NotificationStore(settings.repo, auth),
      images: FirebaseImageStorage(),
    ),
  );
}

class AflahAdminApp extends StatefulWidget {
  const AflahAdminApp({
    super.key,
    required this.auth,
    required this.users,
    required this.catalog,
    required this.orders,
    required this.settings,
    required this.feedback,
    required this.purchases,
    this.content,
    this.notifications,
    this.images,
  });

  /// Who gets new order emails; when not given (tests), kept with
  /// [settings] and test emails are pretend.
  final NotificationStore? notifications;

  /// Where uploaded images go; pretend uploads when not given (tests).
  final ImageStorage? images;

  /// Promotions and warehouses; in memory when not given (tests).
  final ContentStore? content;

  final AuthStore auth;
  final UserStore users;

  /// Already started (see [CatalogStore.start]).
  final CatalogStore catalog;

  /// Live while an admin is signed in.
  final OrderStore orders;

  /// Already started (see [SettingsStore.start]).
  final SettingsStore settings;

  /// Reviews and stock alerts; live while an admin is signed in.
  final FeedbackStore feedback;

  /// Purchases from suppliers; live while an admin is signed in.
  final PurchaseStore purchases;

  @override
  State<AflahAdminApp> createState() => _AflahAdminAppState();
}

class _AflahAdminAppState extends State<AflahAdminApp> {
  late final _catalog = widget.catalog;
  late final _orders = widget.orders;
  late final _settings = widget.settings;
  late final _auth = widget.auth;
  late final _users = widget.users;
  late final _content =
      widget.content ?? ContentStore(MemoryContentRepository(), _auth);
  late final _images = widget.images ?? MemoryImageStorage();
  late final _notifications =
      widget.notifications ??
      NotificationStore(_settings.repo, _auth, sendTest: () async {});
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
              path: '/orders/new',
              pageBuilder: (c, s) => page(s, const NewOrderScreen()),
            ),
            GoRoute(
              path: '/orders/deleted',
              pageBuilder: (c, s) => page(s, const DeletedOrdersScreen()),
            ),
            GoRoute(
              path: '/stock',
              pageBuilder: (c, s) => page(s, const StockScreen()),
            ),
            GoRoute(
              path: '/warehouses',
              pageBuilder: (c, s) => page(s, const WarehousesScreen()),
            ),
            GoRoute(
              path: '/promotions',
              pageBuilder: (c, s) => page(s, const PromotionsScreen()),
            ),
            GoRoute(
              path: '/returns',
              pageBuilder: (c, s) => page(s, const ReturnsScreen()),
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
              path: '/users',
              pageBuilder: (c, s) => page(
                s,
                UsersScreen(initialRole: s.uri.queryParameters['type']),
              ),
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
              path: '/reviews',
              pageBuilder: (c, s) => page(s, const ReviewsScreen()),
            ),
            GoRoute(path: '/stock-alerts', redirect: (c, s) => '/alerts'),
            GoRoute(
              path: '/alerts',
              pageBuilder: (c, s) => page(
                s,
                QuickAlertsScreen(
                  tab: s.uri.queryParameters['tab'],
                  due: s.uri.queryParameters['due'],
                ),
              ),
            ),
            GoRoute(
              path: '/outstanding',
              pageBuilder: (c, s) => page(s, const OutstandingScreen()),
            ),
            GoRoute(
              path: '/statements',
              pageBuilder: (c, s) => page(
                s,
                StatementScreen(accountKey: s.uri.queryParameters['account']),
              ),
            ),
            GoRoute(
              path: '/purchases',
              pageBuilder: (c, s) => page(s, const PurchasesScreen()),
            ),
            GoRoute(
              path: '/purchases/new',
              pageBuilder: (c, s) => page(s, const PurchaseFormScreen()),
            ),
            GoRoute(
              path: '/profit',
              pageBuilder: (c, s) => page(s, const ProfitScreen()),
            ),
            GoRoute(
              path: '/settings',
              pageBuilder: (c, s) => page(s, const SettingsScreen()),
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
        ChangeNotifierProvider.value(value: _users),
        ChangeNotifierProvider.value(value: _catalog),
        ChangeNotifierProvider.value(value: _orders),
        ChangeNotifierProvider.value(value: _settings),
        ChangeNotifierProvider.value(value: widget.feedback),
        ChangeNotifierProvider.value(value: widget.purchases),
        ChangeNotifierProvider.value(value: _content),
        ChangeNotifierProvider.value(value: _notifications),
        Provider<ImageStorage>.value(value: _images),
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
