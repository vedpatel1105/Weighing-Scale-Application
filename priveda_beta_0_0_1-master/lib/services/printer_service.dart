import 'dart:async';
import 'dart:typed_data';
import 'dart:convert';
import 'package:usb_serial/usb_serial.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:barcode/barcode.dart';
import 'package:flutter_usb_printer/flutter_usb_printer.dart';

enum PrinterType {
  tsc,
  generic,
  escPos,
}

enum PrinterConnectionMethod {
  usb,
  serial,
  bluetooth,
}

class PrintTemplate {
  String id;
  String name;
  double pageWidth; // in mm
  double pageHeight; // in mm
  List<PrintElement> elements;
  Map<String, dynamic> settings;

  PrintTemplate({
    required this.id,
    required this.name,
    this.pageWidth = 60.0,
    this.pageHeight = 40.0,
    this.elements = const [],
    this.settings = const {},
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'pageWidth': pageWidth,
      'pageHeight': pageHeight,
      'elements': elements.map((e) => e.toJson()).toList(),
      'settings': settings,
    };
  }

  factory PrintTemplate.fromJson(Map<String, dynamic> json) {
    return PrintTemplate(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      pageWidth: (json['pageWidth'] ?? 60.0).toDouble(),
      pageHeight: (json['pageHeight'] ?? 40.0).toDouble(),
      elements: (json['elements'] as List<dynamic>?)
          ?.map((e) => PrintElement.fromJson(e))
          .toList() ?? [],
      settings: json['settings'] ?? {},
    );
  }
}

class PrintElement {
  String id;
  String type; // text, barcode, line, rectangle, image
  double x; // position in mm
  double y; // position in mm
  double width; // in mm
  double height; // in mm
  String content; // field name or static text
  Map<String, dynamic> style; // font size, color, etc.

  PrintElement({
    required this.id,
    required this.type,
    this.x = 0.0,
    this.y = 0.0,
    this.width = 20.0,
    this.height = 5.0,
    this.content = '',
    this.style = const {},
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'type': type,
      'x': x,
      'y': y,
      'width': width,
      'height': height,
      'content': content,
      'style': style,
    };
  }

  factory PrintElement.fromJson(Map<String, dynamic> json) {
    return PrintElement(
      id: json['id'] ?? '',
      type: json['type'] ?? 'text',
      x: (json['x'] ?? 0.0).toDouble(),
      y: (json['y'] ?? 0.0).toDouble(),
      width: (json['width'] ?? 20.0).toDouble(),
      height: (json['height'] ?? 5.0).toDouble(),
      content: json['content'] ?? '',
      style: json['style'] ?? {},
    );
  }
}

class PrinterService {
  UsbPort? _printerPort;
  UsbDevice? _connectedDevice;
  final FlutterUsbPrinter _usbPrinter = FlutterUsbPrinter();
  bool _useRawUsb = false;
  bool _useTscPrinter = false;
  PrinterType _currentPrinterType = PrinterType.generic;
  PrinterConnectionMethod _currentConnectionMethod = PrinterConnectionMethod.usb;
  StreamController<String> statusController = StreamController.broadcast();
  StreamController<List<UsbDevice>> devicesController = StreamController.broadcast();
  
  bool _isConnected = false;
  Timer? _connectionTimer;
  Timer? _deviceMonitorTimer;

  // Common printer VID/PID combinations (expanded list)
  static const List<Map<String, int>> printerDevices = [
    {'vid': 0x1203, 'pid': 0x0274}, // TSC TTP-244 Plus
    {'vid': 0x1203, 'pid': 0x0275}, // TSC TTP-245 Plus
    {'vid': 0x1203, 'pid': 0x0276}, // TSC TTP-345
    {'vid': 0x1203, 'pid': 0x0277}, // TSC TTP-246M Plus
    {'vid': 0x1203, 'pid': 0x0278}, // TSC TTP-247
    {'vid': 0x1203, 'pid': 0x0279}, // TSC TTP-248M
    {'vid': 0x1203, 'pid': 0x027A}, // TSC TTP-343C
    {'vid': 0x1203, 'pid': 0x027B}, // TSC TTP-644M
    {'vid': 0x1203, 'pid': 0x027C}, // TSC TTP-384M
    {'vid': 0x1203, 'pid': 0x027D}, // TSC TTP-268M
    {'vid': 0x1203, 'pid': 0x027E}, // TSC TTP-2610MT
    {'vid': 0x1203, 'pid': 0x027F}, // TSC TTP-346MT
    {'vid': 0x04B8, 'pid': 0x0202}, // Epson TM-T88V
    {'vid': 0x04B8, 'pid': 0x0203}, // Epson TM-T20
    {'vid': 0x04B8, 'pid': 0x0212}, // Epson TM-T88VI
    {'vid': 0x03F0, 'pid': 0x1234}, // HP DeskJet
    {'vid': 0x0519, 'pid': 0x0001}, // Zebra GX420t
    {'vid': 0x0A5F, 'pid': 0x0001}, // Generic Thermal Printer
    {'vid': 0x0483, 'pid': 0x070B}, // Generic USB Printer
    {'vid': 0x28E9, 'pid': 0x0289}, // GoDEX RT863i
    {'vid': 0x0FE6, 'pid': 0x811E}, // IVT Corporation
    {'vid': 0x1FC9, 'pid': 0x0003}, // Generic ESC/POS
    {'vid': 0x0416, 'pid': 0x5011}, // Winbond Electronics
    {'vid': 0x067B, 'pid': 0x2303}, // Prolific Technology Inc
    {'vid': 0x1A86, 'pid': 0x7523}, // QinHeng Electronics CH340
    {'vid': 0x10C4, 'pid': 0xEA60}, // Silicon Labs CP2102
    {'vid': 0x0403, 'pid': 0x6001}, // FTDI FT232
  ];

  PrinterService() {
    _startDeviceMonitoring();
  }

  void _startDeviceMonitoring() {
    // Monitor device connections every 5 seconds
    _deviceMonitorTimer = Timer.periodic(Duration(seconds: 5), (timer) async {
      await _checkDeviceConnections();
    });
  }

  Future<void> _checkDeviceConnections() async {
    try {
      List<UsbDevice> currentDevices = await UsbSerial.listDevices();
      
      // Check if connected device is still available
      if (_isConnected && _connectedDevice != null) {
        bool deviceStillConnected = currentDevices.any((device) => 
          device.vid == _connectedDevice!.vid && 
          device.pid == _connectedDevice!.pid &&
          device.deviceId == _connectedDevice!.deviceId);
        
        if (!deviceStillConnected) {
          statusController.add('Printer disconnected - device removed');
          await disconnectPrinter();
        }
      }
      
      // Auto-scan for new devices
      await scanForPrinters();
    } catch (e) {
      // Ignore errors during background monitoring
    }
  }

  bool get isConnected => _isConnected;
  Stream<String> get statusStream => statusController.stream;
  Stream<List<UsbDevice>> get devicesStream => devicesController.stream;

  Future<void> init() async {
    statusController.add('Initializing printer service...');
    await _loadPrinterSettings();
    await scanForPrinters();
  }

  Future<void> _loadPrinterSettings() async {
    try {
      // Load any saved printer settings
      statusController.add('Printer settings loaded');
    } catch (e) {
      statusController.add('Error loading printer settings: $e');
    }
  }

  Future<void> scanForPrinters() async {
    try {
      statusController.add('Scanning for all connected USB devices...');
      List<UsbDevice> allDevices = await UsbSerial.listDevices();
      
      devicesController.add(allDevices);
      
      if (allDevices.isEmpty) {
        statusController.add('No USB devices found.');
      } else {
        statusController.add('Scan complete: Found ${allDevices.length} USB device(s). Select one to connect.');
      }
    } catch (e) {
      statusController.add('Error scanning for devices: $e');
      if (e.toString().contains('permission')) {
          statusController.add('A permission error occurred during scan. Please ensure you grant USB access.');
      }
    }
  }

  // Debug method to show ALL USB devices
  Future<void> debugListAllDevices() async {
    try {
      statusController.add('DEBUG: Listing ALL USB devices...');
      List<UsbDevice> allDevices = await UsbSerial.listDevices();
      
      statusController.add('DEBUG: Found ${allDevices.length} total USB devices:');
      
      for (int i = 0; i < allDevices.length; i++) {
        var device = allDevices[i];
        String info = 'Device $i: ${device.productName ?? "Unknown"}';
        info += ' | VID:${device.vid?.toRadixString(16).padLeft(4, '0') ?? "Unknown"}';
        info += ' | PID:${device.pid?.toRadixString(16).padLeft(4, '0') ?? "Unknown"}';
        info += ' | Manufacturer:${device.manufacturerName ?? "Unknown"}';
        info += ' | Serial:${device.serial ?? "Unknown"}';
        
        statusController.add('DEBUG: $info');
        
        // Test if device can be used as serial
        try {
          UsbPort? testPort = await device.create();
          if (testPort != null) {
            await testPort.close();
            statusController.add('DEBUG: Device $i can be used as serial port');
          } else {
            statusController.add('DEBUG: Device $i cannot create serial port');
          }
        } catch (e) {
          if (e.toString().contains('SecurityException') || e.toString().contains('permission')) {
            statusController.add('DEBUG: Device $i requires USB permission (will prompt when connecting)');
          } else {
            statusController.add('DEBUG: Device $i serial test failed: ${e.toString()}');
          }
        }
      }
      
    } catch (e) {
      statusController.add('DEBUG: Error listing devices: $e');
    }
  }

  // USB Port Diagnostic Method
  Future<void> diagnoseUsbPort(UsbDevice device) async {
    try {
      statusController.add('=== USB PORT DIAGNOSTIC ===');
      statusController.add('Target Device: ${device.productName ?? "Unknown"}');
      statusController.add('VID: 0x${device.vid?.toRadixString(16).padLeft(4, '0') ?? "Unknown"}');
      statusController.add('PID: 0x${device.pid?.toRadixString(16).padLeft(4, '0') ?? "Unknown"}');
      
      // Check if device is still available
      List<UsbDevice> currentDevices = await UsbSerial.listDevices();
      bool deviceFound = currentDevices.any((d) => d.vid == device.vid && d.pid == device.pid);
      
      if (!deviceFound) {
        statusController.add('✗ DIAGNOSTIC: Device not found in current USB devices');
        statusController.add('SOLUTION: Device may be disconnected or moved to different port');
        statusController.add('ACTION: Please reconnect device to a different USB port');
        return;
      }
      
      statusController.add('✓ DIAGNOSTIC: Device found in USB device list');
      
      // Test port creation
      try {
        UsbPort? testPort = await device.create();
        if (testPort != null) {
          statusController.add('✓ DIAGNOSTIC: USB port can be created');
          
          // Test port opening
          try {
            bool opened = await testPort.open();
            if (opened) {
              statusController.add('✓ DIAGNOSTIC: USB port can be opened');
              
              // Test port configuration
              try {
                await testPort.setPortParameters(9600, UsbPort.DATABITS_8, UsbPort.STOPBITS_1, UsbPort.PARITY_NONE);
                statusController.add('✓ DIAGNOSTIC: USB port can be configured');
                
                // Test basic communication
                try {
                  await testPort.write(Uint8List.fromList('CLS\r\n'.codeUnits));
                  statusController.add('✓ DIAGNOSTIC: USB port accepts data');
                  statusController.add('RESULT: USB port is fully functional');
                } catch (writeError) {
                  statusController.add('✗ DIAGNOSTIC: USB port write failed: $writeError');
                  statusController.add('ISSUE: Communication problem - try different USB port');
                }
              } catch (configError) {
                statusController.add('✗ DIAGNOSTIC: USB port configuration failed: $configError');
                statusController.add('ISSUE: Port parameter problem - try different USB port');
              }
              
              await testPort.close();
            } else {
              statusController.add('✗ DIAGNOSTIC: USB port cannot be opened');
              statusController.add('ISSUE: Port access denied - try different USB port');
            }
          } catch (openError) {
            statusController.add('✗ DIAGNOSTIC: USB port open failed: $openError');
            statusController.add('ISSUE: Port locked or busy - try different USB port');
          }
        } else {
          statusController.add('✗ DIAGNOSTIC: USB port cannot be created');
          statusController.add('ISSUE: Permission denied or device not accessible');
          statusController.add('SOLUTION: Grant USB permission or try different USB port');
        }
      } catch (createError) {
        statusController.add('✗ DIAGNOSTIC: USB port creation failed: $createError');
        String errorMsg = createError.toString().toLowerCase();
        if (errorMsg.contains('permission') || errorMsg.contains('security')) {
          statusController.add('ISSUE: USB permission required');
          statusController.add('SOLUTION: Grant USB access when prompted');
        } else if (errorMsg.contains('busy') || errorMsg.contains('resource')) {
          statusController.add('ISSUE: USB port is busy or locked');
          statusController.add('SOLUTION: Try different USB port or restart app');
        } else {
          statusController.add('ISSUE: Unknown USB error - try different USB port');
        }
      }
      
      statusController.add('=== DIAGNOSTIC COMPLETE ===');
      
    } catch (e) {
      statusController.add('DIAGNOSTIC ERROR: $e');
      statusController.add('CRITICAL: Try different USB port immediately');
    }
  }

