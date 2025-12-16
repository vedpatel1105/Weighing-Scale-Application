import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import '../models/plu.dart';
import '../models/log_entry.dart';
import '../models/batch.dart';
import '../services/serial_service.dart';
import '../services/file_service.dart';
import '../services/printer_service.dart';
import 'settings_screen.dart';
import 'print_label_screen.dart';
import 'batch_overview_screen.dart';
import 'debug_screen.dart';
import 'plu_management_screen.dart';

class MainScreen extends StatefulWidget {
  final SerialService serialService;
  final FileService fileService;
  final PrinterService printerService;
  final SharedPreferences prefs;

  const MainScreen({
    required this.serialService,
    required this.fileService,
    required this.printerService,
    required this.prefs,
    Key? key,
  }) : super(key: key);

  @override
  _MainScreenState createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  double currentWeight = 0.0;
  double previousWeight = 0.0;
  PLU? selectedPLU;
  int logCount = 0;
  bool autoLogEnabled = false;
  bool logOnlyStable = true;
  List<PLU> pluList = [];
  String connectionStatus = 'Disconnected';
  String _weightUnit = 'kg'; // Default unit

  // Weight stability tracking
  Timer? _stabilityTimer;
  Timer? _logCooldownTimer;
  bool _isWeightStable = false;
  bool _waitingForZero = false;
  bool _canLog = true; // Buffer to prevent multiple logs
  double _stabilityDelay = 2.0; // seconds
  double _ignoreWeightBelow = 0.1; // kg
  double _logCooldownDelay = 2.0; // seconds buffer between logs

  bool _hasLoggedCurrentWeight = false;

  Batch currentBatch = Batch(
    batchNo: '',
    timestamp: DateTime.now().toString(),
    batchTitle: '',
    productName: '',
    price: '',
  );

  @override
  void initState() {
    super.initState();

    // Load settings
    _loadSettings();

    // Listen to connection status
    widget.serialService.connectionStatusStream.listen((status) {
      setState(() {
        connectionStatus = status;
      });
    });

    // Listen to weight data
    widget.serialService.weightStream.listen((weight) {
      _handleWeightUpdate(weight);
    });

    // Initialize serial service
    widget.serialService.init();

    _loadPLUs();
    _loadBatch();
  }

  @override
  void dispose() {
    _stabilityTimer?.cancel();
    _logCooldownTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    setState(() {
      _stabilityDelay = widget.prefs.getDouble('stability_delay') ?? 2.0;
      _ignoreWeightBelow = widget.prefs.getDouble('ignore_weight_below') ?? 0.1;
      _logCooldownDelay = widget.prefs.getDouble('log_cooldown_delay') ?? 2.0;
      logOnlyStable = widget.prefs.getBool('log_only_stable') ?? true;
      autoLogEnabled = widget.prefs.getBool('auto_log') ?? false;
      _weightUnit = widget.prefs.getString('weight_unit') ?? 'kg';
    });
  }

  // Helper methods for weight conversion and display
  String _formatWeight(double weight) {
    if (_weightUnit == 'gm') {
      return '${(weight * 1000).toStringAsFixed(0)} gm';
    } else {
      return '${weight.toStringAsFixed(3)} kg';
    }
  }

  bool _isUnderWeight() {
    if (selectedPLU != null) {
      double net = currentWeight - selectedPLU!.tare;
      return net < selectedPLU!.min && currentWeight >= _ignoreWeightBelow;
    } else {
      // When no PLU selected, negative weight or weight < 500gm is underweight
      return currentWeight < 0 ||
          (currentWeight > 0 &&
              currentWeight < 0.5 &&
              currentWeight >= _ignoreWeightBelow);
    }
  }

  bool _isOverWeight() {
    if (selectedPLU != null) {
      double net = currentWeight - selectedPLU!.tare;
      return net > selectedPLU!.max && currentWeight >= _ignoreWeightBelow;
    } else {
      // When no PLU selected, weight > 500gm is overweight
      return currentWeight > 0.5;
    }
  }

