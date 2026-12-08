import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/company.dart';
import '../models/feedback.dart';
import '../services/download.dart';
import '../state/catalog_store.dart';
import '../state/feedback_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// "Notify me when back in stock" requests, per product, with the stock on
/// hand: email the waiting customers once it's restocked, then mark them.
class StockAlertsScreen extends StatefulWidget {
  const StockAlertsScreen({super.key});

  @override
  State<StockAlertsScreen> createState() => _StockAlertsScreenState();
}

class _StockAlertsScreenState extends State<StockAlertsScreen> {
  /// An [AlertStatus] name, or `all`.
  String _filter = AlertStatus.waiting.name;

  Future<void> _mark(List<StockAlert> alerts, AlertStatus status) async {
    final err = await context.read<FeedbackStore>().setAlertStatus(
      alerts.map((a) => a.id),
      status,
    );
    if (!mounted) return;
    showToast(
      context,
      err ??
          (status == AlertStatus.notified
              ? '${alerts.length} marked as notified'
              : '${alerts.length} moved back to waiting'),
      icon: err == null ? null : LucideIcons.circleAlert,
    );
  }

  /// Lists the waiting customers, each with a button that opens an email
  /// to them alone; the ones emailed are then marked as notified.
  Future<void> _email(String productId, List<StockAlert> alerts) async {
    final waiting = [
      for (final a in alerts)
        if (a.status == AlertStatus.waiting) a,
    ];
    final emailed = await showDialog<Set<String>>(
      context: context,
      builder: (_) => _EmailEachDialog(
        productName: waiting.first.productName,
        emails: [
          ...{for (final a in waiting) a.email},
        ],
      ),
    );
    if (emailed == null || emailed.isEmpty || !mounted) return;
    await _mark([
      for (final a in waiting)
        if (emailed.contains(a.email)) a,
    ], AlertStatus.notified);
  }

