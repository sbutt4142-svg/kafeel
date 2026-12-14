import 'models.dart';

/// Called for every record that changes, so storage can save it.
/// [data] is null when the record is deleted.
typedef SaveFn = void Function(
  String store,
  String id,
  Map<String, Object?>? data,
);

class SaleRequestLine {
  final Product product;
  final double qty;
  SaleRequestLine(this.product, this.qty);
}

class DistributorBillStatus {
  final PurchaseBill bill;
  final int paid;
  DistributorBillStatus(this.bill, this.paid);
  int get due => bill.total - paid;
  bool get isPaid => due <= 0;
  bool get isPart => paid > 0 && due > 0;
}

/// One month of a deal: what the company owes for it.
class DealMonth {
  final DateTime month;
  final int earned;
  final int purchases; // target deals: purchases from the company that month
  DealMonth(this.month, this.earned, this.purchases);
}

class DayReport {
  int sales = 0;
  int dealIncome = 0;
  int dealCash = 0;
  int cashSales = 0;
  int creditSales = 0;
  int cost = 0;
  int returnsValue = 0;
  int returnsCost = 0;
  int discounts = 0;
  final Map<String, int> salesBy = {};
  int receivedFromCustomers = 0;
  int paidToDistributors = 0;
  int expenses = 0;
  int cashRefunds = 0;
  int billCount = 0;

  int get netSales => sales - returnsValue;
  int get profit =>
      sales - cost - (returnsValue - returnsCost) - expenses + dealIncome;
  int get cashInDrawer =>
      cashSales +
      receivedFromCustomers +
      dealCash -
      paidToDistributors -
      expenses -
      cashRefunds;
}

/// All of one shop's records plus the business rules (FIFO, khata, reports).
/// Pure Dart: no Flutter, no storage, so it is easy to test.
class Shop {
  final Map<String, Product> products = {};
  final Map<String, Distributor> distributors = {};
  final Map<String, Customer> customers = {};
  final Map<String, StockBatch> batches = {};
  final Map<String, PurchaseBill> purchases = {};
  final Map<String, Sale> sales = {};
  final Map<String, Payment> payments = {};
  final Map<String, Expense> expenses = {};
  final Map<String, ReturnRecord> returns = {};
  final Map<String, Deal> deals = {};
  final Map<String, DealReceipt> dealReceipts = {};

  SaveFn onSave;
  DateTime Function() clock;

  Shop({SaveFn? onSave, DateTime Function()? clock})
    : onSave = onSave ?? ((_, _, _) {}),
      clock = clock ?? DateTime.now;

  // ---------- simple saves ----------

  void saveProduct(Product p) {
    products[p.id] = p;
    onSave('products', p.id, p.toMap());
  }

  void saveDistributor(Distributor d) {
    distributors[d.id] = d;
    onSave('distributors', d.id, d.toMap());
  }

  void saveCustomer(Customer c) {
    customers[c.id] = c;
    onSave('customers', c.id, c.toMap());
  }

  void addExpense(Expense e) {
    expenses[e.id] = e;
    onSave('expenses', e.id, e.toMap());
  }

  void _saveBatch(StockBatch b) {
    batches[b.id] = b;
    onSave('batches', b.id, b.toMap());
  }

  // ---------- lookups ----------

  Product? productByBarcode(String code) {
    final c = code.trim();
    for (final p in products.values) {
      if (p.barcode == c) return p;
    }
    return null;
  }

  List<Product> search(String text) {
    final q = text.trim().toLowerCase();
    final list =
        products.values
            .where(
              (p) =>
                  q.isEmpty ||
                  p.nameEn.toLowerCase().contains(q) ||
                  p.nameUr.contains(q) ||
                  p.barcode.contains(q),
            )
            .toList()
          ..sort((a, b) => a.nameEn.compareTo(b.nameEn));
    return list;
  }

  List<StockBatch> _batchesOf(String productId) =>
      batches.values
          .where((b) => b.productId == productId && b.qtyLeft > 1e-9)
          .toList()
        ..sort((a, b) {
          final c = a.date.compareTo(b.date);
          return c != 0 ? c : a.id.compareTo(b.id);
        });

  double stockOf(String productId) {
    final p = products[productId];
    final onHand = _batchesOf(productId).fold(0.0, (a, b) => a + b.qtyLeft);
    return onHand - (p?.oversold ?? 0);
  }

