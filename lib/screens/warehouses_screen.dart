import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/content.dart';
import '../state/catalog_store.dart';
import '../state/content_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'stock_screen.dart';

/// The places stock is kept, with what each holds.
class WarehousesScreen extends StatelessWidget {
  const WarehousesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final content = context.watch<ContentStore>();
    final rows = stockRows(context.watch<CatalogStore>().products);
    int unitsIn(String id) =>
        rows.where((r) => r.warehouseId == id).fold(0, (s, r) => s + r.qty);
    int productsIn(String id) => rows
        .where((r) => r.warehouseId == id)
        .map((r) => r.product.id)
        .toSet()
        .length;
    final unassigned = unitsIn('');

    return PageBody(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => context.go('/stock'),
            icon: const Icon(LucideIcons.arrowLeft, size: 16),
            label: const Text('Stock'),
          ),
        ),
        PageHeader(
          title: 'Warehouses',
          subtitle: '${content.warehouses.length} warehouses',
          actions: [
            ElevatedButton.icon(
              onPressed: () => _edit(context, null),
              icon: const Icon(LucideIcons.plus, size: 17),
              label: const Text('Add warehouse'),
            ),
          ],
        ),
        if (content.warehouses.isEmpty)
          const Panel(
            child: EmptyState(
              icon: LucideIcons.warehouse,
              title: 'No warehouses yet',
              message:
                  'Add the places you keep stock. Purchases and stock you '
                  'add then record which warehouse each batch goes into.',
            ),
          )
        else
          Panel(
            padding: EdgeInsets.zero,
            child: AdminTable<Warehouse>(
              items: content.warehouses,
              minWidth: 720,
              columns: [
                TableCol(
                  'Warehouse',
                  (w) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        w.name,
                        style: AppText.sans(14, weight: FontWeight.w700),
                      ),
                      if (w.location.isNotEmpty)
                        Text(
                          w.location,
                          style: AppText.sans(
                            12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                  flex: 2.5,
                ),
                TableCol(
                  'Products',
                  (w) => Text('${productsIn(w.id)}', style: AppText.sans(13)),
                  flex: 1,
                  alignEnd: true,
                ),
                TableCol(
                  'Units',
                  (w) => Text(
                    '${unitsIn(w.id)}',
                    style: AppText.sans(13.5, weight: FontWeight.w700),
                  ),
                  flex: 1,
                  alignEnd: true,
                ),
                TableCol(
                  '',
                  (w) => Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      IconButton(
                        tooltip: 'Edit',
                        onPressed: () => _edit(context, w),
                        icon: const Icon(LucideIcons.pencil, size: 16),
                      ),
                      IconButton(
                        tooltip: 'Delete',
                        onPressed: () => _delete(context, w, unitsIn(w.id)),
                        icon: const Icon(
                          LucideIcons.trash2,
                          size: 16,
                          color: AppColors.error,
                        ),
                      ),
                    ],
                  ),
                  width: 110,
                ),
              ],
              mobileCard: (w) => Row(
                children: [
                  Expanded(
                    child: Text(
                      '${w.name}\n${unitsIn(w.id)} units · '
                      '${productsIn(w.id)} products',
                      style: AppText.sans(13.5),
                    ),
                  ),
                  IconButton(
                    onPressed: () => _edit(context, w),
                    icon: const Icon(LucideIcons.pencil, size: 16),
                  ),
                  IconButton(
                    onPressed: () => _delete(context, w, unitsIn(w.id)),
                    icon: const Icon(LucideIcons.trash2, size: 16),
                  ),
                ],
              ),
            ),
          ),
        if (unassigned > 0) ...[
          const SizedBox(height: 12),
          Text(
            '$unassigned units have no warehouse recorded (stock from before '
            'warehouses). Move them from the Stock page.',
            style: AppText.sans(13, color: AppColors.textSecondary),
          ),
        ],
      ],
    );
  }

  Future<void> _delete(BuildContext context, Warehouse w, int units) async {
    if (units > 0) {
      showToast(
        context,
        '${w.name} still holds $units units. Move them first.',
        icon: LucideIcons.circleAlert,
      );
      return;
    }
    final ok = await confirmDialog(
      context,
      title: 'Delete ${w.name}?',
      message: 'It holds no stock.',
      confirmLabel: 'Delete',
    );
    if (!ok || !context.mounted) return;
    final err = await context.read<ContentStore>().deleteWarehouse(w);
    if (context.mounted) showToast(context, err ?? '${w.name} deleted');
  }

  Future<void> _edit(BuildContext context, Warehouse? w) async {
    final store = context.read<ContentStore>();
    final draft = await showDialog<Warehouse>(
      context: context,
      builder: (_) =>
          _WarehouseDialog(w ?? store.newWarehouse(), isNew: w == null),
    );
    if (draft == null) return;
    final err = await store.saveWarehouse(draft);
    if (context.mounted) showToast(context, err ?? '${draft.name} saved');
  }
}

class _WarehouseDialog extends StatefulWidget {
  const _WarehouseDialog(this.w, {required this.isNew});
  final Warehouse w;
  final bool isNew;

  @override
  State<_WarehouseDialog> createState() => _WarehouseDialogState();
}

class _WarehouseDialogState extends State<_WarehouseDialog> {
  late final _name = TextEditingController(text: widget.w.name);
  late final _location = TextEditingController(text: widget.w.location);
  late final _notes = TextEditingController(text: widget.w.notes);

  @override
  void dispose() {
    _name.dispose();
    _location.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.isNew ? 'Add warehouse' : 'Edit warehouse',
      style: AppText.serif(22),
    ),
    content: SizedBox(
      width: 400,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Name *',
              hintText: 'e.g. Main warehouse',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _location,
            decoration: const InputDecoration(
              labelText: 'Location (optional)',
              hintText: 'e.g. Street 24, Industrial Area',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notes,
            decoration: const InputDecoration(labelText: 'Notes (optional)'),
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
        onPressed: () {
          if (_name.text.trim().isEmpty) return;
          Navigator.pop(
            context,
            widget.w
              ..name = _name.text.trim()
              ..location = _location.text.trim()
              ..notes = _notes.text.trim(),
          );
        },
        child: const Text('Save'),
      ),
    ],
  );
}
