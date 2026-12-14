import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../app/app_state.dart';
import '../core/models.dart';
import '../core/shop.dart';
import 'product_form.dart';
import 'widgets.dart';

class _CartLine {
  final Product product;
  double qty;
  _CartLine(this.product, this.qty);
}

class SaleScreen extends StatefulWidget {
  const SaleScreen({super.key});
  @override
  State<SaleScreen> createState() => _SaleScreenState();
}

class _SaleScreenState extends State<SaleScreen> {
  final List<_CartLine> cart = [];

  int get total =>
      cart.fold(0, (a, l) => a + (l.qty * l.product.salePrice).round());

  Future<void> _add(Product p) async {
    if (p.notForSale) return;
    if (p.loose || p.unit == Unit.kg || p.unit == Unit.litre) {
      final q = await _askWeight(p);
      if (q == null || q <= 0) return;
      setState(() => cart.add(_CartLine(p, q)));
      return;
    }
    setState(() {
      final i = cart.indexWhere((l) => l.product.id == p.id);
      if (i >= 0) {
        cart[i].qty += 1;
      } else {
        cart.add(_CartLine(p, 1));
      }
    });
  }

  Future<void> _code(String code) async {
    final app = AppScope.of(context);
    final p = app.shop.productByBarcode(code);
    if (p != null) return _add(p);
    final created = await editProduct(context, barcode: code);
    if (created != null) await _add(created);
  }

  Future<double?> _askWeight(Product p) {
    final t = AppScope.of(context).t;
    final ctrl = TextEditingController();
    bool byRupees = false;
    return showModalBottomSheet<double>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          final presets = p.unit == Unit.kg
              ? [1.0, 0.5, 0.25, 2.0]
              : [1.0, 0.5, 2.0];
          return Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              MediaQuery.of(c).viewInsets.bottom + 16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${AppScope.of(context).productName(p)} · ${rs(p.salePrice)} / ${p.unit.name}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (final q in presets)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: FilledButton.tonal(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(56),
                            ),
                            onPressed: () => Navigator.pop(c, q),
                            child: Text(
                              qtyText(q, p.unit),
                              style: const TextStyle(fontSize: 18),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(value: false, label: Text(t('weight'))),
                    ButtonSegment(value: true, label: Text(t('amount_rs'))),
                  ],
                  selected: {byRupees},
                  onSelectionChanged: (s) => set(() => byRupees = s.first),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(fontSize: 22),
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    suffixText: byRupees ? 'Rs' : p.unit.name,
                  ),
                  onSubmitted: (_) =>
                      Navigator.pop(c, _parse(ctrl.text, byRupees, p)),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: () =>
                      Navigator.pop(c, _parse(ctrl.text, byRupees, p)),
                  child: const Icon(Icons.check),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  double? _parse(String text, bool byRupees, Product p) {
    final v = double.tryParse(text.trim());
    if (v == null) return null;
    if (!byRupees) return v;
    if (p.salePrice == 0) return null;
    return (v * 100) / p.salePrice;
  }

  Future<void> _finish({String? customerId}) async {
    final app = AppScope.of(context);
    final t = app.t;
    final lines = [for (final l in cart) SaleRequestLine(l.product, l.qty)];
    final sale = app.run((s) => s.sell(lines, customerId: customerId));
    final over = sale.lines.any((l) => l.oversoldQty > 0);
    final who = customerId == null
        ? null
        : app.shop.customers[customerId]?.name;
    setState(cart.clear);
    final msg = who == null
        ? '${t('saved_cash')}: ${rs(sale.total)}'
        : '${t('saved_credit')}: $who ${rs(sale.total)}';
    toast(
      context,
      over ? '$msg\n${t('no_stock_warn')}' : msg,
      action: SnackBarAction(
        label: t('share'),
        onPressed: () =>
            SharePlus.instance.share(ShareParams(text: billText(app, sale))),
      ),
    );
  }

