import 'package:flutter/material.dart';
import 'package:usb_serial/usb_serial.dart';
import '../services/printer_service.dart';
import 'print_template_designer_screen.dart';

class PrinterManagementScreen extends StatefulWidget {
  final PrinterService printerService;

  const PrinterManagementScreen({
    required this.printerService,
    Key? key,
  }) : super(key: key);

  @override
  _PrinterManagementScreenState createState() => _PrinterManagementScreenState();
}

class _PrinterManagementScreenState extends State<PrinterManagementScreen> {
  List<UsbDevice> _printers = [];
  List<PrintTemplate> _templates = [];
  String _connectionStatus = 'Disconnected';
  bool _isScanning = false;

  @override
  void initState() {
    super.initState();
    _initPrinterService();
    _loadTemplates();
  }

  void _initPrinterService() {
    // Listen to printer status
    widget.printerService.statusStream.listen((status) {
      if (mounted) {
        setState(() {
          _connectionStatus = status;
        });
      }
    });

    // Listen to available printers
    widget.printerService.devicesStream.listen((devices) {
      if (mounted) {
        setState(() {
          _printers = devices;
          _isScanning = false;
        });
      }
    });

    // Initial scan
    _scanForPrinters();
  }

  Future<void> _loadTemplates() async {
    try {
      final templates = await widget.printerService.loadTemplates();
      setState(() {
        _templates = templates;
      });
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error loading templates: $e')),
      );
    }
  }

  Future<void> _scanForPrinters() async {
    setState(() {
      _isScanning = true;
    });
    await widget.printerService.scanForPrinters();
  }

  Future<void> _debugListAllDevices() async {
    setState(() {
      _isScanning = true;
    });
    await widget.printerService.debugListAllDevices();
    setState(() {
      _isScanning = false;
    });
  }

  Future<void> _runDiagnostics(UsbDevice device) async {
    try {
      setState(() {
        _isScanning = true;
      });
      
      // Run comprehensive diagnostics
      await widget.printerService.runComprehensiveUsbDiagnostics(device);
      
      setState(() {
        _isScanning = false;
      });
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Diagnostics completed. Check the status log for details.'),
          backgroundColor: Colors.blue,
        ),
      );
      
    } catch (e) {
      setState(() {
        _isScanning = false;
      });
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Diagnostics failed: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _tryComprehensiveConnection(UsbDevice device) async {
    try {
      setState(() {
        _isScanning = true;
      });
      
      // Try direct TSC connection (bypass complex permission checks)
      bool success = await widget.printerService.tryDirectTscConnection(device);
      
      setState(() {
        _isScanning = false;
      });
      
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('TSC printer connected successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('TSC connection failed. Check status log for details.'),
            backgroundColor: Colors.orange,
          ),
        );
      }
      
    } catch (e) {
      setState(() {
        _isScanning = false;
      });
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Connection error: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _tryAdvancedConnection(UsbDevice device) async {
    try {
      setState(() {
        _isScanning = true;
      });
      
      // Try comprehensive TSC connection (with permission handling)
      bool success = await widget.printerService.tryComprehensiveTscConnection(device);
      
      setState(() {
        _isScanning = false;
      });
      
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('TSC printer connected successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Advanced connection failed. Check status log for details.'),
            backgroundColor: Colors.orange,
          ),
        );
      }
      
    } catch (e) {
      setState(() {
        _isScanning = false;
      });
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Connection error: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _trySimpleConnection(UsbDevice device) async {
    try {
      setState(() {
        _isScanning = true;
      });
      
      // Try simple TSC connection (basic methods only)
      bool success = await widget.printerService.trySimpleTscConnection(device);
      
      setState(() {
        _isScanning = false;
      });
      
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('TSC printer connected successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Simple connection failed. Try TSC Fix or Advanced.'),
            backgroundColor: Colors.orange,
          ),
        );
      }
      
    } catch (e) {
      setState(() {
        _isScanning = false;
      });
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Connection error: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _connectToPrinter(UsbDevice device) async {
    try {
      // Show printer type selection dialog
      PrinterType? selectedPrinterType = await _showPrinterTypeDialog(device);
      
      if (selectedPrinterType == null) {
        return; // User cancelled
      }
      
      setState(() {
        _isScanning = true;
      });
      
      bool success = false;
      
      // If it's a TSC printer, use enhanced connection method
      if (selectedPrinterType == PrinterType.tsc) {
        success = await widget.printerService.connectTscPrinterWithDiagnostics(device);
      } else {
        // Use standard connection for other printers
        success = await widget.printerService.connectToPrinter(
          device,
          printerType: selectedPrinterType,
          connectionMethod: PrinterConnectionMethod.usb,
        );
      }
      
      setState(() {
        _isScanning = false;
      });
      
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Connected to printer: ${device.productName ?? "Unknown"} (${selectedPrinterType.name.toUpperCase()})'),
            backgroundColor: Colors.green,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Failed to connect to printer'),
                SizedBox(height: 4),
                Text(
                  'Common causes:\n'
                  '• USB permission denied - look for Android permission dialog\n'
                  '• Device doesn\'t support serial communication\n'
                  '• Try disconnecting and reconnecting the USB device',
                  style: TextStyle(fontSize: 11),
                ),
              ],
            ),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 6),
          ),
        );
      }
    } catch (e) {
      setState(() {
        _isScanning = false;
      });
      
      String errorMessage = 'Error connecting printer: $e';
      Color errorColor = Colors.red;
      int duration = 4;
      
      // Check for specific error types
      if (e.toString().toLowerCase().contains('permission')) {
        errorMessage = 'USB Permission Required!\n'
            'Android needs permission to access the USB device. '
            'Look for a permission dialog and tap "OK" to allow access.';
        errorColor = Colors.orange;
        duration = 7;
      } else if (e.toString().toLowerCase().contains('device not found')) {
        errorMessage = 'Device not found!\n'
            'Make sure the printer is connected and try scanning again.';
        duration = 5;
      }
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMessage),
          backgroundColor: errorColor,
          duration: Duration(seconds: duration),
        ),
      );
    }
  }

  Future<void> _testPrint() async {
    try {
      setState(() {
        _isScanning = true;
      });
      
      bool success = await widget.printerService.printTestPage();
      
      setState(() {
        _isScanning = false;
      });
      
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Test page sent to printer successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to print test page'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      setState(() {
        _isScanning = false;
      });
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error printing test page: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _disconnectPrinter() async {
    await widget.printerService.disconnectPrinter();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Printer disconnected')),
    );
  }

  void _editTemplate(PrintTemplate template) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PrintTemplateDesignerScreen(
          printerService: widget.printerService,
          template: template,
        ),
      ),
    ).then((_) => _loadTemplates());
  }

  void _createNewTemplate() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PrintTemplateDesignerScreen(
          printerService: widget.printerService,
        ),
      ),
    ).then((_) => _loadTemplates());
  }

  Future<void> _deleteTemplate(PrintTemplate template) async {
    bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete Template'),
        content: Text('Are you sure you want to delete "${template.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Delete'),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await widget.printerService.deleteTemplate(template.id);
      _loadTemplates();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Template deleted')),
      );
    }
  }

  Widget _buildPrinterList() {
    return Card(
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Printers',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Row(
                  children: [
                    if (widget.printerService.isConnected)
                      Row(
                        children: [
                          ElevatedButton.icon(
                            onPressed: _testPrint,
                            icon: Icon(Icons.print),
                            label: Text('Test Print'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green,
                              foregroundColor: Colors.white,
                            ),
                          ),
                          SizedBox(width: 8),
                          ElevatedButton.icon(
                            onPressed: _disconnectPrinter,
                            icon: Icon(Icons.link_off),
                            label: Text('Disconnect'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.red,
                              foregroundColor: Colors.white,
                            ),
                          ),
                        ],
                      )
                    else
                      Row(
                        children: [
                          ElevatedButton.icon(
                            onPressed: _isScanning ? null : _scanForPrinters,
                            icon: _isScanning
                                ? SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : Icon(Icons.search),
                            label: Text(_isScanning ? 'Scanning...' : 'Scan'),
                          ),
                          SizedBox(width: 8),
                          ElevatedButton.icon(
                            onPressed: _isScanning ? null : _debugListAllDevices,
                            icon: Icon(Icons.bug_report),
                            label: Text('Debug'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.orange,
                              foregroundColor: Colors.white,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
            SizedBox(height: 8),
            Container(
              padding: EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: widget.printerService.isConnected
                    ? Colors.green.shade50
                    : Colors.red.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: widget.printerService.isConnected
                      ? Colors.green
                      : Colors.red,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    widget.printerService.isConnected
                        ? Icons.check_circle
                        : Icons.error,
                    color: widget.printerService.isConnected
                        ? Colors.green
                        : Colors.red,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _connectionStatus,
                      style: TextStyle(
                        color: widget.printerService.isConnected
                            ? Colors.green.shade800
                            : Colors.red.shade800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 12),
            // USB Permission Guidance
            if (!widget.printerService.isConnected)
              Container(
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blue.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.info_outline, color: Colors.blue.shade700, size: 20),
                        SizedBox(width: 8),
                        Text(
                          'USB Permission Required',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.blue.shade700,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 8),
                    Text(
                      'When connecting to a printer, Android will ask for USB permission. '
                      'Make sure to tap "OK" when the permission dialog appears.',
                      style: TextStyle(fontSize: 12, color: Colors.blue.shade800),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Tip: Check "Use by default" to avoid future prompts.',
                      style: TextStyle(fontSize: 11, color: Colors.blue.shade600, fontStyle: FontStyle.italic),
                    ),
                  ],
                ),
              ),
            SizedBox(height: 12),
            if (_printers.isEmpty && !_isScanning)
              Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.print_disabled,
                      size: 48,
                      color: Colors.grey.shade600,
                    ),
                    SizedBox(height: 8),
                    Text(
                      'No printers found',
                      style: TextStyle(
                        fontSize: 16,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Make sure your printer is connected via USB',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade500,
                      ),
                    ),
                  ],
                ),
              )
            else
              ...(_printers.map((printer) => Card(
                elevation: 2,
                child: ListTile(
                  leading: Icon(Icons.print),
                  title: Text('Printer'),
                  subtitle: Text('VID: ${printer.vid?.toRadixString(16)} PID: ${printer.pid?.toRadixString(16)}'),
                  trailing: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ElevatedButton(
                            onPressed: () => _runDiagnostics(printer),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.orange,
                              foregroundColor: Colors.white,
                            ),
                            child: Text('Diagnose'),
                          ),
                          SizedBox(width: 4),
                          ElevatedButton(
                            onPressed: widget.printerService.isConnected
                                ? null
                                : () => _trySimpleConnection(printer),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green,
                              foregroundColor: Colors.white,
                            ),
                            child: Text('Quick'),
                          ),
                          SizedBox(width: 4),
                          ElevatedButton(
                            onPressed: widget.printerService.isConnected
                                ? null
                                : () => _tryComprehensiveConnection(printer),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.purple,
                              foregroundColor: Colors.white,
                            ),
                            child: Text('TSC Fix'),
                          ),
                        ],
                      ),
                      SizedBox(height: 4),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ElevatedButton(
                            onPressed: widget.printerService.isConnected
                                ? null
                                : () => _tryAdvancedConnection(printer),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.indigo,
                              foregroundColor: Colors.white,
                            ),
                            child: Text('Advanced'),
                          ),
                          SizedBox(width: 4),
                          ElevatedButton(
                            onPressed: widget.printerService.isConnected
                                ? null
                                : () => _connectToPrinter(printer),
                            child: Text('Connect'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ))),
          ],
        ),
      ),
    );
  }

  Widget _buildTemplateList() {
    return Card(
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Print Templates',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: _createNewTemplate,
                  icon: Icon(Icons.add),
                  label: Text('New Template'),
                ),
              ],
            ),
            SizedBox(height: 12),
            if (_templates.isEmpty)
              Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.description_outlined,
                      size: 48,
                      color: Colors.grey.shade600,
                    ),
                    SizedBox(height: 8),
                    Text(
                      'No templates found',
                      style: TextStyle(
                        fontSize: 16,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Create your first print template',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade500,
                      ),
                    ),
                  ],
                ),
              )
            else
              ...(_templates.map((template) => Card(
                elevation: 2,
                child: ListTile(
                  leading: Icon(Icons.description),
                  title: Text(template.name),
                  subtitle: Text('${template.pageWidth}×${template.pageHeight}mm, ${template.elements.length} elements'),
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'edit') {
                        _editTemplate(template);
                      } else if (value == 'delete') {
                        _deleteTemplate(template);
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(Icons.edit, size: 18),
                            SizedBox(width: 8),
                            Text('Edit'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(Icons.delete, size: 18, color: Colors.red),
                            SizedBox(width: 8),
                            Text('Delete', style: TextStyle(color: Colors.red)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  onTap: () => _editTemplate(template),
                ),
              ))),
          ],
        ),
      ),
    );
  }

  Widget _buildPrinterInfo() {
    return Card(
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Printer Information',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 12),
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info, color: Colors.blue.shade600),
                      SizedBox(width: 8),
                      Text(
                        'Supported Printers',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.blue.shade800,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 8),
                  Text(
                    '• TSC TTP-244 Plus, TTP-245 Plus, TTP-345\n'
                    '• Epson TM-T88V, TM-T20, TM-T88VI\n'
                    '• Zebra GX420t\n'
                    '• Generic thermal printers\n'
                    '• Any ESC/POS compatible printer',
                    style: TextStyle(color: Colors.blue.shade700),
                  ),
                ],
              ),
            ),
            SizedBox(height: 12),
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.orange.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.tips_and_updates, color: Colors.orange.shade600),
                      SizedBox(width: 8),
                      Text(
                        'Tips',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.orange.shade800,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 8),
                  Text(
                    '• Connect printer via USB cable\n'
                    '• Grant USB permissions when prompted\n'
                    '• Use 9600 baud rate for most thermal printers\n'
                    '• Create templates with field placeholders like {productName}\n'
                    '• Test print with sample data before using',
                    style: TextStyle(color: Colors.orange.shade700),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<PrinterType?> _showPrinterTypeDialog(UsbDevice device) async {
    return showDialog<PrinterType>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text('Select Printer Type'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Device: ${device.productName ?? "Unknown"}'),
              Text('VID: 0x${device.vid?.toRadixString(16).padLeft(4, '0') ?? "Unknown"}'),
              Text('PID: 0x${device.pid?.toRadixString(16).padLeft(4, '0') ?? "Unknown"}'),
              SizedBox(height: 16),
              Text('Choose printer type:', style: TextStyle(fontWeight: FontWeight.bold)),
              SizedBox(height: 8),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(null),
              child: Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(PrinterType.tsc),
              child: Text('TSC Printer'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(PrinterType.generic),
              child: Text('Generic Printer'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(PrinterType.escPos),
              child: Text('ESC/POS Printer'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Printer Management'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(16),
        child: Column(
          children: [
            _buildPrinterList(),
            SizedBox(height: 16),
            _buildTemplateList(),
            SizedBox(height: 16),
            _buildPrinterInfo(),
          ],
        ),
      ),
    );
  }
}
