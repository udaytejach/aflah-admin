class Category {
  final String id;
  String name;
  String shortName;
  String description;
  String imageUrl;
  bool isActive;
  int sortOrder;

  Category({
    required this.id,
    required this.name,
    required this.shortName,
    required this.description,
    required this.imageUrl,
    this.isActive = true,
    this.sortOrder = 0,
  });

  Category copy() => Category(
    id: id,
    name: name,
    shortName: shortName,
    description: description,
    imageUrl: imageUrl,
    isActive: isActive,
    sortOrder: sortOrder,
  );

  /// Firestore-ready map (used later for the Firebase integration).
  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'shortName': shortName,
    'description': description,
    'imageUrl': imageUrl,
    'isActive': isActive,
    'sortOrder': sortOrder,
  };
}
