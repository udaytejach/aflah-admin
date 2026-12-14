import 'batch.dart';

export 'batch.dart';

/// Sub-categories used in the product list.
const subcategories = ['Organic', 'General Grocery'];

/// Variants with fewer units than this are flagged as low stock.
const int lowStockThreshold = 10;

class ProductVariant {
  String label;
  double price;
  String sku;
  int stock;

  /// Where the stock came from, with expiry dates. Their quantities add up
  /// to [stock], less any units from before batches were recorded.
  List<StockBatch> batches;

  ProductVariant({
    required this.label,
    required this.price,
    required this.sku,
    required this.stock,
    List<StockBatch>? batches,
  }) : batches = batches ?? [];

  factory ProductVariant.fromMap(Map<String, dynamic> m) => ProductVariant(
    label: (m['label'] as String?) ?? '',
    price: ((m['price'] as num?) ?? 0).toDouble(),
    sku: (m['sku'] as String?) ?? '',
    stock: ((m['stock'] as num?) ?? 0).toInt(),
    batches: [
      for (final b in (m['batches'] as List?) ?? const [])
        StockBatch.fromMap(Map<String, dynamic>.from(b as Map)),
    ],
  );

  ProductVariant copy() => ProductVariant(
    label: label,
    price: price,
    sku: sku,
    stock: stock,
    batches: [for (final b in batches) b.copy()],
  );

  /// Batches, earliest expiry first.
  List<StockBatch> get batchesByExpiry => BatchedStock(stock, batches).byExpiry;

  /// Units from before batches were recorded.
  int get unbatched => BatchedStock(stock, batches).unbatched;

  Map<String, Object?> toMap() => {
    'label': label,
    'price': price,
    'sku': sku,
    'stock': stock,
    'batches': [for (final b in batches) b.toMap()],
  };
}

class Product {
  final String id;
  String name;
  String brand;

  /// "Organic" or "General Grocery", from the product list.
  String subcategory;
  String categoryId;
  String shortDescription;
  String description;
  String region;
  List<String> imageUrls;
  List<ProductVariant> variants;
  String? badge;
  bool isBestseller;
  bool isActive;
  List<String> tags;

  Product({
    required this.id,
    required this.name,
    this.brand = '',
    this.subcategory = '',
    required this.categoryId,
    required this.shortDescription,
    required this.description,
    required this.region,
    required this.imageUrls,
    required this.variants,
    this.badge,
    this.isBestseller = false,
    this.isActive = true,
    this.tags = const [],
    this.sortOrder = 0,
    this.unit = SaleUnit.piece,
  });

  /// Sold by the piece or by the box.
  SaleUnit unit;

  /// Position in the store's "Featured" order.
  int sortOrder;

  factory Product.fromMap(String id, Map<String, dynamic> m) => Product(
    id: id,
    name: (m['name'] as String?) ?? '',
    brand: (m['brand'] as String?) ?? '',
    subcategory: (m['subcategory'] as String?) ?? '',
    categoryId: (m['categoryId'] as String?) ?? '',
    shortDescription: (m['shortDescription'] as String?) ?? '',
    description: (m['description'] as String?) ?? '',
    region: (m['region'] as String?) ?? '',
    imageUrls: [for (final u in (m['imageUrls'] as List?) ?? const []) '$u'],
    variants: [
      for (final v in (m['variants'] as List?) ?? const [])
        ProductVariant.fromMap(Map<String, dynamic>.from(v as Map)),
    ],
    badge: m['badge'] as String?,
    isBestseller: (m['isBestseller'] as bool?) ?? false,
    isActive: (m['isActive'] as bool?) ?? true,
    tags: [for (final t in (m['tags'] as List?) ?? const []) '$t'],
    sortOrder: ((m['sortOrder'] as num?) ?? 0).toInt(),
    unit: SaleUnit.parse(m['unit']),
  );

  int get totalStock => variants.fold(0, (s, v) => s + v.stock);
  bool get isOutOfStock => totalStock == 0;
  bool get isLowStock =>
      !isOutOfStock && variants.any((v) => v.stock < lowStockThreshold);
  double get minPrice => variants.isEmpty
      ? 0
      : variants.map((v) => v.price).reduce((a, b) => a < b ? a : b);
  double get maxPrice => variants.isEmpty
      ? 0
      : variants.map((v) => v.price).reduce((a, b) => a > b ? a : b);
  String get imageUrl => imageUrls.isEmpty ? '' : imageUrls.first;

  String get stockLabel => isOutOfStock
      ? 'Out of stock'
      : isLowStock
      ? 'Low stock'
      : 'In stock';

  Product copy() => Product(
    id: id,
    name: name,
    brand: brand,
    subcategory: subcategory,
    categoryId: categoryId,
    shortDescription: shortDescription,
    description: description,
    region: region,
    imageUrls: [...imageUrls],
    variants: [for (final v in variants) v.copy()],
    badge: badge,
    isBestseller: isBestseller,
    isActive: isActive,
    tags: [...tags],
    sortOrder: sortOrder,
    unit: unit,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'brand': brand,
    'subcategory': subcategory,
    'categoryId': categoryId,
    'shortDescription': shortDescription,
    'description': description,
    'region': region,
    'imageUrls': imageUrls,
    'variants': [for (final v in variants) v.toMap()],
    'badge': badge,
    'isBestseller': isBestseller,
    'isActive': isActive,
    'tags': tags,
    'sortOrder': sortOrder,
    'unit': unit.name,
  };
}
