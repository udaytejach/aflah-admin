class Category {
  final String id;
  String name;
  String shortName;
  String description;
  String imageUrl;
  bool isActive;
  int sortOrder;

  /// e.g. Organic, General Grocery. Products pick one of these.
  List<String> subcategories;

  Category({
    required this.id,
    required this.name,
    required this.shortName,
    required this.description,
    required this.imageUrl,
    this.isActive = true,
    this.sortOrder = 0,
    this.subcategories = const [],
  });

  factory Category.fromMap(String id, Map<String, dynamic> m) => Category(
    id: id,
    name: (m['name'] as String?) ?? '',
    shortName: (m['shortName'] as String?) ?? (m['name'] as String?) ?? '',
    description: (m['description'] as String?) ?? '',
    imageUrl: (m['imageUrl'] as String?) ?? '',
    isActive: (m['isActive'] as bool?) ?? true,
    sortOrder: ((m['sortOrder'] as num?) ?? 0).toInt(),
    subcategories: [
      for (final s in (m['subcategories'] as List?) ?? const []) '$s',
    ],
  );

  Category copy() => Category(
    id: id,
    name: name,
    shortName: shortName,
    description: description,
    imageUrl: imageUrl,
    isActive: isActive,
    sortOrder: sortOrder,
    subcategories: [...subcategories],
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'shortName': shortName,
    'description': description,
    'imageUrl': imageUrl,
    'isActive': isActive,
    'sortOrder': sortOrder,
    'subcategories': subcategories,
  };
}
