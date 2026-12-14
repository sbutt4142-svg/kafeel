import 'package:flutter_test/flutter_test.dart';
import 'package:kafeel/app/app_state.dart';
import 'package:kafeel/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('owner and cashier PINs unlock the right role', () async {
    final app = AppState.memory();
    expect(app.locked, false);
    await app.setOwnerPin('1234', 'Salman');
    await app.addCashier('Ali', '5678');
    app.lock();
    expect(app.locked, true);
    expect(app.unlock('0000'), false);
    expect(app.unlock('5678'), true);
    expect(app.isOwner, false);
    expect(app.userName, 'Ali');
    app.lock();
    expect(app.unlock('1234'), true);
    expect(app.isOwner, true);
    expect(app.pinTaken('5678'), true);
    // PINs are not stored as plain text.
    expect(app.settings.toString().contains('1234'), false);
  });

  testWidgets('cashier sees only Sale and Khata, no profit', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final app = AppState.memory();
    await app.setOwnerPin('1234', 'Salman');
    await app.addCashier('Ali', '5678');
    app.lock();
    await tester.pumpWidget(KafeelApp(state: app));
    expect(find.text('Enter your PIN'), findsOneWidget);
    for (final d in ['5', '6', '7', '8']) {
      await tester.tap(find.text(d));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('Sale'), findsOneWidget);
    expect(find.text('Khata'), findsOneWidget);
    expect(find.text('Delivery'), findsNothing);
    expect(find.text('Today'), findsNothing);
    expect(find.text('Profit'), findsNothing);
  });
}