  Future<void> _credit() async {
    final id = await pickCustomer(context, total);
    if (id != null) await _finish(customerId: id);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: Text(t('sale')),
        actions: [
          IconButton(
            tooltip: t('last_sale_cancel'),
            icon: const Icon(Icons.undo),
            onPressed: () => _cancelLast(app),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ScanBox(onCode: _code, onPick: _add, filter: (p) => !p.notForSale),
          const SizedBox(height: 12),
          if (cart.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                t('empty_bill'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: kMuted, fontSize: 16),
              ),
            ),
          for (final l in cart)
            Card(
              child: ListTile(
                title: Text(
                  app.productName(l.product),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  '${qtyText(l.qty, l.product.unit)} × ${rs(l.product.salePrice)}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      rs(l.qty * l.product.salePrice),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Color(0xFF9A2F1F)),
                      onPressed: () => setState(() => cart.remove(l)),
                    ),
                  ],
                ),
                onTap: l.product.loose || l.product.unit == Unit.kg
                    ? null
                    : () => setState(() => l.qty += 1),
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Text(
                    t('total'),
                    style: const TextStyle(fontSize: 16, color: kMuted),
                  ),
                  const Spacer(),
                  Text(
                    rs(total),
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: BigButton(
                      'cash',
                      Icons.payments,
                      cart.isEmpty ? () {} : () => _finish(),
                      filled: true,
                      height: 64,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: BigButton(
                      'credit',
                      Icons.menu_book,
                      cart.isEmpty ? () {} : _credit,
                      filled: true,
                      color: kOrange,
                      height: 64,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _cancelLast(AppState app) async {
    final t = app.t;
    final last = app.shop.lastSale();
    if (last == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t('last_sale_cancel')),
        content: Text(rs(last.total), style: const TextStyle(fontSize: 22)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(t('undo')),
          ),
        ],
      ),
    );
    if (ok == true) app.run((s) => s.cancelSale(last.id));
  }
}

String billText(AppState app, Sale sale) {
  final b = StringBuffer('${app.shopName}\n');
  for (final l in sale.lines) {
    final p = app.shop.products[l.productId];
    if (p == null) continue;
    b.writeln(
      '${p.nameEn}  ${qtyText(l.qty, p.unit)} × ${rs(l.unitPrice)} = ${rs(l.total)}',
    );
  }
  b.writeln('Total: ${rs(sale.total)}');
  if (sale.customerId != null) {
    b.writeln(
      'Khata balance: ${rs(app.shop.customerBalance(sale.customerId!))}',
    );
  }
  return b.toString();
}

/// Lets the shopkeeper pick or add a credit customer. Returns the id.
Future<String?> pickCustomer(BuildContext context, int billTotal) {
  return Navigator.of(
    context,
  ).push<String>(MaterialPageRoute(builder: (_) => _CustomerPicker(billTotal)));
}

class _CustomerPicker extends StatefulWidget {
  final int billTotal;
  const _CustomerPicker(this.billTotal);
  @override
  State<_CustomerPicker> createState() => _CustomerPickerState();
}

class _CustomerPickerState extends State<_CustomerPicker> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    final list =
        app.shop.customers.values
            .where(
              (c) =>
                  q.isEmpty ||
                  c.name.toLowerCase().contains(q.toLowerCase()) ||
                  c.phone.contains(q),
            )
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name));
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: Text('${t('choose_customer')} · ${rs(widget.billTotal)}'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            autofocus: true,
            onChanged: (v) => setState(() => q = v),
            decoration: InputDecoration(
              hintText: t('search'),
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (final c in list)
            Card(
              child: ListTile(
                minTileHeight: 64,
                leading: CircleAvatar(
                  child: Text(c.name.isEmpty ? '?' : c.name[0]),
                ),
                title: Text(c.name, style: const TextStyle(fontSize: 18)),
                subtitle: Text(c.phone),
                trailing: _balanceText(app, c),
                onTap: () => Navigator.pop(context, c.id),
              ),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            icon: const Icon(Icons.person_add),
            label: Text(
              t('add_customer'),
              style: const TextStyle(fontSize: 17),
            ),
            onPressed: () async {
              final c = await addCustomer(context, name: q);
              if (c != null && context.mounted) Navigator.pop(context, c.id);
            },
          ),
        ],
      ),
    );
  }

  Widget _balanceText(AppState app, Customer c) {
    final bal = app.shop.customerBalance(c.id);
    final over =
        c.creditLimit != null && bal + widget.billTotal > c.creditLimit!;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          rs(bal),
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: kOrange,
            fontSize: 16,
          ),
        ),
        if (over)
          Text(
            app.t('over_limit'),
            style: const TextStyle(color: Color(0xFF9A2F1F), fontSize: 12),
          ),
      ],
    );
  }
}

Future<Customer?> addCustomer(BuildContext context, {String name = ''}) async {
  final app = AppScope.of(context);
  final t = app.t;
  final v = await askForm(
    context,
    title: t('add_customer'),
    fields: [
      FormFieldSpec('name', t('name'), initial: name),
      FormFieldSpec('phone', t('phone'), number: true),
      FormFieldSpec('opening', t('opening'), number: true),
    ],
  );
  if (v == null || v['name']!.trim().isEmpty) return null;
  final c = Customer(
    id: newId(),
    name: v['name']!.trim(),
    phone: v['phone']!.trim(),
    opening: toPaisa(v['opening']!),
  );
  app.run((s) => s.saveCustomer(c));
  return c;
}