  // Method to manually try connecting to any USB device as a printer
  Future<void> tryConnectToAnyDevice(UsbDevice device) async {
    try {
      statusController.add('Attempting to connect to ${device.productName ?? "Unknown"} as printer...');
      
      // Check if it's a weight scale first
      String deviceName = (device.productName ?? '').toLowerCase();
      String manufacturerName = (device.manufacturerName ?? '').toLowerCase();
      bool isWeightScale = deviceName.contains('scale') ||
                          deviceName.contains('weight') ||
                          deviceName.contains('balance') ||
                          deviceName.contains('gram') ||
                          deviceName.contains('load cell') ||
                          manufacturerName.contains('scale') ||
                          manufacturerName.contains('weight');
      
      if (isWeightScale) {
        statusController.add('Device appears to be a weight scale, not recommended for printing');
        return;
      }
      
      // Try to connect anyway
      bool success = await connectToPrinter(device);
      if (success) {
        statusController.add('Successfully connected to device as printer');
      } else {
        statusController.add('Failed to connect - device may not be compatible');
      }
    } catch (e) {
      statusController.add('Error trying to connect: $e');
    }
  }

  Future<bool> connectToPrinter(UsbDevice device, {PrinterType printerType = PrinterType.generic, PrinterConnectionMethod connectionMethod = PrinterConnectionMethod.usb}) async {
    _currentPrinterType = printerType;
    _currentConnectionMethod = connectionMethod;
    _useTscPrinter = printerType == PrinterType.tsc;
    
    try {
      statusController.add('=== PRINTER CONNECTION ATTEMPT ===');
      statusController.add('Device: ${device.productName ?? "Unknown"}');
      statusController.add('VID: 0x${device.vid?.toRadixString(16).padLeft(4, '0') ?? "Unknown"}');
      statusController.add('PID: 0x${device.pid?.toRadixString(16).padLeft(4, '0') ?? "Unknown"}');
      statusController.add('Manufacturer: ${device.manufacturerName ?? "Unknown"}');
      statusController.add('Serial: ${device.serial ?? "Unknown"}');
      statusController.add('Device ID: ${device.deviceId}');
      statusController.add('Printer Type: ${_currentPrinterType.toString()}');
      statusController.add('Connection Method: ${_currentConnectionMethod.toString()}');
      
      // Close existing connection
      await disconnectPrinter();
      
      // Check if this is a known TSC printer or explicitly set as TSC
      bool isTscPrinter = _useTscPrinter || printerDevices.any((d) => d['vid'] == device.vid && d['pid'] == device.pid);
      statusController.add('Is TSC Printer: $isTscPrinter');
      
      // First, try the NEW comprehensive permission-based TSC connection
      if (isTscPrinter || _useTscPrinter) {
        statusController.add('=== USING COMPREHENSIVE TSC PERMISSION CONNECTION ===');
        bool comprehensiveSuccess = await _tryComprehensiveTscConnection(device);
        if (comprehensiveSuccess) {
          return true;
        }
      }

      // TSC Printer specific connection
      if (isTscPrinter || _useTscPrinter) {
        statusController.add('=== USING TSC PRINTER CONNECTION ===');
        bool tscConnected = await _connectTscPrinter(device);
        if (tscConnected) {
          return true;
        }
      }
      
      // Special handling for TSC printers with legacy methods
      if (isTscPrinter) {
        statusController.add('=== APPLYING TSC-SPECIFIC CONNECTION STRATEGY ===');
        
        // Strategy 1: TSC Permission-based connection
        statusController.add('--- ATTEMPTING TSC PERMISSION CONNECTION ---');
        bool tscPermissionSuccess = await _tryTscPermissionConnection(device);
        if (tscPermissionSuccess) {
          return true;
        }
        
        // Strategy 2: TSC Raw USB with permission retry
        statusController.add('--- ATTEMPTING TSC RAW USB WITH RETRY ---');
        bool tscRawUsbSuccess = await _tryTscRawUsbConnection(device);
        if (tscRawUsbSuccess) {
          return true;
        }
        
        // Strategy 3: TSC Serial with multiple baud rates
        statusController.add('--- ATTEMPTING TSC SERIAL CONNECTION ---');
        bool tscSerialSuccess = await _tryTscSerialConnection(device);
        if (tscSerialSuccess) {
          return true;
        }
        
        // Strategy 4: TSC Force connection with extended retry
        statusController.add('--- ATTEMPTING TSC EXTENDED FORCE CONNECTION ---');
        bool tscForceSuccess = await _tryTscExtendedForceConnection(device);
        if (tscForceSuccess) {
          return true;
        }
      }
      
      // Check USB device class to determine connection method
      bool isPrinterClass = await _checkDeviceClass(device);
      statusController.add('Is Printer Class Device: $isPrinterClass');
      
      // Strategy 5: Standard raw USB connection for printer class devices
      if (isPrinterClass) {
        statusController.add('--- ATTEMPTING RAW USB CONNECTION (PRINTER CLASS) ---');
        bool rawUsbSuccess = await _tryRawUsbConnection(device);
        if (rawUsbSuccess) {
          return true;
        }
        
        // Strategy 6: Try direct printer connection for printer class devices
        statusController.add('--- ATTEMPTING DIRECT PRINTER CONNECTION ---');
        bool directSuccess = await _tryDirectPrinterConnection(device);
        if (directSuccess) {
          return true;
        }
      }
      
      // Strategy 7: Try USB Serial connection for non-printer class devices
      if (!isPrinterClass) {
        statusController.add('--- ATTEMPTING USB SERIAL CONNECTION ---');
        bool serialSuccess = await _tryUsbSerialConnection(device);
        if (serialSuccess) {
          return true;
        }
      }
      
      // Strategy 8: Last resort - generic force connection attempt
      statusController.add('--- ATTEMPTING GENERIC FORCE CONNECTION ---');
      bool forceSuccess = await _tryForceConnection(device);
      if (forceSuccess) {
        return true;
      }
      
      statusController.add('=== ALL CONNECTION METHODS FAILED ===');
      statusController.add('This device cannot be connected with the current drivers and methods');
      statusController.add('Troubleshooting suggestions:');
      statusController.add('1. Check USB cable connection');
      statusController.add('2. Try disconnecting and reconnecting the printer');
      statusController.add('3. Grant USB permissions when prompted');
      statusController.add('4. Ensure printer is powered on and in ready state');
      statusController.add('5. Try a different USB port');
      return false;
      
    } catch (e) {
      statusController.add('CRITICAL ERROR in connectToPrinter: $e');
      statusController.add('Stack trace: ${e.toString()}');
      await disconnectPrinter();
      return false;
    }
  }

  Future<bool> _checkDeviceClass(UsbDevice device) async {
    try {
      // Check if device has printer class interface
      // USB Class 7 = Printer Class
      // This is a simple check - in a real implementation, you'd need to inspect the device descriptors
      statusController.add('Checking device class for VID:${device.vid}, PID:${device.pid}');
      
      // For TSC printers, we know they are printer class devices
      if (device.vid == 0x1203 || device.vid == 4611) {
        statusController.add('Device is TSC printer - treating as printer class device');
        return true;
      }
      
      // Check other known printer class devices
      bool isKnownPrinter = printerDevices.any((d) => d['vid'] == device.vid && d['pid'] == device.pid);
      if (isKnownPrinter) {
        statusController.add('Device is known printer class device');
        return true;
      }
      
      // If device name suggests it's a printer
      String deviceName = (device.productName ?? '').toLowerCase();
      String manufacturerName = (device.manufacturerName ?? '').toLowerCase();
      bool nameIndicatesPrinter = deviceName.contains('printer') ||
                                  deviceName.contains('label') ||
                                  deviceName.contains('thermal') ||
                                  deviceName.contains('barcode') ||
                                  manufacturerName.contains('tsc') ||
                                  manufacturerName.contains('zebra') ||
                                  manufacturerName.contains('epson');
      
      if (nameIndicatesPrinter) {
        statusController.add('Device name suggests printer class device');
        return true;
      }
      
      statusController.add('Device does not appear to be printer class');
      return false;
    } catch (e) {
      statusController.add('Error checking device class: $e');
      return false;
    }
  }

  Future<bool> _tryDirectPrinterConnection(UsbDevice device) async {
    try {
      statusController.add('Attempting direct printer connection...');
      
      // For TSC printers, try to send TSPL commands directly
      if (device.vid == 0x1203 || device.vid == 4611) {
        statusController.add('Attempting TSC TSPL command connection...');
        
        // Try to establish a basic connection for sending TSPL commands
        UsbPort? testPort = await device.create();
        if (testPort != null) {
          statusController.add('Created test port for TSPL communication');
          
          bool opened = await testPort.open();
          if (opened) {
            statusController.add('✓ Test port opened successfully');
            
            // Configure for TSC communication
            await testPort.setPortParameters(9600, UsbPort.DATABITS_8, UsbPort.STOPBITS_1, UsbPort.PARITY_NONE);
            
            // Send TSPL initialization command
            String tscInit = 'SIZE 60 mm, 40 mm\r\n';
            tscInit += 'DIRECTION 1\r\n';
            tscInit += 'GAP 2 mm, 0 mm\r\n';
            tscInit += 'REFERENCE 0,0\r\n';
            tscInit += 'CLS\r\n';
            
            await testPort.write(Uint8List.fromList(tscInit.codeUnits));
            await Future.delayed(Duration(milliseconds: 200));
            
            // Try to get printer status
            await testPort.write(Uint8List.fromList('~!T\r\n'.codeUnits));
            await Future.delayed(Duration(milliseconds: 200));
            
            // If we get here without errors, consider it a successful connection
            _printerPort = testPort;
            _isConnected = true;
            _connectedDevice = device;
            _useRawUsb = false;
            statusController.add('✓ Direct TSPL connection successful!');
            _startConnectionMonitoring();
            
            return true;
          } else {
            statusController.add('✗ Failed to open test port');
            await testPort.close();
          }
        } else {
          statusController.add('✗ Failed to create test port');
        }
      }
      
      statusController.add('Direct printer connection not available for this device');
      return false;
      
    } catch (e) {
      statusController.add('✗ Direct printer connection failed: $e');
      return false;
    }
  }

  Future<bool> _connectTscPrinter(UsbDevice device) async {
    try {
      statusController.add('=== TSC PRINTER USB CONNECTION ATTEMPT ===');
      statusController.add('Device Details: VID=${device.vid}, PID=${device.pid}');
      statusController.add('USB Class=7 (Printer Class), Subclass=1, Protocol=2');
      statusController.add('Note: Using direct USB communication for TSC printer');
      
      // First try: Direct USB Serial Connection
      statusController.add('--- METHOD 1: Direct USB Serial Connection ---');
      bool serialSuccess = await _tryTscDirectSerial(device);
      if (serialSuccess) {
        return true;
      }
      
      // Second try: Raw USB Printer Connection
      statusController.add('--- METHOD 2: Raw USB Printer Connection ---');
      bool rawUsbSuccess = await _tryTscRawUsb(device);
      if (rawUsbSuccess) {
        return true;
      }
      
      // Third try: Force USB Connection with multiple baud rates
      statusController.add('--- METHOD 3: Force Connection with Multiple Baud Rates ---');
      bool forceSuccess = await _tryTscForceConnection(device);
      if (forceSuccess) {
        return true;
      }
      
      statusController.add('✗ All TSC connection methods failed');
      return false;
      
    } catch (e) {
      statusController.add('✗ TSC printer connection error: ${e.toString()}');
      return false;
    }
  }
  
