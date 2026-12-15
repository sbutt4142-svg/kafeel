import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import 'delivery_screen.dart';
import 'deals_screen.dart';
import 'khata_screen.dart';
import 'market_screens.dart';
import 'other_screens.dart';
import 'sale_screen.dart';
import 'widgets.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  void _go(BuildContext c, Widget w) =>
      Navigator.push(c, MaterialPageRoute(builder: (_) => w));

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    final r = app.shop.today();
    final low = app.shop.lowStock().length;
    // Cashiers only sell and use khata; everything else is the owner's.
    final owner = app.isOwner;
    final expiring = app.shop.expiringSoon().length;
    final companiesOwe = owner ? app.shop.companiesOwe() : 0;
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: kGreen,
        foregroundColor: Colors.white,
        title: Text(app.shopName),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(16),
          child: Text(
            '${app.userName == null ? '' : '${app.userName} · '}'
            'KAFEEL build ${const String.fromEnvironment('KAFEEL_BUILD', defaultValue: 'dev')}',
            style: const TextStyle(color: Colors.white70, fontSize: 11),
          ),
        ),
        actions: [
          if (app.pinsOn)
            IconButton(
              tooltip: t('lock'),
              icon: const Icon(Icons.lock_outline),
              onPressed: app.lock,
            ),
          if (owner)
            PopupMenuButton<Widget>(
              icon: const Icon(Icons.menu),
              onSelected: (w) => _go(context, w),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: const MarketScreen(),
                  child: Row(
                    children: [
                      const Icon(Icons.storefront, color: kGreen),
                      const SizedBox(width: 8),
                      Text(
                        t('market'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: const ProductsScreen(),
                  child: Text(t('products')),
                ),
                PopupMenuItem(
                  value: const ExpensesScreen(),
                  child: Text(t('expenses')),
                ),
                PopupMenuItem(
                  value: const DealsScreen(),
                  child: Text(t('deals')),
                ),
                PopupMenuItem(
                  value: const ReturnsScreen(),
                  child: Text(t('returns')),
                ),
                PopupMenuItem(
                  value: const SettingsScreen(),
                  child: Text(t('settings')),
                ),
              ],
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t('todays_sales'),
                        style: const TextStyle(color: kMuted),
                      ),
                      Text(
                        rs(r.netSales),
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                if (owner)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(t('profit'), style: const TextStyle(color: kMuted)),
                      Text(
                        rs(r.profit),
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: kGreen,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.1,
            children: [
              BigButton(
                'sale',
                Icons.qr_code_scanner,
                () => _go(context, const SaleScreen()),
                filled: true,
              ),
              if (owner)
                BigButton(
                  'delivery',
                  Icons.local_shipping,
                  () => _go(context, const DeliveryScreen()),
                ),
              BigButton(
                'khata',
                Icons.menu_book,
                () => _go(context, const KhataScreen()),
                color: kOrange,
              ),
              if (owner)
                BigButton(
                  'today',
                  Icons.bar_chart,
                  () => _go(context, const TodayScreen()),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (owner)
                ActionChip(
                  avatar: const Icon(Icons.storefront, color: kGreen),
                  backgroundColor: Colors.white,
                  label: Text(t('market')),
                  onPressed: () => _go(context, const MarketScreen()),
                ),
              if (expiring > 0 && owner)
                ActionChip(
                  backgroundColor: const Color(0xFFFBE3E0),
                  label: Text('${t('expiring')}: $expiring'),
                  onPressed: () => _go(context, const ExpiryScreen()),
                ),
              if (companiesOwe > 0)
                ActionChip(
                  backgroundColor: const Color(0xFFE3EEFB),
                  label: Text('${t('companies_owe')}: ${rs(companiesOwe)}'),
                  onPressed: () => _go(context, const DealsScreen()),
                ),
              if (low > 0 && owner)
                ActionChip(
                  backgroundColor: const Color(0xFFFFF1E3),
                  label: Text('${t('low_stock')}: $low'),
                  onPressed: () => _go(context, const ProductsScreen()),
                ),
              ActionChip(
                backgroundColor: const Color(0xFFE6F1EC),
                label: Text('${t('customers_owe')}: ${rs(app.customersOwe)}'),
                onPressed: () => _go(context, const KhataScreen()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});
  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final name = TextEditingController();
  bool urdu = true;
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      backgroundColor: kBg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 40),
            const Text(
              'KAFEEL',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 40,
                fontWeight: FontWeight.w800,
                color: kGreen,
                letterSpacing: 4,
              ),
            ),
            const Text(
              'کفیل',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 32, color: kGreen),
            ),
            const SizedBox(height: 32),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: true,
                  label: Text('اردو', style: TextStyle(fontSize: 18)),
                ),
                ButtonSegment(
                  value: false,
                  label: Text('English', style: TextStyle(fontSize: 18)),
                ),
              ],
              selected: {urdu},
              onSelectionChanged: (s) => setState(() => urdu = s.first),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: name,
              style: const TextStyle(fontSize: 20),
              decoration: InputDecoration(
                labelText: urdu ? 'دکان کا نام' : 'Shop name',
                filled: true,
                fillColor: Colors.white,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(60),
              ),
              onPressed: () {
                if (name.text.trim().isEmpty) return;
                app.updateSettings({
                  'shopName': name.text.trim(),
                  'urdu': urdu,
                });
              },
              child: Text(
                urdu ? 'شروع کریں' : 'Start',
                style: const TextStyle(fontSize: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
