import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/category.dart';
import '../models/product.dart' show subcategories;
import '../services/exports.dart';
import '../state/catalog_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/image_source_field.dart';
import '../widgets/product_delete.dart';

class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  String _query = '';

  Future<void> _edit([Category? existing]) async {
    final store = context.read<CatalogStore>();
    final result = await showDialog<Category>(
      context: context,
      builder: (_) => _CategoryDialog(existing: existing),
    );
    if (result == null || !mounted) return;
    final c = existing == null
        ? Category(
            id: store.uniqueId(result.name, store.categories.map((c) => c.id)),
            name: result.name,
            shortName: result.shortName,
            description: result.description,
            imageUrl: result.imageUrl,
            isActive: result.isActive,
            subcategories: result.subcategories,
          )
        : result;
    store.upsertCategory(c);
    showToast(
      context,
      existing == null ? 'Category "${c.name}" added' : 'Category updated',
    );
  }

  Future<void> _delete(Category c) async {
    final store = context.read<CatalogStore>();
    final count = store.productCount(c.id);
    final others = store.categories.where((x) => x.id != c.id).toList();
    final result = await showDialog<(bool, String?)>(
      context: context,
      builder: (_) => _DeleteCategoryDialog(
        category: c,
        productCount: count,
        others: others,
      ),
    );
    if (result == null || !result.$1 || !mounted) return;
    if (result.$2 == null) {
      // Deleting the products too: only allowed when none has stock left.
      final all = store.products.where((p) => p.categoryId == c.id).toList();
      final inStock = all.where((p) => p.totalStock > 0).toList();
      if (inStock.isNotEmpty) {
        await showProductStockWarning(context, inStock, total: all.length);
        return;
      }
    }
    store.deleteCategory(c.id, moveProductsTo: result.$2);
    showToast(
      context,
      count == 0
          ? 'Category deleted'
          : result.$2 != null
          ? 'Category deleted · $count products moved to ${store.categoryName(result.$2!)}'
          : 'Category and its $count products deleted',
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<CatalogStore>();
    final q = _query.trim().toLowerCase();
    final list = store.categories
        .where(
          (c) =>
              q.isEmpty || c.name.toLowerCase().contains(q) || c.id.contains(q),
        )
        .toList();
    final all = store.categories;

    return PageBody(
      children: [
        PageHeader(
          title: 'Categories',
          subtitle:
              '${all.length} categories · ${all.where((c) => c.isActive).length} visible in the store',
          actions: [
            ExportMenu(
              onExcel: () => Exports.excel(context, [
                Exports.categories(all, store),
              ], 'categories'),
              onPdf: () => Exports.pdf(
                context,
                [Exports.categories(all, store)],
                'categories',
                title: 'Categories',
                subtitle: '${all.length} categories',
              ),
            ),
            ElevatedButton.icon(
              onPressed: () => _edit(),
              icon: const Icon(LucideIcons.plus, size: 17),
              label: const Text('Add category'),
            ),
          ],
        ),
        SearchField(
          hint: 'Search categories',
          onChanged: (v) => setState(() => _query = v),
        ),
        const SizedBox(height: 14),
        if (list.isEmpty)
          const Panel(
            child: EmptyState(
              icon: LucideIcons.layoutGrid,
              title: 'No categories found',
              message: 'Try another search, or add a category.',
            ),
          )
        else
          AdminTable<Category>(
            items: list,
            minWidth: 820,
            onTap: _edit,
            columns: [
              TableCol(
                'Order',
                (c) => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 22,
                      child: Text(
                        '${c.sortOrder}',
                        style: AppText.sans(13, weight: FontWeight.w700),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Move up',
                      visualDensity: VisualDensity.compact,
                      onPressed: q.isEmpty && c.sortOrder > 1
                          ? () => store.moveCategory(c, -1)
                          : null,
                      icon: const Icon(LucideIcons.arrowUp, size: 16),
                    ),
                    IconButton(
                      tooltip: 'Move down',
                      visualDensity: VisualDensity.compact,
                      onPressed: q.isEmpty && c.sortOrder < all.length
                          ? () => store.moveCategory(c, 1)
                          : null,
                      icon: const Icon(LucideIcons.arrowDown, size: 16),
                    ),
                  ],
                ),
                width: 124,
              ),
              TableCol(
                'Category',
                (c) => Row(
                  children: [
                    NetThumb(c.imageUrl, size: 42),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            c.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.sans(13.5, weight: FontWeight.w700),
                          ),
                          Text(
                            c.description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.sans(
                              12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                flex: 3.5,
              ),
              TableCol(
                'Sub-categories',
                (c) => Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final s in c.subcategories)
                      StatusChip(s, AppColors.accent, dense: true),
                  ],
                ),
                flex: 1.6,
              ),
              TableCol(
                'Products',
                (c) => TextButton(
                  onPressed: () => context.go('/products?category=${c.id}'),
                  child: Text('${store.productCount(c.id)}'),
                ),
                flex: 0.8,
              ),
              TableCol(
                'In store',
                (c) => Switch(
                  value: c.isActive,
                  onChanged: (v) {
                    store.toggleCategory(c, v);
                    showToast(
                      context,
                      v
                          ? '${c.shortName} is visible in the store'
                          : '${c.shortName} hidden from the store',
                    );
                  },
                ),
                flex: 0.8,
              ),
              TableCol(
                '',
                (c) => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Edit',
                      onPressed: () => _edit(c),
                      icon: const Icon(LucideIcons.pencil, size: 17),
                    ),
                    IconButton(
                      tooltip: 'Delete',
                      onPressed: () => _delete(c),
                      icon: const Icon(
                        LucideIcons.trash2,
                        size: 17,
                        color: AppColors.error,
                      ),
                    ),
                  ],
                ),
                width: 108,
                alignEnd: true,
              ),
            ],
            mobileCard: (c) => Row(
              children: [
                NetThumb(c.imageUrl, size: 52),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.name,
                        style: AppText.sans(14, weight: FontWeight.w700),
                      ),
                      Text(
                        [
                          '${store.productCount(c.id)} products',
                          ...c.subcategories,
                        ].join(' · '),
                        style: AppText.sans(
                          12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      if (!c.isActive) ...[
                        const SizedBox(height: 4),
                        const StatusChip(
                          'Hidden',
                          AppColors.textSecondary,
                          dense: true,
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Delete',
                  onPressed: () => _delete(c),
                  icon: const Icon(
                    LucideIcons.trash2,
                    size: 18,
                    color: AppColors.error,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CategoryDialog extends StatefulWidget {
  final Category? existing;
  const _CategoryDialog({this.existing});

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _short = TextEditingController(text: widget.existing?.shortName);
  late final _desc = TextEditingController(text: widget.existing?.description);
  late final _image = TextEditingController(
    text: widget.existing?.imageUrl ?? placeholderImage,
  );
  late bool _active = widget.existing?.isActive ?? true;

  /// Chosen from the standard list only, so names are always spelled the
  /// same. New categories start with all of them ticked.
  late final Set<String> _subs = {
    for (final s in widget.existing?.subcategories ?? subcategories)
      if (subcategories.contains(s)) s,
  };
  String? _subError;

  @override
  void dispose() {
    for (final c in [_name, _short, _desc, _image]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _req(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Required' : null;

  /// Why the ticked sub-categories can't be saved, or null.
  String? _checkSubs() {
    if (_subs.isEmpty) return 'Tick at least one sub-category';
    final e = widget.existing;
    if (e == null) return null;
    final store = context.read<CatalogStore>();
    for (final s in e.subcategories.where((s) => !_subs.contains(s))) {
      final n = store.products
          .where((p) => p.categoryId == e.id && p.subcategory == s)
          .length;
      if (n > 0) {
        return '$n ${n == 1 ? 'product uses' : 'products use'} "$s". '
            'Move ${n == 1 ? 'it' : 'them'} first.';
      }
    }
    return null;
  }

  void _submit() {
    final formOk = _form.currentState?.validate() ?? false;
    setState(() => _subError = _checkSubs());
    if (!formOk || _subError != null) return;
    final e = widget.existing;
    final c =
        e?.copy() ??
        Category(
          id: '',
          name: '',
          shortName: '',
          description: '',
          imageUrl: '',
        );
    c
      ..name = _name.text.trim()
      ..shortName = _short.text.trim().isEmpty
          ? _name.text.trim()
          : _short.text.trim()
      ..description = _desc.text.trim()
      ..imageUrl = _image.text.trim()
      ..isActive = _active
      ..subcategories = [
        for (final s in subcategories)
          if (_subs.contains(s)) s,
      ];
    Navigator.pop(context, c);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.existing == null ? 'Add category' : 'Edit category',
        style: AppText.serif(24),
      ),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Name'),
                  validator: _req,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _short,
                  decoration: const InputDecoration(
                    labelText: 'Short name (menus)',
                    hintText: 'Defaults to the name',
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _desc,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Description'),
                  validator: _req,
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ValueListenableBuilder(
                      valueListenable: _image,
                      builder: (_, v, _) => NetThumb(v.text.trim(), size: 52),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ImageSourceField(
                        controller: _image,
                        folder: 'categories/${widget.existing?.id ?? 'new'}',
                        validator: (v) => (v ?? '').trim().startsWith('http')
                            ? null
                            : 'Enter a full URL, or upload an image',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Sub-categories',
                    style: AppText.sans(14, weight: FontWeight.w600),
                  ),
                ),
                for (final s in subcategories)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(s, style: AppText.sans(14)),
                    value: _subs.contains(s),
                    onChanged: (v) => setState(() {
                      v == true ? _subs.add(s) : _subs.remove(s);
                      _subError = null;
                    }),
                  ),
                if (_subError != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _subError!,
                      style: AppText.sans(12.5, color: AppColors.error),
                    ),
                  ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Visible in store',
                    style: AppText.sans(14, weight: FontWeight.w600),
                  ),
                  value: _active,
                  onChanged: (v) => setState(() => _active = v),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: Text(widget.existing == null ? 'Add' : 'Save'),
        ),
      ],
    );
  }
}

class _DeleteCategoryDialog extends StatefulWidget {
  final Category category;
  final int productCount;
  final List<Category> others;
  const _DeleteCategoryDialog({
    required this.category,
    required this.productCount,
    required this.others,
  });

  @override
  State<_DeleteCategoryDialog> createState() => _DeleteCategoryDialogState();
}

class _DeleteCategoryDialogState extends State<_DeleteCategoryDialog> {
  late String? _moveTo = widget.others.isEmpty ? null : widget.others.first.id;
  bool _deleteProducts = false;

  @override
  Widget build(BuildContext context) {
    final n = widget.productCount;
    return AlertDialog(
      title: Text(
        'Delete "${widget.category.name}"?',
        style: AppText.serif(22),
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              n == 0
                  ? 'This category has no products.'
                  : 'This category has $n products. What should happen to them?',
              style: AppText.sans(14, height: 1.5),
            ),
            if (n > 0) ...[
              const SizedBox(height: 12),
              RadioGroup<bool>(
                groupValue: _deleteProducts,
                onChanged: (v) => setState(() => _deleteProducts = v ?? false),
                child: Column(
                  children: [
                    if (widget.others.isNotEmpty)
                      RadioListTile<bool>(
                        contentPadding: EdgeInsets.zero,
                        value: false,
                        title: const Text('Move them to another category'),
                      ),
                    if (!_deleteProducts && widget.others.isNotEmpty)
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: _moveTo,
                        decoration: const InputDecoration(labelText: 'Move to'),
                        items: [
                          for (final c in widget.others)
                            DropdownMenuItem(value: c.id, child: Text(c.name)),
                        ],
                        onChanged: (v) => setState(() => _moveTo = v),
                      ),
                    RadioListTile<bool>(
                      contentPadding: EdgeInsets.zero,
                      value: true,
                      title: Text(
                        'Delete the $n products too',
                        style: AppText.sans(14, color: AppColors.error),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
          onPressed: () => Navigator.pop(context, (
            true,
            n == 0 || _deleteProducts ? null : _moveTo,
          )),
          child: const Text('Delete category'),
        ),
      ],
    );
  }
}
