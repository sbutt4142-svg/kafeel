import 'dart:convert';

import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/models.dart';
import 'delivery_screen.dart';
import 'widgets.dart';

final _month = DateFormat('MMM yyyy');
final _day = DateFormat('d MMM yyyy');

String _mm(DateTime d) => '${d.month.toString().padLeft(2, '0')}-${d.year}';

/// MM-YYYY to the first day of that month, or null.
DateTime? _parseMonth(String text) {
  final d = parseExpiry(text);
  return d == null ? null : DateTime(d.year, d.month);
}

/// Every company deal (shelf rent, target bonus) with what is still due.
/// Pass [distributorId] to show one company's deals only.
class DealsScreen extends StatelessWidget {
  final String? distributorId;
  const DealsScreen({super.key, this.distributorId});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    final shop = app.shop;
    final deals =
        shop.deals.values
            .where(
              (d) => distributorId == null || d.distributorId == distributorId,
            )
            .toList()
          ..sort((a, b) => shop.dealPending(b).compareTo(shop.dealPending(a)));
    final owe = deals.fold(0, (a, d) {
      final p = shop.dealPending(d);
      return p > 0 ? a + p : a;
    });
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: Text(t('deals'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          StatTile(t('companies_owe'), rs(owe), color: kGreen),
          const SizedBox(height: 10),
          BigButton(
            'add_deal',
            Icons.handshake_outlined,
            () => editDeal(context, distributorId: distributorId),
            filled: true,
            height: 64,
          ),
          const SizedBox(height: 8),
          if (deals.isEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                t('deals_help'),
                style: const TextStyle(color: kMuted, fontSize: 15),
              ),
            ),
          for (final d in deals) _DealCard(d),
        ],
      ),
    );
  }
}

