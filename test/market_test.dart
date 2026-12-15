import 'package:flutter_test/flutter_test.dart';
import 'package:kafeel/app/app_state.dart';
import 'package:kafeel/core/models.dart';
import 'package:kafeel/core/shop.dart';
import 'package:kafeel/main.dart';
import 'package:kafeel/market/cloud.dart';
import 'package:kafeel/market/market.dart';
import 'package:kafeel/ui/delivery_screen.dart';
import 'package:kafeel/ui/market_screens.dart';
import 'package:kafeel/ui/widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_firebase.dart';

void main() {
  test('values round-trip through Firestore format', () {
    final m = {
      'a': 1,
      'b': 2.5,
      's': 'x',
      't': true,
      'n': null,
      'l': [
        1,
        {'k': 'v'},
      ],
    };
    expect(decodeFields(encodeFields(m)), m);
  });

  test('trader sets rates, shop orders, trader accepts', () async {
    final fb = FakeFirebase();
    final trader = Market(fb.cloud());
    await trader.traderLogin('123456'); // first login creates the account
    expect(trader.isTrader, isTrue);
    await trader.saveInfo(
      TraderInfo(name: 'Salman Traders', phone: '03001234567'),
    );
    final sugar = MarketItem(
      id: 'i1',
      name: 'Sugar',
      unit: 'bag',
      rate: 700000,
    );
    await trader.saveItem(sugar);
    sugar.rate = 720000;
    await trader.saveRates([sugar], await trader.info());
    expect((await trader.items()).single.rate, 720000);
    expect((await trader.info()).ratesAt, isNotNull);

    // Wrong PIN on another phone.
    final other = Market(fb.cloud());
    expect(
      () => other.traderLogin('000000'),
      throwsA(predicate((e) => '$e' == 'WRONG_PIN')),
    );

    final shop = Market(fb.cloud());
    expect(shop.isTrader, isFalse);
    final o = await shop.placeOrder(
      shopName: 'Bilal Store',
      shopPhone: '03111111111',
      shopAddress: 'Main bazar',
      lines: [OrderLine(itemId: 'i1', name: 'Sugar', rate: 720000, qty: 2)],
    );
    expect(o.total, 1440000);
    expect((await shop.myOrders()).single.status, 'sent');

    final got = (await trader.allOrders()).single;
    expect(got.shopName, 'Bilal Store');
    await trader.setStatus(got, 'accepted');
    expect((await shop.myOrders()).single.status, 'accepted');
  });

  testWidgets('shopkeeper orders from the market page and receives it', (
    tester,
  ) async {
    final fb = FakeFirebase();
    final trader = Market(fb.cloud());
    await trader.traderLogin('123456');
    await trader.saveInfo(TraderInfo(name: 'Salman Traders'));
    await trader.saveItem(
      MarketItem(
        id: 'i1',
        name: 'Tea',
        unit: 'carton',
        rate: 1200000,
        packSize: 24,
        barcode: '111',
      ),
    );
    await trader.saveItem(MarketItem(id: 'i2', name: 'Rice', rate: 30000));

    final state = AppState(null, Shop(), {
      'shopName': 'Bilal Store',
      'urdu': false,
    }, cloud: fb.cloud());
    state.shop.saveProduct(
      Product(id: 'p1', nameEn: 'Tea', barcode: '111', salePrice: 60000),
    );

    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(KafeelApp(state: state));

    await tester.tap(find.text('Market').first);
    await tester.pumpAndSettle();
    expect(find.text('Rs 12,000 / carton'), findsOneWidget);

    // Two cartons of tea, one rice.
    // Rows are sorted by name: Rice, then Tea.
    await tester.tap(find.byIcon(Icons.add).last);
    await tester.pump();
    await tester.tap(find.byIcon(Icons.add).last);
    await tester.pump();
    await tester.tap(find.byIcon(Icons.add).first);
    await tester.pump();
    expect(find.text('Send order · 2 · Rs 24,300'), findsOneWidget);

    await tester.tap(find.text('Send order · 2 · Rs 24,300'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find
          .descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          )
          .at(1),
      '03111111111',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('My orders'), findsOneWidget);
    expect(find.text('New'), findsOneWidget);

    final o = (await trader.allOrders()).single;
    expect(o.lines.length, 2);
    await trader.setStatus(o, 'accepted');

    // Reopen my orders to see it accepted, then add to stock.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.receipt_long));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Accepted'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to stock'));
    await tester.pumpAndSettle();

    final ds = tester.widget<DeliveryScreen>(find.byType(DeliveryScreen));
    expect(ds.distributor!.name, 'Salman Traders');
    expect(ds.lines.single.qty, 48); // 2 cartons x 24
    expect(ds.lines.single.unitPrice, 50000); // Rs 12,000 / 24
    expect(ds.missing.single, contains('Rice'));
  });

  testWidgets('trader panel saves changed rates', (tester) async {
    final fb = FakeFirebase();
    final state = AppState(null, Shop(), {
      'shopName': 'Salman',
      'urdu': false,
    }, cloud: fb.cloud());
    await state.market.traderLogin('654321');
    await state.market.saveItem(MarketItem(id: 'i1', name: 'Oil', rate: 50000));
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AppScope(
        state: state,
        child: const MaterialApp(home: TraderPanelScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rates'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '520');
    await tester.pump();
    await tester.tap(find.text('Save rates (1)'));
    await tester.pumpAndSettle();
    expect((await state.market.items()).single.rate, 52000);
    // Session is kept so the trader stays logged in.
    expect((state.settings['market'] as Map)['email'], kTraderEmail);
  });
}
