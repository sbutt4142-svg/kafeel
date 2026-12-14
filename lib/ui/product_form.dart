import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/models.dart';
import 'widgets.dart';

/// Add or edit a product. For a new loose item pass [loose] and no barcode:
/// the app makes one.
Future<Product?> editProduct(
  BuildContext context, {
  Product? existing,
  String? barcode,
  bool loose = false,
  String? distributorId,
}) {
  return Navigator.of(context).push<Product>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _ProductForm(
        existing: existing,
        barcode: barcode,
        loose: loose,
        distributorId: distributorId,
      ),
    ),
  );
}

class _ProductForm extends StatefulWidget {
  final Product? existing;
  final String? barcode;
  final bool loose;
  final String? distributorId;
  const _ProductForm({
    this.existing,
    this.barcode,
    required this.loose,
    this.distributorId,
  });
  @override
  State<_ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends State<_ProductForm> {
  late final TextEditingController en, ur, price, low, code;
  late bool loose;
  late bool notForSale;
  late Unit unit;
  String? dist;

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    en = TextEditingController(text: p?.nameEn ?? '');
    ur = TextEditingController(text: p?.nameUr ?? '');
    price = TextEditingController(
      text: p == null ? '' : (p.salePrice / 100).toStringAsFixed(0),
    );
    low = TextEditingController(
      text: p == null || p.lowStock == 0 ? '' : p.lowStock.toString(),
    );
    code = TextEditingController(text: p?.barcode ?? widget.barcode ?? '');
    loose = p?.loose ?? widget.loose;
    notForSale = p?.notForSale ?? false;
    unit = p?.unit ?? (loose ? Unit.kg : Unit.piece);
    dist = p?.distributorId ?? widget.distributorId;
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    InputDecoration dec(String l) => InputDecoration(
      labelText: l,
      border: const OutlineInputBorder(),
      filled: true,
      fillColor: Colors.white,
    );
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: Text(widget.existing == null ? t('new_product') : t('products')),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: ur,
            style: const TextStyle(fontSize: 18),
            decoration: dec(t('name_ur')),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: en,
            style: const TextStyle(fontSize: 18),
            decoration: dec(t('name_en')),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: price,
            keyboardType: TextInputType.number,
            style: const TextStyle(fontSize: 18),
            decoration: dec('${t('sale_price')}${loose ? ' / kg' : ''}'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            initialValue: dist,
            decoration: dec(t('distributor')),
            items: [
              const DropdownMenuItem(value: null, child: Text('-')),
              for (final d in app.shop.distributors.values)
                DropdownMenuItem(value: d.id, child: Text(d.name)),
            ],
            onChanged: (v) => setState(() => dist = v),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            value: loose,
            title: Text(t('loose')),
            onChanged: widget.existing != null
                ? null
                : (v) => setState(() {
                    loose = v;
                    unit = v ? Unit.kg : Unit.piece;
                  }),
          ),
          DropdownButtonFormField<Unit>(
            initialValue: unit,
            decoration: dec(t('unit')),
            items: [
              for (final u in Unit.values)
                DropdownMenuItem(value: u, child: Text(u.name)),
            ],
            onChanged: (v) => setState(() => unit = v ?? unit),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: low,
            keyboardType: TextInputType.number,
            decoration: dec(t('low_level')),
          ),
          const SizedBox(height: 12),
          if (!loose)
            TextField(controller: code, decoration: dec(t('barcode'))),
          SwitchListTile(
            value: notForSale,
            title: Text(t('not_for_sale')),
            onChanged: (v) => setState(() => notForSale = v),
          ),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            onPressed: () {
              if (en.text.trim().isEmpty && ur.text.trim().isEmpty) return;
              final dup = loose ? null : app.shop.productByBarcode(code.text);
              if (dup != null &&
                  dup != widget.existing &&
                  code.text.trim().isNotEmpty) {
                toast(
                  context,
                  '${t('already_added')}: ${app.productName(dup)}',
                );
                return;
              }
              final p =
                  widget.existing ??
                  Product(id: newId(), nameEn: '', barcode: '');
              p
                ..nameEn = en.text.trim().isEmpty
                    ? ur.text.trim()
                    : en.text.trim()
                ..nameUr = ur.text.trim()
                ..salePrice = toPaisa(price.text)
                ..distributorId = dist
                ..unit = unit
                ..loose = loose
                ..notForSale = notForSale
                ..lowStock = double.tryParse(low.text) ?? 0
                ..barcode = loose
                    ? (p.barcode.isEmpty
                          ? app.shop.newLooseBarcode()
                          : p.barcode)
                    : code.text.trim();
              app.run((s) => s.saveProduct(p));
              Navigator.pop(context, p);
            },
            child: Text(t('save'), style: const TextStyle(fontSize: 18)),
          ),
        ],
      ),
    );
  }
}
