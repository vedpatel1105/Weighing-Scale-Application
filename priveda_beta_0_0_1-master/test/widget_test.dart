// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:priveda_beta_0_0_1/main.dart';
import 'package:priveda_beta_0_0_1/services/serial_service.dart';
import 'package:priveda_beta_0_0_1/services/file_service.dart';
import 'package:priveda_beta_0_0_1/services/printer_service.dart';

void main() {
  testWidgets('App initialization test', (WidgetTester tester) async {
    // Initialize test dependencies
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final serialService = SerialService();
    final fileService = FileService();
    final printerService = PrinterService();
    await fileService.init();

    // Build our app and trigger a frame.
    await tester.pumpWidget(MyApp(
      serialService: serialService,
      fileService: fileService,
      printerService: printerService,
      prefs: prefs,
    ));

    // Verify that our app loads properly.
    expect(find.text('Weight Checker'), findsOneWidget);
    expect(find.text('Live Weight'), findsOneWidget);
  });
}