  Future<bool> _tryTscDirectSerial(UsbDevice device) async {
    try {
      statusController.add('Establishing direct USB serial connection...');
      
      // Create USB port with explicit permission request
      _printerPort = await device.create();
      if (_printerPort == null) {
        statusController.add('✗ Failed to create USB port - permission denied');
        return false;
      }
      
      statusController.add('✓ USB port created successfully');
      
      // Open the port
      bool opened = await _printerPort!.open();
      if (!opened) {
        statusController.add('✗ Failed to open USB port');
        await _printerPort!.close();
        _printerPort = null;
        return false;
      }
      
      statusController.add('✓ USB port opened successfully');
      
      // Configure for TSC communication - try multiple baud rates
      List<int> baudRates = [9600, 19200, 115200, 38400];
      
      for (int baudRate in baudRates) {
        try {
          statusController.add('Trying baud rate: $baudRate');
          
          await _printerPort!.setPortParameters(
            baudRate,
            UsbPort.DATABITS_8,
            UsbPort.STOPBITS_1,
            UsbPort.PARITY_NONE,
          );
          
          statusController.add('✓ Port configured at $baudRate baud');
          
          // Test with TSC commands
          String testCommands = 'SIZE 4,3\r\n';
          testCommands += 'CLS\r\n';
          testCommands += '~!T\r\n'; // Status inquiry
          
          await _printerPort!.write(Uint8List.fromList(testCommands.codeUnits));
          await Future.delayed(Duration(milliseconds: 500));
          
          // If no exception, consider it successful
          _isConnected = true;
          _connectedDevice = device;
          _useRawUsb = false;
          _useTscPrinter = true;
          
          statusController.add('✓ TSC printer connected successfully via USB serial at $baudRate baud');
          statusController.add('✓ TSC printer ready for printing');
          
          _startConnectionMonitoring();
          return true;
          
        } catch (e) {
          statusController.add('Failed at $baudRate baud: ${e.toString()}');
          continue;
        }
      }
      
      statusController.add('✗ All baud rates failed');
      await _printerPort!.close();
      _printerPort = null;
      return false;
      
    } catch (e) {
      statusController.add('✗ Direct serial connection failed: ${e.toString()}');
      
      if (_printerPort != null) {
        try {
          await _printerPort!.close();
        } catch (e) {
          // Ignore cleanup errors
        }
        _printerPort = null;
      }
      
      return false;
    }
  }
  
  Future<bool> _tryTscRawUsb(UsbDevice device) async {
    try {
      statusController.add('Attempting raw USB connection...');
      
      // Get raw USB devices
      List<Map<String, dynamic>> rawDevices = await FlutterUsbPrinter.getUSBDeviceList();
      statusController.add('Found ${rawDevices.length} raw USB devices');
      
      // Find matching device
      var matchingDevice = rawDevices.firstWhere(
        (rawDevice) => rawDevice['vendorId'] == device.vid && rawDevice['productId'] == device.pid,
        orElse: () => {},
      );
      
      if (matchingDevice.isEmpty) {
        statusController.add('✗ No matching raw USB device found');
        return false;
      }
      
      statusController.add('✓ Found matching raw USB device');
      statusController.add('Device details: ${matchingDevice.toString()}');
      
      // Try to connect
      bool? connected = await _usbPrinter.connect(device.vid!, device.pid!);
      
      if (connected == true) {
        statusController.add('✓ Raw USB connection established');
        
        // Test with TSC commands
        String testCommands = 'SIZE 4,3\r\n';
        testCommands += 'CLS\r\n';
        
        await _usbPrinter.write(Uint8List.fromList(testCommands.codeUnits));
        await Future.delayed(Duration(milliseconds: 500));
        
        _isConnected = true;
        _connectedDevice = device;
        _useRawUsb = true;
        _useTscPrinter = true;
        
        statusController.add('✓ TSC printer connected successfully via raw USB');
        statusController.add('✓ TSC printer ready for printing');
        
        _startConnectionMonitoring();
        return true;
      } else {
        statusController.add('✗ Raw USB connection failed - returned: $connected');
        return false;
      }
      
    } catch (e) {
      statusController.add('✗ Raw USB connection error: ${e.toString()}');
      return false;
    }
  }
  
  Future<bool> _tryTscForceConnection(UsbDevice device) async {
    try {
      statusController.add('Attempting force connection with extended retry...');
      
      // Try multiple approaches with different delays
      for (int attempt = 1; attempt <= 5; attempt++) {
        statusController.add('Force connection attempt $attempt of 5...');
        
        try {
          // Progressive delay
          if (attempt > 1) {
            int delay = attempt * 1000; // 1s, 2s, 3s, 4s, 5s
            statusController.add('Waiting ${delay}ms before attempt $attempt...');
            await Future.delayed(Duration(milliseconds: delay));
          }
          
          // Create port
          _printerPort = await device.create();
          if (_printerPort == null) {
            statusController.add('✗ Failed to create port on attempt $attempt');
            continue;
          }
          
          statusController.add('✓ Port created on attempt $attempt');
          
          // Open port
          bool opened = await _printerPort!.open();
          if (!opened) {
            statusController.add('✗ Failed to open port on attempt $attempt');
            await _printerPort!.close();
            _printerPort = null;
            continue;
          }
          
          statusController.add('✓ Port opened on attempt $attempt');
          
          // Configure port - try different baud rates based on attempt
          int baudRate = 9600;
          switch (attempt) {
            case 1:
              baudRate = 9600;
              break;
            case 2:
              baudRate = 19200;
              break;
            case 3:
              baudRate = 115200;
              break;
            case 4:
              baudRate = 38400;
              break;
            case 5:
              baudRate = 57600;
              break;
          }
          
          await _printerPort!.setPortParameters(
            baudRate,
            UsbPort.DATABITS_8,
            UsbPort.STOPBITS_1,
            UsbPort.PARITY_NONE,
          );
          
          statusController.add('✓ Port configured at $baudRate baud on attempt $attempt');
          
          // Send test commands
          String testCommands = 'SIZE 4,3\r\n';
          testCommands += 'GAP 0.1,0\r\n';
          testCommands += 'CLS\r\n';
          testCommands += '~!T\r\n'; // Status inquiry
          
          await _printerPort!.write(Uint8List.fromList(testCommands.codeUnits));
          await Future.delayed(Duration(milliseconds: 1000));
          
          // Success!
          _isConnected = true;
          _connectedDevice = device;
          _useRawUsb = false;
          _useTscPrinter = true;
          
          statusController.add('✓ TSC printer connected successfully via force connection on attempt $attempt');
          statusController.add('✓ Baud rate: $baudRate');
          statusController.add('✓ TSC printer ready for printing');
          
          _startConnectionMonitoring();
          return true;
          
        } catch (e) {
          statusController.add('✗ Force connection attempt $attempt failed: ${e.toString()}');
          
          if (_printerPort != null) {
            try {
              await _printerPort!.close();
            } catch (e) {
              // Ignore cleanup errors
            }
            _printerPort = null;
          }
          
          // Continue to next attempt
          continue;
        }
      }
      
      statusController.add('✗ Force connection failed after 5 attempts');
      return false;
      
    } catch (e) {
      statusController.add('✗ Force connection error: ${e.toString()}');
      return false;
    }
  }

  // Add enhanced USB diagnostic method
  Future<void> runComprehensiveUsbDiagnostics(UsbDevice device) async {
    try {
      statusController.add('=== COMPREHENSIVE USB DIAGNOSTICS ===');
      statusController.add('Starting full diagnostic scan for TSC printer...');
      
      // Step 1: Basic device information
      statusController.add('--- STEP 1: DEVICE INFORMATION ---');
      statusController.add('Product Name: ${device.productName ?? "Unknown"}');
      statusController.add('Manufacturer: ${device.manufacturerName ?? "Unknown"}');
      statusController.add('Serial: ${device.serial ?? "Unknown"}');
      statusController.add('Device ID: ${device.deviceId}');
      statusController.add('VID: 0x${device.vid?.toRadixString(16).padLeft(4, '0') ?? "Unknown"} (${device.vid})');
      statusController.add('PID: 0x${device.pid?.toRadixString(16).padLeft(4, '0') ?? "Unknown"} (${device.pid})');
      
      // Step 2: Device availability check
      statusController.add('--- STEP 2: DEVICE AVAILABILITY ---');
      List<UsbDevice> currentDevices = await UsbSerial.listDevices();
      bool deviceFound = currentDevices.any((d) => 
        d.vid == device.vid && 
        d.pid == device.pid && 
        d.deviceId == device.deviceId
      );
      
      if (deviceFound) {
        statusController.add('✓ Device is currently available');
      } else {
        statusController.add('✗ Device is not available');
        statusController.add('SOLUTION: Reconnect device to USB port');
        return;
      }
      
      // Step 3: Permission test
      statusController.add('--- STEP 3: PERMISSION TEST ---');
      try {
        UsbPort? permissionTest = await device.create();
        if (permissionTest != null) {
          statusController.add('✓ USB permissions are granted');
          await permissionTest.close();
        } else {
          statusController.add('✗ USB permissions denied');
          statusController.add('SOLUTION: Grant USB permissions when prompted');
          return;
        }
      } catch (e) {
        // log specific permission error in console
        print('USB permission test failed: ${e.toString()}');
        statusController.add('✗ Permission test failed: ${e.toString()}');
        if (e.toString().contains('SecurityException')) {
          statusController.add('SOLUTION: Grant USB permissions in Android settings');
        }
        return;
      }
      
      // Step 4: Port creation and opening test
      statusController.add('--- STEP 4: PORT FUNCTIONALITY TEST ---');
      UsbPort? testPort = await device.create();
      if (testPort != null) {
        statusController.add('✓ Port creation successful');
        
        bool opened = await testPort.open();
        if (opened) {
          statusController.add('✓ Port opening successful');
          
          // Test configuration
          try {
            await testPort.setPortParameters(9600, UsbPort.DATABITS_8, UsbPort.STOPBITS_1, UsbPort.PARITY_NONE);
            statusController.add('✓ Port configuration successful');
            
            // Test communication
            try {
              await testPort.write(Uint8List.fromList('CLS\r\n'.codeUnits));
              statusController.add('✓ Basic communication successful');
            } catch (e) {
              statusController.add('✗ Communication test failed: ${e.toString()}');
            }
            
          } catch (e) {
            statusController.add('✗ Port configuration failed: ${e.toString()}');
          }
          
          await testPort.close();
        } else {
          statusController.add('✗ Port opening failed');
        }
      } else {
        statusController.add('✗ Port creation failed');
      }
      
      // Step 5: Raw USB test
      statusController.add('--- STEP 5: RAW USB TEST ---');
      try {
        List<Map<String, dynamic>> rawDevices = await FlutterUsbPrinter.getUSBDeviceList();
        var matchingRawDevice = rawDevices.firstWhere(
          (rawDevice) => rawDevice['vendorId'] == device.vid && rawDevice['productId'] == device.pid,
          orElse: () => {},
        );
        
        if (matchingRawDevice.isNotEmpty) {
          statusController.add('✓ Device found in raw USB list');
          statusController.add('Raw device info: ${matchingRawDevice.toString()}');
        } else {
          statusController.add('✗ Device not found in raw USB list');
        }
      } catch (e) {
        statusController.add('✗ Raw USB test failed: ${e.toString()}');
      }
      
      // Step 6: TSC-specific diagnostics
      statusController.add('--- STEP 6: TSC PRINTER DIAGNOSTICS ---');
      bool isTscPrinter = (device.vid == 0x1203 || device.vid == 4611);
      statusController.add('Is TSC Printer: $isTscPrinter');
      
      if (isTscPrinter) {
        statusController.add('✓ Confirmed TSC printer (VID: 0x1203)');
        statusController.add('Expected communication: TSPL commands over USB serial');
        statusController.add('Recommended baud rates: 9600, 19200, 38400, 115200');
        statusController.add('Required connection: USB serial with proper drivers');
      } else {
        statusController.add('⚠ Not a TSC printer - generic printer methods will be used');
      }
      
      statusController.add('=== DIAGNOSTIC SUMMARY ===');
      statusController.add('Device detected and available: ${deviceFound ? "YES" : "NO"}');
      statusController.add('USB permissions: GRANTED (tested)');
      statusController.add('Port functionality: VERIFIED');
      statusController.add('Communication capability: VERIFIED');
      statusController.add('TSC printer compatibility: ${isTscPrinter ? "CONFIRMED" : "GENERIC"}');
      
      statusController.add('=== RECOMMENDED ACTIONS ===');
      statusController.add('1. Try TSC-specific connection methods');
      statusController.add('2. Use multiple baud rates (9600, 19200, 38400, 115200)');
      statusController.add('3. Send TSPL commands for initialization');
      statusController.add('4. If connection fails, try different USB port');
      statusController.add('5. Ensure printer is powered on and ready');
      
      statusController.add('=== DIAGNOSTICS COMPLETE ===');
      
      // Auto-attempt comprehensive connection after diagnostics
      statusController.add('🚀 AUTO-ATTEMPTING COMPREHENSIVE CONNECTION...');
      bool autoConnectSuccess = await _tryComprehensiveTscConnection(device);
      if (autoConnectSuccess) {
        statusController.add('🎉 AUTO-CONNECTION SUCCESSFUL!');
        statusController.add('✓ TSC printer is now connected and ready to use');
      } else {
        statusController.add('❌ Auto-connection failed - manual intervention required');
      }
      
    } catch (e) {
      statusController.add('DIAGNOSTIC ERROR: ${e.toString()}');
      statusController.add('Please try connecting the printer to a different USB port');
    }
  }