  /// Stock on the shelf that expires within [days] days (or already has),
  /// soonest first.
  List<StockBatch> expiringSoon({int days = 30}) {
    final limit = clock().add(Duration(days: days));
    return batches.values
        .where(
          (b) =>
              b.expiry != null && b.qtyLeft > 1e-9 && !b.expiry!.isAfter(limit),
        )
        .toList()
      ..sort((a, b) => a.expiry!.compareTo(b.expiry!));
  }

  /// Stock value at purchase cost (FIFO batches still on the shelf).
  int stockValue() =>
      batches.values.fold(0.0, (a, b) => a + b.qtyLeft * b.unitCost).round();

  List<Product> lowStock() => products.values
      .where((p) => p.lowStock > 0 && stockOf(p.id) <= p.lowStock)
      .toList();

  /// A loose item gets its own barcode: "KF" + 6 digits, unique in this shop.
  String newLooseBarcode() {
    var n = products.values.where((p) => p.loose).length + 1;
    while (true) {
      final code = 'KF${n.toString().padLeft(6, '0')}';
      if (productByBarcode(code) == null) return code;
      n++;
    }
  }

  // ---------- deliveries (purchases) ----------

  /// Records a delivery: one stock batch per line. Free units join the batch
  /// and the paid amount is spread over all units.
  /// Returns products whose purchase price changed (old price per product id).
  Map<String, int> receiveDelivery(PurchaseBill bill) {
    purchases[bill.id] = bill;
    onSave('purchases', bill.id, bill.toMap());
    final changed = <String, int>{};
    for (final line in bill.lines) {
      final p = products[line.productId];
      if (p == null) continue;
      var units = line.qty + line.freeQty;
      if (units <= 0) continue;
      final unitCost = line.qty * line.unitPrice * bill.costFactor / units;
      // Units sold earlier with no stock in the app come out of this batch.
      if (p.oversold > 0) {
        final settle = p.oversold < units ? p.oversold : units;
        p.oversold -= settle;
        units -= settle;
      }
      if (units > 0) {
        _saveBatch(
          StockBatch(
            id: newId(),
            productId: p.id,
            date: bill.date,
            purchaseBillId: bill.id,
            qtyIn: units,
            qtyLeft: units,
            unitCost: unitCost,
            expiry: line.expiry,
          ),
        );
      }
      if (line.qty > 0 && line.unitPrice > 0) {
        if (p.lastCost != 0 && p.lastCost != line.unitPrice) {
          changed[p.id] = p.lastCost;
        }
        p.lastCost = line.unitPrice;
      }
      saveProduct(p);
    }
    return changed;
  }

  // ---------- sales ----------

  /// Takes stock oldest batch first and records the sale. Selling more than
  /// the app thinks is on hand is allowed; the extra uses the last purchase
  /// price and is flagged so the missing delivery can be entered.
  Sale sell(
    List<SaleRequestLine> request, {
    String? customerId,
    int discount = 0,
    String soldBy = '',
  }) {
    final lines = <SaleLine>[];
    for (final r in request) {
      final p = r.product;
      var need = r.qty;
      var cost = 0.0;
      final used = <BatchUse>[];
      for (final b in _batchesOf(p.id)) {
        if (need <= 1e-9) break;
        final take = b.qtyLeft < need ? b.qtyLeft : need;
        b.qtyLeft -= take;
        need -= take;
        cost += take * b.unitCost;
        used.add(BatchUse(b.id, take));
        _saveBatch(b);
      }
      var over = 0.0;
      if (need > 1e-9) {
        over = need;
        cost += need * p.lastCost;
        p.oversold += need;
        saveProduct(p);
      }
      lines.add(
        SaleLine(
          productId: p.id,
          qty: r.qty,
          unitPrice: p.salePrice,
          cost: cost.round(),
          used: used,
          oversoldQty: over,
        ),
      );
    }
    final subtotal = lines.fold(0, (a, l) => a + l.total);
    final sale = Sale(
      id: newId(),
      date: clock(),
      lines: lines,
      customerId: customerId,
      discount: discount.clamp(0, subtotal),
      soldBy: soldBy,
    );
    sales[sale.id] = sale;
    onSave('sales', sale.id, sale.toMap());
    return sale;
  }

  /// Cancels a sale and puts its stock back. The sale stays in history.
  void cancelSale(String saleId) {
    final s = sales[saleId];
    if (s == null || s.cancelled) return;
    for (final l in s.lines) {
      for (final u in l.used) {
        final b = batches[u.batchId];
        if (b != null) {
          b.qtyLeft += u.qty;
          _saveBatch(b);
        }
      }
      if (l.oversoldQty > 0) {
        final p = products[l.productId];
        if (p != null) {
          p.oversold = (p.oversold - l.oversoldQty).clamp(0, double.infinity);
          saveProduct(p);
        }
      }
    }
    s.cancelled = true;
    onSave('sales', s.id, s.toMap());
  }