  bool _isNormalWeight() {
    if (selectedPLU != null) {
      double net = currentWeight - selectedPLU!.tare;
      return net >= selectedPLU!.min &&
          net <= selectedPLU!.max &&
          currentWeight >= _ignoreWeightBelow;
    } else {
      // When no PLU selected, normal is around 500gm (±50gm range)
      return currentWeight >= 0.45 &&
          currentWeight <= 0.55 &&
          currentWeight >= _ignoreWeightBelow;
    }
  }

  void _handleWeightUpdate(double weight) {
    double previousWeightValue = currentWeight;
    setState(() {
      currentWeight = weight;
    });

    // Check for weight changes for stability tracking
    if ((currentWeight - previousWeightValue).abs() > 0.01) {
      _isWeightStable = false;
      _stabilityTimer?.cancel();

      // Start stability timer
      _stabilityTimer = Timer(
        Duration(milliseconds: (_stabilityDelay * 1000).round()),
        () {
          setState(() {
            _isWeightStable = true;
          });

          // Handle auto-logging logic
          if (autoLogEnabled && selectedPLU != null) {
            _handleAutoLogging();
          }
        },
      );
    }
  }

  void _handleAutoLogging() {
    if (selectedPLU == null || !autoLogEnabled || !_canLog) return;

    double net = currentWeight - selectedPLU!.tare;

    // If we're waiting for zero and weight is still significant, don't log
    if (_waitingForZero && currentWeight >= _ignoreWeightBelow) {
      return;
    }

    // If weight goes to zero, reset waiting state and allow new logging
    if (currentWeight < _ignoreWeightBelow) {
      _waitingForZero = false;
      _hasLoggedCurrentWeight = false;
      return;
    }

    // Check if we should log based on "log only when stable" setting
    bool shouldLogBasedOnStability = true;
    if (logOnlyStable) {
      // Only log if weight is stable AND in range
      shouldLogBasedOnStability = _isWeightStable && 
                                  (net >= selectedPLU!.min && net <= selectedPLU!.max);
    } else {
      // Log if weight is stable (regardless of range)
      shouldLogBasedOnStability = _isWeightStable;
    }

    // Auto-log conditions:
    // 1. Weight is stable (based on stability setting)
    // 2. Haven't logged this weight reading yet
    // 3. Not waiting for zero
    // 4. Can log (cooldown period has passed)
    if (shouldLogBasedOnStability &&
        !_hasLoggedCurrentWeight &&
        !_waitingForZero &&
        _canLog) {
      
      _logWeight(auto: true);
      _hasLoggedCurrentWeight = true;

      // Set waiting for zero state
      bool waitForZero = widget.prefs.getBool('wait_for_zero') ?? false;
      if (waitForZero) {
        _waitingForZero = true;
      }
    }
  }

  Future<void> _loadPLUs() async {
    pluList = await widget.fileService.loadPLUs();
    setState(() {});
  }

  Future<void> _loadBatch() async {
    final batches = await widget.fileService.loadBatches();
    if (batches.isNotEmpty) {
      currentBatch = batches.last;
    } else {
      // Create first batch if none exists
      await _createNewBatch();
    }
    await _updateLogCount();
    setState(() {});
  }

  Future<void> _updateLogCount() async {
    try {
      final logs = await widget.fileService.loadLogsForBatch(
        currentBatch.batchNo,
      );
      logCount = logs.length;
    } catch (e) {
      print('Error updating log count: $e');
      // If there's an error, keep the current count
    }
  }

