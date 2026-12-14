import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../core/models.dart';
import '../core/shop.dart';
import '../data/store.dart';
import 'l10n.dart';

final _num = NumberFormat('#,##0', 'en_US');

/// Paisa to "Rs 1,234".
String rs(num paisa) => 'Rs ${_num.format((paisa / 100).round())}';

/// Rupees typed by the user to paisa.
int toPaisa(String text) =>
    ((double.tryParse(text.replaceAll(',', '').trim()) ?? 0) * 100).round();

String qtyText(double q, Unit u) {
  if (u == Unit.kg && q < 1) return '${(q * 1000).round()} g';
  final s = q == q.roundToDouble()
      ? q.toInt().toString()
      : q.toStringAsFixed(2);
  return switch (u) {
    Unit.kg => '$s kg',
    Unit.litre => '$s L',
    _ => s,
  };
}

class AppState extends ChangeNotifier {
  final ShopStore? store;
  final Shop shop;
  Map<String, Object?> settings;

  AppState(this.store, this.shop, this.settings);

  /// In-memory state for tests and previews.
  factory AppState.memory() =>
      AppState(null, Shop(), {'shopName': 'Test', 'urdu': false});

  bool get urdu => (settings['urdu'] ?? true) as bool;
  String get shopName => (settings['shopName'] ?? '') as String;
  bool get isSetUp => shopName.isNotEmpty;
  L10n get t => L10n(urdu);

  Future<void> updateSettings(Map<String, Object?> change) async {
    settings = {...settings, ...change};
    notifyListeners();
    await store?.saveSettings(settings);
  }

  /// Runs a change to the shop and redraws the screens.
  T run<T>(T Function(Shop s) change) {
    final r = change(shop);
    notifyListeners();
    return r;
  }

  String productName(Product p) =>
      urdu && p.nameUr.isNotEmpty ? p.nameUr : p.nameEn;

  int get customersOwe => shop.customers.keys.fold(
    0,
    (a, id) => a + shop.customerBalance(id).clamp(0, 1 << 62),
  );

  int get youOwe => shop.distributors.keys.fold(
    0,
    (a, id) => a + shop.distributorBalance(id).clamp(0, 1 << 62),
  );
}
