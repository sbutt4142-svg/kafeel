// Plain data records for KAFEEL. Money is stored in paisa (1 rupee = 100)
// as doubles only where cost is spread (free qty); totals are rounded ints.

String newId() => '${DateTime.now().microsecondsSinceEpoch}${_seq++}';
int _seq = 0;

class Distributor {
  final String id;
  String name;
  String company;
  String phone;
  int opening; // paisa the shop already owed when it started using KAFEEL

  Distributor({
    required this.id,
    required this.name,
    this.company = '',
    this.phone = '',
    this.opening = 0,
  });

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'company': company,
    'phone': phone,
    'opening': opening,
  };

  factory Distributor.fromMap(Map<String, Object?> m) => Distributor(
    id: m['id'] as String,
    name: m['name'] as String,
    company: (m['company'] ?? '') as String,
    phone: (m['phone'] ?? '') as String,
    opening: (m['opening'] ?? 0) as int,
  );
}

class Customer {
  final String id;
  String name;
  String phone;
  String address;
  String cnic; // 13 digits, stored as 12345-1234567-1
  String cnicPhoto; // JPEG, base64
  int opening; // paisa the customer already owed
  int? creditLimit;

  Customer({
    required this.id,
    required this.name,
    this.phone = '',
    this.address = '',
    this.cnic = '',
    this.cnicPhoto = '',
    this.opening = 0,
    this.creditLimit,
  });

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'phone': phone,
    'address': address,
    'cnic': cnic,
    'cnicPhoto': cnicPhoto,
    'opening': opening,
    'creditLimit': creditLimit,
  };

  factory Customer.fromMap(Map<String, Object?> m) => Customer(
    id: m['id'] as String,
    name: m['name'] as String,
    phone: (m['phone'] ?? '') as String,
    address: (m['address'] ?? '') as String,
    cnic: (m['cnic'] ?? '') as String,
    cnicPhoto: (m['cnicPhoto'] ?? '') as String,
    opening: (m['opening'] ?? 0) as int,
    creditLimit: m['creditLimit'] as int?,
  );
}

/// Formats 13 digits as 12345-1234567-1, or returns null if not 13 digits.
String? formatCnic(String input) {
  final d = input.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.length != 13) return null;
  return '${d.substring(0, 5)}-${d.substring(5, 12)}-${d.substring(12)}';
}

enum Unit { piece, kg, litre, pack }

class Product {
  final String id;
  String nameEn;
  String nameUr;
  String barcode;
  String? distributorId;
  Unit unit;
  int salePrice; // paisa per unit
  int lastCost; // paisa per unit, last purchase price
  double lowStock;
  bool loose; // sold by weight, uses an app-made barcode
  bool notForSale; // promotional gift kept in inventory only
  double oversold; // units sold while the app showed no stock

  Product({
    required this.id,
    required this.nameEn,
    this.nameUr = '',
    required this.barcode,
    this.distributorId,
    this.unit = Unit.piece,
    this.salePrice = 0,
    this.lastCost = 0,
    this.lowStock = 0,
    this.loose = false,
    this.notForSale = false,
    this.oversold = 0,
  });

  Map<String, Object?> toMap() => {
    'id': id,
    'nameEn': nameEn,
    'nameUr': nameUr,
    'barcode': barcode,
    'distributorId': distributorId,
    'unit': unit.name,
    'salePrice': salePrice,
    'lastCost': lastCost,
    'lowStock': lowStock,
    'loose': loose,
    'notForSale': notForSale,
    'oversold': oversold,
  };

  factory Product.fromMap(Map<String, Object?> m) => Product(
    id: m['id'] as String,
    nameEn: m['nameEn'] as String,
    nameUr: (m['nameUr'] ?? '') as String,
    barcode: m['barcode'] as String,
    distributorId: m['distributorId'] as String?,
    unit: Unit.values.byName((m['unit'] ?? 'piece') as String),
    salePrice: (m['salePrice'] ?? 0) as int,
    lastCost: (m['lastCost'] ?? 0) as int,
    lowStock: ((m['lowStock'] ?? 0) as num).toDouble(),
    loose: (m['loose'] ?? false) as bool,
    notForSale: (m['notForSale'] ?? false) as bool,
    oversold: ((m['oversold'] ?? 0) as num).toDouble(),
  );
}

/// One delivery line's worth of stock. Sales use the oldest batch first.
class StockBatch {
  final String id;
  final String productId;
  final DateTime date;
  final String? purchaseBillId;
  final double qtyIn;
  double qtyLeft;
  final double unitCost; // paisa, free units spread into this
  final DateTime? expiry;

  StockBatch({
    required this.id,
    required this.productId,
    required this.date,
    this.purchaseBillId,
    required this.qtyIn,
    required this.qtyLeft,
    required this.unitCost,
    this.expiry,
  });

