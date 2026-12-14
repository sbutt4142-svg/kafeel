import 'package:flutter_test/flutter_test.dart';
import 'package:kafeel/core/models.dart';
import 'package:kafeel/core/shop.dart';

void main() {
  late Shop shop;
  late Product tea;
  late Distributor ali;
  var now = DateTime(2026, 12, 14, 10);

  PurchaseBill bill(
    List<PurchaseLine> lines, {
    int paidNow = 0,
    DateTime? date,
  }) => PurchaseBill(
    id: newId(),
    distributorId: ali.id,
    date: date ?? now,
    lines: lines,
    paidNow: paidNow,
  );

  setUp(() {
    now = DateTime(2026, 12, 14, 10);
    shop = Shop(clock: () => now);
    ali = Distributor(id: 'd1', name: 'Ali Traders');
    shop.saveDistributor(ali);
    tea = Product(
      id: 'p1',
      nameEn: 'Tea 190g',
      barcode: '111',
      salePrice: 48000,
      distributorId: 'd1',
    );
    shop.saveProduct(tea);
  });

  test('FIFO: old stock is sold first at its own cost', () {
    shop.receiveDelivery(
      bill([
        PurchaseLine(productId: 'p1', qty: 10, unitPrice: 40000),
      ], date: DateTime(2026, 12, 1)),
    );
    final changed = shop.receiveDelivery(
      bill([PurchaseLine(productId: 'p1', qty: 20, unitPrice: 45000)]),
    );
    expect(changed, {'p1': 40000});

    tea.salePrice = 52000;
    final sale = shop.sell([SaleRequestLine(tea, 12)]);
    // 10 at Rs 400 + 2 at Rs 450
    expect(sale.cost, 10 * 40000 + 2 * 45000);
    expect(sale.total, 12 * 52000);
    expect(shop.stockOf('p1'), 18);
  });

  test('free units spread the paid cost over all units', () {
    shop.receiveDelivery(
      bill([
        PurchaseLine(productId: 'p1', qty: 12, freeQty: 1, unitPrice: 45000),
      ]),
    );
    expect(shop.stockOf('p1'), 13);
    final b = shop.batches.values.single;
    expect(b.unitCost, closeTo(12 * 45000 / 13, 0.001));
    // bill total (what is owed) ignores the free unit
    expect(shop.distributorBalance('d1'), 12 * 45000);
  });

  test('a free different product enters stock at zero cost', () {
    final biscuit = Product(
      id: 'p2',
      nameEn: 'Biscuits',
      barcode: '222',
      salePrice: 6000,
    );
    shop.saveProduct(biscuit);
    shop.receiveDelivery(
      bill([
        PurchaseLine(productId: 'p1', qty: 6, unitPrice: 45000),
        PurchaseLine(productId: 'p2', qty: 0, freeQty: 2, unitPrice: 0),
      ]),
    );
    expect(shop.stockOf('p2'), 2);
    final sale = shop.sell([SaleRequestLine(biscuit, 1)]);
    expect(sale.cost, 0);
  });

  test('selling with no stock is allowed and settled by the next delivery', () {
    tea.lastCost = 40000;
    final sale = shop.sell([SaleRequestLine(tea, 3)]);
    expect(sale.cost, 3 * 40000);
    expect(sale.lines.single.oversoldQty, 3);
    expect(shop.stockOf('p1'), -3);
    shop.receiveDelivery(
      bill([PurchaseLine(productId: 'p1', qty: 10, unitPrice: 40000)]),
    );
    expect(shop.stockOf('p1'), 7);
    expect(tea.oversold, 0);
  });

  test('cancelling a sale puts stock back', () {
    shop.receiveDelivery(
      bill([PurchaseLine(productId: 'p1', qty: 5, unitPrice: 40000)]),
    );
    final sale = shop.sell([SaleRequestLine(tea, 4)]);
    shop.cancelSale(sale.id);
    expect(shop.stockOf('p1'), 5);
    expect(shop.today().sales, 0);
  });

  test('customer khata: credit sales, payments and returns', () {
    final c = Customer(id: 'c1', name: 'Bilal', opening: 100000);
    shop.saveCustomer(c);
    shop.receiveDelivery(
      bill([PurchaseLine(productId: 'p1', qty: 10, unitPrice: 40000)]),
    );
    shop.sell([SaleRequestLine(tea, 2)], customerId: 'c1');
    expect(shop.customerBalance('c1'), 100000 + 96000);
    shop.addPayment(
      Payment(
        id: newId(),
        date: now,
        party: Party.customer,
        partyId: 'c1',
        amount: 50000,
      ),
    );
    shop.customerReturn(tea, 1, customerId: 'c1');
    expect(shop.customerBalance('c1'), 100000 + 96000 - 50000 - 48000);
  });

  test('distributor payments are matched to bills oldest first', () {
    final b1 = bill([
      PurchaseLine(productId: 'p1', qty: 10, unitPrice: 40000),
    ], date: DateTime(2026, 12, 1));
    final b2 = bill([
      PurchaseLine(productId: 'p1', qty: 10, unitPrice: 45000),
    ], paidNow: 100000);
    shop.receiveDelivery(b1);
    shop.receiveDelivery(b2);
    expect(shop.distributorBalance('d1'), 400000 + 450000 - 100000);

    final alloc = shop.suggestAllocation('d1', 500000);
    expect(alloc, {b1.id: 400000, b2.id: 100000});
    shop.addPayment(
      Payment(
        id: newId(),
        date: now,
        party: Party.distributor,
        partyId: 'd1',
        amount: 500000,
        allocations: alloc,
      ),
    );
    final st = shop.distributorBills('d1');
    expect(st[0].isPaid, true);
    expect(st[1].isPart, true);
    expect(st[1].due, 250000);
    expect(shop.distributorBalance('d1'), 250000);
  });

  test(
    'return to distributor removes newest stock and reduces what is owed',
    () {
      shop.receiveDelivery(
        bill([
          PurchaseLine(productId: 'p1', qty: 10, unitPrice: 40000),
        ], date: DateTime(2026, 12, 1)),
      );
      shop.receiveDelivery(
        bill([PurchaseLine(productId: 'p1', qty: 10, unitPrice: 45000)]),
      );
      final r = shop.distributorReturn(tea, 2, 'd1');
      expect(r.value, 90000);
      expect(shop.stockOf('p1'), 18);
      expect(shop.distributorBalance('d1'), 850000 - 90000);
    },
  );

  test('daily closing adds up cash, credit, expenses and profit', () {
    shop.saveCustomer(Customer(id: 'c1', name: 'Bilal'));
    shop.receiveDelivery(
      bill([
        PurchaseLine(productId: 'p1', qty: 10, unitPrice: 40000),
      ], paidNow: 200000),
    );
    shop.sell([SaleRequestLine(tea, 3)]);
    shop.sell([SaleRequestLine(tea, 1)], customerId: 'c1');
    shop.addExpense(
      Expense(id: newId(), date: now, category: 'electricity', amount: 30000),
    );
    final r = shop.today();
    expect(r.sales, 4 * 48000);
    expect(r.cashSales, 3 * 48000);
    expect(r.creditSales, 48000);
    expect(r.profit, 4 * 8000 - 30000);
    expect(r.cashInDrawer, 3 * 48000 - 200000 - 30000);
  });

  test('loose items get unique app barcodes', () {
    final a = shop.newLooseBarcode();
    shop.saveProduct(
      Product(id: 'p9', nameEn: 'Atta', barcode: a, loose: true, unit: Unit.kg),
    );
    expect(a, 'KF000001');
    expect(shop.newLooseBarcode(), 'KF000002');
  });

  test('a bill discount lowers total, profit and the khata', () {
    shop.saveCustomer(Customer(id: 'c1', name: 'Bilal'));
    shop.receiveDelivery(
      bill([PurchaseLine(productId: 'p1', qty: 10, unitPrice: 40000)]),
    );
    final sale = shop.sell(
      [SaleRequestLine(tea, 2)],
      customerId: 'c1',
      discount: 6000,
    );
    expect(sale.subtotal, 96000);
    expect(sale.total, 90000);
    expect(shop.customerBalance('c1'), 90000);
    final r = shop.today();
    expect(r.sales, 90000);
    expect(r.discounts, 6000);
    expect(r.profit, 90000 - 80000);
    // A discount can never be more than the bill.
    final s2 = shop.sell([SaleRequestLine(tea, 1)], discount: 999999);
    expect(s2.total, 0);
  });

  test('bill tax and discount change the amount owed and the unit cost', () {
    final b = PurchaseBill(
      id: 'pb1',
      distributorId: 'd1',
      date: now,
      lines: [PurchaseLine(productId: 'p1', qty: 10, unitPrice: 40000)],
      adjustments: const [
        BillAdjustment('Discount', -20000),
        BillAdjustment('WHT', 9500),
      ],
    );
    shop.receiveDelivery(b);
    expect(b.total, 400000 - 20000 + 9500);
    expect(shop.distributorBalance('d1'), 389500);
    expect(shop.batches.values.single.unitCost, closeTo(38950, 0.001));
    final sale = shop.sell([SaleRequestLine(tea, 1)]);
    expect(sale.cost, 38950);
    // The next delivery still suggests the list price from the company bill.
    expect(tea.lastCost, 40000);
  });

  test('expiry: parse dates and warn on batches expiring soon', () {
    expect(parseExpiry('03-2027'), DateTime(2027, 3, 31));
    expect(parseExpiry('15/01/27'), DateTime(2027, 1, 15));
    expect(parseExpiry('13-2027'), isNull);
    expect(parseExpiry('abc'), isNull);

    shop.receiveDelivery(
      bill([
        PurchaseLine(
          productId: 'p1',
          qty: 5,
          unitPrice: 40000,
          expiry: DateTime(2026, 12, 31),
        ),
      ]),
    );
    shop.receiveDelivery(
      bill([
        PurchaseLine(
          productId: 'p1',
          qty: 5,
          unitPrice: 40000,
          expiry: DateTime(2027, 6, 30),
        ),
      ]),
    );
    final soon = shop.expiringSoon();
    expect(soon.length, 1);
    expect(soon.first.expiry, DateTime(2026, 12, 31));

    shop.sell([SaleRequestLine(tea, 5)]);
    expect(shop.expiringSoon(), isEmpty);
  });

  test('percent tax and discount rows carry to the next delivery', () {
    shop.receiveDelivery(
      bill([
        PurchaseLine(productId: 'p1', qty: 10, unitPrice: 40000),
      ], date: DateTime(2026, 12, 1)),
    );
    expect(shop.usualAdjustments('d1'), isEmpty);
    shop.receiveDelivery(
      PurchaseBill(
        id: newId(),
        distributorId: 'd1',
        date: DateTime(2026, 12, 5),
        lines: [PurchaseLine(productId: 'p1', qty: 10, unitPrice: 40000)],
        adjustments: const [
          BillAdjustment('WHT 0.5%', 2000, percent: 0.5),
          BillAdjustment('Damage claim', -5000),
        ],
      ),
    );
    final usual = shop.usualAdjustments('d1');
    expect(usual.length, 1);
    expect(usual.first.label, 'WHT 0.5%');
    expect(usual.first.forTotal(1000000).amount, 5000);
    expect(
      const BillAdjustment('Disc 2%', -1, percent: 2).forTotal(100000).amount,
      -2000,
    );
  });

  test('company deals: shelf rent and target bonus, received vs pending', () {
    now = DateTime(2027, 3, 10);
    final rent = Deal(
      id: 'r1',
      distributorId: 'd1',
      kind: 'shelf_rent',
      amount: 300000,
      start: DateTime(2027, 1),
    );
    shop.saveDeal(rent);
    expect(shop.dealMonths(rent).length, 3); // Jan, Feb, Mar
    expect(shop.dealEarned(rent), 900000);

    shop.addDealReceipt(
      DealReceipt(
        id: 'x1',
        dealId: 'r1',
        date: DateTime(2027, 2, 2),
        amount: 300000,
      ),
    );
    shop.addDealReceipt(
      DealReceipt(
        id: 'x2',
        dealId: 'r1',
        date: DateTime(2027, 3, 2),
        amount: 300000,
        how: 'bill',
      ),
    );
    expect(shop.dealPending(rent), 300000);
    expect(shop.companiesOwe(), 300000);

    // Target: Rs 5,000 bonus when purchases in a month reach Rs 10,000.
    final tgt = Deal(
      id: 't1',
      distributorId: 'd1',
      kind: 'target',
      amount: 500000,
      target: 1000000,
      start: DateTime(2027, 2),
    );
    shop.saveDeal(tgt);
    shop.receiveDelivery(
      bill([
        PurchaseLine(productId: 'p1', qty: 30, unitPrice: 40000),
      ], date: DateTime(2027, 2, 15)),
    );
    shop.receiveDelivery(
      bill([
        PurchaseLine(productId: 'p1', qty: 5, unitPrice: 40000),
      ], date: DateTime(2027, 3, 3)),
    );
    final months = shop.dealMonths(tgt);
    expect(months.first.purchases, 200000); // March, not met yet
    expect(months.first.earned, 0);
    expect(months.last.earned, 500000); // February met
    expect(shop.dealPending(tgt), 500000);

    // Bill-adjusted receipt lowers what the shop owes the distributor.
    expect(shop.distributorBalance('d1'), 1400000 - 300000);
    // Cash receipt counts as income and cash in drawer.
    final r = shop.report(DateTime(2027, 2), DateTime(2027, 3));
    expect(r.dealIncome, 300000);
    expect(r.dealCash, 300000);
  });

  test('loose items: price per kg, bill by weight', () {
    final rice = Product(
      id: 'p2',
      nameEn: 'Rice',
      barcode: 'KF000001',
      salePrice: 40000, // Rs 400 per kg
      unit: Unit.kg,
    );
    shop.saveProduct(rice);
    final sale = shop.sell([
      SaleRequestLine(rice, 0.2),
      SaleRequestLine(rice, 0.5),
      SaleRequestLine(rice, 100 * 100 / rice.salePrice), // "Rs 100 worth"
    ]);
    expect(sale.lines.map((l) => l.total).toList(), [8000, 20000, 10000]);
    expect(sale.total, 38000);
  });
}
