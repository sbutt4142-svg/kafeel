import 'package:flutter_test/flutter_test.dart';
import 'package:kafeel/app/app_state.dart';
import 'package:kafeel/core/models.dart';
import 'package:kafeel/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('sale line quantity: plus, minus and typing', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final state = AppState.memory();
    state.shop.saveProduct(
      Product(
        id: 'p1',
        nameEn: 'Lemon Sandwich',
        barcode: '9',
        salePrice: 5000,
      ),
    );
    await tester.pumpWidget(KafeelApp(state: state));
    await tester.tap(find.text('Sale'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'lemo');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.add_circle));
    await tester.pump();
    expect(find.text('Rs 50'), findsWidgets);

    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();
    expect(find.text('2'), findsOneWidget);

    await tester.tap(find.text('2'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '12');
    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();
    expect(find.text('12'), findsOneWidget);
    expect(find.text('Rs 600'), findsWidgets);

    await tester.tap(find.byIcon(Icons.remove));
    await tester.pump();
    expect(find.text('11'), findsOneWidget);
  });
}
