import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'screens/main_screen.dart';
import 'screens/printer_management_screen.dart';
import 'screens/print_template_designer_screen.dart';
import 'services/serial_service.dart';
import 'services/file_service.dart';
import 'services/printer_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final serialService = SerialService();
  final fileService = FileService();
  final printerService = PrinterService();
  
  await fileService.init();
  await printerService.init();
  
  runApp(MyApp(
    serialService: serialService,
    fileService: fileService,
    printerService: printerService,
    prefs: prefs,
  ));
}

class MyApp extends StatefulWidget {
  final SerialService serialService;
  final FileService fileService;
  final PrinterService printerService;
  final SharedPreferences prefs;

  const MyApp({
    required this.serialService,
    required this.fileService,
    required this.printerService,
    required this.prefs,
    Key? key,
  }) : super(key: key);

  @override
  _MyAppState createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  @override
  void dispose() {
    widget.serialService.dispose();
    widget.printerService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Weight Checker',
      theme: ThemeData(primarySwatch: Colors.blue),
      home: LayoutBuilder(
        builder: (context, constraints) {
          final screenWidth = constraints.maxWidth;
          final screenHeight = constraints.maxHeight;

          return Scaffold(
            body: Center(
              child: Text(
                'Screen Size: ${screenWidth}x${screenHeight}',
                style: TextStyle(fontSize: screenWidth * 0.05),
              ),
            ),
          );
        },
      ),
      routes: {
        '/': (context) => MainScreen(
              serialService: widget.serialService,
              fileService: widget.fileService,
              printerService: widget.printerService,
              prefs: widget.prefs,
            ),
        '/printer_management': (context) => PrinterManagementScreen(
              printerService: widget.printerService,
            ),
        '/template_designer': (context) => PrintTemplateDesignerScreen(
              printerService: widget.printerService,
            ),
      },
    );
  }
}