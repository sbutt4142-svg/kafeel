import 'package:sembast/sembast.dart';

import '../core/models.dart';
import '../core/shop.dart';
import 'db_factory.dart';

const _stores = [
  'products',
  'distributors',
  'customers',
  'batches',
  'purchases',
  'sales',
  'payments',
  'expenses',
  'returns',
  'deals',
  'dealReceipts',
  'settings',
];

/// Loads the shop from the device and saves every change straight away.
class ShopStore {
  final Database db;
  ShopStore._(this.db);

  static Future<(ShopStore, Shop, Map<String, Object?>)> open() async {
    final db = await openShopDb();
    final store = ShopStore._(db);
    final shop = Shop(onSave: store._save);
    Future<List<Map<String, Object?>>> all(String name) async =>
        (await stringMapStoreFactory.store(name).find(db))
            .map((r) => Map<String, Object?>.from(r.value))
            .toList();
    for (final m in await all('products')) {
      final x = Product.fromMap(m);
      shop.products[x.id] = x;
    }
    for (final m in await all('distributors')) {
      final x = Distributor.fromMap(m);
      shop.distributors[x.id] = x;
    }
    for (final m in await all('customers')) {
      final x = Customer.fromMap(m);
      shop.customers[x.id] = x;
    }
    for (final m in await all('batches')) {
      final x = StockBatch.fromMap(m);
      shop.batches[x.id] = x;
    }
    for (final m in await all('purchases')) {
      final x = PurchaseBill.fromMap(m);
      shop.purchases[x.id] = x;
    }
    for (final m in await all('sales')) {
      final x = Sale.fromMap(m);
      shop.sales[x.id] = x;
    }
    for (final m in await all('payments')) {
      final x = Payment.fromMap(m);
      shop.payments[x.id] = x;
    }
    for (final m in await all('expenses')) {
      final x = Expense.fromMap(m);
      shop.expenses[x.id] = x;
    }
    for (final m in await all('returns')) {
      final x = ReturnRecord.fromMap(m);
      shop.returns[x.id] = x;
    }
    for (final m in await all('deals')) {
      final x = Deal.fromMap(m);
      shop.deals[x.id] = x;
    }
    for (final m in await all('dealReceipts')) {
      final x = DealReceipt.fromMap(m);
      shop.dealReceipts[x.id] = x;
    }
    final settings = await stringMapStoreFactory
        .store('settings')
        .record('shop')
        .get(db);
    return (store, shop, Map<String, Object?>.from(settings ?? {}));
  }

  void _save(String name, String id, Map<String, Object?>? data) {
    assert(_stores.contains(name));
    final rec = stringMapStoreFactory.store(name).record(id);
    if (data == null) {
      rec.delete(db);
    } else {
      rec.put(db, data);
    }
  }

  Future<void> saveSettings(Map<String, Object?> s) =>
      stringMapStoreFactory.store('settings').record('shop').put(db, s);
}