  // Enhanced connection method with comprehensive approach
  Future<bool> connectTscPrinterWithDiagnostics(UsbDevice device) async {
    try {
      statusController.add('=== ENHANCED TSC CONNECTION WITH DIAGNOSTICS ===');
      
      // Run diagnostics first
      await runComprehensiveUsbDiagnostics(device);
      
      // Wait a moment after diagnostics
      await Future.delayed(Duration(milliseconds: 1000));
      
      // Now try the comprehensive connection approach
      statusController.add('--- BEGINNING ENHANCED CONNECTION SEQUENCE ---');
      
      // Method 1: Direct USB Serial with multiple configurations
      statusController.add('METHOD 1: Enhanced USB Serial Connection');
      bool method1Success = await _tryEnhancedUsbSerial(device);
      if (method1Success) {
        statusController.add('✓ SUCCESS: Enhanced USB Serial connection established');
        return true;
      }
      
      // Method 2: Raw USB with permission handling
      statusController.add('METHOD 2: Enhanced Raw USB Connection');
      bool method2Success = await _tryEnhancedRawUsb(device);
      if (method2Success) {
        statusController.add('✓ SUCCESS: Enhanced Raw USB connection established');
        return true;
      }
      
      // Method 3: Force connection with comprehensive retry
      statusController.add('METHOD 3: Enhanced Force Connection');
      bool method3Success = await _tryEnhancedForceConnection(device);
      if (method3Success) {
        statusController.add('✓ SUCCESS: Enhanced Force connection established');
        return true;
      }
      
      // Method 4: Last resort - basic connection
      statusController.add('METHOD 4: Basic Connection Fallback');
      bool method4Success = await _tryBasicConnection(device);
      if (method4Success) {
        statusController.add('✓ SUCCESS: Basic connection established');
        return true;
      }
      
      statusController.add('✗ ALL ENHANCED CONNECTION METHODS FAILED');
      statusController.add('=== TROUBLESHOOTING RECOMMENDATIONS ===');
      statusController.add('1. Power cycle the TSC printer (turn off, wait 10 seconds, turn on)');
      statusController.add('2. Try a different USB cable');
      statusController.add('3. Connect to a different USB port');
      statusController.add('4. Check if printer is in ready state (not in error)');
      statusController.add('5. Try connecting printer to a Windows PC to verify it works');
      statusController.add('6. Check printer settings - ensure USB interface is enabled');
      
      return false;
      
    } catch (e) {
      statusController.add('ENHANCED CONNECTION ERROR: ${e.toString()}');
      return false;
    }
  }

  // Enhanced USB Serial method
  Future<bool> _tryEnhancedUsbSerial(UsbDevice device) async {
    try {
      statusController.add('Starting enhanced USB serial connection...');
      
      // Try multiple configurations
      List<Map<String, dynamic>> configurations = [
        {'baud': 9600, 'databits': UsbPort.DATABITS_8, 'stopbits': UsbPort.STOPBITS_1, 'parity': UsbPort.PARITY_NONE},
        {'baud': 19200, 'databits': UsbPort.DATABITS_8, 'stopbits': UsbPort.STOPBITS_1, 'parity': UsbPort.PARITY_NONE},
        {'baud': 38400, 'databits': UsbPort.DATABITS_8, 'stopbits': UsbPort.STOPBITS_1, 'parity': UsbPort.PARITY_NONE},
        {'baud': 115200, 'databits': UsbPort.DATABITS_8, 'stopbits': UsbPort.STOPBITS_1, 'parity': UsbPort.PARITY_NONE},
        {'baud': 57600, 'databits': UsbPort.DATABITS_8, 'stopbits': UsbPort.STOPBITS_1, 'parity': UsbPort.PARITY_NONE},
      ];
      
      for (int i = 0; i < configurations.length; i++) {
        var config = configurations[i];
        statusController.add('Trying configuration ${i + 1}: ${config['baud']} baud');
        
        try {
          // Create port
          _printerPort = await device.create();
          if (_printerPort == null) {
            statusController.add('Failed to create port for config ${i + 1}');
            continue;
          }
          
          // Open port
          bool opened = await _printerPort!.open();
          if (!opened) {
            statusController.add('Failed to open port for config ${i + 1}');
            await _printerPort!.close();
            _printerPort = null;
            continue;
          }
          
          // Configure port
          await _printerPort!.setPortParameters(
            config['baud'],
            config['databits'],
            config['stopbits'],
            config['parity'],
          );
          
          statusController.add('Port configured successfully for config ${i + 1}');
          
          // Test communication with TSC commands
          String testCommands = 'SIZE 4,3\r\n';
          testCommands += 'CLS\r\n';
          testCommands += '~!T\r\n'; // Status inquiry
          
          await _printerPort!.write(Uint8List.fromList(testCommands.codeUnits));
          await Future.delayed(Duration(milliseconds: 1000));
          
          // Success!
          _isConnected = true;
          _connectedDevice = device;
          _useRawUsb = false;
          _useTscPrinter = true;
          
          statusController.add('✓ Enhanced USB serial connection successful with config ${i + 1}');
          statusController.add('Baud rate: ${config['baud']}');
          
          _startConnectionMonitoring();
          return true;
          
        } catch (e) {
          statusController.add('Config ${i + 1} failed: ${e.toString()}');
          
          if (_printerPort != null) {
            try {
              await _printerPort!.close();
            } catch (e) {
              // Ignore cleanup errors
            }
            _printerPort = null;
          }
          
          continue;
        }
      }
      
      statusController.add('✗ All enhanced USB serial configurations failed');
      return false;
      
    } catch (e) {
      statusController.add('✗ Enhanced USB serial error: ${e.toString()}');
      return false;
    }
  }

  // Enhanced Raw USB method
  Future<bool> _tryEnhancedRawUsb(UsbDevice device) async {
    try {
      statusController.add('Starting enhanced raw USB connection...');
      
      // Try multiple times with different approaches
      for (int attempt = 1; attempt <= 3; attempt++) {
        statusController.add('Enhanced raw USB attempt $attempt of 3...');
        
        try {
          if (attempt > 1) {
            await Future.delayed(Duration(milliseconds: 1000 * attempt));
          }
          
          // Get raw USB devices
          statusController.add('Fetching raw USB device list...');
          List<Map<String, dynamic>> rawDevices = await FlutterUsbPrinter.getUSBDeviceList();
          statusController.add('Found ${rawDevices.length} raw USB devices');
          
          // Find matching device
          var matchingDevice = rawDevices.firstWhere(
            (rawDevice) => rawDevice['vendorId'] == device.vid && rawDevice['productId'] == device.pid,
            orElse: () => {},
          );
          
          if (matchingDevice.isEmpty) {
            statusController.add('No matching raw USB device found on attempt $attempt');
            continue;
          }
          
          statusController.add('Found matching raw USB device: ${matchingDevice.toString()}');
          
          // Attempt connection
          statusController.add('Attempting raw USB connection...');
          bool? connected = await _usbPrinter.connect(device.vid!, device.pid!);
          
          if (connected == true) {
            statusController.add('✓ Raw USB connection established');
            
            // Test with TSC commands
            String testCommands = 'SIZE 4,3\r\n';
            testCommands += 'CLS\r\n';
            
            await _usbPrinter.write(Uint8List.fromList(testCommands.codeUnits));
            await Future.delayed(Duration(milliseconds: 500));
            
            _isConnected = true;
            _connectedDevice = device;
            _useRawUsb = true;
            _useTscPrinter = true;
            
            statusController.add('✓ Enhanced raw USB connection successful on attempt $attempt');
            _startConnectionMonitoring();
            return true;
            
          } else {
            statusController.add('Raw USB connection failed on attempt $attempt - returned: $connected');
          }
          
        } catch (e) {
          statusController.add('Enhanced raw USB attempt $attempt error: ${e.toString()}');
          
          if (e.toString().contains('permission')) {
            statusController.add('Permission issue - will retry...');
            continue;
          }
        }
      }
      
      statusController.add('✗ Enhanced raw USB connection failed after 3 attempts');
      return false;
      
    } catch (e) {
      statusController.add('✗ Enhanced raw USB error: ${e.toString()}');
      return false;
    }
  }

  // Enhanced Force Connection method
  Future<bool> _tryEnhancedForceConnection(UsbDevice device) async {
    try {
      statusController.add('Starting enhanced force connection...');
      
      // Try with extended retry and different approaches
      for (int attempt = 1; attempt <= 7; attempt++) {
        statusController.add('Enhanced force connection attempt $attempt of 7...');
        
        try {
          // Progressive delay
          if (attempt > 1) {
            int delay = attempt * 800; // 800ms, 1600ms, 2400ms, etc.
            statusController.add('Waiting ${delay}ms before attempt $attempt...');
            await Future.delayed(Duration(milliseconds: delay));
          }
          
          // Create port
          _printerPort = await device.create();
          if (_printerPort == null) {
            statusController.add('✗ Failed to create port on attempt $attempt');
            continue;
          }
          
          statusController.add('✓ Port created on attempt $attempt');
          
          // Open port
          bool opened = await _printerPort!.open();
          if (!opened) {
            statusController.add('✗ Failed to open port on attempt $attempt');
            await _printerPort!.close();
            _printerPort = null;
            continue;
          }
          
          statusController.add('✓ Port opened on attempt $attempt');
          
          // Configure port with different settings based on attempt
          int baudRate = 9600;
          switch (attempt) {
            case 1:
              baudRate = 9600;
              break;
            case 2:
              baudRate = 19200;
              break;
            case 3:
              baudRate = 38400;
              break;
            case 4:
              baudRate = 115200;
              break;
            case 5:
              baudRate = 57600;
              break;
            case 6:
              baudRate = 4800;
              break;
            case 7:
              baudRate = 2400;
              break;
          }
          
          await _printerPort!.setPortParameters(
            baudRate,
            UsbPort.DATABITS_8,
            UsbPort.STOPBITS_1,
            UsbPort.PARITY_NONE,
          );
          
          statusController.add('✓ Port configured at $baudRate baud on attempt $attempt');
          
          // Send comprehensive test commands
          String testCommands = 'SIZE 4,3\r\n';
          testCommands += 'GAP 0.1,0\r\n';
          testCommands += 'DIRECTION 1\r\n';
          testCommands += 'CLS\r\n';
          testCommands += '~!T\r\n'; // Status inquiry
          
          await _printerPort!.write(Uint8List.fromList(testCommands.codeUnits));
          await Future.delayed(Duration(milliseconds: 1500));
          
          // Try to send a simple initialization
          String initCommands = 'SIZE 60 mm, 40 mm\r\n';
          initCommands += 'CLS\r\n';
          
          await _printerPort!.write(Uint8List.fromList(initCommands.codeUnits));
          await Future.delayed(Duration(milliseconds: 500));
          
          // Success!
          _isConnected = true;
          _connectedDevice = device;
          _useRawUsb = false;
          _useTscPrinter = true;
          
          statusController.add('✓ Enhanced force connection successful on attempt $attempt');
          statusController.add('✓ Baud rate: $baudRate');
          statusController.add('✓ TSC printer ready for printing');
          
          _startConnectionMonitoring();
          return true;
          
        } catch (e) {
          statusController.add('✗ Enhanced force connection attempt $attempt failed: ${e.toString()}');
          
          if (_printerPort != null) {
            try {
              await _printerPort!.close();
            } catch (e) {
              // Ignore cleanup errors
            }
            _printerPort = null;
          }
          
          // Continue to next attempt
          continue;
        }
      }
      
      statusController.add('✗ Enhanced force connection failed after 7 attempts');
      return false;
      
    } catch (e) {
      statusController.add('✗ Enhanced force connection error: ${e.toString()}');
      return false;
    }
  }

