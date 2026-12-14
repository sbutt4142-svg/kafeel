import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../app/app_state.dart';
import '../core/models.dart';

const kGreen = Color(0xFF0F6B4F);
const kOrange = Color(0xFFC25E0E);
const kInk = Color(0xFF17201C);
const kMuted = Color(0xFF56605B);
const kBg = Color(0xFFF4F6F4);
const kLine = Color(0xFFD5DDD8);

/// Scope that hands the app state to every screen.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);
  static AppState of(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

/// Main word large, the other language small under it.
class TwoLang extends StatelessWidget {
  final String keyName;
  final double size;
  final Color color;
  const TwoLang(this.keyName, {super.key, this.size = 22, this.color = kInk});
  @override
  Widget build(BuildContext context) {
    final t = AppScope.of(context).t;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          t(keyName),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w700,
            color: color,
            height: 1.4,
          ),
        ),
        Text(
          t.sub(keyName),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: color.withValues(alpha: .8)),
        ),
      ],
    );
  }
}

class BigButton extends StatelessWidget {
  final String keyName;
  final IconData icon;
  final VoidCallback onTap;
  final bool filled;
  final Color color;
  final double height;
  const BigButton(
    this.keyName,
    this.icon,
    this.onTap, {
    super.key,
    this.filled = false,
    this.color = kGreen,
    this.height = 150,
  });
  @override
  Widget build(BuildContext context) {
    final fg = filled ? Colors.white : kInk;
    return SizedBox(
      height: height,
      child: Material(
        color: filled ? color : Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            decoration: filled
                ? null
                : BoxDecoration(
                    border: Border.all(color: kLine, width: 2),
                    borderRadius: BorderRadius.circular(18),
                  ),
            alignment: Alignment.center,
            padding: const EdgeInsets.all(6),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: height > 100 ? 44 : 26,
                    color: filled ? Colors.white : color,
                  ),
                  const SizedBox(height: 4),
                  TwoLang(keyName, size: height > 100 ? 24 : 18, color: fg),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Camera barcode scanner plus a search box. Calls [onCode] once per scan.
class ScanBox extends StatefulWidget {
  final void Function(String code) onCode;
  final void Function(Product p) onPick;
  final bool Function(Product p)? filter;
  const ScanBox({
    super.key,
    required this.onCode,
    required this.onPick,
    this.filter,
  });
  @override
  State<ScanBox> createState() => _ScanBoxState();
}

class _ScanBoxState extends State<ScanBox> {
  final _controller = MobileScannerController(
    formats: const [BarcodeFormat.all],
    detectionSpeed: DetectionSpeed.normal,
  );
  String? _last;
  DateTime _lastAt = DateTime(2000);
  bool _cameraOn = true;
  final _search = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    _search.dispose();
    super.dispose();
  }

  void _detect(BarcodeCapture cap) {
    final code = cap.barcodes.firstOrNull?.rawValue;
    if (code == null || code.isEmpty) return;
    final now = DateTime.now();
    // The same code is ignored for 1.5 seconds so one scan adds one item.
    if (code == _last && now.difference(_lastAt).inMilliseconds < 1500) return;
    _last = code;
    _lastAt = now;
    widget.onCode(code);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    final q = _search.text;
    final results = q.isEmpty
        ? const <Product>[]
        : app.shop
              .search(q)
              .where((p) => widget.filter?.call(p) ?? true)
              .take(6)
              .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_cameraOn)
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 170,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  MobileScanner(
                    controller: _controller,
                    onDetect: _detect,
                    errorBuilder: (c, e) => Container(
                      color: kInk,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        'Camera not available (${e.errorCode.name}). Use search below.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ),
                  ),
                  Center(
                    child: Container(
                      width: 230,
                      height: 90,
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: const Color(0xFF6FD3A8),
                          width: 3,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                onSubmitted: (v) {
                  final p = app.shop.productByBarcode(v);
                  if (p != null) {
                    widget.onPick(p);
                  } else if (v.trim().isNotEmpty && results.isEmpty) {
                    widget.onCode(v.trim());
                  }
                  _search.clear();
                  setState(() {});
                },
                style: const TextStyle(fontSize: 17),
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
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              iconSize: 28,
              tooltip: t('camera_off'),
              onPressed: () => setState(() => _cameraOn = !_cameraOn),
              icon: Icon(
                _cameraOn ? Icons.videocam_off : Icons.qr_code_scanner,
              ),
            ),
          ],
        ),
        for (final p in results)
          Card(
            margin: const EdgeInsets.only(top: 6),
            child: ListTile(
              title: Text(
                app.productName(p),
                style: const TextStyle(fontSize: 17),
              ),
              subtitle: Text('${p.nameEn} · ${rs(p.salePrice)}'),
              trailing: const Icon(Icons.add_circle, color: kGreen, size: 32),
              onTap: () {
                widget.onPick(p);
                _search.clear();
                setState(() {});
              },
            ),
          ),
      ],
    );
  }
}

/// A simple form dialog. Returns the field values, or null if cancelled.
Future<Map<String, String>?> askForm(
  BuildContext context, {
  required String title,
  required List<FormFieldSpec> fields,
}) {
  final t = AppScope.of(context).t;
  final ctrls = {
    for (final f in fields) f.key: TextEditingController(text: f.initial),
  };
  return showDialog<Map<String, String>>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final f in fields)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextField(
                  controller: ctrls[f.key],
                  autofocus: f == fields.first,
                  keyboardType: f.number
                      ? const TextInputType.numberWithOptions(decimal: true)
                      : TextInputType.text,
                  style: const TextStyle(fontSize: 18),
                  decoration: InputDecoration(
                    labelText: f.label,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: Text(t('cancel'))),
        FilledButton(
          onPressed: () => Navigator.pop(c, {
            for (final e in ctrls.entries) e.key: e.value.text,
          }),
          child: Text(t('save')),
        ),
      ],
    ),
  );
}

class FormFieldSpec {
  final String key;
  final String label;
  final String initial;
  final bool number;
  const FormFieldSpec(
    this.key,
    this.label, {
    this.initial = '',
    this.number = false,
  });
}

void toast(BuildContext context, String text, {SnackBarAction? action}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text, style: const TextStyle(fontSize: 16)),
        action: action,
        duration: const Duration(seconds: 5),
      ),
    );
}

class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const StatTile(this.label, this.value, {super.key, this.color = kInk});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, color: kMuted),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Full-screen camera scanner. Returns the first barcode read, or null.
Future<String?> scanBarcode(BuildContext context) =>
    Navigator.of(context)
        .push<String>(MaterialPageRoute(builder: (_) => const _ScanPage()));

class _ScanPage extends StatefulWidget {
  const _ScanPage();
  @override
  State<_ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<_ScanPage> {
  final _controller = MobileScannerController(
    formats: const [BarcodeFormat.all],
  );
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppScope.of(context).t;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: Text(t('barcode'))),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: (cap) {
              final code = cap.barcodes.firstOrNull?.rawValue;
              if (_done || code == null || code.isEmpty) return;
              _done = true;
              Navigator.pop(context, code);
            },
            errorBuilder: (c, e) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Camera not available (${e.errorCode.name}). Go back and type the barcode.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ),
          ),
          Center(
            child: Container(
              width: 280,
              height: 140,
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFF6FD3A8), width: 3),
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 40,
            child: Text(
              t('scan_hint'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 18),
            ),
          ),
        ],
      ),
    );
  }
}
