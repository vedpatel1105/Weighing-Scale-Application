import 'package:flutter/material.dart';
import 'package:usb_serial/usb_serial.dart';
import '../services/serial_service.dart';

class DebugScreen extends StatefulWidget {
  final SerialService serialService;

  const DebugScreen({required this.serialService, Key? key}) : super(key: key);

  @override
  _DebugScreenState createState() => _DebugScreenState();
}

class _DebugScreenState extends State<DebugScreen> {
  List<UsbDevice> devices = [];
  List<String> statusMessages = [];
  bool isScanning = false;

  @override
  void initState() {
    super.initState();
    widget.serialService.connectionStatusStream.listen((status) {
      setState(() {
        statusMessages.insert(0, '${DateTime.now().toString().substring(11, 19)}: $status');
        if (statusMessages.length > 50) {
          statusMessages.removeLast();
        }
      });
    });
    _scanDevices();
  }

  Future<void> _scanDevices() async {
    setState(() => isScanning = true);
    try {
      List<UsbDevice> deviceList = await UsbSerial.listDevices();
      setState(() {
        devices = deviceList;
        isScanning = false;
      });
    } catch (e) {
      setState(() {
        statusMessages.insert(0, '${DateTime.now().toString().substring(11, 19)}: Scan error: $e');
        isScanning = false;
      });
    }
  }

  Future<void> _testDevice(UsbDevice device) async {
    try {
      statusMessages.insert(0, '${DateTime.now().toString().substring(11, 19)}: Testing device VID:${device.vid?.toRadixString(16)} PID:${device.pid?.toRadixString(16)}');
      
      UsbPort? port = await device.create();
      if (port != null) {
        bool opened = await port.open();
        if (opened) {
          // Get current baud rate from service
          int baudRate = widget.serialService.currentBaudRate;
          await port.setPortParameters(
            baudRate,
            UsbPort.DATABITS_8,
            UsbPort.STOPBITS_1,
            UsbPort.PARITY_NONE,
          );
          
          statusMessages.insert(0, '${DateTime.now().toString().substring(11, 19)}: Device opened successfully at $baudRate baud');
          
          // Listen for 5 seconds
          var subscription = port.inputStream?.listen((data) {
            String str = String.fromCharCodes(data);
            statusMessages.insert(0, '${DateTime.now().toString().substring(11, 19)}: Raw data: $str');
            setState(() {});
          });
          
          await Future.delayed(Duration(seconds: 5));
          subscription?.cancel();
          await port.close();
          
          statusMessages.insert(0, '${DateTime.now().toString().substring(11, 19)}: Test complete');
        } else {
          statusMessages.insert(0, '${DateTime.now().toString().substring(11, 19)}: Failed to open device');
        }
      } else {
        statusMessages.insert(0, '${DateTime.now().toString().substring(11, 19)}: Failed to create port');
      }
    } catch (e) {
      if (e.toString().contains('permission') || e.toString().contains('SecurityException')) {
        statusMessages.insert(0, '${DateTime.now().toString().substring(11, 19)}: Permission denied. Tap "Request Permission" button.');
      } else {
        statusMessages.insert(0, '${DateTime.now().toString().substring(11, 19)}: Test error: $e');
      }
    }
    setState(() {});
  }

  Future<void> _requestPermission(UsbDevice device) async {
    bool granted = await widget.serialService.requestPermissionForDevice(device);
    if (granted) {
      statusMessages.insert(0, '${DateTime.now().toString().substring(11, 19)}: Permission granted for device');
    } else {
      statusMessages.insert(0, '${DateTime.now().toString().substring(11, 19)}: Permission denied or failed');
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Serial Debug'),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh),
            onPressed: isScanning ? null : _scanDevices,
          ),
        ],
      ),
      body: Column(
        children: [
          // Device List
          Expanded(
            flex: 1,
            child: Card(
              margin: EdgeInsets.all(8),
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.all(8),
                    child: Text('USB Devices', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  ),
                  Expanded(
                    child: isScanning
                        ? Center(child: CircularProgressIndicator())
                        : devices.isEmpty
                            ? Center(child: Text('No devices found'))
                            : ListView.builder(
                                itemCount: devices.length,
                                itemBuilder: (context, index) {
                                  UsbDevice device = devices[index];
                                  return ListTile(
                                    title: Text('Device ${index + 1}'),
                                    subtitle: Text(
                                      'VID: ${device.vid?.toRadixString(16) ?? 'unknown'}\n'
                                      'PID: ${device.pid?.toRadixString(16) ?? 'unknown'}\n'
                                      'Name: ${device.productName ?? 'Unknown'}\n'
                                      'Manufacturer: ${device.manufacturerName ?? 'Unknown'}',
                                    ),
                                    trailing: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        ElevatedButton(
                                          onPressed: () => _requestPermission(device),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.orange,
                                            foregroundColor: Colors.white,
                                          ),
                                          child: Text('Permission'),
                                        ),
                                        SizedBox(height: 4),
                                        ElevatedButton(
                                          onPressed: () => _testDevice(device),
                                          child: Text('Test'),
                                        ),
                                      ],
                                    ),
                                    isThreeLine: true,
                                  );
                                },
                              ),
                  ),
                ],
              ),
            ),
          ),
          // Status Messages
          Expanded(
            flex: 1,
            child: Card(
              margin: EdgeInsets.all(8),
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.all(8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Connection Status', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        ElevatedButton(
                          onPressed: () {
                            setState(() {
                              statusMessages.clear();
                            });
                          },
                          child: Text('Clear'),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: statusMessages.isEmpty
                        ? Center(child: Text('No status messages'))
                        : ListView.builder(
                            itemCount: statusMessages.length,
                            itemBuilder: (context, index) {
                              return Padding(
                                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                child: Text(
                                  statusMessages[index],
                                  style: TextStyle(fontSize: 12, fontFamily: 'monospace'),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
          // Control Buttons
          Padding(
            padding: EdgeInsets.all(8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                ElevatedButton(
                  onPressed: () => widget.serialService.reconnect(),
                  child: Text('Reconnect Scale'),
                ),
                ElevatedButton(
                  onPressed: _scanDevices,
                  child: Text('Scan Devices'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
