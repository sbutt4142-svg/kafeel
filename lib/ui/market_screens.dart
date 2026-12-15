import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/app_state.dart';
import '../core/models.dart';
import '../market/cloud.dart';
import '../market/market.dart';
import 'delivery_screen.dart';
import 'widgets.dart';

final _when = DateFormat('d MMM, h:mm a');

String _qty(double q) =>
    q == q.roundToDouble() ? q.toInt().toString() : q.toStringAsFixed(2);

String _err(AppState app, Object e) {
  final t = app.t;
  if (e is CloudError) {
    if (e.code == 'WRONG_PIN') return t('wrong_pin');
    return '${t('no_internet')} ($e)';
  }
  return t('no_internet');
}

/// Pakistani number to the wa.me form (0300... -> 92300...).
String _waNumber(String phone) {
  var p = phone.replaceAll(RegExp(r'[^0-9]'), '');
  if (p.startsWith('0')) p = '92${p.substring(1)}';
  return p;
}

void _call(String phone) =>
    launchUrl(Uri.parse('tel:$phone'), mode: LaunchMode.externalApplication);

void _whatsapp(String phone, [String text = '']) => launchUrl(
  Uri.parse(
    'https://wa.me/${_waNumber(phone)}'
    '${text.isEmpty ? '' : '?text=${Uri.encodeComponent(text)}'}',
  ),
  mode: LaunchMode.externalApplication,
);

Widget statusChip(AppState app, String status) {
  final color = switch (status) {
    'sent' => kOrange,
    'accepted' => const Color(0xFF1E5FAF),
    'delivered' => kGreen,
    _ => kMuted,
  };
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      app.t('st_$status'),
      style: TextStyle(color: color, fontWeight: FontWeight.w700),
    ),
  );
}

class _Loading extends StatelessWidget {
  final Object? error;
  final VoidCallback retry;
  const _Loading({this.error, required this.retry});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (error == null) return const Center(child: CircularProgressIndicator());
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.wifi_off, size: 48, color: kMuted),
            const SizedBox(height: 12),
            Text(
              _err(app, error!),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 12),
            FilledButton(onPressed: retry, child: Text(app.t('retry'))),
          ],
        ),
      ),
    );
  }
}

// ======================= Shopkeeper: the market page =======================

class MarketScreen extends StatefulWidget {
  const MarketScreen({super.key});
  @override
  State<MarketScreen> createState() => _MarketScreenState();
}

