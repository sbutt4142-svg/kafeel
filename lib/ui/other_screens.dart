import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../app/app_state.dart';
import '../core/models.dart';
import '../core/shop.dart';
import 'product_form.dart';
import 'staff.dart';
import 'widgets.dart';

// ---------------- Today / reports ----------------

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});
  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  String period = 'day';
  final counted = TextEditingController();

  DayReport _report(AppState app) {
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final end = today.add(const Duration(days: 1));
    final from = switch (period) {
      'week' => today.subtract(const Duration(days: 6)),
      'month' => DateTime(n.year, n.month, 1),
      _ => today,
    };
    return app.shop.report(from, end);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    final r = _report(app);
    final diff = counted.text.isEmpty
        ? null
        : toPaisa(counted.text) - r.cashInDrawer;
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: Text(t('today'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'day', label: Text(t('day'))),
              ButtonSegment(value: 'week', label: Text(t('week'))),
              ButtonSegment(value: 'month', label: Text(t('month'))),
            ],
            selected: {period},
            onSelectionChanged: (s) => setState(() => period = s.first),
          ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.8,
            children: [
              StatTile(t('sales'), rs(r.netSales)),
              StatTile(t('cash_sales'), rs(r.cashSales)),
              StatTile(t('credit_given'), rs(r.creditSales)),
              StatTile(t('received'), rs(r.receivedFromCustomers)),
              StatTile(t('paid_dist'), rs(r.paidToDistributors)),
              StatTile(t('expenses'), rs(r.expenses)),
              if (r.dealIncome > 0)
                StatTile(t('deal_income'), rs(r.dealIncome), color: kGreen),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: kGreen,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t('profit'),
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
                Text(
                  rs(r.profit),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          if (period == 'day') ...[
            const SizedBox(height: 12),
            StatTile(t('drawer'), rs(r.cashInDrawer)),
            const SizedBox(height: 8),
            TextField(
              controller: counted,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(fontSize: 20),
              decoration: InputDecoration(
                labelText: t('counted'),
                filled: true,
                fillColor: Colors.white,
                border: const OutlineInputBorder(),
              ),
            ),
            if (diff != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '${t('difference')}: ${diff < 0 ? '-' : '+'}${rs(diff.abs())}',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: diff == 0 ? kGreen : kOrange,
                  ),
                ),
              ),
          ],
          const SizedBox(height: 12),
          if (r.salesBy.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              t('sales_by'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            for (final e in r.salesBy.entries)
              ListTile(
                dense: true,
                leading: const Icon(Icons.person_outline),
                title: Text(e.key),
                trailing: Text(
                  rs(e.value),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
          ],
          StatTile(t('stock_value'), rs(app.shop.stockValue())),
        ],
      ),
    );
  }
}

