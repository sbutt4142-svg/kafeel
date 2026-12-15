import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/models.dart';
import 'product_form.dart';
import 'widgets.dart';

class DeliveryScreen extends StatefulWidget {
  /// Filled in when a market order is received into stock.
  final Distributor? distributor;
  final List<PurchaseLine> lines;
  final String billNo;
  final List<String> missing;
  const DeliveryScreen({
    super.key,
    this.distributor,
    this.lines = const [],
    this.billNo = '',
    this.missing = const [],
  });
  @override
  State<DeliveryScreen> createState() => _DeliveryScreenState();
}

class _DeliveryScreenState extends State<DeliveryScreen> {
  Distributor? dist;
  final billNo = TextEditingController();
  final List<PurchaseLine> lines = [];

  final List<BillAdjustment> adjustments = [];
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    lines.addAll(widget.lines);
    billNo.text = widget.billNo;
    final d = widget.distributor;
    if (d != null) {
      dist = d;
      adjustments.addAll(AppScope.of(context).shop.usualAdjustments(d.id));
    }
  }

  int get linesTotal => lines.fold(0, (a, l) => a + l.total);

  /// Percent rows follow the product total as lines are added.
  List<BillAdjustment> get liveAdjustments => [
    for (final a in adjustments) a.forTotal(linesTotal),
  ];
  int get total => linesTotal + liveAdjustments.fold(0, (a, x) => a + x.amount);

  /// Adds a tax (added to the bill) or a discount (taken off), in Rs or %.
  Future<void> _addAdjustment({required bool tax}) async {
    final t = AppScope.of(context).t;
    final label = TextEditingController(text: tax ? 'WHT' : t('discount'));
    final value = TextEditingController();
    var percent = tax;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(tax ? t('add_tax') : t('add_bill_discount')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: label,
                decoration: InputDecoration(
                  labelText: t('name'),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Rs')),
                  ButtonSegment(value: true, label: Text('%')),
                ],
                selected: {percent},
                onSelectionChanged: (s) => set(() => percent = s.first),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: value,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: const TextStyle(fontSize: 24),
                textAlign: TextAlign.center,
                decoration: InputDecoration(
                  suffixText: percent ? '%' : 'Rs',
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(t('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Icon(Icons.check),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final n = double.tryParse(value.text.trim()) ?? 0;
    if (n <= 0) return;
    // Percent is of the product total, as on company bills.
    final amount = percent
        ? (linesTotal * n / 100).round()
        : toPaisa(value.text);
    final name = label.text.trim().isEmpty
        ? (tax ? 'Tax' : t('discount'))
        : label.text.trim();
    setState(
      () => adjustments.add(
        BillAdjustment(
          percent ? '$name ${value.text.trim()}%' : name,
          tax ? amount : -amount,
          percent: percent ? n : 0,
        ),
      ),
    );
  }

  Future<void> _pickDistributor() async {
    final app = AppScope.of(context);
    final t = app.t;
    final picked = await showModalBottomSheet<Distributor>(
      context: context,
      builder: (c) => ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Text(
            t('pick_distributor'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          for (final d in app.shop.distributors.values)
            ListTile(
              minTileHeight: 56,
              title: Text(d.name, style: const TextStyle(fontSize: 18)),
              subtitle: Text(d.company),
              onTap: () => Navigator.pop(c, d),
            ),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            icon: const Icon(Icons.add),
            label: Text(t('add_distributor')),
            onPressed: () async {
              final d = await addDistributor(context);
              if (d != null && c.mounted) Navigator.pop(c, d);
            },
          ),
        ],
      ),
    );
    if (picked == null) return;
    setState(() {
      dist = picked;
      adjustments
        ..clear()
        ..addAll(app.shop.usualAdjustments(picked.id));
    });
  }

  Future<void> _code(String code) async {
    final app = AppScope.of(context);
    var p = app.shop.productByBarcode(code);
    p ??= await editProduct(context, barcode: code, distributorId: dist?.id);
    if (p != null) await _addLine(p);
  }

  Future<void> _addLine(Product p) async {
    final app = AppScope.of(context);
    final t = app.t;
    final v = await askForm(
      context,
      title: '${app.productName(p)}\n${t('sale_price')}: ${rs(p.salePrice)}',
      fields: [
        FormFieldSpec('qty', t('qty'), number: true),
        FormFieldSpec('free', t('free_qty'), number: true),
        FormFieldSpec(
          'price',
          t('price'),
          number: true,
          initial: p.lastCost == 0 ? '' : (p.lastCost / 100).toStringAsFixed(0),
        ),
        FormFieldSpec('exp', t('expiry_hint')),
      ],
    );
    if (v == null) return;
    final expText = v['exp']!.trim();
    final expiry = expText.isEmpty ? null : parseExpiry(expText);
    if (expText.isNotEmpty && expiry == null && mounted) {
      toast(context, t('expiry_wrong'));
      return;
    }
    final qty = double.tryParse(v['qty']!) ?? 0;
    final free = double.tryParse(v['free']!) ?? 0;
    if (qty + free <= 0) return;
    final price = toPaisa(v['price']!);
    setState(
      () => lines.add(
        PurchaseLine(
          productId: p.id,
          qty: qty,
          freeQty: free,
          unitPrice: qty == 0 ? 0 : price,
          expiry: expiry,
        ),
      ),
    );
  }

  Future<void> _save(String mode) async {
    final app = AppScope.of(context);
    final t = app.t;
    if (dist == null || lines.isEmpty) return;
    var paid = 0;
    if (mode == 'now') paid = total;
    if (mode == 'part') {
      final v = await askForm(
        context,
        title: t('part_paid'),
        fields: [FormFieldSpec('a', t('paid_amount'), number: true)],
      );
      if (v == null) return;
      paid = toPaisa(v['a']!).clamp(0, total);
    }
    final bill = PurchaseBill(
      id: newId(),
      distributorId: dist!.id,
      billNo: billNo.text.trim(),
      date: DateTime.now(),
      lines: List.of(lines),
      adjustments: liveAdjustments,
      paidNow: paid,
    );
    final changed = app.run((s) => s.receiveDelivery(bill));
    for (final e in changed.entries) {
      if (!mounted) return;
      await _offerPriceUpdate(app.shop.products[e.key]!, e.value);
    }
    if (!mounted) return;
    toast(context, '${t('delivery')}: ${rs(bill.total)}');
    Navigator.pop(context);
  }

  /// Purchase price changed: suggest a selling price that keeps the same margin.
  Future<void> _offerPriceUpdate(Product p, int oldCost) async {
    final app = AppScope.of(context);
    final t = app.t;
    final suggested = p.salePrice + (p.lastCost - oldCost);
    final ctrl = TextEditingController(
      text: (suggested / 100).toStringAsFixed(0),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${t('price_changed')}: ${app.productName(p)}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${rs(oldCost)} → ${rs(p.lastCost)}',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text('${t('sale_price')}: ${rs(p.salePrice)}'),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.number,
              style: const TextStyle(fontSize: 20),
              decoration: InputDecoration(
                labelText: t('sale_price'),
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(t('keep_price')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(t('update_price')),
          ),
        ],
      ),
    );
    if (ok == true) {
      p.salePrice = toPaisa(ctrl.text);
      app.run((s) => s.saveProduct(p));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: Text(t('delivery'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              minTileHeight: 64,
              leading: const Icon(
                Icons.local_shipping,
                color: kGreen,
                size: 32,
              ),
              title: Text(
                dist?.name ?? t('pick_distributor'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: dist == null
                  ? null
                  : Text(
                      '${t('balance')}: ${rs(app.shop.distributorBalance(dist!.id))}',
                    ),
              trailing: const Icon(Icons.expand_more),
              onTap: _pickDistributor,
            ),
          ),
          if (dist != null) ...[
            const SizedBox(height: 8),
            TextField(
              controller: billNo,
              decoration: InputDecoration(
                labelText: t('bill_no'),
                filled: true,
                fillColor: Colors.white,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            if (widget.missing.isNotEmpty)
              Card(
                color: const Color(0xFFFFF1E3),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    '${t('not_in_products')}:\n${widget.missing.join('\n')}',
                    style: const TextStyle(fontSize: 15),
                  ),
                ),
              ),
            ScanBox(onCode: _code, onPick: _addLine),
            const SizedBox(height: 8),
            for (final l in lines) _lineTile(app, l),
            if (lines.isNotEmpty) ...[
              const SizedBox(height: 4),
              for (final (i, a) in liveAdjustments.indexed)
                Card(
                  color: a.amount < 0
                      ? const Color(0xFFE6F1EC)
                      : const Color(0xFFFFF1E3),
                  child: ListTile(
                    title: Text(a.label),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          a.amount < 0
                              ? '- ${rs(-a.amount)}'
                              : '+ ${rs(a.amount)}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () =>
                              setState(() => adjustments.removeAt(i)),
                        ),
                      ],
                    ),
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      icon: const Icon(Icons.remove_circle_outline),
                      label: Text(t('add_bill_discount')),
                      onPressed: () => _addAdjustment(tax: false),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      icon: const Icon(Icons.add_circle_outline),
                      label: Text(t('add_tax')),
                      onPressed: () => _addAdjustment(tax: true),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
      bottomNavigationBar: dist == null
          ? null
          : SafeArea(
              child: Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Text(
                          t('bill_total'),
                          style: const TextStyle(fontSize: 15, color: kMuted),
                        ),
                        const Spacer(),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              rs(total),
                              style: const TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: BigButton(
                            'paid_now',
                            Icons.check_circle,
                            () => _save('now'),
                            filled: true,
                            height: 60,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: BigButton(
                            'pay_later',
                            Icons.schedule,
                            () => _save('later'),
                            filled: true,
                            color: kOrange,
                            height: 60,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: BigButton(
                            'part_paid',
                            Icons.pie_chart,
                            () => _save('part'),
                            height: 60,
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

  Widget _lineTile(AppState app, PurchaseLine l) {
    final p = app.shop.products[l.productId]!;
    final t = app.t;
    final exp = l.expiry == null
        ? ''
        : ' · exp ${l.expiry!.month.toString().padLeft(2, '0')}-${l.expiry!.year}';
    final free = l.freeQty > 0
        ? ' + ${qtyText(l.freeQty, p.unit)} ${t('free')}'
        : '';
    return Card(
      child: ListTile(
        title: Text(
          app.productName(p),
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${qtyText(l.qty, p.unit)}$free$exp × ${rs(l.unitPrice)}',
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              rs(l.total),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => setState(() => lines.remove(l)),
            ),
          ],
        ),
      ),
    );
  }
}

Future<Distributor?> addDistributor(BuildContext context) async {
  final app = AppScope.of(context);
  final t = app.t;
  final v = await askForm(
    context,
    title: t('add_distributor'),
    fields: [
      FormFieldSpec('name', t('name')),
      FormFieldSpec('company', 'Company'),
      FormFieldSpec('phone', t('phone'), number: true),
      FormFieldSpec('opening', t('opening'), number: true),
    ],
  );
  if (v == null || v['name']!.trim().isEmpty) return null;
  final d = Distributor(
    id: newId(),
    name: v['name']!.trim(),
    company: v['company']!.trim(),
    phone: v['phone']!.trim(),
    opening: toPaisa(v['opening']!),
  );
  app.run((s) => s.saveDistributor(d));
  return d;
}
