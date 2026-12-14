import 'package:material_ui/material_ui.dart';

import 'widgets.dart';

/// Big number pad for entering a PIN. Calls [onDone] with 4 digits.
class PinPad extends StatefulWidget {
  final String title;
  final void Function(String pin) onDone;
  const PinPad({super.key, required this.title, required this.onDone});
  @override
  State<PinPad> createState() => PinPadState();
}

class PinPadState extends State<PinPad> {
  String pin = '';

  void clear() => setState(() => pin = '');

  void _press(String d) {
    if (pin.length >= 4) return;
    setState(() => pin += d);
    if (pin.length == 4) widget.onDone(pin);
  }

  @override
  Widget build(BuildContext context) {
    Widget key(String label, VoidCallback onTap, {IconData? icon}) => Padding(
      padding: const EdgeInsets.all(6),
      child: SizedBox(
        width: 80,
        height: 68,
        child: FilledButton.tonal(
          onPressed: onTap,
          child: icon != null
              ? Icon(icon, size: 28)
              : Text(label, style: const TextStyle(fontSize: 28)),
        ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < 4; i++)
              Container(
                margin: const EdgeInsets.all(8),
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < pin.length ? kGreen : Colors.transparent,
                  border: Border.all(color: kGreen, width: 2),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        // Digits always left to right, even in Urdu.
        Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
            children: [
              for (final row in const [
                ['1', '2', '3'],
                ['4', '5', '6'],
                ['7', '8', '9'],
              ])
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [for (final d in row) key(d, () => _press(d))],
                ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(width: 92),
                  key('0', () => _press('0')),
                  key(
                    '',
                    () => setState(
                      () => pin = pin.isEmpty
                          ? ''
                          : pin.substring(0, pin.length - 1),
                    ),
                    icon: Icons.backspace_outlined,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _pad = GlobalKey<PinPadState>();
  bool wrong = false;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    return Scaffold(
      backgroundColor: kBg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Text(
                  app.shopName,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: kGreen,
                  ),
                ),
                const SizedBox(height: 24),
                PinPad(
                  key: _pad,
                  title: t('enter_pin'),
                  onDone: (pin) {
                    if (!app.unlock(pin)) {
                      setState(() => wrong = true);
                      _pad.currentState?.clear();
                    }
                  },
                ),
                if (wrong)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      t('wrong_pin'),
                      style: const TextStyle(
                        color: Color(0xFF9A2F1F),
                        fontSize: 16,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Asks for a new 4-digit PIN twice. Returns it, or null if cancelled.
Future<String?> askNewPin(BuildContext context, String title) {
  return Navigator.of(context).push<String>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _NewPin(title: title),
    ),
  );
}

class _NewPin extends StatefulWidget {
  final String title;
  const _NewPin({required this.title});
  @override
  State<_NewPin> createState() => _NewPinState();
}

class _NewPinState extends State<_NewPin> {
  final _pad = GlobalKey<PinPadState>();
  String? first;
  String? error;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: Text(widget.title)),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              PinPad(
                key: _pad,
                title: first == null ? t('new_pin') : t('pin_again'),
                onDone: (pin) {
                  if (first == null) {
                    if (app.pinTaken(pin)) {
                      setState(() => error = t('pin_taken'));
                    } else {
                      setState(() {
                        first = pin;
                        error = null;
                      });
                    }
                    _pad.currentState?.clear();
                  } else if (pin == first) {
                    Navigator.pop(context, pin);
                  } else {
                    setState(() {
                      first = null;
                      error = t('pin_mismatch');
                    });
                    _pad.currentState?.clear();
                  }
                },
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    error!,
                    style: const TextStyle(
                      color: Color(0xFF9A2F1F),
                      fontSize: 16,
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

/// Settings card for the owner: turn on PINs and manage cashiers.
class StaffCard extends StatelessWidget {
  const StaffCard({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              t('staff'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            Text(t('staff_help'), style: const TextStyle(color: kMuted)),
            const SizedBox(height: 8),
            if (!app.pinsOn)
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                icon: const Icon(Icons.lock),
                label: Text(t('set_owner_pin')),
                onPressed: () async {
                  final pin = await askNewPin(context, t('set_owner_pin'));
                  if (pin != null) await app.setOwnerPin(pin, t('owner'));
                },
              )
            else ...[
              for (final c in app.cashiers)
                ListTile(
                  leading: const Icon(Icons.person),
                  title: Text(c['name']!),
                  subtitle: Text(t('cashier')),
                  trailing: IconButton(
                    tooltip: t('remove'),
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => app.removeCashier(c['name']!),
                  ),
                ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                icon: const Icon(Icons.person_add),
                label: Text(t('add_cashier')),
                onPressed: () async {
                  final v = await askForm(
                    context,
                    title: t('add_cashier'),
                    fields: [FormFieldSpec('n', t('name'))],
                  );
                  final name = v?['n']?.trim() ?? '';
                  if (name.isEmpty || !context.mounted) return;
                  final pin = await askNewPin(context, name);
                  if (pin != null) await app.addCashier(name, pin);
                },
              ),
              TextButton(
                onPressed: () async {
                  final pin = await askNewPin(context, t('change_owner_pin'));
                  if (pin != null) {
                    await app.setOwnerPin(pin, app.userName ?? t('owner'));
                  }
                },
                child: Text(t('change_owner_pin')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