  Sale? lastSale() {
    final list = sales.values.where((s) => !s.cancelled).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    return list.isEmpty ? null : list.last;
  }

  // ---------- returns ----------

  /// Customer brings an item back: stock returns at its average sold cost.
  ReturnRecord customerReturn(Product p, double qty, {String? customerId}) {
    final cost = (p.lastCost * qty).round();
    _saveBatch(
      StockBatch(
        id: newId(),
        productId: p.id,
        date: clock(),
        qtyIn: qty,
        qtyLeft: qty,
        unitCost: p.lastCost.toDouble(),
      ),
    );
    final r = ReturnRecord(
      id: newId(),
      date: clock(),
      party: Party.customer,
      partyId: customerId,
      productId: p.id,
      qty: qty,
      value: (p.salePrice * qty).round(),
      cost: cost,
    );
    returns[r.id] = r;
    onSave('returns', r.id, r.toMap());
    return r;
  }

  /// Shop sends goods back to a distributor: taken from the newest batches.
  ReturnRecord distributorReturn(Product p, double qty, String distributorId) {
    final list = _batchesOf(p.id).reversed;
    var need = qty;
    var cost = 0.0;
    for (final b in list) {
      if (need <= 1e-9) break;
      final take = b.qtyLeft < need ? b.qtyLeft : need;
      b.qtyLeft -= take;
      need -= take;
      cost += take * b.unitCost;
      _saveBatch(b);
    }
    if (need > 1e-9) cost += need * p.lastCost;
    final r = ReturnRecord(
      id: newId(),
      date: clock(),
      party: Party.distributor,
      partyId: distributorId,
      productId: p.id,
      qty: qty,
      value: cost.round(),
      cost: cost.round(),
    );
    returns[r.id] = r;
    onSave('returns', r.id, r.toMap());
    return r;
  }

  // ---------- khata ----------

  int customerBalance(String customerId) {
    final c = customers[customerId];
    var bal = c?.opening ?? 0;
    for (final s in sales.values) {
      if (!s.cancelled && s.customerId == customerId) bal += s.total;
    }
    for (final p in payments.values) {
      if (p.party == Party.customer && p.partyId == customerId) bal -= p.amount;
    }
    for (final r in returns.values) {
      if (r.party == Party.customer && r.partyId == customerId) bal -= r.value;
    }
    return bal;
  }

  int distributorBalance(String distributorId) {
    final d = distributors[distributorId];
    var bal = d?.opening ?? 0;
    for (final b in purchases.values) {
      if (b.distributorId == distributorId) bal += b.total - b.paidNow;
    }
    for (final p in payments.values) {
      if (p.party == Party.distributor && p.partyId == distributorId) {
        bal -= p.amount;
      }
    }
    for (final r in returns.values) {
      if (r.party == Party.distributor && r.partyId == distributorId) {
        bal -= r.value;
      }
    }
    for (final x in dealReceipts.values) {
      if (x.how == 'bill' && deals[x.dealId]?.distributorId == distributorId) {
        bal -= x.amount;
      }
    }
    return bal;
  }

  List<DistributorBillStatus> distributorBills(String distributorId) {
    final paid = <String, int>{};
    for (final p in payments.values) {
      if (p.party != Party.distributor || p.partyId != distributorId) continue;
      p.allocations.forEach((k, v) => paid[k] = (paid[k] ?? 0) + v);
    }
    final list =
        purchases.values
            .where((b) => b.distributorId == distributorId)
            .map((b) => DistributorBillStatus(b, b.paidNow + (paid[b.id] ?? 0)))
            .toList()
          ..sort((a, b) => a.bill.date.compareTo(b.bill.date));
    return list;
  }

  /// Default split of a distributor payment: oldest unpaid bills first.
  Map<String, int> suggestAllocation(String distributorId, int amount) {
    final out = <String, int>{};
    var left = amount;
    for (final s in distributorBills(distributorId)) {
      if (left <= 0) break;
      if (s.due <= 0) continue;
      final take = s.due < left ? s.due : left;
      out[s.bill.id] = take;
      left -= take;
    }
    return out;
  }

  void addPayment(Payment p) {
    payments[p.id] = p;
    onSave('payments', p.id, p.toMap());
  }