  Map<String, Object?> toMap() => {
    'id': id,
    'productId': productId,
    'date': date.toIso8601String(),
    'purchaseBillId': purchaseBillId,
    'qtyIn': qtyIn,
    'qtyLeft': qtyLeft,
    'unitCost': unitCost,
    'expiry': expiry?.toIso8601String(),
  };

  factory StockBatch.fromMap(Map<String, Object?> m) => StockBatch(
    id: m['id'] as String,
    productId: m['productId'] as String,
    date: DateTime.parse(m['date'] as String),
    purchaseBillId: m['purchaseBillId'] as String?,
    qtyIn: (m['qtyIn'] as num).toDouble(),
    qtyLeft: (m['qtyLeft'] as num).toDouble(),
    unitCost: (m['unitCost'] as num).toDouble(),
    expiry: m['expiry'] == null ? null : DateTime.parse(m['expiry'] as String),
  );
}

class PurchaseLine {
  final String productId;
  final double qty; // paid units
  final double freeQty;
  final int unitPrice; // paisa per paid unit
  final DateTime? expiry;

  PurchaseLine({
    required this.productId,
    required this.qty,
    this.freeQty = 0,
    required this.unitPrice,
    this.expiry,
  });

  int get total => (qty * unitPrice).round();

  Map<String, Object?> toMap() => {
    'productId': productId,
    'qty': qty,
    'freeQty': freeQty,
    'unitPrice': unitPrice,
    'expiry': expiry?.toIso8601String(),
  };

  factory PurchaseLine.fromMap(Map<String, Object?> m) => PurchaseLine(
    productId: m['productId'] as String,
    qty: (m['qty'] as num).toDouble(),
    freeQty: ((m['freeQty'] ?? 0) as num).toDouble(),
    unitPrice: m['unitPrice'] as int,
    expiry: m['expiry'] == null ? null : DateTime.parse(m['expiry'] as String),
  );
}

/// Reads an expiry typed as MM-YYYY, MM/YY or DD-MM-YYYY. A month alone
/// means the last day of that month. Returns null if it can't be read.
DateTime? parseExpiry(String text) {
  final parts = text
      .trim()
      .split(RegExp(r'[-/. ]+'))
      .where((x) => x.isNotEmpty)
      .map(int.tryParse)
      .toList();
  if (parts.isEmpty || parts.contains(null)) return null;
  int year(int y) => y < 100 ? 2000 + y : y;
  if (parts.length == 2) {
    final m = parts[0]!, y = year(parts[1]!);
    if (m < 1 || m > 12) return null;
    return DateTime(y, m + 1, 0); // last day of month
  }
  if (parts.length == 3) {
    final d = parts[0]!, m = parts[1]!, y = year(parts[2]!);
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    return DateTime(y, m, d);
  }
  return null;
}

/// A tax added to, or a discount taken off, a whole distributor bill.
class BillAdjustment {
  final String label; // e.g. "WHT", "Discount"
  final int amount; // paisa: positive for tax, negative for discount
  /// Percent of the product total, or 0 for a fixed Rs amount. Percent rows
  /// are offered again on the next delivery from the same distributor.
  final double percent;
  const BillAdjustment(this.label, this.amount, {this.percent = 0});

  bool get isTax => amount >= 0;

  /// The same row worked out again for a new product total.
  BillAdjustment forTotal(int linesTotal) => percent == 0
      ? this
      : BillAdjustment(
          label,
          (isTax ? 1 : -1) * (linesTotal * percent / 100).round(),
          percent: percent,
        );

  Map<String, Object?> toMap() => {
    'label': label,
    'amount': amount,
    'percent': percent,
  };
  factory BillAdjustment.fromMap(Map<String, Object?> m) => BillAdjustment(
    m['label'] as String,
    m['amount'] as int,
    percent: ((m['percent'] ?? 0) as num).toDouble(),
  );
}

class PurchaseBill {
  final String id;
  final String distributorId;
  final String billNo;
  final DateTime date;
  final List<PurchaseLine> lines;
  final List<BillAdjustment> adjustments;
  final int paidNow;

  PurchaseBill({
    required this.id,
    required this.distributorId,
    this.billNo = '',
    required this.date,
    required this.lines,
    this.adjustments = const [],
    this.paidNow = 0,
  });

  int get linesTotal => lines.fold(0, (a, l) => a + l.total);
  int get total => linesTotal + adjustments.fold(0, (a, x) => a + x.amount);

  /// How much each line's cost moves once tax and discount are spread over
  /// the bill in proportion to line value.
  double get costFactor => linesTotal == 0 ? 1 : total / linesTotal;

