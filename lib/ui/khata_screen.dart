import 'dart:convert';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../app/app_state.dart';
import '../app/l10n.dart';
import '../core/models.dart';
import 'customer_form.dart';
import 'deals_screen.dart';
import 'delivery_screen.dart';
import 'widgets.dart';

final _date = DateFormat('d MMM');

class KhataScreen extends StatelessWidget {
  const KhataScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: kBg,
        appBar: AppBar(
          title: Text(t('khata')),
          bottom: TabBar(
            tabs: [
              Tab(text: t('customers_owe')),
              Tab(text: t('you_owe')),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _list(context, app, customers: true),
            _list(context, app, customers: false),
          ],
        ),
      ),
    );
  }

  Widget _list(BuildContext context, AppState app, {required bool customers}) {
    final t = app.t;
    final rows = customers
        ? [
            for (final c in app.shop.customers.values)
              (c.id, c.name, c.phone, app.shop.customerBalance(c.id)),
          ]
        : [
            for (final d in app.shop.distributors.values)
              (d.id, d.name, d.company, app.shop.distributorBalance(d.id)),
          ];
    rows.sort((a, b) => b.$4.compareTo(a.$4));
    final total = rows.fold(0, (a, r) => a + (r.$4 > 0 ? r.$4 : 0));
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        StatTile(t('total'), rs(total), color: kOrange),
        const SizedBox(height: 8),
        for (final r in rows)
          Card(
            child: ListTile(
              minTileHeight: 64,
              title: Text(
                r.$2,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(r.$3),
              trailing: Text(
                rs(r.$4),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => customers
                      ? CustomerDetail(r.$1)
                      : DistributorDetail(r.$1),
                ),
              ),
            ),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
          ),
          icon: const Icon(Icons.add),
          label: Text(customers ? t('add_customer') : t('add_distributor')),
          onPressed: () =>
              customers ? addCustomer(context) : addDistributor(context),
        ),
      ],
    );
  }
}

class CustomerDetail extends StatelessWidget {
  final String id;
  const CustomerDetail(this.id, {super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    final c = app.shop.customers[id]!;
    final bal = app.shop.customerBalance(id);
    final entries = <(DateTime, String, int)>[
      for (final s in app.shop.sales.values)
        if (s.customerId == id && !s.cancelled)
          (s.date, '${t('sale')} (${s.lines.length} ${t('items')})', s.total),
      for (final p in app.shop.payments.values)
        if (p.party == Party.customer && p.partyId == id)
          (p.date, t('received'), -p.amount),
      for (final r in app.shop.returns.values)
        if (r.party == Party.customer && r.partyId == id)
          (r.date, t('returns'), -r.value),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: Text(c.name)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          StatTile(t('balance'), rs(bal), color: kOrange),
          const SizedBox(height: 10),
          _details(context, t, c),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: BigButton(
                  'receive',
                  Icons.call_received,
                  () => _receive(context, app),
                  filled: true,
                  height: 70,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: BigButton('remind', Icons.share, () {
                  SharePlus.instance.share(
                    ShareParams(
                      text:
                          '${app.shopName}\n${c.name}, your khata balance is ${rs(bal)}. Thank you.\n'
                          '${c.name}، آپ کا بقایا ${rs(bal)} ہے۔ شکریہ',
                    ),
                  );
                }, height: 70),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (c.opening != 0) _row(t('opening'), '', c.opening),
          for (final e in entries) _row(_date.format(e.$1), e.$2, e.$3),
        ],
      ),
    );
  }

