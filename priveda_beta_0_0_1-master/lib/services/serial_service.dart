import 'dart:async';
import 'dart:typed_data';
import 'dart:convert';
import 'package:usb_serial/usb_serial.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SerialService {
  UsbPort? scalePort;
  UsbPort? printerPort;
  StreamController<double> weightController = StreamController.broadcast();
  StreamController<String> connectionStatusController = StreamController.broadcast();
  StreamController<List<int>> availableBaudRatesController = StreamController.broadcast();
  
  String _buffer = '';
  bool _isConnected = false;
  Timer? _reconnectTimer;
  Timer? _heartbeatTimer;
  int _selectedBaudRate = 9600; // Default to 9600 as suggested
  
  // Common VID/PID combinations for weight scales
  static const List<Map<String, int>> scaleDevices = [
    {'vid': 0x0403, 'pid': 0x6001}, // FTDI FT232
    {'vid': 0x0403, 'pid': 0x6015}, // FTDI FT231X
    {'vid': 0x1A86, 'pid': 0x7523}, // CH340
    {'vid': 0x10C4, 'pid': 0xEA60}, // CP2102
    {'vid': 0x067B, 'pid': 0x2303}, // PL2303
    {'vid': 0x0404, 'pid': 0x6015}, // Original hardcoded value
  ];
  
  // Common VID/PID combinations for printers
  static const List<Map<String, int>> printerDevices = [
    {'vid': 0x1203, 'pid': 0x0274}, // TSC TTP-244 Plus (your printer)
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

  bool get isConnected => _isConnected;
  Stream<double> get weightStream => weightController.stream;
  Stream<String> get connectionStatusStream => connectionStatusController.stream;
  Stream<List<int>> get availableBaudRatesStream => availableBaudRatesController.stream;
  
  // Available baud rates for user selection
  List<int> get availableBaudRates => [9600, 19200, 38400, 57600, 115200];
  
  // Get current baud rate
  int get currentBaudRate => _selectedBaudRate;
  
  // Set the baud rate to use for connection
  void setBaudRate(int baudRate) {
    _selectedBaudRate = baudRate;
  }

  Future<void> init() async {
    connectionStatusController.add('Initializing...');
    await _loadSavedBaudRate();
    await _connectToScale();
    _startHeartbeat();
  }

  Future<void> _loadSavedBaudRate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _selectedBaudRate = prefs.getInt('baud_rate') ?? 9600;
      connectionStatusController.add('Using saved baud rate: $_selectedBaudRate bps');
    } catch (e) {
      connectionStatusController.add('Could not load saved baud rate, using default: 9600 bps');
      _selectedBaudRate = 9600;
    }
  }

  Future<void> _connectToScale() async {
    try {
      connectionStatusController.add('Scanning for devices...');
      List<UsbDevice> devices = await UsbSerial.listDevices();
      
      if (devices.isEmpty) {
        connectionStatusController.add('No USB devices found');
        _scheduleReconnect();
        return;
      }

      UsbDevice? scaleDevice;
      
      // Try to find scale device
      for (var device in devices) {
        for (var scaleConfig in scaleDevices) {
          if (device.vid == scaleConfig['vid'] && device.pid == scaleConfig['pid']) {
            scaleDevice = device;
            break;
          }
        }
        if (scaleDevice != null) break;
      }

      if (scaleDevice == null) {
        connectionStatusController.add('Scale not found. Available devices:');
        for (var device in devices) {
          connectionStatusController.add('VID: ${device.vid?.toRadixString(16) ?? 'unknown'}, PID: ${device.pid?.toRadixString(16) ?? 'unknown'}');
        }
        _scheduleReconnect();
        return;
      }

      // Request USB permission explicitly
      connectionStatusController.add('Requesting USB permission...');
      
      try {
        // The usb_serial package automatically requests permission when creating a port
        // But we need to handle the case where permission is denied
        scalePort = await scaleDevice.create();
        
        if (scalePort == null) {
          connectionStatusController.add('Failed to create port - permission may be denied or device unavailable');
          connectionStatusController.add('Make sure to grant USB permission when prompted');
          _scheduleReconnect();
          return;
        }
        
        connectionStatusController.add('USB access granted and port created successfully');
      } catch (e) {
        String errorMsg = e.toString().toLowerCase();
        if (errorMsg.contains('permission') || errorMsg.contains('securityexception') || errorMsg.contains('access')) {
          connectionStatusController.add('USB permission denied. Please:');
          connectionStatusController.add('1. Disconnect and reconnect the USB device');
          connectionStatusController.add('2. Grant permission when prompted');
          connectionStatusController.add('3. Try the reconnect button');
          _scheduleReconnect();
          return;
        } else {
          connectionStatusController.add('Error creating port: $e');
          _scheduleReconnect();
          return;
        }
      }

      connectionStatusController.add('Connecting to scale...');

      bool opened = await scalePort!.open();
      if (!opened) {
        connectionStatusController.add('Failed to open port - check USB connection');
        _scheduleReconnect();
        return;
      }

      // Use the selected baud rate first, then try others if it fails
      List<int> baudRates = [_selectedBaudRate];
      // Add other rates if the selected one is not in the list
      List<int> otherRates = [9600, 19200, 38400, 57600, 115200]
          .where((rate) => rate != _selectedBaudRate)
          .toList();
      baudRates.addAll(otherRates);
      
      bool configured = false;
      
      for (int baudRate in baudRates) {
        try {
          await scalePort!.setPortParameters(
            baudRate,
            UsbPort.DATABITS_8,
            UsbPort.STOPBITS_1,
            UsbPort.PARITY_NONE,
          );
          configured = true;
          connectionStatusController.add('Connected at $baudRate baud');
          break;
        } catch (e) {
          connectionStatusController.add('Failed to connect at $baudRate baud: $e');
          continue;
        }
      }

      if (!configured) {
        connectionStatusController.add('Failed to configure port');
        await scalePort!.close();
        scalePort = null;
        _scheduleReconnect();
        return;
      }

      _isConnected = true;
      connectionStatusController.add('Scale connected successfully');
      _startReading();
      
    } catch (e) {
      connectionStatusController.add('Connection error: $e');
      _scheduleReconnect();
    }
  }

  void _startReading() {
    _buffer = '';
    scalePort?.inputStream?.listen(
      (Uint8List data) {
        try {
          String str = utf8.decode(data, allowMalformed: true);
          _buffer += str;
          _processBuffer();
        } catch (e) {
          connectionStatusController.add('Data decode error: $e');
        }
      },
      onError: (error) {
        connectionStatusController.add('Stream error: $error');
        _isConnected = false;
        _scheduleReconnect();
      },
      onDone: () {
        connectionStatusController.add('Stream closed');
        _isConnected = false;
        _scheduleReconnect();
      },
    );
  }

  void _processBuffer() {
    // Process complete lines from the buffer
    while (_buffer.contains('\n') || _buffer.contains('\r')) {
      int lineEnd = _buffer.indexOf('\n');
      if (lineEnd == -1) lineEnd = _buffer.indexOf('\r');
      
      String line = _buffer.substring(0, lineEnd).trim();
      _buffer = _buffer.substring(lineEnd + 1);
      
      if (line.isNotEmpty) {
        _parseWeightData(line);
      }
    }
    
    // Keep buffer size reasonable
    if (_buffer.length > 1000) {
      _buffer = _buffer.substring(_buffer.length - 500);
    }
  }

  void _parseWeightData(String data) {
    try {
      // Sanitize input data first
      if (data.isEmpty || data.length > 100) {
        return; // Skip empty or overly long data
      }
      
      // Remove any control characters and trim
      data = data.replaceAll(RegExp(r'[\x00-\x1F\x7F-\x9F]'), '').trim();
      
      if (data.isEmpty) {
        return;
      }
      
      // Multiple weight parsing patterns - ordered from most specific to least
      List<RegExp> patterns = [
        RegExp(r'ST,\s*([+-]?\d{1,6}\.?\d{0,3})'), // Format: ST, 123.45
        RegExp(r'WT\s*[:\s]\s*([+-]?\d{1,6}\.?\d{0,3})'), // Format: WT: 123.45
        RegExp(r'([+-]?\d{1,6}\.\d{1,3})(?![.\d])'), // Specific decimal format
        RegExp(r'([+-]?\d{1,6})(?![.\d])'), // Integer weights
        RegExp(r'([+-]?\d*\.?\d+)'), // Fallback decimal number
      ];

      for (RegExp pattern in patterns) {
        Match? match = pattern.firstMatch(data);
        if (match != null) {
          String? weightStr = match.group(1) ?? match.group(0);
          
          if (weightStr == null || weightStr.isEmpty) {
            continue;
          }
          
          // Clean up the weight string more carefully
          weightStr = weightStr.replaceAll(RegExp(r'[^\d\.\-\+]'), '');
          
          // Validate the string format before parsing
          if (!RegExp(r'^[+-]?\d*\.?\d*$').hasMatch(weightStr) || weightStr.isEmpty) {
            continue;
          }
          
          // Check for multiple decimal points
          if (weightStr.split('.').length > 2) {
            continue;
          }
          
          double? weight = double.tryParse(weightStr);
          if (weight != null && weight.isFinite) {
            // Validate reasonable weight range (adjust as needed)
            if (weight >= -999999 && weight <= 999999) {
              weightController.add(weight);
              return;
            }
          }
        }
      }
      
      // If no patterns matched and data looks like it might contain weight info, log for debugging
      if (data.length < 50 && (data.contains(RegExp(r'\d')) || data.toLowerCase().contains('weight'))) {
        connectionStatusController.add('Unparsed data: "$data"');
      }
    } catch (e) {
      // More specific error handling
      if (e is RangeError) {
        connectionStatusController.add('Range error parsing weight data: ${e.message}');
      } else if (e is FormatException) {
        connectionStatusController.add('Format error parsing weight data: ${e.message}');
      } else {
        connectionStatusController.add('Parse error: ${e.toString()}');
      }
    }
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(Duration(seconds: 5), (timer) {
      if (_isConnected && scalePort != null) {
        // Send a simple command to check if scale is still responding
        try {
          // Most scales respond to these commands
          scalePort!.write(Uint8List.fromList('\r\n'.codeUnits));
        } catch (e) {
          connectionStatusController.add('Heartbeat failed: $e');
          _isConnected = false;
          _scheduleReconnect();
        }
      }
    });
  }

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: 5), () {
      if (!_isConnected) {
        _connectToScale();
      }
    });
  }

  Future<void> reconnect() async {
    _isConnected = false;
    _reconnectTimer?.cancel();
    await scalePort?.close();
    scalePort = null;
    await _connectToScale();
  }

  Future<void> printLabel(List<String> lines) async {
    connectionStatusController.add('=== STARTING PRINT JOB ===');
    
    if (printerPort == null) {
      connectionStatusController.add('Printer not connected, attempting connection...');
      await _connectToPrinter();
    }
    
    if (printerPort == null) {
      connectionStatusController.add('✗ Printer connection failed');
      throw Exception('Printer not connected');
    }

    try {
      connectionStatusController.add('Sending print commands...');
      
      // TSC printer initialization commands
      await _sendPrintCommand('SIZE 60 mm,40 mm\r\n');
      await Future.delayed(Duration(milliseconds: 50));
      
      await _sendPrintCommand('GAP 2 mm,0 mm\r\n');
      await Future.delayed(Duration(milliseconds: 50));
      
      await _sendPrintCommand('DENSITY 8\r\n');
      await Future.delayed(Duration(milliseconds: 50));
      
      await _sendPrintCommand('CLS\r\n');
      await Future.delayed(Duration(milliseconds: 100));
      
      // Print text lines
      int y = 20;
      for (int i = 0; i < lines.length; i++) {
        String line = lines[i];
        String cmd = 'TEXT 20,$y,"0",0,1,1,"$line"\r\n';
        connectionStatusController.add('Printing line ${i + 1}: $line');
        await _sendPrintCommand(cmd);
        await Future.delayed(Duration(milliseconds: 50));
        y += 40;
      }
      
      // Print the label
      await _sendPrintCommand('PRINT 1\r\n');
      await Future.delayed(Duration(milliseconds: 500));
      
      connectionStatusController.add('✓ Print job completed successfully');
      
    } catch (e) {
      connectionStatusController.add('✗ Print job failed: $e');
      throw Exception('Print failed: $e');
    }
  }
  
  Future<void> _sendPrintCommand(String command) async {
    try {
      await printerPort!.write(Uint8List.fromList(command.codeUnits));
      connectionStatusController.add('Command sent: ${command.replaceAll('\r\n', '\\r\\n')}');
    } catch (e) {
      connectionStatusController.add('Command failed: $e');
      throw e;
    }
  }

  Future<void> _connectToPrinter() async {
    connectionStatusController.add('=== PRINTER CONNECTION ATTEMPT ===');
    List<UsbDevice> devices = await UsbSerial.listDevices();
    
    UsbDevice? printerDevice;
    
    // Find printer device
    for (var device in devices) {
      for (var printerConfig in printerDevices) {
        if (device.vid == printerConfig['vid'] && device.pid == printerConfig['pid']) {
          printerDevice = device;
          connectionStatusController.add('Found printer device: ${device.productName ?? "Unknown"}');
          connectionStatusController.add('VID: 0x${device.vid?.toRadixString(16).padLeft(4, '0') ?? "Unknown"}');
          connectionStatusController.add('PID: 0x${device.pid?.toRadixString(16).padLeft(4, '0') ?? "Unknown"}');
          break;
        }
      }
      if (printerDevice != null) break;
    }
    
    if (printerDevice == null) {
      connectionStatusController.add('No compatible printer found');
      return;
    }
    
    // Try multiple connection strategies
    try {
      connectionStatusController.add('--- ATTEMPTING PRINTER CONNECTION ---');
      
      // Strategy 1: Standard connection
      try {
        printerPort = await printerDevice.create();
        if (printerPort != null) {
          await printerPort!.open();
          await printerPort!.setPortParameters(
            9600,
            UsbPort.DATABITS_8,
            UsbPort.STOPBITS_1,
            UsbPort.PARITY_NONE,
          );
          connectionStatusController.add('✓ Printer connected successfully');
          return;
        }
      } catch (e) {
        connectionStatusController.add('Standard connection failed: $e');
      }
      
      // Strategy 2: Try different baud rates
      if (printerPort != null) {
        List<int> baudRates = [9600, 115200, 38400, 19200, 57600, 4800];
        for (int baudRate in baudRates) {
          try {
            await printerPort!.setPortParameters(
              baudRate,
              UsbPort.DATABITS_8,
              UsbPort.STOPBITS_1,
              UsbPort.PARITY_NONE,
            );
            connectionStatusController.add('✓ Printer configured at $baudRate baud');
            return;
          } catch (e) {
            connectionStatusController.add('Failed at $baudRate baud: $e');
            continue;
          }
        }
      }
      
      // Strategy 3: Force connection with minimal configuration
      try {
        printerPort = await printerDevice.create();
        if (printerPort != null) {
          bool opened = await printerPort!.open();
          if (opened) {
            connectionStatusController.add('✓ Force connection successful - minimal configuration');
            return;
          }
        }
      } catch (e) {
        connectionStatusController.add('Force connection failed: $e');
      }
      
      connectionStatusController.add('✗ All printer connection strategies failed');
      printerPort = null;
      
    } catch (e) {
      connectionStatusController.add('Printer connection error: $e');
      printerPort = null;
    }
  }

  Future<bool> requestPermissionForDevice(UsbDevice device) async {
    try {
      connectionStatusController.add('Requesting permission for device VID: ${device.vid?.toRadixString(16)} PID: ${device.pid?.toRadixString(16)}');
      
      // Try to create a port - this should trigger permission dialog
      UsbPort? testPort = await device.create();
      if (testPort != null) {
        await testPort.close();
        connectionStatusController.add('Permission granted for device');
        return true;
      } else {
        connectionStatusController.add('Failed to get permission for device');
        return false;
      }
    } catch (e) {
      String errorMsg = e.toString().toLowerCase();
      if (errorMsg.contains('permission') || errorMsg.contains('securityexception')) {
        connectionStatusController.add('Permission denied for device');
        return false;
      } else {
        connectionStatusController.add('Permission request failed: $e');
        return false;
      }
    }
  }

  void dispose() {
    _reconnectTimer?.cancel();
    _heartbeatTimer?.cancel();
    scalePort?.close();
    printerPort?.close();
    weightController.close();
    connectionStatusController.close();
  }
}