  /// The percent tax and discount rows from the last bill of a distributor,
  /// so the next delivery starts with them (e.g. WHT 0.5%).
  List<BillAdjustment> usualAdjustments(String distributorId) {
    PurchaseBill? last;
    for (final b in purchases.values) {
      if (b.distributorId != distributorId) continue;
      if (last == null || b.date.isAfter(last.date)) last = b;
    }
    return [
      for (final a in last?.adjustments ?? const <BillAdjustment>[])
        if (a.percent > 0) a,
    ];
  }

  // ---------- company deals ----------

  void saveDeal(Deal d) {
    deals[d.id] = d;
    onSave('deals', d.id, d.toMap());
  }

  void deleteDeal(String id) {
    deals.remove(id);
    onSave('deals', id, null);
    for (final x in dealReceipts.values.where((x) => x.dealId == id).toList()) {
      dealReceipts.remove(x.id);
      onSave('dealReceipts', x.id, null);
    }
  }

  void addDealReceipt(DealReceipt r) {
    dealReceipts[r.id] = r;
    onSave('dealReceipts', r.id, r.toMap());
  }

  /// Total of purchase bills from a distributor in one calendar month.
  int monthPurchases(String distributorId, DateTime month) {
    final from = DateTime(month.year, month.month);
    final to = DateTime(month.year, month.month + 1);
    return purchases.values
        .where(
          (b) =>
              b.distributorId == distributorId &&
              !b.date.isBefore(from) &&
              b.date.isBefore(to),
        )
        .fold(0, (a, b) => a + b.total);
  }

  /// Every month of a deal up to this month, newest first. Fixed deals earn
  /// their amount each month; a target deal earns only when that month's
  /// purchases reach the target.
  List<DealMonth> dealMonths(Deal d) {
    final n = clock();
    var last = DateTime(n.year, n.month);
    final end = d.end;
    if (end != null && DateTime(end.year, end.month).isBefore(last)) {
      last = DateTime(end.year, end.month);
    }
    final out = <DealMonth>[];
    var m = DateTime(d.start.year, d.start.month);
    while (!m.isAfter(last)) {
      final bought = monthPurchases(d.distributorId, m);
      final earned = !d.isTarget || bought >= d.target ? d.amount : 0;
      out.add(DealMonth(m, earned, bought));
      m = DateTime(m.year, m.month + 1);
    }
    return out.reversed.toList();
  }

  int dealEarned(Deal d) => dealMonths(d).fold(0, (a, m) => a + m.earned);

  int dealReceived(Deal d) => dealReceipts.values
      .where((x) => x.dealId == d.id)
      .fold(0, (a, x) => a + x.amount);

  int dealPending(Deal d) => dealEarned(d) - dealReceived(d);

  /// What companies still owe the shop across all deals.
  int companiesOwe() => deals.values.fold(0, (a, d) {
    final p = dealPending(d);
    return p > 0 ? a + p : a;
  });

  // ---------- reports ----------

  DayReport report(DateTime from, DateTime to) {
    bool inRange(DateTime d) => !d.isBefore(from) && d.isBefore(to);
    final r = DayReport();
    for (final s in sales.values) {
      if (s.cancelled || !inRange(s.date)) continue;
      r.billCount++;
      r.sales += s.total;
      r.discounts += s.discount;
      if (s.soldBy.isNotEmpty) {
        r.salesBy[s.soldBy] = (r.salesBy[s.soldBy] ?? 0) + s.total;
      }
      r.cost += s.cost;
      if (s.onCredit) {
        r.creditSales += s.total;
      } else {
        r.cashSales += s.total;
      }
    }
    for (final p in payments.values) {
      if (!inRange(p.date)) continue;
      if (p.party == Party.customer) {
        r.receivedFromCustomers += p.amount;
      } else {
        r.paidToDistributors += p.amount;
      }
    }
    for (final b in purchases.values) {
      if (inRange(b.date)) r.paidToDistributors += b.paidNow;
    }
    for (final e in expenses.values) {
      if (inRange(e.date)) r.expenses += e.amount;
    }
    for (final x in dealReceipts.values) {
      if (!inRange(x.date)) continue;
      r.dealIncome += x.amount;
      if (x.how == 'cash') r.dealCash += x.amount;
    }
    for (final x in returns.values) {
      if (x.party != Party.customer || !inRange(x.date)) continue;
      r.returnsValue += x.value;
      r.returnsCost += x.cost;
      if (x.partyId == null) r.cashRefunds += x.value;
    }
    return r;
  }

  DayReport today() {
    final n = clock();
    final start = DateTime(n.year, n.month, n.day);
    return report(start, start.add(const Duration(days: 1)));
  }
}
