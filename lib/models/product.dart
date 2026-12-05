/// Variants with fewer units than this are flagged as low stock.
const int lowStockThreshold = 10;

class ProductVariant {
  String label;
  double price;
  String sku;
  int stock;

  ProductVariant({
    required this.label,
    required this.price,
    required this.sku,
    required this.stock,
  });

  ProductVariant copy() =>
      ProductVariant(label: label, price: price, sku: sku, stock: stock);

  Map<String, Object?> toMap() => {
    'label': label,
    'price': price,
    'sku': sku,
    'stock': stock,
  };
}

class Product {
  final String id;
  String name;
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
  });

  int get totalStock => variants.fold(0, (s, v) => s + v.stock);
  bool get isOutOfStock => totalStock == 0;
  bool get isLowStock =>
      !isOutOfStock && variants.any((v) => v.stock < lowStockThreshold);
  double get minPrice =>
      variants.map((v) => v.price).reduce((a, b) => a < b ? a : b);
  double get maxPrice =>
      variants.map((v) => v.price).reduce((a, b) => a > b ? a : b);
  String get imageUrl => imageUrls.isEmpty ? '' : imageUrls.first;

  String get stockLabel => isOutOfStock
      ? 'Out of stock'
      : isLowStock
      ? 'Low stock'
      : 'In stock';

  Product copy() => Product(
    id: id,
    name: name,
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
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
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
  };
}
