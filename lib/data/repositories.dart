import '../models/category.dart';
import '../models/order.dart';
import '../models/product.dart';
import 'seed_catalog.dart';
import 'seed_orders.dart';

/// Data access contracts. The prototype uses in-memory mocks; after client
/// approval, add Firestore implementations (e.g. `FirestoreCatalogRepository`)
/// and swap them in `main.dart`. No screen talks to data sources directly.
abstract class CatalogRepository {
  Future<List<Category>> fetchCategories();
  Future<List<Product>> fetchProducts();
  Future<void> saveCategory(Category category);
  Future<void> deleteCategory(String id);
  Future<void> saveProduct(Product product);
  Future<void> deleteProduct(String id);
}

abstract class OrderRepository {
  Future<List<Order>> fetchOrders(List<Product> catalog);
  Future<void> saveOrder(Order order);
}

class MockCatalogRepository implements CatalogRepository {
  @override
  Future<List<Category>> fetchCategories() async => seedCategories();
  @override
  Future<List<Product>> fetchProducts() async => seedProducts();
  @override
  Future<void> saveCategory(Category category) async {}
  @override
  Future<void> deleteCategory(String id) async {}
  @override
  Future<void> saveProduct(Product product) async {}
  @override
  Future<void> deleteProduct(String id) async {}
}

class MockOrderRepository implements OrderRepository {
  @override
  Future<List<Order>> fetchOrders(List<Product> catalog) async =>
      seedOrders(catalog);
  @override
  Future<void> saveOrder(Order order) async {}
}