  Widget _details(BuildContext context, L10n t, Customer c) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (c.phone.isNotEmpty) Text('${t('phone')}: ${c.phone}'),
          if (c.address.isNotEmpty) Text('${t('address')}: ${c.address}'),
          if (c.cnic.isNotEmpty) Text('${t('cnic')}: ${c.cnic}'),
          if (c.cnicPhoto.isNotEmpty) ...[
            const SizedBox(height: 8),
            GestureDetector(
              onTap: () => showDialog<void>(
                context: context,
                builder: (_) => Dialog(
                  child: InteractiveViewer(
                    child: Image.memory(base64Decode(c.cnicPhoto)),
                  ),
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.memory(
                  base64Decode(c.cnicPhoto),
                  height: 120,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );

  Widget _row(String date, String what, int amount) => Card(
    child: ListTile(
      leading: Text(date),
      title: Text(what),
      trailing: Text(
        amount < 0 ? '- ${rs(-amount)}' : rs(amount),
        style: TextStyle(
          fontWeight: FontWeight.w700,
          color: amount < 0 ? kGreen : kInk,
        ),
      ),
    ),
  );

  Future<void> _receive(BuildContext context, AppState app) async {
    final t = app.t;
    final v = await askForm(
      context,
      title: t('receive'),
      fields: [
        FormFieldSpec('a', t('amount_rs'), number: true),
        FormFieldSpec('m', t('method'), initial: 'cash'),
      ],
    );
    if (v == null) return;
    final amount = toPaisa(v['a']!);
    if (amount <= 0) return;
    app.run(
      (s) => s.addPayment(
        Payment(
          id: newId(),
          date: DateTime.now(),
          party: Party.customer,
          partyId: id,
          amount: amount,
          method: v['m']!,
        ),
      ),
    );
  }
}

class DistributorDetail extends StatelessWidget {
  final String id;
  const DistributorDetail(this.id, {super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    final d = app.shop.distributors[id]!;
    final bills = app.shop.distributorBills(id).reversed.toList();
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: Text(d.name)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          StatTile(
            t('balance'),
            rs(app.shop.distributorBalance(id)),
            color: kOrange,
          ),
          const SizedBox(height: 10),
          if (app.isOwner)
            BigButton(
              'pay',
              Icons.call_made,
              () => _pay(context, app),
              filled: true,
              height: 70,
            ),
          if (app.isOwner) ...[
            const SizedBox(height: 10),
            BigButton(
              'deals',
              Icons.handshake_outlined,
              () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => DealsScreen(distributorId: id),
                ),
              ),
              height: 60,
            ),
          ],
          const SizedBox(height: 10),
          Text(
            t('bills'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          for (final b in bills)
            Card(
              child: ListTile(
                title: Text('${_date.format(b.bill.date)}  ${b.bill.billNo}'),
                subtitle: Text(
                  '${t('total')} ${rs(b.bill.total)} · ${t('paid')} ${rs(b.paid)}',
                ),
                trailing: Chip(
                  label: Text(
                    b.isPaid
                        ? t('paid')
                        : b.isPart
                        ? t('part')
                        : t('unpaid'),
                  ),
                  backgroundColor: b.isPaid
                      ? const Color(0xFFE6F1EC)
                      : const Color(0xFFFFF1E3),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Pay a distributor. Unpaid bills are ticked oldest first; the shopkeeper
  /// can untick any.
  Future<void> _pay(BuildContext context, AppState app) async {
    final t = app.t;
    final unpaid = app.shop
        .distributorBills(id)
        .where((b) => b.due > 0)
        .toList();
    final ctrl = TextEditingController();
    final ticked = <String>{for (final b in unpaid) b.bill.id};
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          final sum = unpaid
              .where((b) => ticked.contains(b.bill.id))
              .fold(0, (a, b) => a + b.due);
          if (ctrl.text.isEmpty || ctrl.text == '0') {
            ctrl.text = (sum / 100).toStringAsFixed(0);
          }
          return AlertDialog(
            title: Text(t('pay')),
            content: SizedBox(
              width: 360,
              child: ListView(
                shrinkWrap: true,
                children: [
                  TextField(
                    controller: ctrl,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(fontSize: 20),
                    decoration: InputDecoration(
                      labelText: t('amount_rs'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  for (final b in unpaid)
                    CheckboxListTile(
                      value: ticked.contains(b.bill.id),
                      title: Text(
                        '${_date.format(b.bill.date)} ${b.bill.billNo}',
                      ),
                      subtitle: Text(rs(b.due)),
                      onChanged: (v) => set(() {
                        v == true
                            ? ticked.add(b.bill.id)
                            : ticked.remove(b.bill.id);
                        final s = unpaid
                            .where((x) => ticked.contains(x.bill.id))
                            .fold(0, (a, x) => a + x.due);
                        ctrl.text = (s / 100).toStringAsFixed(0);
                      }),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text(t('cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: Text(t('pay')),
              ),
            ],
          );
        },
      ),
    );
    if (ok != true) return;
    final amount = toPaisa(ctrl.text);
    if (amount <= 0) return;
    // Spread the amount over the ticked bills, oldest first.
    final alloc = <String, int>{};
    var left = amount;
    for (final b in unpaid) {
      if (left <= 0 || !ticked.contains(b.bill.id)) continue;
      final take = b.due < left ? b.due : left;
      alloc[b.bill.id] = take;
      left -= take;
    }
    app.run(
      (s) => s.addPayment(
        Payment(
          id: newId(),
          date: DateTime.now(),
          party: Party.distributor,
          partyId: id,
          amount: amount,
          allocations: alloc,
        ),
      ),
    );
  }
}