class _MarketScreenState extends State<MarketScreen> {
  TraderInfo? info;
  List<MarketItem> items = [];
  Object? error;
  bool loading = true;
  final Map<String, double> cart = {};
  final search = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final m = AppScope.of(context).market;
    if (!m.ready) {
      setState(() => loading = false);
      return;
    }
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final r = await Future.wait([m.info(), m.items()]);
      if (!mounted) return;
      setState(() {
        info = r[0] as TraderInfo;
        items = r[1] as List<MarketItem>;
        loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e;
          loading = false;
        });
      }
    }
  }

  int get cartTotal => cart.entries.fold(0, (a, e) {
    final i = items.where((x) => x.id == e.key).firstOrNull;
    return a + (i == null ? 0 : (i.rate * e.value).round());
  });

  Future<void> _typeQty(MarketItem i) async {
    final app = AppScope.of(context);
    final v = await askForm(
      context,
      title: app.urdu && i.nameUr.isNotEmpty ? i.nameUr : i.name,
      fields: [
        FormFieldSpec(
          'q',
          '${app.t('qty')}${i.unit.isEmpty ? '' : ' (${i.unit})'}',
          number: true,
          initial: cart[i.id] == null ? '' : _qty(cart[i.id]!),
        ),
      ],
    );
    if (v == null) return;
    final q = double.tryParse(v['q']!.trim()) ?? 0;
    setState(() => q <= 0 ? cart.remove(i.id) : cart[i.id] = q);
  }

  Future<void> _send() async {
    final app = AppScope.of(context);
    final t = app.t;
    final v = await askForm(
      context,
      title: '${t('send_order')} · ${rs(cartTotal)}',
      fields: [
        FormFieldSpec('shop', t('shop_name'), initial: app.shopName),
        FormFieldSpec(
          'phone',
          t('phone'),
          number: true,
          initial: (app.settings['mktPhone'] ?? '') as String,
        ),
        FormFieldSpec(
          'address',
          t('address'),
          initial: (app.settings['mktAddress'] ?? '') as String,
        ),
        FormFieldSpec('note', t('note')),
      ],
    );
    if (v == null || !mounted) return;
    final shop = v['shop']!.trim();
    final phone = v['phone']!.trim();
    if (shop.isEmpty || phone.length < 10) {
      toast(context, '${t('shop_name')}, ${t('phone')}: ${t('required')}');
      return;
    }
    app.updateSettings({'mktPhone': phone, 'mktAddress': v['address']!.trim()});
    final lines = [
      for (final i in items)
        if (cart[i.id] != null)
          OrderLine(
            itemId: i.id,
            name: i.nameUr.isEmpty ? i.name : '${i.name} / ${i.nameUr}',
            unit: i.unit,
            rate: i.rate,
            qty: cart[i.id]!,
            packSize: i.packSize,
            barcode: i.barcode,
          ),
    ];
    try {
      await app.market.placeOrder(
        shopName: shop,
        shopPhone: phone,
        shopAddress: v['address']!.trim(),
        lines: lines,
        note: v['note']!.trim(),
      );
      if (!mounted) return;
      setState(cart.clear);
      toast(context, t('order_sent'));
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const MyOrdersScreen()),
      );
    } catch (e) {
      if (mounted) toast(context, _err(app, e));
    }
  }

  Future<void> _traderLogin() async {
    final app = AppScope.of(context);
    final t = app.t;
    if (app.market.isTrader) {
      _openPanel();
      return;
    }
    final v = await askForm(
      context,
      title: '${t('trader_login')}\n${t('first_pin')}',
      fields: [FormFieldSpec('pin', t('pin6'), number: true)],
    );
    if (v == null || !mounted) return;
    final pin = v['pin']!.trim();
    if (pin.length != 6) {
      toast(context, t('pin6'));
      return;
    }
    try {
      await app.market.traderLogin(pin);
      if (mounted) _openPanel();
    } catch (e) {
      if (mounted) toast(context, _err(app, e));
    }
  }

  Future<void> _openPanel() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const TraderPanelScreen()),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    final q = search.text.trim().toLowerCase();
    final shown = [
      for (final i in items)
        if (q.isEmpty ||
            i.name.toLowerCase().contains(q) ||
            i.nameUr.contains(q))
          i,
    ];
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: Text(info?.name ?? t('market')),
        actions: [
          IconButton(
            tooltip: t('my_orders'),
            icon: const Icon(Icons.receipt_long),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const MyOrdersScreen()),
            ),
          ),
          if (info != null)
            IconButton(
              tooltip: t('share_rates'),
              icon: const Icon(Icons.share),
              onPressed: () => SharePlus.instance.share(
                ShareParams(text: rateListText(info!, items, rs)),
              ),
            ),
          PopupMenuButton<int>(
            onSelected: (_) => _traderLogin(),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 0,
                child: Text(
                  app.market.isTrader ? t('trader_panel') : t('trader_login'),
                ),
              ),
            ],
          ),
        ],
      ),
      body: !app.market.ready
          ? Center(
              child: Text(
                t('market_not_ready'),
                style: const TextStyle(fontSize: 18),
              ),
            )
          : loading || error != null
          ? _Loading(error: error, retry: _load)
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 100),
                children: [
                  _header(app, info!),
                  const SizedBox(height: 8),
                  TextField(
                    controller: search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: t('search'),
                      filled: true,
                      fillColor: Colors.white,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        t('no_items'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 16),
                      ),
                    ),
                  for (final i in shown) _itemRow(app, i),
                ],
              ),
            ),
      bottomNavigationBar: cart.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(60),
                  ),
                  onPressed: _send,
                  child: Text(
                    '${t('send_order')} · ${cart.length} · ${rs(cartTotal)}',
                    style: const TextStyle(fontSize: 19),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _header(AppState app, TraderInfo i) {
    final t = app.t;
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.storefront, color: kGreen, size: 32),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        i.name,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (i.city.isNotEmpty)
                        Text(i.city, style: const TextStyle(color: kMuted)),
                    ],
                  ),
                ),
              ],
            ),
            if (i.about.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(i.about),
            ],
            if (i.ratesAt != null) ...[
              const SizedBox(height: 6),
              Text(
                '${t('rates_updated')}: ${_when.format(i.ratesAt!)}',
                style: const TextStyle(
                  color: kGreen,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (i.phone.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.call),
                      label: Text(t('call')),
                      onPressed: () => _call(i.phone),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.chat),
                      label: Text(t('whatsapp')),
                      onPressed: () => _whatsapp(i.phone),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _itemRow(AppState app, MarketItem i) {
    final q = cart[i.id];
    final name = app.urdu && i.nameUr.isNotEmpty ? i.nameUr : i.name;
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: i.inStock ? kInk : kMuted,
                    ),
                  ),
                  Text(
                    i.inStock
                        ? '${rs(i.rate)}${i.unit.isEmpty ? '' : ' / ${i.unit}'}'
                        : app.t('out_of_stock'),
                    style: TextStyle(
                      fontSize: 16,
                      color: i.inStock ? kGreen : kOrange,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            if (i.inStock)
              q == null
                  ? FilledButton.tonal(
                      onPressed: () => setState(() => cart[i.id] = 1),
                      child: const Icon(Icons.add),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton.outlined(
                          icon: const Icon(Icons.remove),
                          onPressed: () => setState(
                            () =>
                                q <= 1 ? cart.remove(i.id) : cart[i.id] = q - 1,
                          ),
                        ),
                        InkWell(
                          onTap: () => _typeQty(i),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Text(
                              _qty(q),
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        IconButton.filled(
                          icon: const Icon(Icons.add),
                          onPressed: () => setState(() => cart[i.id] = q + 1),
                        ),
                      ],
                    ),
          ],
        ),
      ),
    );
  }
}

