import 'package:flutter/material.dart';
import '../services/serial_service.dart';
import '../services/file_service.dart';
import '../services/printer_service.dart';

class PrintLabelScreen extends StatefulWidget {
  final SerialService serialService;
  final FileService fileService;
  final PrinterService printerService;

  const PrintLabelScreen({
    required this.serialService,
    required this.fileService,
    required this.printerService,
    Key? key,
  }) : super(key: key);

  @override
  _PrintLabelScreenState createState() => _PrintLabelScreenState();
}

class _PrintLabelScreenState extends State<PrintLabelScreen> {
  List<Map<String, dynamic>> fields = [];
  String extraText = '';
  int batchRow = -1, pluRow = -1, logRow = -1;
  List<PrintTemplate> _templates = [];
  PrintTemplate? _selectedTemplate;
  Map<String, String> _fieldValues = {};
  double? _currentWeight;

  @override
  void initState() {
    super.initState();
    _loadFields();
    _loadTemplates();
    _listenToWeight();
  }

  void _listenToWeight() {
    widget.serialService.weightStream.listen((weight) {
      if (mounted) {
        setState(() {
          _currentWeight = weight;
          _fieldValues['netWeight'] = weight.toStringAsFixed(3);
          _fieldValues['grossWeight'] = (weight + 0.05).toStringAsFixed(3); // Add approximate tare
          _fieldValues['timestamp'] = DateTime.now().toString().substring(0, 19);
        });
      }
    });
  }

