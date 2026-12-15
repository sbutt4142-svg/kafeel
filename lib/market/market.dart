import 'cloud.dart';

/// The trader (SALMAN) logs in with this account. Only it can change
/// rates and see every order (see firestore.rules).
const kTraderEmail = 'trader@kafeel.app';

/// One product on the trader's rate list.
class MarketItem {
  final String id;
  String name;
  String nameUr;
  String unit; // e.g. carton, bag, kg
  int rate; // paisa per unit
  int packSize; // pieces in one unit, for the shop's stock
  String barcode; // barcode of one piece, to match the shop's products
  bool inStock;
  int sort;

  MarketItem({
    required this.id,
    required this.name,
    this.nameUr = '',
    this.unit = '',
    this.rate = 0,
    this.packSize = 1,
    this.barcode = '',
    this.inStock = true,
    this.sort = 0,
  });

  Map<String, Object?> toMap() => {
    'name': name,
    'nameUr': nameUr,
    'unit': unit,
    'rate': rate,
    'packSize': packSize,
    'barcode': barcode,
    'inStock': inStock,
    'sort': sort,
  };

  factory MarketItem.fromDoc(Doc d) => MarketItem(
    id: d.id,
    name: (d.data['name'] ?? '') as String,
    nameUr: (d.data['nameUr'] ?? '') as String,
    unit: (d.data['unit'] ?? '') as String,
    rate: ((d.data['rate'] ?? 0) as num).toInt(),
    packSize: ((d.data['packSize'] ?? 1) as num).toInt().clamp(1, 100000),
    barcode: (d.data['barcode'] ?? '') as String,
    inStock: (d.data['inStock'] ?? true) as bool,
    sort: ((d.data['sort'] ?? 0) as num).toInt(),
  );
}

/// The trader's shop details shown at the top of the market page.
class TraderInfo {
  String name;
  String phone;
  String city;
  String about;
  DateTime? ratesAt;

  TraderInfo({
    this.name = 'KAFEEL Market',
    this.phone = '',
    this.city = '',
    this.about = '',
    this.ratesAt,
  });

  Map<String, Object?> toMap() => {
    'name': name,
    'phone': phone,
    'city': city,
    'about': about,
    'ratesAt': ratesAt?.millisecondsSinceEpoch,
  };

  factory TraderInfo.fromDoc(Doc? d) {
    final m = d?.data ?? const {};
    final at = m['ratesAt'] as int?;
    return TraderInfo(
      name: (m['name'] ?? 'KAFEEL Market') as String,
      phone: (m['phone'] ?? '') as String,
      city: (m['city'] ?? '') as String,
      about: (m['about'] ?? '') as String,
      ratesAt: at == null ? null : DateTime.fromMillisecondsSinceEpoch(at),
    );
  }
}

class OrderLine {
  final String itemId;
  final String name;
  final String unit;
  final int rate;
  final double qty;
  final int packSize;
  final String barcode;

  OrderLine({
    required this.itemId,
    required this.name,
    this.unit = '',
    required this.rate,
    required this.qty,
    this.packSize = 1,
    this.barcode = '',
  });

  int get total => (rate * qty).round();

  Map<String, Object?> toMap() => {
    'itemId': itemId,
    'name': name,
    'unit': unit,
    'rate': rate,
    'qty': qty,
    'packSize': packSize,
    'barcode': barcode,
  };

  factory OrderLine.fromMap(Map<String, Object?> m) => OrderLine(
    itemId: (m['itemId'] ?? '') as String,
    name: (m['name'] ?? '') as String,
    unit: (m['unit'] ?? '') as String,
    rate: ((m['rate'] ?? 0) as num).toInt(),
    qty: ((m['qty'] ?? 0) as num).toDouble(),
    packSize: ((m['packSize'] ?? 1) as num).toInt().clamp(1, 100000),
    barcode: (m['barcode'] ?? '') as String,
  );
}

/// sent -> accepted -> delivered, or rejected / cancelled.
const orderStatuses = [
  'sent',
  'accepted',
  'delivered',
  'rejected',
  'cancelled',
];

class MarketOrder {
  final String id;
  final String shopUid;
  final String shopName;
  final String shopPhone;
  final String shopAddress;
  final List<OrderLine> lines;
  final String note;
  String status;
  String traderNote;
  final DateTime createdAt;
  DateTime updatedAt;

  MarketOrder({
    required this.id,
    required this.shopUid,
    required this.shopName,
    this.shopPhone = '',
    this.shopAddress = '',
    required this.lines,
    this.note = '',
    this.status = 'sent',
    this.traderNote = '',
    required this.createdAt,
    required this.updatedAt,
  });

  int get total => lines.fold(0, (a, l) => a + l.total);

  Map<String, Object?> toMap() => {
    'shopUid': shopUid,
    'shopName': shopName,
    'shopPhone': shopPhone,
    'shopAddress': shopAddress,
    'lines': [for (final l in lines) l.toMap()],
    'total': total,
    'note': note,
    'status': status,
    'traderNote': traderNote,
    'createdAt': createdAt.millisecondsSinceEpoch,
    'updatedAt': updatedAt.millisecondsSinceEpoch,
  };

