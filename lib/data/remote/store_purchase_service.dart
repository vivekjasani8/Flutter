import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../purchases/purchase_service.dart';

/// Google Play Billing and the App Store, through the `in_app_purchase`
/// plugin. Every purchase is acknowledged once it arrives (Play refunds
/// purchases that aren't acknowledged within 3 days).
class StorePurchaseService implements PurchaseService {
  StorePurchaseService() {
    _sub = InAppPurchase.instance.purchaseStream.listen(
      _onUpdates,
      onError: (Object e) => debugPrint('Purchases: $e'),
    );
  }

  late final StreamSubscription<List<PurchaseDetails>> _sub;
  final _owned = <String>{};
  final _changes = StreamController<Set<String>>.broadcast();
  final _products = <String, ProductDetails>{};
  final _waiting = <String, Completer<PurchaseOutcome>>{};

  @override
  Future<void> start() async {
    try {
      if (!await InAppPurchase.instance.isAvailable()) return;
      // Android looks this up without asking the player anything. On iOS
      // restoring can ask for the Apple ID password, so there it waits for
      // the player's Restore purchases tap.
      if (defaultTargetPlatform == TargetPlatform.android) {
        await InAppPurchase.instance.restorePurchases();
      }
    } on Object catch (e) {
      debugPrint('Purchases: $e');
    }
  }

  @override
  Stream<Set<String>> get ownedChanges async* {
    yield {..._owned};
    yield* _changes.stream;
  }

  Future<ProductDetails?> _product(String id) async {
    final known = _products[id];
    if (known != null) return known;
    try {
      if (!await InAppPurchase.instance.isAvailable()) return null;
      final found = await InAppPurchase.instance.queryProductDetails({id});
      for (final p in found.productDetails) {
        _products[p.id] = p;
      }
    } on Object catch (e) {
      debugPrint('Purchases: $e');
    }
    return _products[id];
  }

  @override
  Future<String?> priceOf(String productId) async =>
      (await _product(productId))?.price;

  @override
  Future<PurchaseOutcome> buy(String productId) async {
    final product = await _product(productId);
    if (product == null) return PurchaseOutcome.unavailable;
    final answer = Completer<PurchaseOutcome>();
    _waiting[productId] = answer;
    try {
      final started = await InAppPurchase.instance.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: product),
      );
      if (!started) {
        _waiting.remove(productId);
        return PurchaseOutcome.failed;
      }
    } on Object catch (e) {
      debugPrint('Purchases: $e');
      _waiting.remove(productId);
      // Play says "already owned" for a purchase made on another phone:
      // look it up instead.
      unawaited(restore());
      return PurchaseOutcome.failed;
    }
    return answer.future;
  }

  @override
  Future<void> restore() async {
    try {
      await InAppPurchase.instance.restorePurchases();
    } on Object catch (e) {
      debugPrint('Purchases: $e');
    }
  }

  void _onUpdates(List<PurchaseDetails> updates) {
    for (final p in updates) {
      final outcome = switch (p.status) {
        PurchaseStatus.purchased ||
        PurchaseStatus.restored => PurchaseOutcome.bought,
        PurchaseStatus.pending => PurchaseOutcome.pending,
        PurchaseStatus.canceled => PurchaseOutcome.cancelled,
        PurchaseStatus.error => PurchaseOutcome.failed,
      };
      if (outcome == PurchaseOutcome.bought && _owned.add(p.productID)) {
        _changes.add({..._owned});
      }
      if (p.pendingCompletePurchase) {
        unawaited(
          InAppPurchase.instance
              .completePurchase(p)
              .then((_) {}, onError: (Object e) => debugPrint('Purchases: $e')),
        );
      }
      final waiting = _waiting.remove(p.productID);
      if (waiting != null && !waiting.isCompleted) waiting.complete(outcome);
    }
  }

  void dispose() {
    unawaited(_sub.cancel());
    unawaited(_changes.close());
  }
}
