import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import 'support_products.dart';

/// Whether the store is reachable and products have been loaded.
enum SupportAvailability { loading, unavailable, ready }

/// Drives the "support the developer" consumable in-app purchases.
///
/// Owns the [InAppPurchase.purchaseStream] subscription and finalizes every
/// purchase so nothing stays stuck in the billing queue. The owning widget is
/// responsible for calling [dispose] (it extends [ChangeNotifier]).
class SupportController extends ChangeNotifier {
  SupportController({InAppPurchase? iap})
    : _iap = iap ?? InAppPurchase.instance;

  final InAppPurchase _iap;
  StreamSubscription<List<PurchaseDetails>>? _subscription;

  SupportAvailability availability = SupportAvailability.loading;

  /// Store-localized products (price strings included), smallest tip first.
  List<ProductDetails> products = const [];

  /// True while a purchase is mid-flight (show a spinner / block buttons).
  bool purchasePending = false;

  /// Called once when a purchase succeeds, so the UI can thank the user.
  VoidCallback? onThanks;

  /// Called with a short, user-facing message on cancel or error.
  void Function(String message)? onError;

  /// Subscribe to purchase updates, then load availability + products.
  ///
  /// Subscribing first ensures any *pending / unfinished* transactions that the
  /// store replays on subscription get completed here, so a previously stuck
  /// purchase can't block new ones.
  Future<void> init() async {
    _subscription = _iap.purchaseStream.listen(
      _onPurchaseUpdated,
      onError: (Object _) =>
          onError?.call('ストアとの通信でエラーが発生しました'),
    );

    final available = await _iap.isAvailable();
    if (!available) {
      availability = SupportAvailability.unavailable;
      notifyListeners();
      return;
    }

    final response = await _iap.queryProductDetails(SupportProducts.all);
    // notFoundIDs and response.error are non-fatal: show whatever resolved.
    products = response.productDetails.toList()
      ..sort((a, b) => _order(a.id).compareTo(_order(b.id)));
    availability = SupportAvailability.ready;
    notifyListeners();
  }

  /// Start the purchase flow for [product] (a consumable tip).
  Future<void> buy(ProductDetails product) async {
    try {
      // Consumable: autoConsume (default true) lets Android re-purchase again.
      await _iap.buyConsumable(
        purchaseParam: PurchaseParam(productDetails: product),
      );
    } catch (_) {
      onError?.call('購入を開始できませんでした');
    }
  }

  Future<void> _onPurchaseUpdated(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      switch (purchase.status) {
        case PurchaseStatus.pending:
          purchasePending = true;
          notifyListeners();
        case PurchaseStatus.canceled:
          purchasePending = false;
          notifyListeners();
        case PurchaseStatus.error:
          purchasePending = false;
          notifyListeners();
          onError?.call('購入を完了できませんでした');
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          purchasePending = false;
          notifyListeners();
          onThanks?.call();
      }
      // Always finalize so the transaction never lingers in the queue
      // (Android consumes via buyConsumable; both platforms need this call).
      if (purchase.pendingCompletePurchase) {
        await _iap.completePurchase(purchase);
      }
    }
  }

  int _order(String id) => switch (id) {
    SupportProducts.small => 0,
    SupportProducts.medium => 1,
    SupportProducts.large => 2,
    _ => 99,
  };

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