  void _copy(List<StockAlert> alerts) {
    final emails = {for (final a in alerts) a.email}.join(', ');
    Clipboard.setData(ClipboardData(text: emails));
    showToast(context, 'Emails copied');
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<FeedbackStore>();
    final catalog = context.watch<CatalogStore>();
    final byProduct = <String, List<StockAlert>>{};
    for (final a in store.alerts) {
      if (_filter != 'all' && a.status.name != _filter) continue;
      (byProduct[a.productId] ??= []).add(a);
    }
    // Products back in stock first: those customers can be told now.
    int stockOf(String id) => catalog.productById(id)?.totalStock ?? 0;
    final groups = byProduct.entries.toList()
      ..sort((a, b) {
        final c = (stockOf(b.key) > 0 ? 1 : 0) - (stockOf(a.key) > 0 ? 1 : 0);
        return c != 0 ? c : b.value.length - a.value.length;
      });

    return PageBody(
      children: [
        PageHeader(
          title: 'Stock alerts',
          subtitle:
              '${store.waitingAlerts} customers waiting for products to come '
              'back in stock',
          actions: [
            FilterDropdown<String>(
              value: _filter,
              icon: LucideIcons.listFilter,
              items: {
                for (final s in AlertStatus.values) s.name: s.label,
                'all': 'All requests',
              },
              onChanged: (v) => setState(() => _filter = v),
            ),
          ],
        ),
        if (!store.alertsLoaded)
          const Panel(
            child: Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator()),
            ),
          )
        else if (store.alertsError != null)
          Panel(
            child: EmptyState(
              icon: LucideIcons.cloudOff,
              title: 'Stock alerts unavailable',
              message: store.alertsError!,
            ),
          )
        else if (groups.isEmpty)
          const Panel(
            child: EmptyState(
              icon: LucideIcons.bellOff,
              title: 'No requests',
              message:
                  'When customers ask to be told about an out-of-stock '
                  'product, they appear here.',
            ),
          )
        else
          for (final g in groups) ...[
            _ProductAlerts(
              productId: g.key,
              alerts: g.value,
              stock: stockOf(g.key),
              onCopy: () => _copy(g.value),
              onEmail: () => _email(g.key, g.value),
              onMark: (s) => _mark([
                for (final a in g.value)
                  if (a.status != s) a,
              ], s),
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

class _ProductAlerts extends StatelessWidget {
  final String productId;
  final List<StockAlert> alerts;
  final int stock;
  final VoidCallback onCopy;
  final VoidCallback onEmail;
  final void Function(AlertStatus status) onMark;
  const _ProductAlerts({
    required this.productId,
    required this.alerts,
    required this.stock,
    required this.onCopy,
    required this.onEmail,
    required this.onMark,
  });

  @override
  Widget build(BuildContext context) {
    final name = alerts.first.productName.isEmpty
        ? productId
        : alerts.first.productName;
    final emails = {for (final a in alerts) a.email}.toList();
    final waiting = alerts.any((a) => a.status == AlertStatus.waiting);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              InkWell(
                onTap: () => context.go('/products/$productId'),
                child: Text(
                  name,
                  style: AppText.sans(
                    14.5,
                    weight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
              StatusChip(
                stock > 0 ? 'Back in stock · $stock' : 'Out of stock',
                stock > 0 ? const Color(0xFF15803D) : AppColors.error,
                dense: true,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${emails.length} ${emails.length == 1 ? 'customer' : 'customers'}'
            ' · latest ${alerts.first.createdAt == null ? 'just now' : formatDateTime(alerts.first.createdAt!)}',
            style: AppText.sans(12.5, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 8),
          SelectableText(
            emails.join(', '),
            style: AppText.sans(13.5, height: 1.5),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (waiting)
                Tooltip(
                  message: stock > 0
                      ? 'Email each waiting customer'
                      : 'Available once the product is back in stock',
                  child: ElevatedButton.icon(
                    onPressed: stock > 0 ? onEmail : null,
                    icon: const Icon(LucideIcons.send, size: 16),
                    label: const Text('Email customers'),
                  ),
                ),
              OutlinedButton.icon(
                onPressed: onCopy,
                icon: const Icon(LucideIcons.copy, size: 16),
                label: const Text('Copy emails'),
              ),
              if (waiting)
                OutlinedButton.icon(
                  onPressed: () => onMark(AlertStatus.notified),
                  icon: const Icon(LucideIcons.mailCheck, size: 16),
                  label: const Text('Mark as notified'),
                )
              else
                TextButton(
                  onPressed: () => onMark(AlertStatus.waiting),
                  child: const Text('Move back to waiting'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One email per customer: browsers open one email per click, so each
/// customer gets their own button.
class _EmailEachDialog extends StatefulWidget {
  final String productName;
  final List<String> emails;
  const _EmailEachDialog({required this.productName, required this.emails});

  @override
  State<_EmailEachDialog> createState() => _EmailEachDialogState();
}

class _EmailEachDialogState extends State<_EmailEachDialog> {
  final _opened = <String>{};

  void _open(String email) {
    openMail(
      backInStockMail(
        productName: widget.productName,
        to: email,
        company: Company.name,
        email: Company.email,
        phone: Company.phone,
      ),
    );
    setState(() => _opened.add(email));
  }

  @override
  Widget build(BuildContext context) {
    final n = _opened.length;
    return AlertDialog(
      title: Text('Email customers', style: AppText.serif(22)),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Each button opens your email app with a message to that '
              'customer about ${widget.productName}. Send it, then come '
              'back for the next.',
              style: AppText.sans(13.5, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final email in widget.emails)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        _opened.contains(email)
                            ? LucideIcons.circleCheck
                            : LucideIcons.mail,
                        color: _opened.contains(email)
                            ? const Color(0xFF15803D)
                            : AppColors.textSecondary,
                      ),
                      title: Text(
                        email,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.sans(14),
                      ),
                      trailing: _opened.contains(email)
                          ? TextButton(
                              onPressed: () => _open(email),
                              child: const Text('Again'),
                            )
                          : ElevatedButton.icon(
                              onPressed: () => _open(email),
                              icon: const Icon(LucideIcons.send, size: 15),
                              label: const Text('Email'),
                            ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: n == 0 ? null : () => Navigator.pop(context, _opened),
          child: Text(n == 0 ? 'Done' : 'Done: mark $n as notified'),
        ),
      ],
    );
  }
}