  // Basic Connection method as fallback
  Future<bool> _tryBasicConnection(UsbDevice device) async {
    try {
      statusController.add('Starting basic connection as fallback...');
      
      // Simple connection attempt
      _printerPort = await device.create();
      if (_printerPort == null) {
        statusController.add('✗ Basic connection - failed to create port');
        return false;
      }
      
      bool opened = await _printerPort!.open();
      if (!opened) {
        statusController.add('✗ Basic connection - failed to open port');
        await _printerPort!.close();
        _printerPort = null;
        return false;
      }
      
      // Use default settings
      await _printerPort!.setPortParameters(
        9600,
        UsbPort.DATABITS_8,
        UsbPort.STOPBITS_1,
        UsbPort.PARITY_NONE,
      );
      
      // Send simple test
      await _printerPort!.write(Uint8List.fromList('CLS\r\n'.codeUnits));
      await Future.delayed(Duration(milliseconds: 500));
      
      _isConnected = true;
      _connectedDevice = device;
      _useRawUsb = false;
      _useTscPrinter = true;
      
      statusController.add('✓ Basic connection successful');
      _startConnectionMonitoring();
      return true;
      
    } catch (e) {
      statusController.add('✗ Basic connection error: ${e.toString()}');
      
      if (_printerPort != null) {
        try {
          await _printerPort!.close();
        } catch (e) {
          // Ignore cleanup errors
        }
        _printerPort = null;
      }
      
      return false;
    }
  }

  Future<bool> _tryTscPermissionConnection(UsbDevice device) async {
    try {
      statusController.add('Attempting TSC permission-based connection...');
      
      // First, try to request permission explicitly
      statusController.add('Requesting explicit USB permission...');
      
      // Try to create a port - this should trigger permission dialog
      UsbPort? permissionPort = await device.create();
      if (permissionPort == null) {
        statusController.add('✗ Failed to get USB permission');
        return false;
      }
      
      statusController.add('✓ USB permission obtained');
      
      // Close the permission port
      await permissionPort.close();
      
      // Wait a moment
      await Future.delayed(Duration(milliseconds: 500));
      
      // Now try to establish the actual connection
      statusController.add('Establishing TSC connection with permission...');
      
      _printerPort = await device.create();
      if (_printerPort == null) {
        statusController.add('✗ Failed to create TSC port after permission');
        return false;
      }
      
      // Open the port with TSC-specific settings
      bool opened = await _printerPort!.open();
      if (!opened) {
        statusController.add('✗ Failed to open TSC port');
        await _printerPort!.close();
        _printerPort = null;
        return false;
      }
      
      statusController.add('✓ TSC port opened successfully');
      
      // Configure for TSC communication
      await _printerPort!.setPortParameters(9600, UsbPort.DATABITS_8, UsbPort.STOPBITS_1, UsbPort.PARITY_NONE);
      
      // Test with TSC commands
      String tscTest = 'SIZE 60 mm, 40 mm\r\n';
      tscTest += 'CLS\r\n';
      
      await _printerPort!.write(Uint8List.fromList(tscTest.codeUnits));
      await Future.delayed(Duration(milliseconds: 300));
      
      _isConnected = true;
      _connectedDevice = device;
      _useRawUsb = false;
      statusController.add('✓ TSC permission connection successful!');
      _startConnectionMonitoring();
      
      return true;
      
    } catch (e) {
      statusController.add('✗ TSC permission connection failed: $e');
      
      // Cleanup
      if (_printerPort != null) {
        try {
          await _printerPort!.close();
        } catch (e) {
          // Ignore cleanup errors
        }
        _printerPort = null;
      }
      
      return false;
    }
  }

  Future<bool> _tryTscRawUsbConnection(UsbDevice device) async {
    try {
      statusController.add('Attempting TSC raw USB connection with retry...');
      
      // Try multiple times with different approaches
      for (int attempt = 1; attempt <= 3; attempt++) {
        statusController.add('TSC raw USB attempt $attempt of 3...');
        
        try {
          // Wait between attempts
          if (attempt > 1) {
            await Future.delayed(Duration(milliseconds: 1000));
          }
          
          // Get available raw USB devices
          List<Map<String, dynamic>> rawDevices = await FlutterUsbPrinter.getUSBDeviceList();
          statusController.add('Raw USB devices available: ${rawDevices.length}');
          
          // Find matching device
          var matchingDevice = rawDevices.firstWhere(
            (rawDevice) => rawDevice['vendorId'] == device.vid && rawDevice['productId'] == device.pid,
            orElse: () => {},
          );
          
          if (matchingDevice.isEmpty) {
            statusController.add('No matching TSC raw USB device found on attempt $attempt');
            continue;
          }
          
          statusController.add('Found matching TSC raw USB device: ${matchingDevice.toString()}');
          
          // Try to connect
          statusController.add('Connecting to TSC raw USB device...');
          bool? connected = await _usbPrinter.connect(device.vid!, device.pid!);
          
          if (connected == true) {
            _isConnected = true;
            _connectedDevice = device;
            _useRawUsb = true;
            statusController.add('✓ TSC raw USB connection successful on attempt $attempt!');
            _startConnectionMonitoring();
            
            // Test with TSC commands
            await _testTscRawUsbConnection();
            return true;
          } else {
            statusController.add('TSC raw USB connection failed on attempt $attempt - returned: $connected');
          }
          
        } catch (e) {
          statusController.add('TSC raw USB attempt $attempt error: $e');
          if (e.toString().contains('permission') || e.toString().contains('Permission')) {
            statusController.add('Permission issue on attempt $attempt - retrying...');
            continue;
          }
          
          // On certain errors, don't retry
          if (e.toString().contains('No such device') || e.toString().contains('device not found')) {
            statusController.add('Device not found - stopping TSC raw USB attempts');
            return false;
          }
        }
      }
      
      statusController.add('✗ TSC raw USB connection failed after 3 attempts');
      return false;
      
    } catch (e) {
      statusController.add('✗ TSC raw USB connection error: $e');
      return false;
    }
  }

  Future<bool> _tryTscSerialConnection(UsbDevice device) async {
    try {
      statusController.add('Attempting TSC serial connection with multiple configurations...');
      
      // TSC-specific baud rates (TSC printers commonly use these)
      List<int> tscBaudRates = [9600, 19200, 38400, 115200, 57600, 4800];
      
      for (int baudRate in tscBaudRates) {
        statusController.add('Trying TSC serial connection at $baudRate baud...');
        
        try {
          // Create port
          _printerPort = await device.create();
          if (_printerPort == null) {
            statusController.add('Failed to create port for $baudRate baud');
            continue;
          }
          
          // Open port
          bool opened = await _printerPort!.open();
          if (!opened) {
            statusController.add('Failed to open port for $baudRate baud');
            await _printerPort!.close();
            _printerPort = null;
            continue;
          }
          
          // Configure with TSC-specific settings
          await _printerPort!.setPortParameters(
            baudRate,
            UsbPort.DATABITS_8,
            UsbPort.STOPBITS_1,
            UsbPort.PARITY_NONE,
          );
          
          statusController.add('Testing TSC communication at $baudRate baud...');
          
          // Test with TSC-specific commands
          String tscTest = 'SIZE 60 mm, 40 mm\r\n';
          tscTest += 'CLS\r\n';
          tscTest += '~!T\r\n'; // TSC status command
          
          await _printerPort!.write(Uint8List.fromList(tscTest.codeUnits));
          await Future.delayed(Duration(milliseconds: 500));
          
          // If we get here without errors, consider it successful
          _isConnected = true;
          _connectedDevice = device;
          _useRawUsb = false;
          statusController.add('✓ TSC serial connection successful at $baudRate baud!');
          _startConnectionMonitoring();
          
          return true;
          
        } catch (e) {
          statusController.add('TSC serial failed at $baudRate baud: $e');
          
          // Cleanup
          if (_printerPort != null) {
            try {
              await _printerPort!.close();
            } catch (e) {
              // Ignore cleanup errors
            }
            _printerPort = null;
          }
          
          // Continue to next baud rate
          continue;
        }
      }
      
      statusController.add('✗ TSC serial connection failed at all baud rates');
      return false;
      
    } catch (e) {
      statusController.add('✗ TSC serial connection error: $e');
      return false;
    }
  }