// ======================= Shopkeeper: my orders =======================

class MyOrdersScreen extends StatefulWidget {
  const MyOrdersScreen({super.key});
  @override
  State<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

class _MyOrdersScreenState extends State<MyOrdersScreen> {
  List<MarketOrder>? orders;
  Object? error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final o = await AppScope.of(context).market.myOrders();
      if (mounted) setState(() => orders = o);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: Text(t('my_orders'))),
      body: orders == null
          ? _Loading(error: error, retry: _load)
          : RefreshIndicator(
              onRefresh: _load,
              child: _OrderList(
                orders: orders!,
                onTap: (o) async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => OrderDetailScreen(order: o),
                    ),
                  );
                  _load();
                },
              ),
            ),
    );
  }
}

class _OrderList extends StatelessWidget {
  final List<MarketOrder> orders;
  final void Function(MarketOrder) onTap;
  final bool showShop;
  const _OrderList({
    required this.orders,
    required this.onTap,
    this.showShop = false,
  });
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (orders.isEmpty) {
      return ListView(
        children: [
          Padding(
            padding: const EdgeInsets.all(32),
            child: Text(
              app.t('no_orders'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16),
            ),
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        for (final o in orders)
          Card(
            color: Colors.white,
            child: ListTile(
              minTileHeight: 64,
              title: Text(
                showShop ? o.shopName : rs(o.total),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                '${showShop ? '${rs(o.total)} · ' : ''}'
                '${o.lines.length} ${app.t('items')} · ${_when.format(o.createdAt)}',
              ),
              trailing: statusChip(app, o.status),
              onTap: () => onTap(o),
            ),
          ),
      ],
    );
  }
}

// ======================= Order details (both sides) =======================

class OrderDetailScreen extends StatefulWidget {
  final MarketOrder order;
  final bool asTrader;
  const OrderDetailScreen({
    super.key,
    required this.order,
    this.asTrader = false,
  });
  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  bool busy = false;

  Future<void> _do(Future<void> Function() f) async {
    final app = AppScope.of(context);
    setState(() => busy = true);
    try {
      await f();
    } catch (e) {
      if (mounted) toast(context, _err(app, e));
    }
    if (mounted) setState(() => busy = false);
  }

