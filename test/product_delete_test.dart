import 'package:aflah_admin/data/repositories.dart';
import 'package:aflah_admin/models/category.dart';
import 'package:aflah_admin/models/product.dart';
import 'package:aflah_admin/state/catalog_store.dart';
import 'package:flutter_test/flutter_test.dart';

Product product(String id, List<int> stock) => Product.fromMap(id, {
  'name': id,
  'categoryId': 'pulses',
  'variants': [
    for (final (i, s) in stock.indexed)
      {'label': 'S$i', 'sku': '$id-$i', 'price': 10, 'stock': s},
  ],
});

Future<CatalogStore> store() async {
  final s = CatalogStore(
    MemoryCatalogRepository(
      categories: [
        Category.fromMap('pulses', {'name': 'Pulses'}),
        Category.fromMap('rice', {'name': 'Rice'}),
      ],
      products: [
        product('empty', [0, 0]),
        product('stocked', [0, 3]),
      ],
    ),
  );
  await s.start();
  return s;
}

void main() {
  test('only products with no stock are deleted', () async {
    final s = await store();
    s.deleteProducts(['empty', 'stocked']);
    expect(s.productById('empty'), isNull);
    expect(s.productById('stocked'), isNotNull);
  });

  test(
    'a category delete that would remove stocked products is refused',
    () async {
      final s = await store();
      s.deleteCategory('pulses');
      expect(s.categories.map((c) => c.id), contains('pulses'));
      expect(s.productById('empty'), isNotNull);

      // Moving the products elsewhere is still allowed
      s.deleteCategory('pulses', moveProductsTo: 'rice');
      expect(s.categories.map((c) => c.id), isNot(contains('pulses')));
      expect(s.productById('stocked')!.categoryId, 'rice');
    },
  );
}