// ---------------- Products ----------------

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});
  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  String q = '';
  bool lowOnly = false;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    final low = app.shop.lowStock().map((p) => p.id).toSet();
    final list = app.shop
        .search(q)
        .where((p) => !lowOnly || low.contains(p.id))
        .toList();
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: Text(t('products')),
        actions: [
          IconButton(
            tooltip: t('order_list'),
            icon: const Icon(Icons.share),
            onPressed: () => _shareOrder(app),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: Text(t('add_product')),
        onPressed: () => _add(context),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
        children: [
          TextField(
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
          CheckboxListTile(
            value: lowOnly,
            title: Text('${t('low_stock')} (${low.length})'),
            onChanged: (v) => setState(() => lowOnly = v ?? false),
          ),
          for (final p in list)
            Card(
              child: ListTile(
                title: Text(
                  app.productName(p),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  '${p.nameEn} · ${p.barcode}${p.notForSale ? ' · ${t('not_for_sale')}' : ''}',
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      rs(p.salePrice),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${t('stock')} ${qtyText(app.shop.stockOf(p.id), p.unit)}',
                      style: TextStyle(
                        color: low.contains(p.id) ? kOrange : kMuted,
                      ),
                    ),
                  ],
                ),
                onTap: () => editProduct(context, existing: p),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _add(BuildContext context) async {
    final t = AppScope.of(context).t;
    final loose = await showModalBottomSheet<bool>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              minTileHeight: 60,
              leading: const Icon(Icons.qr_code),
              title: Text(t('add_product')),
              onTap: () => Navigator.pop(c, false),
            ),
            ListTile(
              minTileHeight: 60,
              leading: const Icon(Icons.scale),
              title: Text(t('add_loose')),
              onTap: () => Navigator.pop(c, true),
            ),
          ],
        ),
      ),
    );
    if (loose == null || !context.mounted) return;
    await editProduct(context, loose: loose);
  }

  void _shareOrder(AppState app) {
    final low = app.shop.lowStock();
    final byDist = <String, List<Product>>{};
    for (final p in low) {
      final d = app.shop.distributors[p.distributorId]?.name ?? '-';
      byDist.putIfAbsent(d, () => []).add(p);
    }
    final b = StringBuffer('${app.shopName}: order list\n');
    byDist.forEach((d, ps) {
      b.writeln('\n$d');
      for (final p in ps) {
        b.writeln(
          '- ${p.nameEn} (stock ${qtyText(app.shop.stockOf(p.id), p.unit)})',
        );
      }
    });
    SharePlus.instance.share(ShareParams(text: b.toString()));
  }
}

// ---------------- Expenses ----------------

class ExpensesScreen extends StatelessWidget {
  const ExpensesScreen({super.key});
  static const cats = ['rent', 'electricity', 'salary', 'transport', 'other'];

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    final list = app.shop.expenses.values.toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: Text(t('expenses'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            t('add_expense'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in cats)
                ActionChip(
                  padding: const EdgeInsets.all(12),
                  label: Text(t(c), style: const TextStyle(fontSize: 16)),
                  onPressed: () => _add(context, app, c),
                ),
            ],
          ),
          const SizedBox(height: 16),
          for (final e in list)
            Card(
              child: ListTile(
                leading: Text(DateFormat('d MMM').format(e.date)),
                title: Text(t(e.category)),
                subtitle: e.note.isEmpty ? null : Text(e.note),
                trailing: Text(
                  rs(e.amount),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _add(BuildContext context, AppState app, String cat) async {
    final t = app.t;
    final last =
        app.shop.expenses.values.where((e) => e.category == cat).toList()
          ..sort((a, b) => a.date.compareTo(b.date));
    final v = await askForm(
      context,
      title: t(cat),
      fields: [
        FormFieldSpec(
          'a',
          t('amount_rs'),
          number: true,
          initial: last.isEmpty
              ? ''
              : (last.last.amount / 100).toStringAsFixed(0),
        ),
        FormFieldSpec('n', t('note')),
      ],
    );
    if (v == null) return;
    final a = toPaisa(v['a']!);
    if (a <= 0) return;
    app.run(
      (s) => s.addExpense(
        Expense(
          id: newId(),
          date: DateTime.now(),
          category: cat,
          amount: a,
          note: v['n']!,
        ),
      ),
    );
  }
}

// ---------------- Returns ----------------

class ReturnsScreen extends StatefulWidget {
  const ReturnsScreen({super.key});
  @override
  State<ReturnsScreen> createState() => _ReturnsScreenState();
}

class _ReturnsScreenState extends State<ReturnsScreen> {
  bool toDistributor = false;
  String? partyId;
  Product? product;
  final qty = TextEditingController(text: '1');

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    final parties = toDistributor
        ? [for (final d in app.shop.distributors.values) (d.id, d.name)]
        : [for (final c in app.shop.customers.values) (c.id, c.name)];
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: Text(t('returns'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, label: Text(t('customer_return'))),
              ButtonSegment(value: true, label: Text(t('distributor_return'))),
            ],
            selected: {toDistributor},
            onSelectionChanged: (s) => setState(() {
              toDistributor = s.first;
              partyId = null;
            }),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            key: ValueKey(toDistributor),
            initialValue: partyId,
            decoration: InputDecoration(
              labelText: toDistributor ? t('distributor') : t('customers'),
              filled: true,
              fillColor: Colors.white,
              border: const OutlineInputBorder(),
            ),
            items: [
              if (!toDistributor)
                DropdownMenuItem(value: null, child: Text(t('cash_customer'))),
              for (final p in parties)
                DropdownMenuItem(value: p.$1, child: Text(p.$2)),
            ],
            onChanged: (v) => setState(() => partyId = v),
          ),
          const SizedBox(height: 12),
          if (product == null)
            ScanBox(
              onCode: (c) =>
                  setState(() => product = app.shop.productByBarcode(c)),
              onPick: (p) => setState(() => product = p),
            )
          else
            Card(
              child: ListTile(
                title: Text(
                  app.productName(product!),
                  style: const TextStyle(fontSize: 18),
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => product = null),
                ),
              ),
            ),
          const SizedBox(height: 12),
          TextField(
            controller: qty,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(fontSize: 20),
            decoration: InputDecoration(
              labelText: t('qty'),
              filled: true,
              fillColor: Colors.white,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            onPressed: () {
              final q = double.tryParse(qty.text) ?? 0;
              if (product == null || q <= 0) return;
              if (toDistributor && partyId == null) return;
              final r = app.run(
                (s) => toDistributor
                    ? s.distributorReturn(product!, q, partyId!)
                    : s.customerReturn(product!, q, customerId: partyId),
              );
              toast(context, '${t('returns')}: ${rs(r.value)}');
              setState(() {
                product = null;
                qty.text = '1';
              });
            },
            child: Text(t('save'), style: const TextStyle(fontSize: 18)),
          ),
        ],
      ),
    );
  }
}

