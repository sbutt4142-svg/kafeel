import 'package:flutter_test/flutter_test.dart';
import 'package:kafeel/app/app_state.dart';
import 'package:kafeel/core/models.dart';
import 'package:kafeel/main.dart';
import 'package:kafeel/ui/customer_form.dart';
import 'package:kafeel/ui/home_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('CNIC is formatted and checked', () {
    expect(formatCnic('3520212345671'), '35202-1234567-1');
    expect(formatCnic('35202-1234567-1'), '35202-1234567-1');
    expect(formatCnic('12345'), null);
  });

  testWidgets('credit customer cannot be saved without required details', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final state = AppState.memory();
    await tester.pumpWidget(KafeelApp(state: state));
    addCustomer(tester.element(find.byType(HomeScreen)), name: 'Bilal');
    await tester.pumpAndSettle();
    expect(find.text('CNIC photo *'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'CNIC number *'),
      '123',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Required'), findsNWidgets(2)); // phone, address
    expect(find.text('Enter 13 digits, like 12345-1234567-1'), findsOneWidget);
    expect(state.shop.customers, isEmpty);
  });
}