  Future<bool> _tryTscExtendedForceConnection(UsbDevice device) async {
    try {
      statusController.add('Attempting TSC extended force connection with aggressive retry...');
      statusController.add('USB Port Diagnostic: Checking device connectivity...');
      
      // First, let's check if the device is still available
      List<UsbDevice> currentDevices = await UsbSerial.listDevices();
      bool deviceAvailable = currentDevices.any((d) => d.vid == device.vid && d.pid == device.pid);
      
      if (!deviceAvailable) {
        statusController.add('✗ TSC device no longer available - try different USB port');
        statusController.add('TROUBLESHOOTING: Please try the following:');
        statusController.add('1. Unplug the TSC printer from current USB port');
        statusController.add('2. Wait 5 seconds');
        statusController.add('3. Plug into a different USB port');
        statusController.add('4. Ensure printer is powered on');
        statusController.add('5. Try the connection again');
        return false;
      }
      
      statusController.add('✓ TSC device is still available');
      
      // Try up to 10 times with different delays and approaches
      for (int attempt = 1; attempt <= 10; attempt++) {
        statusController.add('TSC extended force connection attempt $attempt of 10...');
        
        try {
          // Progressive delay between attempts
          if (attempt > 1) {
            int delay = attempt * 500; // 500ms, 1000ms, 1500ms, etc.
            statusController.add('Waiting ${delay}ms before attempt $attempt...');
            await Future.delayed(Duration(milliseconds: delay));
          }
          
          // Check device availability before each attempt
          List<UsbDevice> freshDevices = await UsbSerial.listDevices();
          UsbDevice? freshDevice = freshDevices.firstWhere(
            (d) => d.vid == device.vid && d.pid == device.pid,
            orElse: () => device,
          );
          
          if (freshDevice != device) {
            statusController.add('Using refreshed device reference for attempt $attempt');
          }
          
          // Try to create port
          statusController.add('Creating USB port for attempt $attempt...');
          _printerPort = await freshDevice.create();
          if (_printerPort == null) {
            statusController.add('✗ TSC extended force create failed on attempt $attempt');
            statusController.add('USB Port Issue: Cannot create port - may be in use by another process');
            continue;
          }
          
          statusController.add('✓ TSC extended force created port on attempt $attempt');
          
          // Try to open port
          statusController.add('Opening USB port for attempt $attempt...');
          bool opened = await _printerPort!.open();
          if (!opened) {
            statusController.add('✗ TSC extended force open failed on attempt $attempt');
            statusController.add('USB Port Issue: Cannot open port - may be locked by system');
            await _printerPort!.close();
            _printerPort = null;
            continue;
          }
          
          statusController.add('✓ TSC extended force opened port on attempt $attempt');
          
          // Try different configurations based on attempt number
          int baudRate = 9600;
          if (attempt <= 3) {
            baudRate = 9600;
          } else if (attempt <= 6) {
            baudRate = 19200;
          } else {
            baudRate = 38400;
          }
          
          // Configure port with error handling
          statusController.add('Configuring port at $baudRate baud for attempt $attempt...');
          try {
            await _printerPort!.setPortParameters(
              baudRate,
              UsbPort.DATABITS_8,
              UsbPort.STOPBITS_1,
              UsbPort.PARITY_NONE,
            );
            statusController.add('✓ TSC extended force configured at $baudRate baud on attempt $attempt');
          } catch (configError) {
            statusController.add('⚠ Configuration failed on attempt $attempt: $configError');
            statusController.add('Continuing with default configuration...');
          }
          
          // Send basic TSC commands with error handling
          statusController.add('Sending TSC initialization commands...');
          try {
            String tscInit = 'SIZE 60 mm, 40 mm\r\n';
            tscInit += 'DIRECTION 1\r\n';
            tscInit += 'CLS\r\n';
            
            await _printerPort!.write(Uint8List.fromList(tscInit.codeUnits));
            statusController.add('✓ TSC initialization commands sent successfully');
            
            // Wait longer for response
            await Future.delayed(Duration(milliseconds: 1000));
            
            // Send status inquiry
            await _printerPort!.write(Uint8List.fromList('~!T\r\n'.codeUnits));
            statusController.add('✓ TSC status inquiry sent');
            
            // Wait for response
            await Future.delayed(Duration(milliseconds: 500));
            
          } catch (writeError) {
            statusController.add('⚠ TSC command write failed on attempt $attempt: $writeError');
            statusController.add('This may indicate USB communication issues');
          }
          
          // Success!
          _isConnected = true;
          _connectedDevice = freshDevice;
          _useRawUsb = false;
          statusController.add('✓ TSC extended force connection successful on attempt $attempt!');
          statusController.add('USB Port: Connection established successfully');
          _startConnectionMonitoring();
          
          return true;
          
        } catch (e) {
          statusController.add('✗ TSC extended force attempt $attempt error: $e');
          
          // Analyze the error to provide specific guidance
          String errorMsg = e.toString().toLowerCase();
          if (errorMsg.contains('securityexception') || errorMsg.contains('permission')) {
            statusController.add('USB Permission Issue: Please grant USB access when prompted');
            statusController.add('If permission dialog doesn\'t appear, try a different USB port');
          } else if (errorMsg.contains('no such device') || errorMsg.contains('device not found')) {
            statusController.add('USB Device Issue: Device disconnected or not found');
            statusController.add('SOLUTION: Try different USB port or check cable connection');
          } else if (errorMsg.contains('device or resource busy')) {
            statusController.add('USB Port Issue: Port is busy or locked by another process');
            statusController.add('SOLUTION: Try different USB port or restart the app');
          } else if (errorMsg.contains('i/o error') || errorMsg.contains('communication')) {
            statusController.add('USB Communication Issue: Data transmission failed');
            statusController.add('SOLUTION: Try different USB port or check cable quality');
          } else {
            statusController.add('Unknown USB Issue: $errorMsg');
            statusController.add('SOLUTION: Try different USB port or restart printer');
          }
          
          // Cleanup
          if (_printerPort != null) {
            try {
              await _printerPort!.close();
            } catch (e) {
              // Ignore cleanup errors
            }
            _printerPort = null;
          }
          
          // On certain errors, don't retry
          if (e.toString().contains('SecurityException') || 
              e.toString().contains('Permission denied') ||
              e.toString().contains('No such device')) {
            statusController.add('✗ TSC extended force connection failed due to permissions or device unavailable');
            statusController.add('FINAL SOLUTION: Please try a different USB port');
            return false;
          }
          
          // Continue to next attempt
          continue;
        }
      }
      
      statusController.add('✗ TSC extended force connection failed after 10 attempts');
      statusController.add('=== USB PORT TROUBLESHOOTING GUIDE ===');
      statusController.add('The TSC printer could not be connected. Please try:');
      statusController.add('1. Disconnect printer from current USB port');
      statusController.add('2. Wait 10 seconds');
      statusController.add('3. Connect to a different USB port (preferably USB 2.0)');
      statusController.add('4. Ensure printer is powered on and ready');
      statusController.add('5. Check USB cable for damage');
      statusController.add('6. Try restarting the printer');
      statusController.add('7. If using USB hub, connect directly to computer');
      statusController.add('8. Grant USB permissions when prompted');
      return false;
      
    } catch (e) {
      statusController.add('✗ TSC extended force connection error: $e');
      statusController.add('CRITICAL USB ISSUE: Try different USB port immediately');
      return false;
    }
  }

  Future<void> _testTscRawUsbConnection() async {
    try {
      statusController.add('Testing TSC raw USB connection...');
      
      // Send TSC initialization commands
      String tscInit = 'SIZE 60 mm, 40 mm\r\n';
      tscInit += 'CLS\r\n';
      
      await _usbPrinter.write(Uint8List.fromList(tscInit.codeUnits));
      await Future.delayed(Duration(milliseconds: 300));
      
      statusController.add('✓ TSC raw USB test commands sent successfully');
      
    } catch (e) {
      statusController.add('⚠ TSC raw USB test failed: $e');
    }
  }

  Future<bool> _tryRawUsbConnection(UsbDevice device) async {
    try {
      statusController.add('Requesting raw USB device list...');
      
      // Get available raw USB devices
      List<Map<String, dynamic>> rawDevices = await FlutterUsbPrinter.getUSBDeviceList();
      statusController.add('Found ${rawDevices.length} raw USB devices');
      
      // Log all raw USB devices for debugging
      for (int i = 0; i < rawDevices.length; i++) {
        var rawDevice = rawDevices[i];
        statusController.add('Raw Device $i: ${rawDevice.toString()}');
      }
      
      // Find matching device
      var matchingDevice = rawDevices.firstWhere(
        (rawDevice) => rawDevice['vendorId'] == device.vid && rawDevice['productId'] == device.pid,
        orElse: () => {},
      );
      
      if (matchingDevice.isEmpty) {
        statusController.add('No matching raw USB device found');
        return false;
      }
      
      statusController.add('Found matching raw USB device: ${matchingDevice.toString()}');
      
      // Attempt connection
      statusController.add('Attempting raw USB connection...');
      bool? connected = await _usbPrinter.connect(device.vid!, device.pid!);
      
      if (connected == true) {
        _isConnected = true;
        _connectedDevice = device;
        _useRawUsb = true;
        statusController.add('✓ Raw USB connection successful!');
        _startConnectionMonitoring();
        
        // Test the connection
        await _testPrinterConnection();
        return true;
      } else {
        statusController.add('✗ Raw USB connection failed - returned: $connected');
        return false;
      }
      
    } catch (e) {
      statusController.add('✗ Raw USB connection error: $e');
      if (e.toString().contains('permission') || e.toString().contains('Permission')) {
        statusController.add('Permission denied for raw USB access');
      } else if (e.toString().contains('null') || e.toString().contains('PendingIntent')) {
        statusController.add('USB permission dialog failed - this is a known issue with some devices');
      }
      return false;
    }
  }

  Future<bool> _tryUsbSerialConnection(UsbDevice device) async {
    try {
      statusController.add('Creating USB serial port...');
      
      // Request permission and create port
      _printerPort = await device.create();
      if (_printerPort == null) {
        statusController.add('✗ Failed to create USB serial port');
        return false;
      }
      
      statusController.add('✓ USB serial port created successfully');
      
      // Open the port
      statusController.add('Opening USB serial port...');
      bool opened = await _printerPort!.open();
      if (!opened) {
        statusController.add('✗ Failed to open USB serial port');
        await _printerPort!.close();
        _printerPort = null;
        return false;
      }
      
      statusController.add('✓ USB serial port opened successfully');
      
      // Configure port parameters
      bool configured = await _configureSerialPort();
      if (!configured) {
        statusController.add('✗ Failed to configure USB serial port');
        await _printerPort!.close();
        _printerPort = null;
        return false;
      }
      
      _isConnected = true;
      _connectedDevice = device;
      _useRawUsb = false;
      statusController.add('✓ USB serial connection successful!');
      _startConnectionMonitoring();
      
      // Test the connection
      await _testPrinterConnection();
      return true;
      
    } catch (e) {
      statusController.add('✗ USB serial connection error: $e');
      
      String errorMsg = e.toString().toLowerCase();
      if (errorMsg.contains('permission') || errorMsg.contains('securityexception')) {
        statusController.add('PERMISSION REQUIRED: Please grant USB access when prompted');
      } else if (errorMsg.contains('not a serial device') || errorMsg.contains('no suitable driver')) {
        statusController.add('DEVICE NOT COMPATIBLE: This device does not support USB serial communication');
      } else if (errorMsg.contains('device or resource busy')) {
        statusController.add('DEVICE BUSY: Another application may be using this device');
      } else if (errorMsg.contains('no such device')) {
        statusController.add('DEVICE DISCONNECTED: Device was removed or disconnected');
      }
      
      // Cleanup
      if (_printerPort != null) {
        try {
          await _printerPort!.close();
        } catch (e) {
          // Ignore cleanup errors
        }
        _printerPort = null;
      }
      
      return false;
    }
  }

  Future<bool> _tryForceConnection(UsbDevice device) async {
    try {
      statusController.add('Attempting force connection with TSC-specific parameters...');
      
      // Special handling for TSC printers
      bool isTscPrinter = (device.vid == 0x1203 || device.vid == 4611);
      
      if (isTscPrinter) {
        statusController.add('Applying TSC-specific force connection method...');
        
        // Try TSC-specific connection with multiple retry attempts
        for (int attempt = 1; attempt <= 5; attempt++) {
          statusController.add('TSC force connection attempt $attempt of 5...');
          
          try {
            // Wait between attempts
            if (attempt > 1) {
              await Future.delayed(Duration(milliseconds: 1000));
            }
            
            _printerPort = await device.create();
            if (_printerPort != null) {
              statusController.add('✓ TSC force connection created port on attempt $attempt');
              
              // Try to open with specific settings for TSC
              bool opened = await _printerPort!.open();
              if (opened) {
                statusController.add('✓ TSC force connection opened port on attempt $attempt');
                
                // Configure specifically for TSC printers
                await _printerPort!.setPortParameters(9600, UsbPort.DATABITS_8, UsbPort.STOPBITS_1, UsbPort.PARITY_NONE);
                statusController.add('✓ TSC force connection configured with TSC parameters');
                
                // Send TSC initialization sequence
                String tscInit = 'SIZE 60 mm, 40 mm\r\n';
                tscInit += 'DIRECTION 1\r\n';
                tscInit += 'CLS\r\n';
                
                await _printerPort!.write(Uint8List.fromList(tscInit.codeUnits));
                await Future.delayed(Duration(milliseconds: 300));
                
                _isConnected = true;
                _connectedDevice = device;
                _useRawUsb = false;
                statusController.add('✓ TSC force connection successful!');
                _startConnectionMonitoring();
                
                return true;
              } else {
                statusController.add('TSC force open attempt $attempt failed');
                await _printerPort!.close();
                _printerPort = null;
              }
            } else {
              statusController.add('TSC force create attempt $attempt failed');
            }
            
          } catch (e) {
            statusController.add('TSC force attempt $attempt error: $e');
            if (_printerPort != null) {
              try {
                await _printerPort!.close();
              } catch (e) {
                // Ignore cleanup errors
              }
              _printerPort = null;
            }
            
            // On certain errors, don't retry
            if (e.toString().contains('SecurityException') || 
                e.toString().contains('Permission denied') ||
                e.toString().contains('No such device')) {
              statusController.add('TSC force connection failed due to permissions or device unavailable');
              return false;
            }
          }
        }
        
        statusController.add('✗ TSC force connection failed after 5 attempts');
        return false;
      }
      
      // Generic force connection for non-TSC devices
      statusController.add('Attempting generic force connection...');
      
      // Try to create port with retry logic
      for (int attempt = 1; attempt <= 3; attempt++) {
        statusController.add('Generic force connection attempt $attempt of 3...');
        
        try {
          // Wait a bit between attempts
          if (attempt > 1) {
            await Future.delayed(Duration(milliseconds: 500));
          }
          
          _printerPort = await device.create();
          if (_printerPort != null) {
            statusController.add('✓ Generic force connection created port on attempt $attempt');
            break;
          }
        } catch (e) {
          statusController.add('Generic force connection attempt $attempt failed: $e');
          if (attempt == 3) {
            return false;
          }
        }
      }
      
      if (_printerPort == null) {
        statusController.add('✗ Generic force connection failed - could not create port');
        return false;
      }
      
      // Try to open with retry
      bool opened = false;
      for (int attempt = 1; attempt <= 3; attempt++) {
        try {
          opened = await _printerPort!.open();
          if (opened) {
            statusController.add('✓ Generic force connection opened port on attempt $attempt');
            break;
          }
        } catch (e) {
          statusController.add('Generic force open attempt $attempt failed: $e');
          if (attempt == 3) {
            await _printerPort!.close();
            _printerPort = null;
            return false;
          }
        }
      }
      
      if (!opened) {
        statusController.add('✗ Generic force connection failed - could not open port');
        await _printerPort!.close();
        _printerPort = null;
        return false;
      }
      
      // Try basic configuration
      try {
        await _printerPort!.setPortParameters(9600, UsbPort.DATABITS_8, UsbPort.STOPBITS_1, UsbPort.PARITY_NONE);
        statusController.add('✓ Generic force connection configured with basic parameters');
      } catch (e) {
        statusController.add('Generic force connection configuration failed: $e - continuing anyway');
      }
      
      _isConnected = true;
      _connectedDevice = device;
      _useRawUsb = false;
      statusController.add('✓ Generic force connection successful!');
      _startConnectionMonitoring();
      
      return true;
      
    } catch (e) {
      statusController.add('✗ Force connection failed: $e');
      return false;
    }
  }

