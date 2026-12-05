import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../data/repositories.dart';
import '../data/seed_catalog.dart';
import '../data/seed_orders.dart' show referenceNow;
import '../models/category.dart';
import '../models/product.dart';

/// Categories and products, with create / update / delete.
class CatalogStore extends ChangeNotifier {
  final CatalogRepository repo;
  CatalogStore(this.repo);

  List<Category> _categories = [];
  List<Product> _products = [];

  /// Seeds synchronously so the prototype has data on first frame.
  void loadSeed() {
    _categories = seedCategories();
    _products = seedProducts();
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
    repo.saveCategory(c);
    notifyListeners();
  }

  /// Deletes a category; its products move to [moveProductsTo] if given,
  /// otherwise they are deleted too.
  void deleteCategory(String id, {String? moveProductsTo}) {
    if (moveProductsTo != null) {
      for (final p in _products.where((p) => p.categoryId == id)) {
        p.categoryId = moveProductsTo;
        repo.saveProduct(p);
      }
    } else {
      _products.removeWhere((p) => p.categoryId == id);
    }
    _categories.removeWhere((c) => c.id == id);
    _renumber();
    repo.deleteCategory(id);
    notifyListeners();
  }

  void toggleCategory(Category c, bool active) {
    c.isActive = active;
    repo.saveCategory(c);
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
    notifyListeners();
  }

  void _renumber() {
    final list = categories;
    for (var k = 0; k < list.length; k++) {
      list[k].sortOrder = k + 1;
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
    repo.saveProduct(p);
    notifyListeners();
  }

  void deleteProducts(Iterable<String> ids) {
    final set = ids.toSet();
    _products.removeWhere((p) => set.contains(p.id));
    for (final id in set) {
      repo.deleteProduct(id);
    }
    notifyListeners();
  }

  void setProductsActive(Iterable<String> ids, bool active) {
    final set = ids.toSet();
    for (final p in _products.where((p) => set.contains(p.id))) {
      p.isActive = active;
      repo.saveProduct(p);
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
    imageUrls: [unsplash('1542838132-92c53300491e')],
    variants: [ProductVariant(label: '500 g', price: 0, sku: '', stock: 0)],
    tags: const [],
  );

  /// Used in exports.
  DateTime get now => referenceNow;
}