class _DealCard extends StatelessWidget {
  final Deal d;
  const _DealCard(this.d);
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    final shop = app.shop;
    final pending = shop.dealPending(d);
    final company = shop.distributors[d.distributorId]?.name ?? '?';
    return Card(
      child: ListTile(
        onTap: () =>
            Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => DealDetail(d.id))),
        title: Text(
          '$company · ${t(d.kind)}',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          '${rs(d.amount)} / ${t('month')}'
          '${d.isTarget ? ' · ${t('target')} ${rs(d.target)}' : ''}\n'
          '${t('earned')} ${rs(shop.dealEarned(d))} · '
          '${t('got')} ${rs(shop.dealReceived(d))}',
        ),
        isThreeLine: true,
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(t('pending'), style: const TextStyle(fontSize: 12)),
            Text(
              rs(pending),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: pending > 0 ? kOrange : kGreen,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DealDetail extends StatelessWidget {
  final String id;
  const DealDetail(this.id, {super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    final shop = app.shop;
    final d = shop.deals[id];
    if (d == null) return const Scaffold();
    final company = shop.distributors[d.distributorId]?.name ?? '?';
    final months = shop.dealMonths(d);
    final receipts =
        shop.dealReceipts.values.where((x) => x.dealId == id).toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    final pending = shop.dealPending(d);
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: Text('$company · ${t(d.kind)}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => editDeal(context, deal: d),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _delete(context, app, d),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(child: StatTile(t('earned'), rs(shop.dealEarned(d)))),
              const SizedBox(width: 8),
              Expanded(
                child: StatTile(
                  t('got'),
                  rs(shop.dealReceived(d)),
                  color: kGreen,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: StatTile(
                  t('pending'),
                  rs(pending),
                  color: pending > 0 ? kOrange : kGreen,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          BigButton(
            'mark_received',
            Icons.call_received,
            () => _receive(context, app, d),
            filled: true,
            height: 64,
          ),
          if (d.note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(d.note, style: const TextStyle(fontSize: 15)),
            ),
          if (d.photo.isNotEmpty) ...[
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () => showDialog<void>(
                context: context,
                builder: (_) => Dialog(
                  child: InteractiveViewer(
                    child: Image.memory(base64Decode(d.photo)),
                  ),
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(
                  base64Decode(d.photo),
                  height: 140,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          for (final m in months)
            Card(
              child: ListTile(
                title: Text(_month.format(m.month)),
                subtitle: d.isTarget
                    ? Text(
                        '${t('purchases_month')} ${rs(m.purchases)} / ${rs(d.target)}'
                        '${m.earned == 0 && m == months.first ? '\n${rs(d.target - m.purchases)} ${t('to_go')}' : ''}',
                      )
                    : null,
                trailing: Text(
                  m.earned > 0 ? rs(m.earned) : t('not_achieved'),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: m.earned > 0 ? kGreen : kMuted,
                  ),
                ),
              ),
            ),
          if (receipts.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              t('got'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            for (final x in receipts)
              Card(
                child: ListTile(
                  title: Text(rs(x.amount)),
                  subtitle: Text(
                    '${_day.format(x.date)} · '
                    '${x.how == 'bill' ? t('in_bill') : t('cash')}',
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _receive(BuildContext context, AppState app, Deal d) async {
    final t = app.t;
    final pending = app.shop.dealPending(d);
    final ctrl = TextEditingController(
      text: pending > 0 ? (pending / 100).toStringAsFixed(0) : '',
    );
    var how = 'cash';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(t('mark_received')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: ctrl,
                keyboardType: TextInputType.number,
                autofocus: true,
                style: const TextStyle(fontSize: 20),
                decoration: InputDecoration(
                  labelText: t('amount_rs'),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Text(t('how_received')),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'cash', label: Text(t('cash'))),
                  ButtonSegment(value: 'bill', label: Text(t('in_bill'))),
                ],
                selected: {how},
                onSelectionChanged: (s) => set(() => how = s.first),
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
              child: Text(t('save')),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final amount = toPaisa(ctrl.text);
    if (amount <= 0) return;
    app.run(
      (s) => s.addDealReceipt(
        DealReceipt(
          id: newId(),
          dealId: d.id,
          date: DateTime.now(),
          amount: amount,
          how: how,
        ),
      ),
    );
  }

  Future<void> _delete(BuildContext context, AppState app, Deal d) async {
    final t = app.t;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${t('delete')}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(t('delete')),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    Navigator.pop(context);
    app.run((s) => s.deleteDeal(d.id));
  }
}

/// New deal, or edit [deal].
Future<void> editDeal(
  BuildContext context, {
  Deal? deal,
  String? distributorId,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => _DealForm(deal: deal, distributorId: distributorId),
  ),
);

class _DealForm extends StatefulWidget {
  final Deal? deal;
  final String? distributorId;
  const _DealForm({this.deal, this.distributorId});
  @override
  State<_DealForm> createState() => _DealFormState();
}

class _DealFormState extends State<_DealForm> {
  late String? distributorId =
      widget.deal?.distributorId ?? widget.distributorId;
  late String kind = widget.deal?.kind ?? 'shelf_rent';
  late final amount = TextEditingController(
    text: widget.deal == null
        ? ''
        : (widget.deal!.amount / 100).toStringAsFixed(0),
  );
  late final target = TextEditingController(
    text: widget.deal == null || widget.deal!.target == 0
        ? ''
        : (widget.deal!.target / 100).toStringAsFixed(0),
  );
  late final start = TextEditingController(
    text: _mm(widget.deal?.start ?? DateTime.now()),
  );
  late final end = TextEditingController(
    text: widget.deal?.end == null ? '' : _mm(widget.deal!.end!),
  );
  late final note = TextEditingController(text: widget.deal?.note ?? '');
  late String photo = widget.deal?.photo ?? '';
  bool tried = false;

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final f = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1400,
        imageQuality: 60,
      );
      if (f == null) return;
      final bytes = await f.readAsBytes();
      setState(() => photo = base64Encode(bytes));
    } catch (e) {
      if (mounted) toast(context, 'Photo: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    final companies = app.shop.distributors.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    final isTarget = kind == 'target';
    InputDecoration dec(String label, {String? error}) => InputDecoration(
      labelText: label,
      errorText: error,
      border: const OutlineInputBorder(),
      filled: true,
      fillColor: Colors.white,
    );
    final startOk = _parseMonth(start.text) != null;
    final endOk = end.text.trim().isEmpty || _parseMonth(end.text) != null;
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: Text(t('add_deal'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            t('deals_help'),
            style: const TextStyle(color: kMuted, fontSize: 14),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: distributorId,
                  isExpanded: true,
                  decoration: dec(
                    '${t('distributor')} *',
                    error: tried && distributorId == null
                        ? t('required')
                        : null,
                  ),
                  items: [
                    for (final d in companies)
                      DropdownMenuItem(value: d.id, child: Text(d.name)),
                  ],
                  onChanged: (v) => setState(() => distributorId = v),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add_business_outlined),
                tooltip: t('add_distributor'),
                onPressed: () async {
                  final d = await addDistributor(context);
                  if (d != null) setState(() => distributorId = d.id);
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: [
              for (final k in Deal.kinds)
                ButtonSegment(value: k, label: Text(t(k))),
            ],
            selected: {kind},
            onSelectionChanged: (s) => setState(() => kind = s.first),
          ),
          const SizedBox(height: 12),
          if (isTarget) ...[
            TextField(
              controller: target,
              keyboardType: TextInputType.number,
              style: const TextStyle(fontSize: 18),
              decoration: dec(
                '${t('target_amount')} *',
                error: tried && toPaisa(target.text) <= 0
                    ? t('required')
                    : null,
              ),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: amount,
            keyboardType: TextInputType.number,
            style: const TextStyle(fontSize: 18),
            decoration: dec(
              '${t(isTarget ? 'bonus_amount' : 'monthly_amount')} *',
              error: tried && toPaisa(amount.text) <= 0 ? t('required') : null,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: start,
                  onChanged: (_) => setState(() {}),
                  decoration: dec(
                    t('start_month'),
                    error: tried && !startOk ? t('month_wrong') : null,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: end,
                  onChanged: (_) => setState(() {}),
                  decoration: dec(
                    t('end_month'),
                    error: tried && !endOk ? t('month_wrong') : null,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(controller: note, maxLines: 2, decoration: dec(t('note'))),
          const SizedBox(height: 12),
          Text(
            t('contract_photo'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          if (photo.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(
                base64Decode(photo),
                height: 160,
                fit: BoxFit.cover,
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text(t('take_photo')),
                  onPressed: () => _pickPhoto(ImageSource.camera),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text(t('gallery')),
                  onPressed: () => _pickPhoto(ImageSource.gallery),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(60),
              backgroundColor: kGreen,
            ),
            onPressed: () => _save(app),
            child: Text(t('save'), style: const TextStyle(fontSize: 20)),
          ),
        ],
      ),
    );
  }

  void _save(AppState app) {
    final a = toPaisa(amount.text);
    final tg = kind == 'target' ? toPaisa(target.text) : 0;
    final s = _parseMonth(start.text);
    final e = end.text.trim().isEmpty ? null : _parseMonth(end.text);
    final bad =
        distributorId == null ||
        a <= 0 ||
        (kind == 'target' && tg <= 0) ||
        s == null ||
        (end.text.trim().isNotEmpty && e == null);
    if (bad) {
      setState(() => tried = true);
      return;
    }
    final d = widget.deal;
    final deal = Deal(
      id: d?.id ?? newId(),
      distributorId: distributorId!,
      kind: kind,
      note: note.text.trim(),
      amount: a,
      target: tg,
      start: s,
      end: e,
      photo: photo,
    );
    app.run((x) => x.saveDeal(deal));
    Navigator.pop(context);
  }
}