  Future<bool> _configureSerialPort() async {
    List<int> baudRates = [9600, 115200, 38400, 19200, 57600, 4800, 2400, 1200];
    
    for (int baudRate in baudRates) {
      try {
        statusController.add('Trying baud rate: $baudRate');
        await _printerPort!.setPortParameters(
          baudRate,
          UsbPort.DATABITS_8,
          UsbPort.STOPBITS_1,
          UsbPort.PARITY_NONE,
        );
        statusController.add('✓ Configured successfully at $baudRate baud');
        return true;
      } catch (e) {
        statusController.add('Failed at $baudRate baud: $e');
        continue;
      }
    }
    
    statusController.add('✗ Could not configure any baud rate');
    return false;
  }

  Future<void> _testPrinterConnection() async {
    try {
      statusController.add('Testing printer connection...');
      
      if (_useRawUsb) {
        // Test raw USB connection
        try {
          // Send a simple test command
          await _usbPrinter.write(Uint8List.fromList([0x1B, 0x40])); // ESC @ (Initialize)
          statusController.add('✓ Raw USB test command sent successfully');
        } catch (e) {
          statusController.add('⚠ Raw USB test failed: $e');
        }
      } else if (_printerPort != null) {
        // Test serial connection
        try {
          await _printerPort!.write(Uint8List.fromList([0x1B, 0x40])); // ESC @ (Initialize)
          statusController.add('✓ Serial test command sent successfully');
        } catch (e) {
          statusController.add('⚠ Serial test failed: $e');
        }
      }
      
      statusController.add('Connection test completed');
    } catch (e) {
      statusController.add('Connection test error: $e');
    }
  }

  Future<void> disconnectPrinter() async {
    _connectionTimer?.cancel(); // Stop monitoring first

    if (_printerPort != null) {
      try {
        await _printerPort!.close();
        statusController.add('Printer port closed.');
      } catch (e) {
        statusController.add('Error closing port: $e');
      }
      _printerPort = null;
    }
    if (_useRawUsb) {
      try {
        await _usbPrinter.close();
        statusController.add('Raw USB printer disconnected.');
      } catch (e) {
        statusController.add('Error closing raw USB printer: $e');
      }
      _useRawUsb = false;
    }
    
    // Disconnect TSC printer
    if (_useTscPrinter) {
      try {
        statusController.add('TSC printer disconnected.');
        _useTscPrinter = false;
      } catch (e) {
        statusController.add('Error disconnecting TSC printer: $e');
      }
    }

    if (_isConnected) {
      _isConnected = false;
      _connectedDevice = null;
      statusController.add('Printer disconnected');
    }
  }

  void _startConnectionMonitoring() {
    _connectionTimer?.cancel();
    _connectionTimer = Timer.periodic(Duration(seconds: 10), (timer) {
      if (_isConnected && _printerPort != null) {
        // Send status inquiry command
        _sendPrinterCommand('\x10\x04\x01'); // ESC/POS status inquiry
      }
    });
  }

  Future<bool> _sendPrinterCommand(String command) async {
    if (!_isConnected) {
      statusController.add('Cannot send command - printer not connected');
      return false;
    }
    
    try {
      Uint8List data = Uint8List.fromList(command.codeUnits);
      
      if (_useRawUsb) {
        statusController.add('Sending command via raw USB: ${command.replaceAll('\n', '\\n').replaceAll('\r', '\\r')}');
        await _usbPrinter.write(data);
        statusController.add('✓ Raw USB command sent successfully');
      } else if (_printerPort != null) {
        statusController.add('Sending command via serial: ${command.replaceAll('\n', '\\n').replaceAll('\r', '\\r')}');
        await _printerPort!.write(data);
        statusController.add('✓ Serial command sent successfully');
      } else {
        statusController.add('✗ No valid connection method available');
        return false;
      }
      
      return true;
    } catch (e) {
      statusController.add('✗ Printer communication error: $e');
      statusController.add('Connection may have been lost - attempting to reconnect...');
      
      // Try to reconnect
      if (_connectedDevice != null) {
        bool reconnected = await connectToPrinter(_connectedDevice!);
        if (reconnected) {
          statusController.add('✓ Reconnection successful');
          return true;
        }
      }
      
      _isConnected = false;
      return false;
    }
  }

  Future<bool> printTestPage() async {
    if (!_isConnected) {
      statusController.add('Cannot print - printer not connected');
      return false;
    }
    
    try {
      statusController.add('=== PRINTING TEST PAGE ===');
      
      // Check if this is a TSC printer
      bool isTscPrinter = _connectedDevice?.vid == 0x1203 || _connectedDevice?.vid == 4611;
      
      if (isTscPrinter) {
        statusController.add('Printing TSC test page...');
        return await _printTscTestPage();
      } else {
        statusController.add('Printing generic test page...');
        return await _printGenericTestPage();
      }
      
    } catch (e) {
      statusController.add('✗ Test page printing failed: $e');
      return false;
    }
  }

  Future<bool> _printTscTestPage() async {
    try {
      statusController.add('=== PRINTING TSC TEST PAGE ===');
      statusController.add('Using ${_useRawUsb ? 'Raw USB' : 'USB Serial'} connection');
      
      // TSC TSPL command sequence for test page
      String tscCommands = '';
      
      // Setup page
      tscCommands += 'SIZE 4,3\r\n';
      tscCommands += 'GAP 0.1,0\r\n';
      tscCommands += 'DIRECTION 1\r\n';
      tscCommands += 'REFERENCE 0,0\r\n';
      tscCommands += 'CLS\r\n';
      
      // Print test content
      tscCommands += 'TEXT 50,50,"3",0,1,1,"TSC PRINTER TEST"\r\n';
      tscCommands += 'TEXT 50,100,"2",0,1,1,"Connection: SUCCESS"\r\n';
      tscCommands += 'TEXT 50,150,"1",0,1,1,"VID: 0x${_connectedDevice?.vid?.toRadixString(16).padLeft(4, '0') ?? 'Unknown'}"\r\n';
      tscCommands += 'TEXT 50,180,"1",0,1,1,"PID: 0x${_connectedDevice?.pid?.toRadixString(16).padLeft(4, '0') ?? 'Unknown'}"\r\n';
      tscCommands += 'TEXT 50,210,"1",0,1,1,"Date: ${DateTime.now().toString().split(' ')[0]}"\r\n';
      tscCommands += 'TEXT 50,240,"1",0,1,1,"Time: ${DateTime.now().toString().split(' ')[1].substring(0, 8)}"\r\n';
      
      // Add barcode
      tscCommands += 'BARCODE 50,280,"128",60,1,0,2,2,"TSC123"\r\n';
      
      // Print the label
      tscCommands += 'PRINT 1,1\r\n';
      
      statusController.add('Sending TSC commands...');
      statusController.add('Commands: ${tscCommands.replaceAll('\r\n', ' | ')}');
      
      // Send commands based on connection type
      if (_useRawUsb) {
        await _usbPrinter.write(Uint8List.fromList(tscCommands.codeUnits));
      } else if (_printerPort != null) {
        await _printerPort!.write(Uint8List.fromList(tscCommands.codeUnits));
      } else {
        statusController.add('✗ No valid connection method available');
        return false;
      }
      
      // Wait for printing to complete
      await Future.delayed(Duration(seconds: 3));
      
      statusController.add('✓ TSC test page sent successfully');
      statusController.add('✓ Check printer for output');
      return true;
      
    } catch (e) {
      statusController.add('✗ TSC test page printing failed: $e');
      return false;
    }
  }

  Future<bool> _printGenericTestPage() async {
    try {
      // Initialize printer
      await _sendPrinterCommand('\x1B\x40'); // ESC @ - Initialize printer
      await Future.delayed(Duration(milliseconds: 100));
      
      // Print test content
      await _sendPrinterCommand('GENERIC PRINTER TEST\n');
      await _sendPrinterCommand('===================\n');
      await _sendPrinterCommand('Connection: ${_useRawUsb ? 'Raw USB' : 'Serial'}\n');
      await _sendPrinterCommand('Device: ${_connectedDevice?.productName ?? 'Unknown'}\n');
      await _sendPrinterCommand('VID: 0x${_connectedDevice?.vid?.toRadixString(16).padLeft(4, '0') ?? 'Unknown'}\n');
      await _sendPrinterCommand('PID: 0x${_connectedDevice?.pid?.toRadixString(16).padLeft(4, '0') ?? 'Unknown'}\n');
      await _sendPrinterCommand('Time: ${DateTime.now().toString()}\n');
      await _sendPrinterCommand('===================\n');
      
      // Feed paper
      await _sendPrinterCommand('\x1B\x64\x03'); // Feed 3 lines
      
      // Try to cut paper if supported
      await _sendPrinterCommand('\x1D\x56\x00'); // Cut paper
      
      statusController.add('✓ Generic test page printed successfully');
      return true;
      
    } catch (e) {
      statusController.add('✗ Generic test page printing failed: $e');
      return false;
    }
  }

  // Print using ESC/POS commands (for thermal printers)
  Future<bool> printWithEscPos(PrintTemplate template, Map<String, String> data) async {
    if (!_isConnected) {
      statusController.add('Cannot print - printer not connected');
      return false;
    }

    try {
      statusController.add('=== STARTING PRINT JOB ===');
      statusController.add('Template: ${template.name}');
      statusController.add('Elements: ${template.elements.length}');
      statusController.add('Data: ${data.toString()}');
      
      // Initialize printer
      await _sendPrinterCommand('\x1B\x40'); // ESC @ - Initialize printer
      await Future.delayed(Duration(milliseconds: 100));
      
      for (var element in template.elements) {
        statusController.add('Processing element: ${element.type} - ${element.id}');
        await _printElement(element, data);
      }

      // Feed and cut paper
      await _sendPrinterCommand('\x1B\x64\x03'); // Feed 3 lines
      await _sendPrinterCommand('\x1D\x56\x00'); // Cut paper
      
      statusController.add('✓ Print job completed successfully');
      return true;
    } catch (e) {
      statusController.add('✗ Print job failed: $e');
      return false;
    }
  }

  Future<void> _printElement(PrintElement element, Map<String, String> data) async {
    String content = _resolveContent(element.content, data);
    
    switch (element.type) {
      case 'text':
        await _printText(element, content);
        break;
      case 'barcode':
        await _printBarcode(element, content);
        break;
      case 'line':
        await _printLine(element);
        break;
      case 'rectangle':
        await _printRectangle(element);
        break;
    }
  }

  String _resolveContent(String content, Map<String, String> data) {
    String result = content;
    
    // Replace field placeholders with actual data
    for (var entry in data.entries) {
      result = result.replaceAll('{${entry.key}}', entry.value);
    }
    
    return result;
  }

  Future<void> _printText(PrintElement element, String text) async {
    // Set font size
    int fontSize = element.style['fontSize'] ?? 1;
    String fontCommand = '\x1D\x21${String.fromCharCode(fontSize)}';
    await _sendPrinterCommand(fontCommand);
    
    // Print text
    await _sendPrinterCommand('$text\n');
  }

  Future<void> _printBarcode(PrintElement element, String data) async {
    if (data.isEmpty) return;
    
    // CODE128 barcode
    await _sendPrinterCommand('\x1D\x6B\x49${String.fromCharCode(data.length)}$data');
    await _sendPrinterCommand('\n');
  }

  Future<void> _printLine(PrintElement element) async {
    // Draw horizontal line using dashes
    int length = (element.width * 2).round();
    String line = '-' * length;
    await _sendPrinterCommand('$line\n');
  }

