import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/company.dart';
import '../services/download.dart';
import '../state/auth_store.dart';
import '../state/catalog_store.dart';
import '../state/credit_report.dart';
import '../state/feedback_store.dart';
import '../state/order_store.dart';
import '../theme/app_theme.dart';
import 'common.dart';

final shellScaffoldKey = GlobalKey<ScaffoldState>();

class _NavItem {
  final String label;
  final IconData icon;
  final String path;
  const _NavItem(this.label, this.icon, this.path);
}

/// The menu: section titles (strings) and their pages.
const _menu = <Object>[
  _NavItem('Dashboard', LucideIcons.layoutDashboard, '/'),
  'Sales',
  _NavItem('Orders', LucideIcons.shoppingBag, '/orders'),
  _NavItem('Returns', LucideIcons.undo2, '/returns'),
  _NavItem('Invoices', LucideIcons.receipt, '/invoices'),
  _NavItem('Outstanding', LucideIcons.wallet, '/outstanding'),
  _NavItem('Statement of account', LucideIcons.fileText, '/statements'),
  _NavItem('Users', LucideIcons.users, '/users'),
  'Catalog',
  _NavItem('Products', LucideIcons.package, '/products'),
  _NavItem('Categories', LucideIcons.layoutGrid, '/categories'),
  _NavItem('Stock', LucideIcons.boxes, '/stock'),
  _NavItem('Warehouses', LucideIcons.warehouse, '/warehouses'),
  _NavItem('Quick alerts', LucideIcons.bellRing, '/alerts'),
  _NavItem('Reviews', LucideIcons.messageSquare, '/reviews'),
  'Purchasing & finance',
  _NavItem('Purchases', LucideIcons.receiptText, '/purchases'),
  _NavItem('Profit & loss', LucideIcons.trendingUp, '/profit'),
  _NavItem('Reports', LucideIcons.chartColumn, '/reports'),
  'Store',
  _NavItem('Promotions', LucideIcons.images, '/promotions'),
  _NavItem('Settings', LucideIcons.settings, '/settings'),
];