  void _logWeight({bool auto = false}) async {
    // Check if we can log (cooldown buffer)
    if (!_canLog && !auto) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Please wait ${_logCooldownDelay.toInt()} seconds between manual logs'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    // Only allow logging if both PLU and batch are selected
    if (selectedPLU == null) {
      if (!auto) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Please select a PLU before logging weight')),
        );
      }
      return;
    }

    if (currentBatch.batchNo.isEmpty) {
      if (!auto) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Please create a batch before logging weight'),
          ),
        );
      }
      return;
    }

    double tare = selectedPLU!.tare;
    double net = currentWeight - tare;

    // Check "log only when stable" setting for manual logs
    if (!auto && logOnlyStable) {
      if (!_isWeightStable) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Weight is not stable. Please wait for weight to stabilize.'),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }
      
      // If log only stable is enabled, check if weight is in range
      if (net < selectedPLU!.min || net > selectedPLU!.max) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Weight is out of range. Current: ${_formatWeight(net)}, Range: ${_formatWeight(selectedPLU!.min)}-${_formatWeight(selectedPLU!.max)}'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
    }

    // For auto logging, the checks are already done in _handleAutoLogging

    final entry = LogEntry(
      timestamp: DateTime.now().toString(),
      recordNumber: logCount + 1, // Use logCount + 1 for next record number
      pluCode: selectedPLU!.pluCode,
      pluName: selectedPLU!.pluName,
      pluNo: selectedPLU!.pluNo,
      tare: tare,
      grossWeight: currentWeight,
      netWeight: net,
      minLimit: selectedPLU!.min,
      maxLimit: selectedPLU!.max,
      batchNo: currentBatch.batchNo,
      batchTitle: currentBatch.batchTitle,
      productName: currentBatch.productName,
      price: currentBatch.price,
      customFields: {
        ...currentBatch.customFields,
        'PLU_Used': '${selectedPLU!.pluCode} - ${selectedPLU!.pluName}',
        'PLU_Range':
            '${_formatWeight(selectedPLU!.min)} - ${_formatWeight(selectedPLU!.max)}',
        'PLU_Tare': '${_formatWeight(selectedPLU!.tare)}',
        'Batch_PLU_Association':
            'Batch: ${currentBatch.batchNo} | PLU: ${selectedPLU!.pluCode}',
        'Weight_Status': _isUnderWeight()
            ? 'Under'
            : _isOverWeight()
            ? 'Over'
            : 'Normal',
        'Log_Type': auto ? 'Auto' : 'Manual',
        'Weight_Stable': _isWeightStable ? 'Yes' : 'No',
      },
    );

    await widget.fileService.logWeight(entry);
    await _updateLogCount(); // Update count after logging
    
    // Start cooldown timer to prevent rapid logging
    _canLog = false;
    _logCooldownTimer?.cancel();
    _logCooldownTimer = Timer(
      Duration(milliseconds: (_logCooldownDelay * 1000).round()),
      () {
        setState(() {
          _canLog = true;
        });
      },
    );

    setState(() {});

    if (!auto) {
      String statusInfo = _isUnderWeight()
          ? ' (Under)'
          : _isOverWeight()
          ? ' (Over)'
          : ' (Normal)';
      String stabilityInfo = _isWeightStable ? ' [Stable]' : ' [Unstable]';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Weight logged: ${_formatWeight(net)} for PLU ${selectedPLU!.pluCode}$statusInfo$stabilityInfo (Record #${logCount})',
          ),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  Future<void> _endCurrentBatch() async {
    if (logCount == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Cannot end batch with no logged weights'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    // Show confirmation dialog
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('End Current Batch'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Are you sure you want to end the current batch?'),
            SizedBox(height: 12),
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue[50],
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue[200]!),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Current Batch: ${currentBatch.batchNo}',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text('Records: $logCount'),
                  if (selectedPLU != null)
                    Text('Current PLU: ${selectedPLU!.pluCode}'),
                ],
              ),
            ),
            SizedBox(height: 12),
            Text('A new batch will be created automatically.'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text('End Batch'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _createNewBatch();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Batch ended. New batch created: ${currentBatch.batchNo}',
          ),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  Future<void> _createNewBatch() async {
    // Generate new batch number
    final batches = await widget.fileService.loadBatches();
    String newBatchNo =
        'BATCH${(batches.length + 1).toString().padLeft(3, '0')}';

    // Create new batch
    currentBatch = Batch(
      batchNo: newBatchNo,
      timestamp: DateTime.now().toString(),
      batchTitle: '',
      productName: '',
      price: '',
    );

    // Save the new batch
    await widget.fileService.saveBatch(currentBatch);

    // Reset log count for new batch (don't reset PLU selection)
    logCount = 0;
    _hasLoggedCurrentWeight = false;
    _waitingForZero = false;
    _canLog = true; // Reset log cooldown for new batch

    setState(() {});
  }

  void _showPermissionHelp() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text('USB Permission Help'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'If you see "USB permission denied" errors:',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 8),
                Text(
                  '1. Go to Debug screen and tap "Permission" for your scale device',
                ),
                Text('2. Grant permission when Android asks'),
                Text('3. If permission dialog doesn\'t appear:'),
                Text(
                  '   • Go to Android Settings > Apps > Priveda > Permissions',
                ),
                Text('   • Enable any USB-related permissions'),
                Text('   • Reconnect the USB device'),
                SizedBox(height: 8),
                Text('4. Make sure:'),
                Text(
                  '   • USB cable supports data transfer (not just charging)',
                ),
                Text('   • Device is properly connected'),
                Text('   • Scale is powered on'),
                SizedBox(height: 8),
                Text('5. Try unplugging and reconnecting the USB device'),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('OK'),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        DebugScreen(serialService: widget.serialService),
                  ),
                );
              },
              child: Text('Go to Debug'),
            ),
          ],
        );
      },
    );
  }

  // Show PLU details modal
  void _showPLUDetails() {
    if (selectedPLU == null) return;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('PLU Details'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildDetailRow('PLU No', selectedPLU!.pluNo),
              _buildDetailRow('PLU Code', selectedPLU!.pluCode),
              _buildDetailRow('PLU Name', selectedPLU!.pluName),
              _buildDetailRow('Tare', _formatWeight(selectedPLU!.tare)),
              _buildDetailRow('Min Weight', _formatWeight(selectedPLU!.min)),
              _buildDetailRow('Max Weight', _formatWeight(selectedPLU!.max)),
              if (selectedPLU!.info.isNotEmpty) ...[
                Divider(),
                Text(
                  'Additional Info:',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 8),
                ...selectedPLU!.info.entries.map(
                  (entry) => _buildDetailRow(entry.key, entry.value),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Close'),
          ),
        ],
      ),
    );
  }

  // Show Batch details modal
  void _showBatchDetails() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Batch Details'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildDetailRow('Batch No', currentBatch.batchNo),
              _buildDetailRow(
                'Timestamp',
                DateTime.parse(currentBatch.timestamp).toString().split('.')[0],
              ),
              if (currentBatch.batchTitle.isNotEmpty)
                _buildDetailRow('Batch Title', currentBatch.batchTitle),
              if (currentBatch.productName.isNotEmpty)
                _buildDetailRow('Product Name', currentBatch.productName),
              if (currentBatch.price.isNotEmpty)
                _buildDetailRow('Price', currentBatch.price),
              if (currentBatch.customFields.isNotEmpty) ...[
                Divider(),
                Text(
                  'Custom Fields:',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 8),
                ...currentBatch.customFields.entries.map(
                  (entry) => _buildDetailRow(entry.key, entry.value),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label + ':',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: Colors.grey[700],
              ),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? 'Not set' : value,
              style: TextStyle(
                color: value.isEmpty ? Colors.grey[500] : Colors.grey[800],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoCard(String title, String value, Color color) {
    return Container(
      padding: EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey[800],
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Text(
            title,
            style: TextStyle(
              color: Colors.white70,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCircularIndicator(String label, bool isActive, Color color) {
    return Column(
      children: [
        Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isActive ? color : Colors.grey[300],
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: isActive ? Colors.white : Colors.grey[600],
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSelectionCard(
    String title,
    String subtitle,
    VoidCallback onTap,
    VoidCallback onInfo,
  ) {
    return Container(
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[300]!),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            spreadRadius: 1,
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[800],
                ),
              ),
              IconButton(
                onPressed: onInfo,
                icon: Icon(Icons.info_outline, color: Colors.blue),
                iconSize: 20,
              ),
            ],
          ),
          SizedBox(height: 8),
          Text(
            subtitle,
            style: TextStyle(fontSize: 14, color: Colors.grey[600]),
          ),
          SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: onTap,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text('Select'),
            ),
          ),
        ],
      ),
    );
  }

  // Method to show PLU selection dialog
  void _showPLUSelectionDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Select PLU'),
        content: Container(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: pluList.length,
            itemBuilder: (context, index) {
              final plu = pluList[index];
              return ListTile(
                title: Text('${plu.pluCode} - ${plu.pluName}'),
                subtitle: Text(
                  'No: ${plu.pluNo} | Range: ${_formatWeight(plu.min)}-${_formatWeight(plu.max)}',
                ),
                onTap: () {
                  setState(() {
                    selectedPLU = plu;
                    _hasLoggedCurrentWeight = false;
                    _waitingForZero = false;
                    _canLog = true; // Reset log cooldown when selecting new PLU
                  });
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'PLU Selected: ${plu.pluCode} - ${plu.pluName}',
                      ),
                      backgroundColor: Colors.green,
                    ),
                  );
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancel'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Triveni Electronics'),
        backgroundColor: Colors.green,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            onPressed: () => Navigator.pushNamed(context, '/printer_management'),
            icon: Icon(Icons.print),
            tooltip: 'Printer Management',
          ),
          IconButton(
            onPressed: _showPermissionHelp,
            icon: Icon(Icons.help_outline),
            tooltip: 'Help',
          ),
          IconButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => SettingsScreen(
                  prefs: widget.prefs,
                  currentBatch: currentBatch,
                  serialService: widget.serialService,
                ),
              ),
            ).then((_) => _loadSettings()),
            icon: Icon(Icons.settings),
            tooltip: 'Settings',
          ),
        ],
      ),
      body: Column(
        children: [
          // Connection Status Bar
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(vertical: 8, horizontal: 16),
            decoration: BoxDecoration(
              color: widget.serialService.isConnected
                  ? Colors.green[100]
                  : Colors.red[100],
              border: Border(
                bottom: BorderSide(
                  color: widget.serialService.isConnected
                      ? Colors.green
                      : Colors.red,
                  width: 2,
                ),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  widget.serialService.isConnected
                      ? Icons.link
                      : Icons.link_off,
                  color: widget.serialService.isConnected
                      ? Colors.green[800]
                      : Colors.red[800],
                  size: 20,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Scale Status: ${widget.serialService.isConnected ? 'Connected' : 'Disconnected'}',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: widget.serialService.isConnected
                          ? Colors.green[800]
                          : Colors.red[800],
                      fontSize: 14,
                    ),
                  ),
                ),
                if (!widget.serialService.isConnected)
                  TextButton(
                    onPressed: () => widget.serialService.reconnect(),
                    child: Text(
                      'Reconnect',
                      style: TextStyle(color: Colors.blue[700]),
                    ),
                  ),
              ],
            ),
          ),

          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: Column(
                children: [
                  // Live Weight Display like the uploaded image
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.grey[900],
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.2),
                          spreadRadius: 2,
                          blurRadius: 8,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Icon(Icons.circle, color: Colors.blue, size: 12),
                            SizedBox(width: 8),
                            Text(
                              'Live Weight Display',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 16),

                        // Big weight display
                        Text(
                          _formatWeight(currentWeight),
                          style: TextStyle(
                            color: Colors.green,
                            fontSize: 48,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2,
                          ),
                        ),

                        SizedBox(height: 16),

                        // Info cards row
                        Row(
                          children: [
                            Expanded(
                              child: _buildInfoCard(
                                'Records',
                                logCount.toString(),
                                Colors.blue,
                              ),
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: _buildInfoCard(
                                'PLU Name',
                                selectedPLU?.pluName ?? 'None',
                                Colors.green,
                              ),
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: _buildInfoCard(
                                'Min',
                                selectedPLU != null
                                    ? _formatWeight(selectedPLU!.min)
                                    : 'N/A',
                                Colors.orange,
                              ),
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: _buildInfoCard(
                                'Max',
                                selectedPLU != null
                                    ? _formatWeight(selectedPLU!.max)
                                    : 'N/A',
                                Colors.orange,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 12),

                        // Additional status info cards
                        Row(
                          children: [
                            Expanded(
                              child: _buildInfoCard(
                                'Auto Log',
                                autoLogEnabled ? 'ON' : 'OFF',
                                autoLogEnabled ? Colors.green : Colors.grey,
                              ),
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: _buildInfoCard(
                                'Stability',
                                _isWeightStable ? 'STABLE' : 'UNSTABLE',
                                _isWeightStable ? Colors.green : Colors.orange,
                              ),
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: _buildInfoCard(
                                'Log Buffer',
                                _canLog ? 'READY' : 'WAIT',
                                _canLog ? Colors.green : Colors.red,
                              ),
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: _buildInfoCard(
                                'Only Stable',
                                logOnlyStable ? 'ON' : 'OFF',
                                logOnlyStable ? Colors.blue : Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 20),

                  // Three circular indicators
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _buildCircularIndicator(
                        'UNDER',
                        _isUnderWeight(),
                        Colors.red,
                      ),
                      _buildCircularIndicator(
                        'NORMAL',
                        _isNormalWeight(),
                        Colors.green,
                      ),
                      _buildCircularIndicator(
                        'OVER',
                        _isOverWeight(),
                        Colors.orange,
                      ),
                    ],
                  ),
                  SizedBox(height: 20),

                  // Weight breakdown similar to image
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.grey[100],
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey[300]!),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            children: [
                              Text(
                                'Gross Weight',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey[600],
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                _formatWeight(currentWeight),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.grey[800],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              Text(
                                'Tare Weight',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey[600],
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                selectedPLU != null
                                    ? _formatWeight(selectedPLU!.tare)
                                    : _formatWeight(0.0),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.grey[800],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              Text(
                                'Net Weight',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey[600],
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                selectedPLU != null
                                    ? _formatWeight(
                                        currentWeight - selectedPLU!.tare,
                                      )
                                    : _formatWeight(currentWeight),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.blue,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 20),
                  // Action buttons - Three horizontal buttons
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _canLog ? _logWeight : null,
                          icon: Icon(_canLog ? Icons.save : Icons.timer),
                          label: Text(_canLog ? 'Log Weight' : 'Cooldown...'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _canLog ? Colors.green : Colors.grey,
                            foregroundColor: Colors.white,
                            padding: EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => PrintLabelScreen(
                                fileService: widget.fileService,
                                serialService: widget.serialService,
                                printerService: widget.printerService,
                              ),
                            ),
                          ),
                          icon: Icon(Icons.print),
                          label: Text('Print Label'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blue,
                            foregroundColor: Colors.white,
                            padding: EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _endCurrentBatch,
                          icon: Icon(Icons.stop),
                          label: Text('End Batch'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red,
                            foregroundColor: Colors.white,
                            padding: EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 20),
                  // PLU and Batch selection cards
                  Row(
                    children: [
                      Expanded(
                        child: _buildSelectionCard(
                          'PLU Selection',
                          selectedPLU != null
                              ? '${selectedPLU!.pluCode} - ${selectedPLU!.pluName}'
                              : 'No PLU selected',
                          _showPLUSelectionDialog,
                          () => selectedPLU != null ? _showPLUDetails() : null,
                        ),
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: _buildSelectionCard(
                          'Batch Info',
                          currentBatch.batchNo.isNotEmpty
                              ? '${currentBatch.batchNo}${currentBatch.productName.isNotEmpty ? '\n${currentBatch.productName}' : ''}'
                              : 'No active batch',
                          () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => BatchOverviewScreen(
                                fileService: widget.fileService,
                              ),
                            ),
                          ).then((_) async {
                            // Refresh data when returning from batch overview
                            await _loadBatch();
                            setState(() {});
                          }),
                          () => currentBatch.batchNo.isNotEmpty
                              ? _showBatchDetails()
                              : null,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        backgroundColor: Colors.white,
        selectedItemColor: Colors.green,
        unselectedItemColor: Colors.grey,
        currentIndex: 0, // Home is selected
        items: [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.inventory), label: 'PLU'),
          BottomNavigationBarItem(
            icon: Icon(Icons.batch_prediction),
            label: 'Batch',
          ),
        ],
        onTap: (index) {
          switch (index) {
            case 0:
              // Already on home, do nothing
              break;
            case 1:
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      PLUManagementScreen(fileService: widget.fileService),
                ),
              );
              break;
            case 2:
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      BatchOverviewScreen(fileService: widget.fileService),
                ),
              ).then((_) async {
                // Refresh data when returning from batch overview
                await _loadBatch();
                setState(() {});
              });
              break;
          }
        },
      ),
    );
  }
}
