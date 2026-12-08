import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/repositories.dart';

/// Delivery charges applied to new storefront orders. Each order keeps the
/// charges it was placed with.
class SettingsStore extends ChangeNotifier {
  SettingsStore(this.repo);

  final SettingsRepository repo;
  StreamSubscription<DeliverySettings?>? _sub;

  DeliverySettings? _delivery;
  bool _loaded = false;

  /// Null when never saved (the storefront then refuses orders).
  DeliverySettings? get delivery => _delivery;
  bool get loaded => _loaded;

  /// Completes once the settings have loaded, or failed to.
  Future<void> start() {
    _sub?.cancel();
    final first = Completer<void>();
    _sub = repo.watchDelivery().listen(
      (d) {
        _delivery = d;
        _loaded = true;
        if (!first.isCompleted) first.complete();
        notifyListeners();
      },
      onError: (Object _) {
        if (!first.isCompleted) first.complete();
      },
    );
    return first.future;
  }

  /// Returns an error message, or null when saved.
  Future<String?> saveDelivery(DeliverySettings d) async {
    try {
      await repo.saveDelivery(d);
      return null;
    } catch (_) {
      return 'Could not save the delivery charges. Check your connection '
          'and that you are signed in as an admin.';
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