  String _text(AppState app, MarketOrder o) {
    final b = StringBuffer('*${o.shopName}* ${o.shopPhone}\n');
    if (o.shopAddress.isNotEmpty) b.writeln(o.shopAddress);
    b.writeln(_when.format(o.createdAt));
    b.writeln();
    for (final l in o.lines) {
      b.writeln(
        '${_qty(l.qty)} ${l.unit} ${l.name} x ${rs(l.rate)} = ${rs(l.total)}',
      );
    }
    b.writeln();
    b.writeln('${app.t('total')}: ${rs(o.total)}');
    if (o.note.isNotEmpty) b.writeln('${app.t('note')}: ${o.note}');
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    final o = widget.order;
    final m = app.market;
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: Text(rs(o.total)),
        actions: [
          IconButton(
            icon: const Icon(Icons.share),
            onPressed: () =>
                SharePlus.instance.share(ShareParams(text: _text(app, o))),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          o.shopName,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      statusChip(app, o.status),
                    ],
                  ),
                  Text('${o.shopPhone}  ·  ${_when.format(o.createdAt)}'),
                  if (o.shopAddress.isNotEmpty) Text(o.shopAddress),
                  if (o.note.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      '${t('note')}: ${o.note}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                  if (o.traderNote.isNotEmpty)
                    Text(o.traderNote, style: const TextStyle(color: kOrange)),
                  if (widget.asTrader && o.shopPhone.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.call),
                            label: Text(t('call')),
                            onPressed: () => _call(o.shopPhone),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.chat),
                            label: Text(t('whatsapp')),
                            onPressed: () => _whatsapp(o.shopPhone),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          Card(
            color: Colors.white,
            child: Column(
              children: [
                for (final l in o.lines)
                  ListTile(
                    title: Text(l.name),
                    subtitle: Text(
                      '${_qty(l.qty)} ${l.unit} × ${rs(l.rate)}',
                      style: const TextStyle(fontSize: 15),
                    ),
                    trailing: Text(
                      rs(l.total),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                const Divider(height: 1),
                ListTile(
                  title: Text(
                    t('order_total'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  trailing: Text(
                    rs(o.total),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: kGreen,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: busy
              ? const LinearProgressIndicator()
              : Row(
                  children: [
                    if (widget.asTrader && o.status == 'sent') ...[
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(56),
                          ),
                          onPressed: () =>
                              _do(() => m.setStatus(o, 'rejected')),
                          child: Text(t('reject')),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(56),
                          ),
                          onPressed: () =>
                              _do(() => m.setStatus(o, 'accepted')),
                          child: Text(
                            t('accept'),
                            style: const TextStyle(fontSize: 18),
                          ),
                        ),
                      ),
                    ],
                    if (widget.asTrader && o.status == 'accepted')
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(56),
                          ),
                          onPressed: () =>
                              _do(() => m.setStatus(o, 'delivered')),
                          child: Text(
                            t('mark_delivered'),
                            style: const TextStyle(fontSize: 18),
                          ),
                        ),
                      ),
                    if (!widget.asTrader && o.status == 'sent')
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(56),
                          ),
                          onPressed: () => _do(() => m.cancel(o)),
                          child: Text(t('cancel_order')),
                        ),
                      ),
                    if (!widget.asTrader &&
                        app.isSetUp &&
                        app.isOwner &&
                        (o.status == 'accepted' || o.status == 'delivered'))
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(56),
                          ),
                          icon: const Icon(Icons.local_shipping),
                          onPressed: () => receiveOrder(context, o),
                          label: Text(
                            t('add_to_stock'),
                            style: const TextStyle(fontSize: 18),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Opens the delivery screen filled from a market order.
Future<void> receiveOrder(BuildContext context, MarketOrder o) async {
  final app = AppScope.of(context);
  TraderInfo info;
  try {
    info = await app.market.info();
  } catch (_) {
    info = TraderInfo();
  }
  final shop = app.shop;
  var dist = shop.distributors.values
      .where((d) => d.name.toLowerCase() == info.name.toLowerCase())
      .firstOrNull;
  if (dist == null) {
    dist = Distributor(id: newId(), name: info.name, phone: info.phone);
    app.run((s) => s.saveDistributor(dist!));
  }
  final lines = <PurchaseLine>[];
  final missing = <String>[];
  for (final l in o.lines) {
    Product? p;
    if (l.barcode.isNotEmpty) p = shop.productByBarcode(l.barcode);
    if (p == null) {
      final names = l.name.toLowerCase().split(' / ');
      p = shop.products.values
          .where(
            (x) =>
                names.contains(x.nameEn.toLowerCase()) ||
                (x.nameUr.isNotEmpty && names.contains(x.nameUr.toLowerCase())),
          )
          .firstOrNull;
    }
    if (p == null) {
      missing.add('${_qty(l.qty)} ${l.unit} ${l.name}');
      continue;
    }
    lines.add(
      PurchaseLine(
        productId: p.id,
        qty: l.qty * l.packSize,
        unitPrice: (l.rate / l.packSize).round(),
      ),
    );
  }
  if (!context.mounted) return;
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => DeliveryScreen(
        distributor: dist,
        lines: lines,
        billNo: 'M-${o.id.split('-').first.substring(5)}',
        missing: missing,
      ),
    ),
  );
}

// ======================= Trader panel (SALMAN) =======================

class TraderPanelScreen extends StatefulWidget {
  const TraderPanelScreen({super.key});
  @override
  State<TraderPanelScreen> createState() => _TraderPanelScreenState();
}

class _TraderPanelScreenState extends State<TraderPanelScreen> {
  TraderInfo? info;
  List<MarketItem> items = [];
  List<MarketOrder> orders = [];
  Object? error;
  bool loading = true;
  String filter = 'sent';