  factory MarketOrder.fromDoc(Doc d) {
    final m = d.data;
    DateTime at(String k) =>
        DateTime.fromMillisecondsSinceEpoch(((m[k] ?? 0) as num).toInt());
    return MarketOrder(
      id: d.id,
      shopUid: (m['shopUid'] ?? '') as String,
      shopName: (m['shopName'] ?? '') as String,
      shopPhone: (m['shopPhone'] ?? '') as String,
      shopAddress: (m['shopAddress'] ?? '') as String,
      lines: [
        for (final l in (m['lines'] ?? const []) as List)
          OrderLine.fromMap(Map<String, Object?>.from(l as Map)),
      ],
      note: (m['note'] ?? '') as String,
      status: (m['status'] ?? 'sent') as String,
      traderNote: (m['traderNote'] ?? '') as String,
      createdAt: at('createdAt'),
      updatedAt: at('updatedAt'),
    );
  }
}

/// Everything the market screens need from the cloud.
class Market {
  final Cloud cloud;
  Market(this.cloud);

  bool get ready => cloud.configured;
  bool get isTrader => cloud.signedIn && cloud.email == kTraderEmail;

  Future<TraderInfo> info() async =>
      TraderInfo.fromDoc(await cloud.get('market/shop'));

  Future<List<MarketItem>> items() async {
    final list = [
      for (final d in await cloud.list('items')) MarketItem.fromDoc(d),
    ];
    list.sort((a, b) {
      final s = a.sort.compareTo(b.sort);
      return s != 0 ? s : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return list;
  }

  // ---------- trader ----------

  /// Logs in as the trader. The first login sets the PIN.
  Future<void> traderLogin(String pin) async {
    final pw = 'kafeel-$pin';
    try {
      await cloud.signIn(kTraderEmail, pw);
    } on CloudError catch (e) {
      if (!e.code.contains('INVALID_LOGIN_CREDENTIALS') &&
          !e.code.contains('EMAIL_NOT_FOUND')) {
        rethrow;
      }
      try {
        await cloud.signUp(kTraderEmail, pw);
      } on CloudError catch (e2) {
        // Account exists, so the PIN was wrong.
        if (e2.code.contains('EMAIL_EXISTS')) throw CloudError('WRONG_PIN');
        rethrow;
      }
    }
  }

  void logout() => cloud.signOut();

  Future<void> saveInfo(TraderInfo i) => cloud.set('market/shop', i.toMap());

  Future<void> saveItem(MarketItem i) => cloud.set('items/${i.id}', i.toMap());

  Future<void> deleteItem(String id) => cloud.delete('items/$id');

  /// Saves changed rates in one go and marks today's rates as updated.
  Future<void> saveRates(List<MarketItem> changed, TraderInfo info) {
    info.ratesAt = DateTime.now();
    return cloud.setMany({
      for (final i in changed) 'items/${i.id}': i.toMap(),
      'market/shop': info.toMap(),
    });
  }

  Future<List<MarketOrder>> allOrders() async {
    final list = [
      for (final d in await cloud.list('orders')) MarketOrder.fromDoc(d),
    ];
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  Future<void> setStatus(
    MarketOrder o,
    String status, {
    String note = '',
  }) async {
    o.status = status;
    o.updatedAt = DateTime.now();
    await cloud.update('orders/${o.id}', {
      'status': status,
      'traderNote': note,
      'updatedAt': o.updatedAt.millisecondsSinceEpoch,
    });
  }

  // ---------- shopkeeper ----------

  Future<void> _ensureShopSession() async {
    if (!cloud.signedIn) await cloud.signInAnonymously();
  }

  Future<MarketOrder> placeOrder({
    required String shopName,
    required String shopPhone,
    required String shopAddress,
    required List<OrderLine> lines,
    String note = '',
  }) async {
    await _ensureShopSession();
    final now = DateTime.now();
    final o = MarketOrder(
      id: '${now.millisecondsSinceEpoch}-${cloud.uid!.substring(0, cloud.uid!.length.clamp(0, 6))}',
      shopUid: cloud.uid!,
      shopName: shopName,
      shopPhone: shopPhone,
      shopAddress: shopAddress,
      lines: lines,
      note: note,
      createdAt: now,
      updatedAt: now,
    );
    await cloud.set('orders/${o.id}', o.toMap());
    return o;
  }

  Future<List<MarketOrder>> myOrders() async {
    if (!cloud.signedIn) return [];
    final list = [
      for (final d in await cloud.where('orders', 'shopUid', cloud.uid!))
        MarketOrder.fromDoc(d),
    ];
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  Future<void> cancel(MarketOrder o) async {
    o.status = 'cancelled';
    o.updatedAt = DateTime.now();
    await cloud.update('orders/${o.id}', {
      'status': 'cancelled',
      'updatedAt': o.updatedAt.millisecondsSinceEpoch,
    });
  }
}

/// Rate list as plain text for WhatsApp.
String rateListText(
  TraderInfo info,
  List<MarketItem> items,
  String Function(int) rs,
) {
  final b = StringBuffer('*${info.name}*');
  if (info.city.isNotEmpty) b.write(' - ${info.city}');
  b.writeln();
  final d = info.ratesAt ?? DateTime.now();
  b.writeln('Rates ${d.day}-${d.month}-${d.year}');
  b.writeln();
  for (final i in items.where((i) => i.inStock)) {
    b.writeln(
      '${i.name}${i.unit.isEmpty ? '' : ' (${i.unit})'}: ${rs(i.rate)}',
    );
  }
  b.writeln();
  if (kMarketWebUrl.isNotEmpty) {
    b.writeln('Order: $kMarketWebUrl');
  } else {
    b.writeln('Order in the KAFEEL app: Menu > Market');
  }
  if (info.phone.isNotEmpty) b.writeln('Call: ${info.phone}');
  return b.toString();
}