// ---------------- Settings ----------------

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: Text(t('settings'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const StaffCard(),
          const SizedBox(height: 8),
          ListTile(
            title: Text(t('shop_name')),
            subtitle: Text(app.shopName),
            trailing: const Icon(Icons.edit),
            onTap: () async {
              final v = await askForm(
                context,
                title: t('shop_name'),
                fields: [
                  FormFieldSpec('n', t('shop_name'), initial: app.shopName),
                ],
              );
              if (v != null && v['n']!.trim().isNotEmpty) {
                app.updateSettings({'shopName': v['n']!.trim()});
              }
            },
          ),
          const ListTile(
            title: Text('Version'),
            subtitle: Text(
              'KAFEEL build ${String.fromEnvironment('KAFEEL_BUILD', defaultValue: 'dev')}',
            ),
          ),
          SwitchListTile(
            title: Text(t('language')),
            subtitle: Text(app.urdu ? 'اردو' : 'English'),
            value: app.urdu,
            onChanged: (v) => app.updateSettings({'urdu': v}),
          ),
        ],
      ),
    );
  }
}

// ---------------- Expiry ----------------

class ExpiryScreen extends StatelessWidget {
  const ExpiryScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    final today = DateTime.now();
    final list = app.shop.expiringSoon(days: 30);
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: Text(t('expiring'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(t('nothing'), textAlign: TextAlign.center),
            ),
          for (final b in list)
            Builder(
              builder: (_) {
                final p = app.shop.products[b.productId];
                final days =
                    DateTime(b.expiry!.year, b.expiry!.month, b.expiry!.day)
                        .difference(
                          DateTime(today.year, today.month, today.day),
                        )
                        .inDays;
                final gone = days < 0;
                return Card(
                  color: gone ? const Color(0xFFFBE3E0) : Colors.white,
                  child: ListTile(
                    title: Text(
                      p == null ? '-' : app.productName(p),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      '${t('stock')} ${qtyText(b.qtyLeft, p?.unit ?? Unit.piece)} · '
                      '${DateFormat('d MMM yyyy').format(b.expiry!)}',
                    ),
                    trailing: Text(
                      gone ? t('expired') : '$days ${t('expires_in')}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: gone ? const Color(0xFF9A2F1F) : kOrange,
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
