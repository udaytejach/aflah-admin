import 'dart:async';

import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../data/repositories.dart';
import '../models/category.dart';
import '../models/product.dart';

/// Placeholder image for new categories and products.
const placeholderImage =
    'https://images.unsplash.com/photo-1542838132-92c53300491e'
    '?auto=format&fit=crop&w=900&q=80';

/// Categories and products, live from the repository (Firestore in the
/// app). Edits show at once and are saved in the background; the live
/// stream then confirms them, or puts them back if the save was refused.
class CatalogStore extends ChangeNotifier {
  final CatalogRepository repo;
  CatalogStore(this.repo);

  List<Category> _categories = [];
  List<Product> _products = [];
  final _subs = <StreamSubscription<Object?>>[];

  /// Last failed save, for the shell to show. Cleared when read.
  String? _writeError;
  String? takeWriteError() {
    final e = _writeError;
    _writeError = null;
    return e;
  }

  /// Subscribes to the catalog; completes once both lists have loaded.
  Future<void> start() {
    final cats = Completer<void>(), prods = Completer<void>();
    void fail(Object e) => _report('Could not load the catalog: $e');
    _subs
      ..add(
        repo.watchCategories().listen((list) {
          _categories = list;
          if (!cats.isCompleted) cats.complete();
          notifyListeners();
        }, onError: fail),
      )
      ..add(
        repo.watchProducts().listen((list) {
          _products = list..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
          if (!prods.isCompleted) prods.complete();
          notifyListeners();
        }, onError: fail),
      );
    return Future.wait([cats.future, prods.future]);
  }

  void _save(Future<void> write) {
    write.catchError((Object e) => _report('Saving failed: $e'));
  }

  void _report(String message) {
    _writeError = message;
    notifyListeners();
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  List<Category> get categories =>
      [..._categories]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  List<Product> get products => List.unmodifiable(_products);

  Category? categoryById(String id) {
    for (final c in _categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  Product? productById(String id) {
    for (final p in _products) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Sub-categories offered for [categoryId]: the category's own list, or
  /// the standard ones if it has none.
  List<String> subcategoriesOf(String categoryId) {
    final own = categoryById(categoryId)?.subcategories ?? const [];
    return own.isEmpty ? subcategories : own;
  }

  /// Every sub-category in use, for filters.
  List<String> get allSubcategories => {
    ...subcategories,
    for (final c in _categories) ...c.subcategories,
    for (final p in _products)
      if (p.subcategory.isNotEmpty) p.subcategory,
  }.toList();

  String categoryName(String id) =>
      categoryById(id)?.shortName ?? 'Uncategorised';

  int productCount(String categoryId) =>
      _products.where((p) => p.categoryId == categoryId).length;

  int get lowStockCount => _products.where((p) => p.isLowStock).length;
  int get outOfStockCount => _products.where((p) => p.isOutOfStock).length;

  static String slugify(String s) => s
      .toLowerCase()
      .replaceAll('&', 'and')
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');

  String uniqueId(String name, Iterable<String> taken) {
    final base = slugify(name).isEmpty ? 'item' : slugify(name);
    var id = base;
    var n = 2;
    final set = taken.toSet();
    while (set.contains(id)) {
      id = '$base-${n++}';
    }
    return id;
  }

  // ---- Categories ----

  void upsertCategory(Category c) {
    final i = _categories.indexWhere((e) => e.id == c.id);
    if (i >= 0) {
      _categories[i] = c;
    } else {
      c.sortOrder = _categories.length + 1;
      _categories.add(c);
    }
    _save(repo.saveCategory(c));
    notifyListeners();
  }

  /// Deletes a category; its products move to [moveProductsTo] if given,
  /// otherwise they are deleted too.
  /// Refused (nothing changes) when its products would be deleted while
  /// some still hold stock.
  void deleteCategory(String id, {String? moveProductsTo}) {
    if (moveProductsTo == null &&
        _products.any((p) => p.categoryId == id && p.totalStock > 0)) {
      return;
    }
    if (moveProductsTo != null) {
      for (final p in _products.where((p) => p.categoryId == id)) {
        p.categoryId = moveProductsTo;
        _save(repo.saveProduct(p));
      }
    } else {
      for (final p in _products.where((p) => p.categoryId == id)) {
        _save(repo.deleteProduct(p.id));
      }
      _products.removeWhere((p) => p.categoryId == id);
    }
    _categories.removeWhere((c) => c.id == id);
    _renumber();
    _save(repo.deleteCategory(id));
    notifyListeners();
  }

  void toggleCategory(Category c, bool active) {
    c.isActive = active;
    _save(repo.saveCategory(c));
    notifyListeners();
  }

  void moveCategory(Category c, int delta) {
    final list = categories;
    final i = list.indexOf(c);
    final j = (i + delta).clamp(0, list.length - 1);
    if (i == j) return;
    list.insert(j, list.removeAt(i));
    for (var k = 0; k < list.length; k++) {
      list[k].sortOrder = k + 1;
    }
    _save(Future.wait([for (final c in list) repo.saveCategory(c)]));
    notifyListeners();
  }

  /// Closes gaps in the category order after a delete.
  void _renumber() {
    final list = categories;
    for (var k = 0; k < list.length; k++) {
      if (list[k].sortOrder != k + 1) {
        list[k].sortOrder = k + 1;
        _save(repo.saveCategory(list[k]));
      }
    }
  }

  // ---- Products ----

  void upsertProduct(Product p) {
    final i = _products.indexWhere((e) => e.id == p.id);
    if (i >= 0) {
      _products[i] = p;
    } else {
      _products.insert(0, p);
    }
    _save(repo.saveProduct(p));
    notifyListeners();
  }

  /// Deletes the products that have no stock left; ones still holding
  /// stock are kept (the screens warn before getting here).
  void deleteProducts(Iterable<String> ids) {
    final set = {
      for (final id in ids)
        if ((productById(id)?.totalStock ?? 0) == 0) id,
    };
    _products.removeWhere((p) => set.contains(p.id));
    for (final id in set) {
      _save(repo.deleteProduct(id));
    }
    notifyListeners();
  }

  void setProductsActive(Iterable<String> ids, bool active) {
    final set = ids.toSet();
    for (final p in _products.where((p) => set.contains(p.id))) {
      p.isActive = active;
      _save(repo.saveProduct(p));
    }
    notifyListeners();
  }

  Product blankProduct() => Product(
    id: '',
    name: '',
    categoryId: categories.isEmpty ? '' : categories.first.id,
    shortDescription: '',
    description: '',
    region: '',
    brand: 'Aflah',
    subcategory: 'Organic',
    imageUrls: [placeholderImage],
    variants: [ProductVariant(label: '500 g', price: 0, sku: '', stock: 0)],
    tags: const [],
  );

  /// Used in exports.
  DateTime get now => DateTime.now();
}