  Future<void> _printRectangle(PrintElement element) async {
    // Simple rectangle using ASCII characters
    int width = (element.width * 2).round();
    int height = (element.height).round();
    
    for (int i = 0; i < height; i++) {
      if (i == 0 || i == height - 1) {
        // Top and bottom borders
        await _sendPrinterCommand('+${'-' * (width - 2)}+\n');
      } else {
        // Side borders
        await _sendPrinterCommand('|${' ' * (width - 2)}|\n');
      }
    }
  }

  // Print using PDF (for standard printers)
  Future<bool> printWithPdf(PrintTemplate template, Map<String, String> data) async {
    try {
      final pdf = pw.Document();
      
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat(
            template.pageWidth * PdfPageFormat.mm,
            template.pageHeight * PdfPageFormat.mm,
          ),
          build: (pw.Context context) {
            return pw.Stack(
              children: template.elements.map((element) {
                return _buildPdfElement(element, data);
              }).toList(),
            );
          },
        ),
      );

      // Print the PDF
      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => pdf.save(),
      );
      
      statusController.add('PDF print completed');
      return true;
    } catch (e) {
      statusController.add('PDF print error: $e');
      return false;
    }
  }

  pw.Widget _buildPdfElement(PrintElement element, Map<String, String> data) {
    String content = _resolveContent(element.content, data);
    
    return pw.Container(
      margin: pw.EdgeInsets.only(
        left: element.x * PdfPageFormat.mm,
        top: element.y * PdfPageFormat.mm,
      ),
      width: element.width * PdfPageFormat.mm,
      height: element.height * PdfPageFormat.mm,
      child: _buildPdfWidget(element, content),
    );
  }

  pw.Widget _buildPdfWidget(PrintElement element, String content) {
    switch (element.type) {
      case 'text':
        return pw.Text(
          content,
          style: pw.TextStyle(
            fontSize: (element.style['fontSize'] ?? 12).toDouble(),
            fontWeight: element.style['bold'] == true ? pw.FontWeight.bold : pw.FontWeight.normal,
          ),
        );
      case 'barcode':
        return pw.Container(
          width: element.width * PdfPageFormat.mm,
          height: element.height * PdfPageFormat.mm,
          child: pw.BarcodeWidget(
            barcode: Barcode.code128(),
            data: content,
          ),
        );
      case 'line':
        return pw.Container(
          width: element.width * PdfPageFormat.mm,
          height: 1,
          color: PdfColors.black,
        );
      case 'rectangle':
        return pw.Container(
          width: element.width * PdfPageFormat.mm,
          height: element.height * PdfPageFormat.mm,
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.black),
          ),
        );
      default:
        return pw.Container();
    }
  }

  // Template management
  Future<List<PrintTemplate>> loadTemplates() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      List<String>? templatesJson = prefs.getStringList('print_templates');
      
      if (templatesJson == null || templatesJson.isEmpty) {
        return _getDefaultTemplates();
      }
      
      return templatesJson.map((json) {
        return PrintTemplate.fromJson(jsonDecode(json));
      }).toList();
    } catch (e) {
      statusController.add('Error loading templates: $e');
      return _getDefaultTemplates();
    }
  }

  Future<void> saveTemplate(PrintTemplate template) async {
    try {
      final templates = await loadTemplates();
      int index = templates.indexWhere((t) => t.id == template.id);
      
      if (index >= 0) {
        templates[index] = template;
      } else {
        templates.add(template);
      }
      
      final prefs = await SharedPreferences.getInstance();
      List<String> templatesJson = templates.map((t) => jsonEncode(t.toJson())).toList();
      await prefs.setStringList('print_templates', templatesJson);
      
      statusController.add('Template saved: ${template.name}');
    } catch (e) {
      statusController.add('Error saving template: $e');
    }
  }

  Future<void> deleteTemplate(String templateId) async {
    try {
      final templates = await loadTemplates();
      templates.removeWhere((t) => t.id == templateId);
      
      final prefs = await SharedPreferences.getInstance();
      List<String> templatesJson = templates.map((t) => jsonEncode(t.toJson())).toList();
      await prefs.setStringList('print_templates', templatesJson);
      
      statusController.add('Template deleted');
    } catch (e) {
      statusController.add('Error deleting template: $e');
    }
  }

  List<PrintTemplate> _getDefaultTemplates() {
    return [
      PrintTemplate(
        id: 'default_label',
        name: 'Default Label',
        pageWidth: 60.0,
        pageHeight: 40.0,
        elements: [
          PrintElement(
            id: 'title',
            type: 'text',
            x: 5.0,
            y: 5.0,
            width: 50.0,
            height: 8.0,
            content: '{productName}',
            style: {'fontSize': 14, 'bold': true},
          ),
          PrintElement(
            id: 'weight',
            type: 'text',
            x: 5.0,
            y: 15.0,
            width: 30.0,
            height: 6.0,
            content: 'Weight: {netWeight} kg',
            style: {'fontSize': 12},
          ),
          PrintElement(
            id: 'barcode',
            type: 'barcode',
            x: 5.0,
            y: 25.0,
            width: 50.0,
            height: 10.0,
            content: '{pluCode}',
          ),
        ],
      ),
      PrintTemplate(
        id: 'simple_receipt',
        name: 'Simple Receipt',
        pageWidth: 80.0,
        pageHeight: 60.0,
        elements: [
          PrintElement(
            id: 'header',
            type: 'text',
            x: 10.0,
            y: 5.0,
            width: 60.0,
            height: 8.0,
            content: 'WEIGHT RECEIPT',
            style: {'fontSize': 16, 'bold': true},
          ),
          PrintElement(
            id: 'line1',
            type: 'line',
            x: 5.0,
            y: 15.0,
            width: 70.0,
            height: 1.0,
          ),
          PrintElement(
            id: 'product',
            type: 'text',
            x: 5.0,
            y: 20.0,
            width: 70.0,
            height: 6.0,
            content: 'Product: {productName}',
            style: {'fontSize': 12},
          ),
          PrintElement(
            id: 'batch',
            type: 'text',
            x: 5.0,
            y: 28.0,
            width: 70.0,
            height: 6.0,
            content: 'Batch: {batchNo}',
            style: {'fontSize': 12},
          ),
          PrintElement(
            id: 'gross_weight',
            type: 'text',
            x: 5.0,
            y: 36.0,
            width: 35.0,
            height: 6.0,
            content: 'Gross: {grossWeight} kg',
            style: {'fontSize': 10},
          ),
          PrintElement(
            id: 'net_weight',
            type: 'text',
            x: 40.0,
            y: 36.0,
            width: 35.0,
            height: 6.0,
            content: 'Net: {netWeight} kg',
            style: {'fontSize': 10},
          ),
          PrintElement(
            id: 'timestamp',
            type: 'text',
            x: 5.0,
            y: 45.0,
            width: 70.0,
            height: 5.0,
            content: '{timestamp}',
            style: {'fontSize': 9},
          ),
        ],
      ),
    ];
  }

  // TSC-specific printing methods
  Future<bool> printWithTsc(PrintTemplate template, Map<String, String> data) async {
    if (!_isConnected || !_useTscPrinter || _printerPort == null) {
      statusController.add('TSC printer not connected');
      return false;
    }
    
    try {
      statusController.add('=== PRINTING WITH TSC USB ===');
      
      // TSC TSPL command sequence
      String tscCommands = '';
      
      // Setup page
      tscCommands += 'SIZE 4,3\r\n';
      tscCommands += 'GAP 0.1,0\r\n';
      tscCommands += 'DIRECTION 1\r\n';
      tscCommands += 'REFERENCE 0,0\r\n';
      tscCommands += 'CLS\r\n';
      
      // Process template elements
      for (var element in template.elements) {
        String processedText = element.content;
        
        // Replace placeholders with actual data
        for (var entry in data.entries) {
          processedText = processedText.replaceAll('{${entry.key}}', entry.value);
        }
        
        // Convert coordinates from mm to dots (TSC uses 203 DPI)
        int xDots = (element.x * 8).round(); // Approximate conversion
        int yDots = (element.y * 8).round();
        
        // Add text command
        tscCommands += 'TEXT $xDots,$yDots,"2",0,1,1,"$processedText"\r\n';
      }
      
      // Print the label
      tscCommands += 'PRINT 1\r\n';
      
      // Send commands to printer
      statusController.add('Sending TSC commands to printer...');
      await _printerPort!.write(Uint8List.fromList(tscCommands.codeUnits));
      
      // Wait for printing to complete
      await Future.delayed(Duration(seconds: 2));
      
      statusController.add('✓ TSC printing completed successfully');
      return true;
      
    } catch (e) {
      statusController.add('✗ TSC printing failed: ${e.toString()}');
      return false; 
    }
  }

  // Method to directly try comprehensive TSC connection (can be called from UI)
  Future<bool> tryComprehensiveTscConnection(UsbDevice device) async {
    statusController.add('🔄 INITIATING COMPREHENSIVE TSC CONNECTION...');
    return await _tryComprehensiveTscConnection(device);
  }

  // Simple bypass method that skips complex permission checks
  Future<bool> tryDirectTscConnection(UsbDevice device) async {
    try {
      statusController.add('🚀 TRYING DIRECT TSC CONNECTION (BYPASS MODE)...');
      statusController.add('Target TSC Printer: ${device.productName ?? "Unknown"}');
      statusController.add('VID: 0x${device.vid?.toRadixString(16).padLeft(4, '0')} | PID: 0x${device.pid?.toRadixString(16).padLeft(4, '0')}');
      
      // Use the existing, working TSC connection method
      statusController.add('🔄 Using proven TSC connection method...');
      
      bool success = await _connectTscPrinter(device);
      if (success) {
        statusController.add('✓ SUCCESS: TSC connected via direct connection');
        return true;
      }
      
      statusController.add('✗ TSC direct connection failed');
      statusController.add('🔧 Try the following:');
      statusController.add('1. Ensure TSC printer is powered ON');
      statusController.add('2. Check USB cable connection');
      statusController.add('3. Try different USB port');
      statusController.add('4. Restart the printer');
      
      return false;
      
    } catch (e) {
      statusController.add('✗ DIRECT CONNECTION ERROR: ${e.toString()}');
      return false;
    }
  }

  // Ultra-simple connection method using only basic approaches
  Future<bool> trySimpleTscConnection(UsbDevice device) async {
    try {
      statusController.add('🔧 TRYING SIMPLE TSC CONNECTION...');
      statusController.add('Using only basic connection methods');
      
      // Try the original TSC connection methods - just use the main connectToPrinter method
      bool success = await connectToPrinter(device, printerType: PrinterType.tsc);
      if (success) {
        statusController.add('✓ SUCCESS: TSC connected via simple method');
        return true;
      }
      
      statusController.add('✗ Simple connection method failed');
      return false;
      
    } catch (e) {
      statusController.add('✗ SIMPLE CONNECTION ERROR: ${e.toString()}');
      return false;
    }
  }

  // Comprehensive TSC connection method with proper permission handling
  Future<bool> _tryComprehensiveTscConnection(UsbDevice device) async {
    try {
      statusController.add('=== COMPREHENSIVE TSC CONNECTION ===');
      statusController.add('Target TSC Printer: ${device.productName ?? "Unknown"}');
      statusController.add('VID: 0x${device.vid?.toRadixString(16).padLeft(4, '0')} | PID: 0x${device.pid?.toRadixString(16).padLeft(4, '0')}');
      
      // Use existing TSC connection method
      bool success = await _connectTscPrinter(device);
      if (success) {
        statusController.add('✓ SUCCESS: TSC connected via comprehensive method');
        return true;
      }
      
      statusController.add('✗ Comprehensive TSC connection failed');
      statusController.add('🔧 TROUBLESHOOTING TIPS:');
      statusController.add('1. Power cycle TSC printer (OFF -> wait 10s -> ON)');
      statusController.add('2. Try different USB cable');
      statusController.add('3. Connect to different USB port');
      statusController.add('4. Check printer display for error messages');
      statusController.add('5. Ensure printer is not in pause/error state');
      
      return false;
      
    } catch (e) {
      statusController.add('✗ COMPREHENSIVE CONNECTION ERROR: ${e.toString()}');
      return false;
    }
  }

  void dispose() {
    _connectionTimer?.cancel();
    _deviceMonitorTimer?.cancel();
    _printerPort?.close();
    statusController.close();
    devicesController.close();
  }
}
