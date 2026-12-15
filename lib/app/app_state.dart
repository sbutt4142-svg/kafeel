import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../core/models.dart';
import '../core/shop.dart';
import '../data/store.dart';
import '../market/cloud.dart';
import '../market/market.dart';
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

  late final Market market;

  AppState(this.store, this.shop, this.settings, {Cloud? cloud}) {
    final c = cloud ?? Cloud();
    c.restore((settings['market'] as Map?)?.cast<String, Object?>());
    c.onSession = (s) => updateSettings({'market': s});
    market = Market(c);
  }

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

  // ---------- owner and cashier PINs ----------

  /// Who is using the app now. Null while locked.
  String? userName;
  bool isOwner = true;

  static String hashPin(String pin) =>
      sha256.convert(utf8.encode('kafeel-pin:$pin')).toString();

  String? get ownerPinHash => settings['ownerPin'] as String?;
  bool get pinsOn => ownerPinHash != null;
  bool get locked => pinsOn && userName == null;

  /// Cashiers as {name, pin (hash)}.
  List<Map<String, String>> get cashiers => [
    for (final c in (settings['cashiers'] ?? const []) as List)
      Map<String, String>.from(c as Map),
  ];

  /// Unlocks with a PIN. Returns false if no one has that PIN.
  bool unlock(String pin) {
    final h = hashPin(pin);
    if (h == ownerPinHash) {
      userName = settings['ownerName'] as String? ?? 'Owner';
      isOwner = true;
    } else {
      final c = cashiers.where((c) => c['pin'] == h).firstOrNull;
      if (c == null) return false;
      userName = c['name'];
      isOwner = false;
    }
    notifyListeners();
    return true;
  }

  void lock() {
    if (!pinsOn) return;
    userName = null;
    isOwner = false;
    notifyListeners();
  }

  /// True if a PIN is already used by the owner or another cashier.
  bool pinTaken(String pin) {
    final h = hashPin(pin);
    return h == ownerPinHash || cashiers.any((c) => c['pin'] == h);
  }

  Future<void> setOwnerPin(String pin, String name) async {
    userName = name;
    isOwner = true;
    await updateSettings({'ownerPin': hashPin(pin), 'ownerName': name});
  }

  Future<void> addCashier(String name, String pin) => updateSettings({
    'cashiers': [
      ...cashiers,
      {'name': name, 'pin': hashPin(pin)},
    ],
  });

  Future<void> removeCashier(String name) => updateSettings({
    'cashiers': [
      for (final c in cashiers)
        if (c['name'] != name) c,
    ],
  });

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
