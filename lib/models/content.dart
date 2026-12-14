/// A slide in the store's home-page slider: an image with a headline and
/// an optional button.
class Promotion {
  Promotion({
    required this.id,
    required this.imageUrl,
    this.title = '',
    this.subtitle = '',
    this.buttonText = '',
    this.link = '',
    this.active = true,
    this.sortOrder = 0,
  });

  final String id;
  String imageUrl;
  String title;
  String subtitle;

  /// e.g. "Shop now"; no button when empty.
  String buttonText;

  /// Where the button goes in the store, e.g. /shop or /product/ghee.
  String link;

  /// Shown in the store only when active.
  bool active;

  /// Lower first.
  int sortOrder;

  factory Promotion.fromMap(String id, Map<String, dynamic> m) => Promotion(
    id: id,
    imageUrl: '${m['imageUrl'] ?? ''}',
    title: '${m['title'] ?? ''}',
    subtitle: '${m['subtitle'] ?? ''}',
    buttonText: '${m['buttonText'] ?? ''}',
    link: '${m['link'] ?? ''}',
    active: m['active'] != false,
    sortOrder: ((m['sortOrder'] as num?) ?? 0).toInt(),
  );

  Map<String, Object?> toMap() => {
    'imageUrl': imageUrl,
    'title': title,
    'subtitle': subtitle,
    'buttonText': buttonText,
    'link': link,
    'active': active,
    'sortOrder': sortOrder,
  };
}

/// A place stock is kept.
class Warehouse {
  Warehouse({
    required this.id,
    required this.name,
    this.location = '',
    this.notes = '',
  });

  final String id;
  String name;

  /// e.g. "Street 24, Industrial Area, Doha".
  String location;
  String notes;

  factory Warehouse.fromMap(String id, Map<String, dynamic> m) => Warehouse(
    id: id,
    name: '${m['name'] ?? ''}',
    location: '${m['location'] ?? ''}',
    notes: '${m['notes'] ?? ''}',
  );

  Map<String, Object?> toMap() => {
    'name': name,
    'location': location,
    'notes': notes,
  };
}
