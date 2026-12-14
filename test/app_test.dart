import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:kafeel/app/app_state.dart';
import 'package:kafeel/core/models.dart';
import 'package:kafeel/core/shop.dart';
import 'package:kafeel/main.dart';
import 'package:kafeel/ui/home_screen.dart';
import 'package:kafeel/ui/product_form.dart';

void main() {
  testWidgets('home shows today and opens khata and today screens', (
    tester,
  ) async {
    final state = AppState.memory();
    final shop = state.shop;
    shop.saveDistributor(Distributor(id: 'd1', name: 'Ali Traders'));
    final tea = Product(
      id: 'p1',
      nameEn: 'Tea',
      barcode: '1',
      salePrice: 52000,
    );
    shop.saveProduct(tea);
    shop.receiveDelivery(
      PurchaseBill(
        id: 'b1',
        distributorId: 'd1',
        date: DateTime.now(),
        lines: [PurchaseLine(productId: 'p1', qty: 10, unitPrice: 45000)],
      ),
    );
    shop.saveCustomer(Customer(id: 'c1', name: 'Bilal'));
    shop.sell([SaleRequestLine(tea, 2)], customerId: 'c1');

    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(KafeelApp(state: state));
    expect(find.text('Rs 1,040'), findsOneWidget); // today's sales
    expect(find.text('Rs 140'), findsOneWidget); // profit

    await tester.tap(find.text('Khata'));
    await tester.pumpAndSettle();
    expect(find.text('Bilal'), findsOneWidget);
    await tester.tap(find.text('Bilal'));
    await tester.pumpAndSettle();
    expect(find.text('Rs 1,040'), findsWidgets);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expect(find.text('Rs 140'), findsOneWidget);
  });

  testWidgets('switching to Urdu changes the labels', (tester) async {
    final state = AppState.memory();
    await tester.pumpWidget(KafeelApp(state: state));
    expect(find.text('Sale'), findsOneWidget);
    await state.updateSettings({'urdu': true});
    await tester.pumpAndSettle();
    expect(find.text('فروخت'), findsOneWidget);
  });

  testWidgets('new product form offers barcode scanning', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(KafeelApp(state: AppState.memory()));
    editProduct(tester.element(find.byType(HomeScreen)));
    await tester.pumpAndSettle();
    expect(find.text('Scan barcode'), findsOneWidget);
    expect(find.byTooltip('Scan barcode'), findsOneWidget);
  });
}