  Map<String, Object?> toMap() => {
    'id': id,
    'distributorId': distributorId,
    'billNo': billNo,
    'date': date.toIso8601String(),
    'lines': lines.map((l) => l.toMap()).toList(),
    'adjustments': adjustments.map((a) => a.toMap()).toList(),
    'paidNow': paidNow,
  };

  factory PurchaseBill.fromMap(Map<String, Object?> m) => PurchaseBill(
    id: m['id'] as String,
    distributorId: m['distributorId'] as String,
    billNo: (m['billNo'] ?? '') as String,
    date: DateTime.parse(m['date'] as String),
    lines: (m['lines'] as List)
        .map((e) => PurchaseLine.fromMap((e as Map).cast<String, Object?>()))
        .toList(),
    adjustments: ((m['adjustments'] ?? const []) as List)
        .map((e) => BillAdjustment.fromMap((e as Map).cast<String, Object?>()))
        .toList(),
    paidNow: (m['paidNow'] ?? 0) as int,
  );
}

/// Which batches a sale line used, so a cancellation can put stock back.
class BatchUse {
  final String batchId;
  final double qty;
  BatchUse(this.batchId, this.qty);
  Map<String, Object?> toMap() => {'batchId': batchId, 'qty': qty};
  factory BatchUse.fromMap(Map<String, Object?> m) =>
      BatchUse(m['batchId'] as String, (m['qty'] as num).toDouble());
}

class SaleLine {
  final String productId;
  final double qty;
  final int unitPrice; // paisa
  final int cost; // FIFO cost of the whole line, paisa
  final List<BatchUse> used;
  final double oversoldQty;

  SaleLine({
    required this.productId,
    required this.qty,
    required this.unitPrice,
    required this.cost,
    this.used = const [],
    this.oversoldQty = 0,
  });

  int get total => (qty * unitPrice).round();

  Map<String, Object?> toMap() => {
    'productId': productId,
    'qty': qty,
    'unitPrice': unitPrice,
    'cost': cost,
    'used': used.map((u) => u.toMap()).toList(),
    'oversoldQty': oversoldQty,
  };

  factory SaleLine.fromMap(Map<String, Object?> m) => SaleLine(
    productId: m['productId'] as String,
    qty: (m['qty'] as num).toDouble(),
    unitPrice: m['unitPrice'] as int,
    cost: m['cost'] as int,
    used: ((m['used'] ?? const []) as List)
        .map((e) => BatchUse.fromMap((e as Map).cast<String, Object?>()))
        .toList(),
    oversoldQty: ((m['oversoldQty'] ?? 0) as num).toDouble(),
  );
}

class Sale {
  final String id;
  final DateTime date;
  final List<SaleLine> lines;
  final String? customerId; // set when sold on credit
  final int discount; // paisa off the whole bill
  final String soldBy; // owner or cashier name, empty if PINs are off
  bool cancelled;

  Sale({
    required this.id,
    required this.date,
    required this.lines,
    this.customerId,
    this.discount = 0,
    this.soldBy = '',
    this.cancelled = false,
  });

  bool get onCredit => customerId != null;
  int get subtotal => lines.fold(0, (a, l) => a + l.total);
  int get total => subtotal - discount;
  int get cost => lines.fold(0, (a, l) => a + l.cost);

  Map<String, Object?> toMap() => {
    'id': id,
    'date': date.toIso8601String(),
    'lines': lines.map((l) => l.toMap()).toList(),
    'customerId': customerId,
    'discount': discount,
    'soldBy': soldBy,
    'cancelled': cancelled,
  };

  factory Sale.fromMap(Map<String, Object?> m) => Sale(
    id: m['id'] as String,
    date: DateTime.parse(m['date'] as String),
    lines: (m['lines'] as List)
        .map((e) => SaleLine.fromMap((e as Map).cast<String, Object?>()))
        .toList(),
    customerId: m['customerId'] as String?,
    discount: (m['discount'] ?? 0) as int,
    soldBy: (m['soldBy'] ?? '') as String,
    cancelled: (m['cancelled'] ?? false) as bool,
  );
}

enum Party { customer, distributor }

class Payment {
  final String id;
  final DateTime date;
  final Party party;
  final String partyId;
  final int amount; // paisa
  final String method; // cash, bank, jazzcash, easypaisa
  /// Distributor payments only: purchase bill id -> paisa paid toward it.
  final Map<String, int> allocations;

  Payment({
    required this.id,
    required this.date,
    required this.party,
    required this.partyId,
    required this.amount,
    this.method = 'cash',
    this.allocations = const {},
  });

  Map<String, Object?> toMap() => {
    'id': id,
    'date': date.toIso8601String(),
    'party': party.name,
    'partyId': partyId,
    'amount': amount,
    'method': method,
    'allocations': allocations,
  };

