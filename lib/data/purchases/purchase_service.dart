/// Products sold in the stores (Play Console → Monetize → In-app products,
/// App Store Connect → In-App Purchases; docs/ADS_SETUP.md).
abstract final class Products {
  /// One-time purchase: no more ads between levels. Ads for rewards stay,
  /// as the player's choice.
  static const removeAds = 'remove_ads';
}

enum PurchaseOutcome {
  /// Bought (or it turned out to be owned already).
  bought,

  /// Waiting on the store (a slow payment method). It arrives later.
  pending,
  cancelled,
  failed,

  /// The store doesn't sell it here (no store, or not set up yet).
  unavailable,
}

/// Google Play Billing or the App Store. Null in tests, on the web preview
/// and on desktops.
abstract class PurchaseService {
  /// Connects to the store. On Android it also quietly looks up what this
  /// store account already owns (a new phone or a reinstall). Never throws.
  Future<void> start();

  /// Product ids this store account owns: what is known now, then each
  /// change.
  Stream<Set<String>> get ownedChanges;

  /// The product's price in the player's currency, or null if the store
  /// doesn't sell it here.
  Future<String?> priceOf(String productId);

  /// Buys a one-time product. Returns when the store has an answer.
  Future<PurchaseOutcome> buy(String productId);

  /// Asks the store for everything this account owns (the stores want a
  /// button for it). Owned products arrive through [ownedChanges].
  Future<void> restore();
}