class AdminShell extends StatelessWidget {
  final Widget child;
  const AdminShell({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final desktop = Breakpoints.isDesktop(context);
    final location = GoRouterState.of(context).uri.path;
    final sidebar = _Sidebar(location: location);
    return Scaffold(
      key: shellScaffoldKey,
      drawer: desktop ? null : Drawer(width: 270, child: sidebar),
      body: Row(
        children: [
          if (desktop) SizedBox(width: 250, child: sidebar),
          if (desktop) const VerticalDivider(width: 1),
          Expanded(
            child: Column(
              children: [
                _TopBar(compact: !desktop),
                const Divider(height: 1),
                Expanded(child: _SaveErrorToasts(child: child)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shows a message when a catalog or order save is refused or fails.
class _SaveErrorToasts extends StatefulWidget {
  const _SaveErrorToasts({required this.child});
  final Widget child;

  @override
  State<_SaveErrorToasts> createState() => _SaveErrorToastsState();
}

class _SaveErrorToastsState extends State<_SaveErrorToasts> {
  late final CatalogStore _catalog = context.read<CatalogStore>();
  late final OrderStore _orders = context.read<OrderStore>();

  @override
  void initState() {
    super.initState();
    _catalog.addListener(_check);
    _orders.addListener(_check);
  }

  void _check() {
    if (!mounted) return;
    final e = _catalog.takeWriteError() ?? _orders.takeWriteError();
    if (e != null) {
      showToast(context, e, icon: LucideIcons.circleAlert);
      return;
    }
    final n = _orders.takeNotice();
    if (n != null) showToast(context, n, icon: LucideIcons.packageCheck);
  }

  @override
  void dispose() {
    _catalog.removeListener(_check);
    _orders.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _Sidebar extends StatelessWidget {
  final String location;
  const _Sidebar({required this.location});

  bool _active(String path) =>
      path == '/' ? location == '/' : location.startsWith(path);

  @override
  Widget build(BuildContext context) {
    final openOrders = context.select<OrderStore, int>((s) => s.openCount);
    final stockAlerts = context.select<CatalogStore, int>(
      (s) => s.lowStockCount + s.outOfStockCount,
    );
    final pendingReviews = context.select<FeedbackStore, int>(
      (s) => s.pendingReviews,
    );
    final waitingAlerts = context.select<FeedbackStore, int>(
      (s) => s.waitingAlerts,
    );
    // Recomputed on every order change, like the open-order count.
    final overdueCredit = context.select<OrderStore, int>(
      (s) => creditAlerts(s.orders).where((o) => o.isOverdue(s.today)).length,
    );
    // Scrolls when the menu is taller than the window; otherwise the info
    // card sits at the bottom.
    return Container(
      color: AppColors.surface,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              // At least the window's height, so the info card sits at the
              // bottom; taller menus scroll. (No intrinsic sizing: ListTile
              // reports it too small.)
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                        child: Row(
                          children: [
                            const AflahLogo(height: 46),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primarySoft,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'ADMIN',
                                style: AppText.sans(
                                  11,
                                  weight: FontWeight.w800,
                                  color: AppColors.primary,
                                  letterSpacing: 1.2,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      for (final entry in _menu)
                        switch (entry) {
                          String title => _SectionLabel(title),
                          _NavItem item => Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 2,
                            ),
                            child: Material(
                              color: _active(item.path)
                                  ? AppColors.primary
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              child: ListTile(
                                dense: true,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                leading: Icon(
                                  item.icon,
                                  size: 19,
                                  color: _active(item.path)
                                      ? Colors.white
                                      : AppColors.textSecondary,
                                ),
                                title: Text(
                                  item.label,
                                  style: AppText.sans(
                                    14,
                                    weight: FontWeight.w600,
                                    color: _active(item.path)
                                        ? Colors.white
                                        : AppColors.textPrimary,
                                  ),
                                ),
                                trailing: switch (item.path) {
                                  '/orders' when openOrders > 0 => _Count(
                                    openOrders,
                                    _active(item.path),
                                  ),
                                  '/products' when stockAlerts > 0 => _Count(
                                    stockAlerts,
                                    _active(item.path),
                                    warn: true,
                                  ),
                                  '/alerts'
                                      when waitingAlerts + overdueCredit > 0 =>
                                    _Count(
                                      waitingAlerts + overdueCredit,
                                      _active(item.path),
                                      warn: overdueCredit > 0,
                                    ),
                                  '/reviews' when pendingReviews > 0 => _Count(
                                    pendingReviews,
                                    _active(item.path),
                                  ),
                                  _ => null,
                                },
                                onTap: () {
                                  if (!Breakpoints.isDesktop(context)) {
                                    Navigator.of(context).pop();
                                  }
                                  context.go(item.path);
                                },
                              ),
                            ),
                          ),
                          _ => const SizedBox.shrink(),
                        },
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.background,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    LucideIcons.cloud,
                                    size: 15,
                                    color: AppColors.accent,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Live store',
                                    style: AppText.sans(
                                      12.5,
                                      weight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Products, categories, users, orders and delivery charges are live from the store database.',
                                style: AppText.sans(
                                  12,
                                  color: AppColors.textSecondary,
                                  height: 1.4,
                                ),
                              ),
                              const SizedBox(height: 8),
                              InkWell(
                                onTap: () => openUrl(Company.storefrontUrl),
                                child: Row(
                                  children: [
                                    Text(
                                      'View storefront',
                                      style: AppText.sans(
                                        12.5,
                                        weight: FontWeight.w700,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    const Icon(
                                      LucideIcons.externalLink,
                                      size: 13,
                                      color: AppColors.primary,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small heading between groups of menu items.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(26, 16, 16, 6),
    child: Text(
      title.toUpperCase(),
      style: AppText.sans(
        11,
        weight: FontWeight.w800,
        color: AppColors.textSecondary,
        letterSpacing: 1.1,
      ),
    ),
  );
}

class _Count extends StatelessWidget {
  final int n;
  final bool onPrimary;
  final bool warn;
  const _Count(this.n, this.onPrimary, {this.warn = false});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: onPrimary
          ? Colors.white
          : (warn ? AppColors.accentSoft : AppColors.primarySoft),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      '$n',
      style: AppText.sans(
        11.5,
        weight: FontWeight.w800,
        color: warn ? AppColors.gold : AppColors.primary,
      ),
    ),
  );
}

class _TopBar extends StatelessWidget {
  final bool compact;
  const _TopBar({required this.compact});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthStore>();
    return Container(
      height: 64,
      color: AppColors.surface,
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 24),
      child: Row(
        children: [
          if (compact) ...[
            IconButton(
              tooltip: 'Menu',
              onPressed: () => shellScaffoldKey.currentState?.openDrawer(),
              icon: const Icon(LucideIcons.menu),
            ),
            const AflahLogo(height: 40),
          ] else
            Text(
              'Welcome back',
              style: AppText.sans(
                15,
                weight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          const Spacer(),
          PopupMenuButton<String>(
            tooltip: 'Account',
            position: PopupMenuPosition.under,
            onSelected: (v) {
              if (v == 'out') {
                context.read<AuthStore>().signOut();
              } else if (v == 'store') {
                openUrl(Company.storefrontUrl);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                enabled: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      auth.name,
                      style: AppText.sans(14, weight: FontWeight.w700),
                    ),
                    Text(
                      auth.email,
                      style: AppText.sans(12.5, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'store',
                child: Text('Open storefront'),
              ),
              const PopupMenuItem(value: 'out', child: Text('Sign out')),
            ],
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 17,
                    backgroundColor: AppColors.primary,
                    child: Text(
                      'SA',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 8),
                    Text(
                      auth.name,
                      style: AppText.sans(14, weight: FontWeight.w600),
                    ),
                    const Icon(LucideIcons.chevronDown, size: 16),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