  Future<void> _loadTemplates() async {
    try {
      final templates = await widget.printerService.loadTemplates();
      setState(() {
        _templates = templates;
        if (_templates.isNotEmpty && _selectedTemplate == null) {
          _selectedTemplate = _templates.first;
        }
      });
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error loading templates: $e')),
      );
    }
  }

  Future<void> _loadFields() async {
    try {
      final batches = await widget.fileService.loadBatches();
      final plus = await widget.fileService.loadPLUs();
      final logs = (await widget.fileService.loadLogFile())
          .map((row) => Map<String, String>.from(row))
          .toList();

      setState(() {
        fields = [
          if (batches.isNotEmpty)
            ...batches.last.toMap().keys.map((f) => {
                  'field': f,
                  'type': 'Batch Fields',
                  'selected': false,
                  'value': batches.last.toMap()[f].toString()
                }),
          if (plus.isNotEmpty)
            ...plus.last.toMap().keys.map((f) => {
                  'field': f,
                  'type': 'PLU Fields',
                  'selected': false,
                  'value': plus.last.toMap()[f].toString()
                }),
          if (logs.isNotEmpty)
            ...logs.last.keys.map((f) => {
                  'field': f,
                  'type': 'Log Fields',
                  'selected': false,
                  'value': logs.last[f].toString()
                }),
        ];

        // Initialize field values
        for (var field in fields) {
          _fieldValues[field['field']] = field['value'];
        }
      });
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error loading fields: $e')),
      );
    }
  }

  Future<Map<String, String>> _buildPrintData() async {
    try {
      final batches = await widget.fileService.loadBatches();
      final plus = await widget.fileService.loadPLUs();
      final logs = (await widget.fileService.loadLogFile())
          .map((row) => Map<String, String>.from(row))
          .toList();

      final batch = batchRow >= 0 && batchRow < batches.length
          ? batches[batchRow]
          : (batches.isNotEmpty ? batches.last : null);
      final plu = pluRow >= 0 && pluRow < plus.length
          ? plus[pluRow]
          : (plus.isNotEmpty ? plus.last : null);
      final log = logRow >= 0 && logRow < logs.length
          ? logs[logRow]
          : (logs.isNotEmpty ? logs.last : null);

      Map<String, String> data = {};

      // Add batch data
      if (batch != null) {
        batch.toMap().forEach((key, value) {
          data[key] = value.toString();
        });
      }

      // Add PLU data
      if (plu != null) {
        plu.toMap().forEach((key, value) {
          data[key] = value.toString();
        });
      }

      // Add log data
      if (log != null) {
        log.forEach((key, value) {
          data[key] = value.toString();
        });
      }

      // Add current weight data
      if (_currentWeight != null) {
        data['netWeight'] = _currentWeight!.toStringAsFixed(3);
        data['grossWeight'] = (_currentWeight! + 0.05).toStringAsFixed(3);
      }

      // Add timestamp
      data['timestamp'] = DateTime.now().toString().substring(0, 19);

      // Add extra text if provided
      if (extraText.isNotEmpty) {
        data['extraText'] = extraText;
      }

      return data;
    } catch (e) {
      throw Exception('Error building print data: $e');
    }
  }

  Future<void> _printLabel() async {
    if (_selectedTemplate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Please select a template')),
      );
      return;
    }

    if (!widget.printerService.isConnected) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Printer not connected'),
          action: SnackBarAction(
            label: 'Connect',
            onPressed: () {
              Navigator.pushNamed(context, '/printer_management');
            },
          ),
        ),
      );
      return;
    }

    try {
      final printData = await _buildPrintData();

      // Show print preview dialog
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Print Preview'),
          content: Container(
            width: 300,
            height: 400,
            child: SingleChildScrollView(
              child: _buildTemplatePreview(printData),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(context);
                await _executePrint(printData);
              },
              child: Text('Print'),
            ),
          ],
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error preparing print: $e')),
      );
    }
  }

  Future<void> _executePrint(Map<String, String> data) async {
    try {
      bool success = await widget.printerService.printWithEscPos(_selectedTemplate!, data);
      if (!success) {
        success = await widget.printerService.printWithPdf(_selectedTemplate!, data);
      }

      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Label printed successfully')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Print failed')),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Print error: $e')),
      );
    }
  }

  Widget _buildTemplatePreview(Map<String, String> data) {
    if (_selectedTemplate == null) return Container();

    double scale = 2.0;
    return Container(
      width: _selectedTemplate!.pageWidth * scale,
      height: _selectedTemplate!.pageHeight * scale,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.grey),
      ),
      child: Stack(
        children: _selectedTemplate!.elements.map((element) {
          String content = _resolveContent(element.content, data);
          return Positioned(
            left: element.x * scale,
            top: element.y * scale,
            child: Container(
              width: element.width * scale,
              height: element.height * scale,
              child: _buildElementWidget(element, content, scale),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildElementWidget(PrintElement element, String content, double scale) {
    double fontSize = (element.style['fontSize'] ?? 12).toDouble() * scale / 4;

    switch (element.type) {
      case 'text':
        return Container(
          alignment: Alignment.centerLeft,
          child: Text(
            content,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: element.style['bold'] == true
                  ? FontWeight.bold
                  : FontWeight.normal,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        );
      case 'barcode':
        return Container(
          color: Colors.black,
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Expanded(
                  child: Center(
                    child: Text(
                      'BARCODE',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: fontSize * 0.8,
                      ),
                    ),
                  ),
                ),
                Text(
                  content,
                  style: TextStyle(fontSize: fontSize * 0.6),
                ),
              ],
            ),
          ),
        );
      case 'line':
        return Container(
          height: 2,
          color: Colors.black,
        );
      case 'rectangle':
        return Container(
          decoration: BoxDecoration(
            border: Border.all(color: Colors.black, width: 1),
          ),
        );
      default:
        return Container();
    }
  }

  String _resolveContent(String content, Map<String, String> data) {
    String result = content;
    for (var entry in data.entries) {
      result = result.replaceAll('{${entry.key}}', entry.value);
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Print Label'),
        backgroundColor: Colors.green,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: Icon(Icons.print),
            onPressed: () {
              Navigator.pushNamed(context, '/printer_management');
            },
            tooltip: 'Printer Management',
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Printer Status
            Card(
              color: widget.printerService.isConnected
                  ? Colors.green.shade50
                  : Colors.red.shade50,
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(
                      widget.printerService.isConnected
                          ? Icons.print
                          : Icons.print_disabled,
                      color: widget.printerService.isConnected
                          ? Colors.green
                          : Colors.red,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.printerService.isConnected
                            ? 'Printer Connected'
                            : 'Printer Not Connected',
                        style: TextStyle(
                          color: widget.printerService.isConnected
                              ? Colors.green.shade800
                              : Colors.red.shade800,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (!widget.printerService.isConnected)
                      ElevatedButton(
                        onPressed: () {
                          Navigator.pushNamed(context, '/printer_management');
                        },
                        child: Text('Connect'),
                      ),
                  ],
                ),
              ),
            ),
            SizedBox(height: 16),

            // Current Weight Display
            if (_currentWeight != null)
              Card(
                color: Colors.blue.shade50,
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(Icons.scale, color: Colors.blue),
                      SizedBox(width: 8),
                      Text(
                        'Current Weight: ${_currentWeight!.toStringAsFixed(3)} kg',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.blue.shade800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            SizedBox(height: 16),

            // Template Selection
            Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Select Print Template',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 8),
                    DropdownButtonFormField<PrintTemplate>(
                      value: _selectedTemplate,
                      decoration: InputDecoration(
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                      items: _templates.map((template) {
                        return DropdownMenuItem(
                          value: template,
                          child: Text('${template.name} (${template.pageWidth}×${template.pageHeight}mm)'),
                        );
                      }).toList(),
                      onChanged: (template) {
                        setState(() {
                          _selectedTemplate = template;
                        });
                      },
                    ),
                    SizedBox(height: 8),
                    Row(
                      children: [
                        ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pushNamed(context, '/printer_management')
                                .then((_) => _loadTemplates());
                          },
                          icon: Icon(Icons.add),
                          label: Text('New Template'),
                        ),
                        SizedBox(width: 8),
                        if (_selectedTemplate != null)
                          ElevatedButton.icon(
                            onPressed: () async {
                              final data = await _buildPrintData();
                              showDialog(
                                context: context,
                                builder: (context) => AlertDialog(
                                  title: Text('Template Preview'),
                                  content: Container(
                                    width: 300,
                                    height: 300,
                                    child: _buildTemplatePreview(data),
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(context),
                                      child: Text('Close'),
                                    ),
                                  ],
                                ),
                              );
                            },
                            icon: Icon(Icons.preview),
                            label: Text('Preview'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: 16),

            // Data Source Selection
            Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Data Source',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 8),
                    TextField(
                      decoration: InputDecoration(
                        labelText: 'Extra Text',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                      onChanged: (val) => extraText = val,
                    ),
                    SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            decoration: InputDecoration(
                              labelText: 'Batch Row (optional)',
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            ),
                            keyboardType: TextInputType.number,
                            onChanged: (val) => batchRow = int.tryParse(val) ?? -1,
                          ),
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            decoration: InputDecoration(
                              labelText: 'PLU Row (optional)',
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            ),
                            keyboardType: TextInputType.number,
                            onChanged: (val) => pluRow = int.tryParse(val) ?? -1,
                          ),
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            decoration: InputDecoration(
                              labelText: 'Log Row (optional)',
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            ),
                            keyboardType: TextInputType.number,
                            onChanged: (val) => logRow = int.tryParse(val) ?? -1,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: 24),

            // Print Button
            Container(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _printLabel,
                icon: Icon(Icons.print),
                label: Text('Print Label'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  foregroundColor: Colors.white,
                  padding: EdgeInsets.symmetric(vertical: 16),
                  textStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}