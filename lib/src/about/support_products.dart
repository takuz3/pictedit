/// Product identifiers for the "support the developer" in-app purchases.
///
/// These are **consumable** (投げ銭 / tip) products: each one can be bought any
/// number of times and grants no lasting entitlement.
///
/// IMPORTANT — store setup:
/// Every ID below must be registered as a *consumable / 消耗型* in-app product
/// using the **exact same identifier** in BOTH stores:
///   • App Store Connect (iOS)   — App内課金 → 消耗型
///   • Google Play Console (Android) — アプリ内アイテム（消費型）
/// If an ID is missing or mismatched in either store, that button will simply
/// not appear (the ID comes back in `notFoundIDs`).
class SupportProducts {
  SupportProducts._();

  /// Smallest tip (e.g. ¥100). Price is whatever you set per store.
  static const String small = 'support_small';

  /// Medium tip (e.g. ¥300).
  static const String medium = 'support_medium';

  /// Largest tip (e.g. ¥500).
  static const String large = 'support_large';

  /// All IDs to query from the store, smallest-to-largest for display order.
  static const Set<String> all = {small, medium, large};
}