  /// Rate boxes, by item id. Changed ones are saved together.
  final Map<String, TextEditingController> rateBoxes = {};
  final Set<String> changed = {};
  bool saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final m = AppScope.of(context).market;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final r = await Future.wait([m.info(), m.items(), m.allOrders()]);
      if (!mounted) return;
      setState(() {
        info = r[0] as TraderInfo;
        items = r[1] as List<MarketItem>;
        orders = r[2] as List<MarketOrder>;
        changed.clear();
        rateBoxes.clear();
        for (final i in items) {
          rateBoxes[i.id] = TextEditingController(
            text: (i.rate / 100).toStringAsFixed(0),
          );
        }
        loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e;
          loading = false;
        });
      }
    }
  }

  Future<void> _saveRates() async {
    final app = AppScope.of(context);
    final list = [
      for (final i in items)
        if (changed.contains(i.id)) i..rate = toPaisa(rateBoxes[i.id]!.text),
    ];
    setState(() => saving = true);
    try {
      await app.market.saveRates(list, info!);
      if (!mounted) return;
      changed.clear();
      toast(context, app.t('rates_saved'));
    } catch (e) {
      if (mounted) toast(context, _err(app, e));
    }
    if (mounted) setState(() => saving = false);
  }

  Future<void> _editInfo() async {
    final app = AppScope.of(context);
    final t = app.t;
    final i = info!;
    final v = await askForm(
      context,
      title: t('shop_info'),
      fields: [
        FormFieldSpec('name', t('shop_name'), initial: i.name),
        FormFieldSpec('phone', t('phone'), initial: i.phone, number: true),
        FormFieldSpec('city', t('city'), initial: i.city),
        FormFieldSpec('about', t('about'), initial: i.about),
      ],
    );
    if (v == null || v['name']!.trim().isEmpty) return;
    i
      ..name = v['name']!.trim()
      ..phone = v['phone']!.trim()
      ..city = v['city']!.trim()
      ..about = v['about']!.trim();
    try {
      await app.market.saveInfo(i);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) toast(context, _err(app, e));
    }
  }

  Future<void> _editItem([MarketItem? item]) async {
    final app = AppScope.of(context);
    final t = app.t;
    final r = await showDialog<Object>(
      context: context,
      builder: (_) => _ItemDialog(item: item, nextSort: items.length),
    );
    if (r == null || !mounted) return;
    try {
      if (r == 'delete') {
        await app.market.deleteItem(item!.id);
      } else {
        await app.market.saveItem(r as MarketItem);
      }
      _load();
    } catch (e) {
      if (mounted) toast(context, _err(app, e));
    }
    if (mounted && r != 'delete') toast(context, t('save'));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    final newCount = orders.where((o) => o.status == 'sent').length;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: kBg,
        appBar: AppBar(
          title: Text(t('trader_panel')),
          actions: [
            if (info != null) ...[
              IconButton(
                tooltip: t('shop_info'),
                icon: const Icon(Icons.storefront),
                onPressed: _editInfo,
              ),
              IconButton(
                tooltip: t('share_rates'),
                icon: const Icon(Icons.share),
                onPressed: () => SharePlus.instance.share(
                  ShareParams(text: rateListText(info!, items, rs)),
                ),
              ),
            ],
            IconButton(
              tooltip: t('logout'),
              icon: const Icon(Icons.logout),
              onPressed: () {
                app.market.logout();
                Navigator.pop(context);
              },
            ),
          ],
          bottom: TabBar(
            tabs: [
              Tab(text: '${t('orders')}${newCount > 0 ? ' ($newCount)' : ''}'),
              Tab(text: t('rates')),
            ],
          ),
        ),
        body: loading || error != null
            ? _Loading(error: error, retry: _load)
            : TabBarView(children: [_ordersTab(app), _ratesTab(app)]),
      ),
    );
  }

  Widget _ordersTab(AppState app) {
    final t = app.t;
    final shown = [
      for (final o in orders)
        if (filter == 'all' || o.status == filter) o,
    ];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: Wrap(
            spacing: 8,
            children: [
              for (final f in ['sent', 'accepted', 'delivered', 'all'])
                ChoiceChip(
                  label: Text(f == 'all' ? t('all') : t('st_$f')),
                  selected: filter == f,
                  onSelected: (_) => setState(() => filter = f),
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: _OrderList(
              orders: shown,
              showShop: true,
              onTap: (o) async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => OrderDetailScreen(order: o, asTrader: true),
                  ),
                );
                setState(() {});
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _ratesTab(AppState app) {
    final t = app.t;
    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 80),
              children: [
                if (items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      t('no_items'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                for (final i in items)
                  Card(
                    color: changed.contains(i.id)
                        ? const Color(0xFFFFF8E6)
                        : Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () => _editItem(i),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    i.name,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    [
                                      if (i.unit.isNotEmpty) i.unit,
                                      if (!i.inStock) t('out_of_stock'),
                                    ].join(' · '),
                                    style: TextStyle(
                                      color: i.inStock ? kMuted : kOrange,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 110,
                            child: TextField(
                              controller: rateBoxes[i.id],
                              keyboardType: TextInputType.number,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                              decoration: const InputDecoration(
                                prefixText: 'Rs ',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (_) =>
                                  setState(() => changed.add(i.id)),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.edit),
                            onPressed: () => _editItem(i),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                    ),
                    icon: const Icon(Icons.add),
                    label: Text(t('new_product')),
                    onPressed: () => _editItem(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                    ),
                    onPressed: changed.isEmpty || saving ? null : _saveRates,
                    child: saving
                        ? const CircularProgressIndicator()
                        : Text(
                            '${t('save_rates')}'
                            '${changed.isEmpty ? '' : ' (${changed.length})'}',
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Add or change one product on the rate list. Returns the item, or
/// 'delete'.
class _ItemDialog extends StatefulWidget {
  final MarketItem? item;
  final int nextSort;
  const _ItemDialog({this.item, required this.nextSort});
  @override
  State<_ItemDialog> createState() => _ItemDialogState();
}

class _ItemDialogState extends State<_ItemDialog> {
  late final i = widget.item;
  late final name = TextEditingController(text: i?.name ?? '');
  late final nameUr = TextEditingController(text: i?.nameUr ?? '');
  late final unit = TextEditingController(text: i?.unit ?? '');
  late final rate = TextEditingController(
    text: i == null ? '' : (i!.rate / 100).toStringAsFixed(0),
  );
  late final pack = TextEditingController(text: '${i?.packSize ?? 1}');
  late final barcode = TextEditingController(text: i?.barcode ?? '');
  late bool inStock = i?.inStock ?? true;

  Widget _field(
    TextEditingController c,
    String label, {
    bool number = false,
    Widget? suffix,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(
      controller: c,
      keyboardType: number ? TextInputType.number : TextInputType.text,
      style: const TextStyle(fontSize: 17),
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        suffixIcon: suffix,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = AppScope.of(context).t;
    return AlertDialog(
      title: Text(i == null ? t('new_product') : t('edit')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _field(name, t('name_en')),
            _field(nameUr, t('name_ur')),
            _field(unit, t('market_unit')),
            _field(rate, t('rate'), number: true),
            _field(pack, t('pack_size'), number: true),
            _field(
              barcode,
              t('barcode'),
              suffix: IconButton(
                icon: const Icon(Icons.qr_code_scanner),
                onPressed: () async {
                  final c = await scanBarcode(context);
                  if (c != null) setState(() => barcode.text = c);
                },
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t('in_stock')),
              value: inStock,
              onChanged: (v) => setState(() => inStock = v),
            ),
          ],
        ),
      ),
      actions: [
        if (i != null)
          TextButton(
            onPressed: () => Navigator.pop(context, 'delete'),
            child: Text(t('delete'), style: const TextStyle(color: kOrange)),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t('cancel')),
        ),
        FilledButton(
          onPressed: () {
            if (name.text.trim().isEmpty) return;
            Navigator.pop(
              context,
              MarketItem(
                id: i?.id ?? newId(),
                name: name.text.trim(),
                nameUr: nameUr.text.trim(),
                unit: unit.text.trim(),
                rate: toPaisa(rate.text),
                packSize: int.tryParse(pack.text.trim()) ?? 1,
                barcode: barcode.text.trim(),
                inStock: inStock,
                sort: i?.sort ?? widget.nextSort,
              ),
            );
          },
          child: Text(t('save')),
        ),
      ],
    );
  }
}