  factory Payment.fromMap(Map<String, Object?> m) => Payment(
    id: m['id'] as String,
    date: DateTime.parse(m['date'] as String),
    party: Party.values.byName(m['party'] as String),
    partyId: m['partyId'] as String,
    amount: m['amount'] as int,
    method: (m['method'] ?? 'cash') as String,
    allocations: ((m['allocations'] ?? const {}) as Map).map(
      (k, v) => MapEntry(k as String, v as int),
    ),
  );
}

class Expense {
  final String id;
  final DateTime date;
  final String category; // rent, electricity, salary, transport, other
  final int amount;
  final String note;

  Expense({
    required this.id,
    required this.date,
    required this.category,
    required this.amount,
    this.note = '',
  });

  Map<String, Object?> toMap() => {
    'id': id,
    'date': date.toIso8601String(),
    'category': category,
    'amount': amount,
    'note': note,
  };

  factory Expense.fromMap(Map<String, Object?> m) => Expense(
    id: m['id'] as String,
    date: DateTime.parse(m['date'] as String),
    category: m['category'] as String,
    amount: m['amount'] as int,
    note: (m['note'] ?? '') as String,
  );
}

/// A customer return (stock back in) or a return to a distributor (stock out).
class ReturnRecord {
  final String id;
  final DateTime date;
  final Party party;
  final String? partyId; // null for a cash customer
  final String productId;
  final double qty;
  final int value; // paisa refunded or credited
  final int cost; // paisa of stock cost moved

  ReturnRecord({
    required this.id,
    required this.date,
    required this.party,
    this.partyId,
    required this.productId,
    required this.qty,
    required this.value,
    required this.cost,
  });

  Map<String, Object?> toMap() => {
    'id': id,
    'date': date.toIso8601String(),
    'party': party.name,
    'partyId': partyId,
    'productId': productId,
    'qty': qty,
    'value': value,
    'cost': cost,
  };

  factory ReturnRecord.fromMap(Map<String, Object?> m) => ReturnRecord(
    id: m['id'] as String,
    date: DateTime.parse(m['date'] as String),
    party: Party.values.byName(m['party'] as String),
    partyId: m['partyId'] as String?,
    productId: m['productId'] as String,
    qty: (m['qty'] as num).toDouble(),
    value: m['value'] as int,
    cost: m['cost'] as int,
  );
}

/// A contract with a company: shelf rent, a monthly target bonus, or another
/// fixed monthly payment the company owes the shop.
class Deal {
  static const kinds = ['shelf_rent', 'target', 'other'];

  final String id;
  String distributorId;
  String kind;
  String note;
  int amount; // paisa per month (for a target: bonus per month achieved)
  int target; // paisa of purchases per month needed (target deals only)
  DateTime start; // first month counted
  DateTime? end; // last month counted, null = ongoing
  String photo; // base64 JPEG of the contract, may be empty

  Deal({
    required this.id,
    required this.distributorId,
    required this.kind,
    this.note = '',
    required this.amount,
    this.target = 0,
    required this.start,
    this.end,
    this.photo = '',
  });

  bool get isTarget => kind == 'target';

  Map<String, Object?> toMap() => {
    'id': id,
    'distributorId': distributorId,
    'kind': kind,
    'note': note,
    'amount': amount,
    'target': target,
    'start': start.toIso8601String(),
    'end': end?.toIso8601String(),
    'photo': photo,
  };

  factory Deal.fromMap(Map<String, Object?> m) => Deal(
    id: m['id'] as String,
    distributorId: m['distributorId'] as String,
    kind: m['kind'] as String,
    note: (m['note'] ?? '') as String,
    amount: m['amount'] as int,
    target: (m['target'] ?? 0) as int,
    start: DateTime.parse(m['start'] as String),
    end: m['end'] == null ? null : DateTime.parse(m['end'] as String),
    photo: (m['photo'] ?? '') as String,
  );
}

/// Money received from a company against a deal: as cash, or taken off
/// what the shop owes that distributor ("bill").
class DealReceipt {
  final String id;
  final String dealId;
  final DateTime date;
  final int amount;
  final String how; // cash | bill

  DealReceipt({
    required this.id,
    required this.dealId,
    required this.date,
    required this.amount,
    this.how = 'cash',
  });

  Map<String, Object?> toMap() => {
    'id': id,
    'dealId': dealId,
    'date': date.toIso8601String(),
    'amount': amount,
    'how': how,
  };

  factory DealReceipt.fromMap(Map<String, Object?> m) => DealReceipt(
    id: m['id'] as String,
    dealId: m['dealId'] as String,
    date: DateTime.parse(m['date'] as String),
    amount: m['amount'] as int,
    how: (m['how'] ?? 'cash') as String,
  );
}
