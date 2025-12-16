import 'package:flutter/material.dart';
import '../services/printer_service.dart';

class PrintTemplateDesignerScreen extends StatefulWidget {
  final PrinterService printerService;
  final PrintTemplate? template;

  const PrintTemplateDesignerScreen({
    super.key,
    required this.printerService,
    this.template,
  });

  @override
  State<PrintTemplateDesignerScreen> createState() => _PrintTemplateDesignerScreenState();
}

class _PrintTemplateDesignerScreenState extends State<PrintTemplateDesignerScreen> {
  late PrintTemplate _template;
  PrintElement? _selectedElement;
  final double _scale = 3.0; // 3 pixels per mm for better visibility
  final TextEditingController _templateNameController = TextEditingController();
  final TextEditingController _widthController = TextEditingController();
  final TextEditingController _heightController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _template = widget.template ?? PrintTemplate(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      name: 'New Template',
      pageWidth: 80.0, // 80mm default width (typical thermal printer)
      pageHeight: 120.0, // 120mm default height
      elements: [],
    );
    _templateNameController.text = _template.name;
    _widthController.text = _template.pageWidth.toString();
    _heightController.text = _template.pageHeight.toString();
  }

  @override
  void dispose() {
    _templateNameController.dispose();
    _widthController.dispose();
    _heightController.dispose();
    super.dispose();
  }

  void _addElement(String type) {
    final newElement = PrintElement(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      type: type,
      x: 10.0,
      y: 10.0,
      width: type == 'line' ? 50.0 : 30.0,
      height: type == 'line' ? 1.0 : 8.0,
      content: type == 'text' ? 'Sample Text' : 
               type == 'barcode' ? '1234567890' : '',
      style: {
        'fontSize': 12,
        'bold': false,
        'align': 'left',
      },
    );
    
    setState(() {
      _template.elements.add(newElement);
      _selectedElement = newElement;
    });
  }

  void _deleteSelectedElement() {
    if (_selectedElement != null) {
      setState(() {
        _template.elements.remove(_selectedElement);
        _selectedElement = null;
      });
    }
  }

  void _moveElement(PrintElement element, double dx, double dy) {
    setState(() {
      // Convert pixels back to mm
      double deltaX = dx / _scale;
      double deltaY = dy / _scale;
      
      // Constrain to template bounds
      element.x = (element.x + deltaX).clamp(0.0, _template.pageWidth - element.width);
      element.y = (element.y + deltaY).clamp(0.0, _template.pageHeight - element.height);
    });
  }

  void _resizeElement(PrintElement element, double width, double height) {
    setState(() {
      // Convert pixels to mm and constrain to template bounds
      double newWidth = (width / _scale).clamp(5.0, _template.pageWidth - element.x);
      double newHeight = (height / _scale).clamp(2.0, _template.pageHeight - element.y);
      
      element.width = newWidth;
      element.height = newHeight;
    });
  }

  Widget _buildRuler({required bool isVertical, required double length}) {
    const int majorTickInterval = 10; // Every 10mm
    const int minorTickInterval = 5;  // Every 5mm
    
    return Container(
      width: isVertical ? 20 : length * _scale,
      height: isVertical ? length * _scale : 20,
      color: Colors.grey[100],
      child: CustomPaint(
        painter: RulerPainter(
          isVertical: isVertical,
          length: length,
          scale: _scale,
          majorTickInterval: majorTickInterval,
          minorTickInterval: minorTickInterval,
        ),
      ),
    );
  }

  Widget _buildDesignArea() {
    return Container(
      width: _template.pageWidth * _scale,
      height: _template.pageHeight * _scale,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.grey[400]!, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 4,
            offset: Offset(2, 2),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Grid pattern
          CustomPaint(
            size: Size(_template.pageWidth * _scale, _template.pageHeight * _scale),
            painter: GridPainter(scale: _scale),
          ),
          // Template elements
          ..._template.elements.map((element) => _buildDraggableElement(element)),
        ],
      ),
    );
  }

  Widget _buildDraggableElement(PrintElement element) {
    bool isSelected = _selectedElement == element;
    
    return Positioned(
      left: element.x * _scale,
      top: element.y * _scale,
      child: GestureDetector(
        onTap: () {
          setState(() {
            _selectedElement = element;
          });
        },
        onPanUpdate: (details) {
          _moveElement(element, details.delta.dx, details.delta.dy);
        },
        child: Container(
          width: element.width * _scale,
          height: element.height * _scale,
          decoration: BoxDecoration(
            border: Border.all(
              color: isSelected ? Colors.blue : Colors.grey[400]!,
              width: isSelected ? 2 : 1,
            ),
            color: isSelected ? Colors.blue.withOpacity(0.1) : Colors.transparent,
          ),
          child: Stack(
            children: [
              _buildElementPreview(element),
              if (isSelected) ...[
                // Resize handles
                Positioned(
                  right: -4,
                  bottom: -4,
                  child: GestureDetector(
                    onPanUpdate: (details) {
                      _resizeElement(
                        element,
                        element.width * _scale + details.delta.dx,
                        element.height * _scale + details.delta.dy,
                      );
                    },
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: Colors.blue,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildElementPreview(PrintElement element) {
    switch (element.type) {
      case 'text':
        return Container(
          width: double.infinity,
          height: double.infinity,
          alignment: element.style['align'] == 'center' ? Alignment.center :
                    element.style['align'] == 'right' ? Alignment.centerRight :
                    Alignment.centerLeft,
          child: Text(
            element.content,
            style: TextStyle(
              fontSize: (element.style['fontSize'] ?? 12) * _scale / 4,
              fontWeight: element.style['bold'] == true ? FontWeight.bold : FontWeight.normal,
            ),
            overflow: TextOverflow.ellipsis,
            maxLines: (element.height * _scale / 16).floor(),
          ),
        );
      case 'barcode':
        return Container(
          width: double.infinity,
          height: double.infinity,
          color: Colors.grey[300],
          child: Center(
            child: Text(
              'BARCODE\n${element.content}',
              style: TextStyle(fontSize: 8),
              textAlign: TextAlign.center,
            ),
          ),
        );
      case 'line':
        return Container(
          width: double.infinity,
          height: double.infinity,
          color: Colors.black,
        );
      case 'rectangle':
        return Container(
          width: double.infinity,
          height: double.infinity,
          decoration: BoxDecoration(
            border: Border.all(color: Colors.black, width: 2),
          ),
        );
      default:
        return Container();
    }
  }

  Widget _buildElementPropertiesPanel() {
    if (_selectedElement == null) {
      return Container(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Template Properties', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            SizedBox(height: 16),
            TextField(
              controller: _templateNameController,
              decoration: InputDecoration(labelText: 'Template Name'),
              onChanged: (value) {
                _template.name = value;
              },
            ),
            SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _widthController,
                    decoration: InputDecoration(labelText: 'Width (mm)'),
                    keyboardType: TextInputType.number,
                    onChanged: (value) {
                      double? newWidth = double.tryParse(value);
                      if (newWidth != null && newWidth > 0) {
                        setState(() {
                          _template.pageWidth = newWidth;
                        });
                      }
                    },
                  ),
                ),
                SizedBox(width: 16),
                Expanded(
                  child: TextField(
                    controller: _heightController,
                    decoration: InputDecoration(labelText: 'Height (mm)'),
                    keyboardType: TextInputType.number,
                    onChanged: (value) {
                      double? newHeight = double.tryParse(value);
                      if (newHeight != null && newHeight > 0) {
                        setState(() {
                          _template.pageHeight = newHeight;
                        });
                      }
                    },
                  ),
                ),
              ],
            ),
            SizedBox(height: 24),
            Text('Add Elements', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  onPressed: () => _addElement('text'),
                  icon: Icon(Icons.text_fields),
                  label: Text('Text'),
                ),
                ElevatedButton.icon(
                  onPressed: () => _addElement('barcode'),
                  icon: Icon(Icons.qr_code),
                  label: Text('Barcode'),
                ),
                ElevatedButton.icon(
                  onPressed: () => _addElement('line'),
                  icon: Icon(Icons.horizontal_rule),
                  label: Text('Line'),
                ),
                ElevatedButton.icon(
                  onPressed: () => _addElement('rectangle'),
                  icon: Icon(Icons.crop_square),
                  label: Text('Rectangle'),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Container(
      padding: EdgeInsets.all(16),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Element Properties', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                IconButton(
                  onPressed: _deleteSelectedElement,
                  icon: Icon(Icons.delete, color: Colors.red),
                ),
              ],
            ),
            SizedBox(height: 16),
            
            // Position
            Text('Position', style: TextStyle(fontWeight: FontWeight.bold)),
            SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: InputDecoration(labelText: 'X (mm)'),
                    keyboardType: TextInputType.number,
                    controller: TextEditingController(text: _selectedElement!.x.toStringAsFixed(1)),
                    onChanged: (value) {
                      double? x = double.tryParse(value);
                      if (x != null) {
                        setState(() {
                          _selectedElement!.x = x.clamp(0.0, _template.pageWidth - _selectedElement!.width);
                        });
                      }
                    },
                  ),
                ),
                SizedBox(width: 16),
                Expanded(
                  child: TextField(
                    decoration: InputDecoration(labelText: 'Y (mm)'),
                    keyboardType: TextInputType.number,
                    controller: TextEditingController(text: _selectedElement!.y.toStringAsFixed(1)),
                    onChanged: (value) {
                      double? y = double.tryParse(value);
                      if (y != null) {
                        setState(() {
                          _selectedElement!.y = y.clamp(0.0, _template.pageHeight - _selectedElement!.height);
                        });
                      }
                    },
                  ),
                ),
              ],
            ),
            SizedBox(height: 16),
            
            // Size
            Text('Size', style: TextStyle(fontWeight: FontWeight.bold)),
            SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: InputDecoration(labelText: 'Width (mm)'),
                    keyboardType: TextInputType.number,
                    controller: TextEditingController(text: _selectedElement!.width.toStringAsFixed(1)),
                    onChanged: (value) {
                      double? width = double.tryParse(value);
                      if (width != null && width > 0) {
                        setState(() {
                          _selectedElement!.width = width.clamp(5.0, _template.pageWidth - _selectedElement!.x);
                        });
                      }
                    },
                  ),
                ),
                SizedBox(width: 16),
                Expanded(
                  child: TextField(
                    decoration: InputDecoration(labelText: 'Height (mm)'),
                    keyboardType: TextInputType.number,
                    controller: TextEditingController(text: _selectedElement!.height.toStringAsFixed(1)),
                    onChanged: (value) {
                      double? height = double.tryParse(value);
                      if (height != null && height > 0) {
                        setState(() {
                          _selectedElement!.height = height.clamp(2.0, _template.pageHeight - _selectedElement!.y);
                        });
                      }
                    },
                  ),
                ),
              ],
            ),
            SizedBox(height: 16),
            
            // Content
            if (_selectedElement!.type == 'text' || _selectedElement!.type == 'barcode') ...[
              Text('Content', style: TextStyle(fontWeight: FontWeight.bold)),
              SizedBox(height: 8),
              TextField(
                decoration: InputDecoration(labelText: 'Content'),
                controller: TextEditingController(text: _selectedElement!.content),
                maxLines: _selectedElement!.type == 'text' ? 3 : 1,
                onChanged: (value) {
                  setState(() {
                    _selectedElement!.content = value;
                  });
                },
              ),
              SizedBox(height: 16),
            ],
            
            // Text-specific properties
            if (_selectedElement!.type == 'text') ...[
              Text('Text Style', style: TextStyle(fontWeight: FontWeight.bold)),
              SizedBox(height: 8),
              TextField(
                decoration: InputDecoration(labelText: 'Font Size'),
                keyboardType: TextInputType.number,
                controller: TextEditingController(text: (_selectedElement!.style['fontSize'] ?? 12).toString()),
                onChanged: (value) {
                  int? size = int.tryParse(value);
                  if (size != null && size > 0) {
                    setState(() {
                      _selectedElement!.style['fontSize'] = size;
                    });
                  }
                },
              ),
              SizedBox(height: 8),
              CheckboxListTile(
                title: Text('Bold'),
                value: _selectedElement!.style['bold'] == true,
                onChanged: (value) {
                  setState(() {
                    _selectedElement!.style['bold'] = value;
                  });
                },
              ),
              DropdownButtonFormField<String>(
                decoration: InputDecoration(labelText: 'Alignment'),
                value: _selectedElement!.style['align'] ?? 'left',
                items: [
                  DropdownMenuItem(value: 'left', child: Text('Left')),
                  DropdownMenuItem(value: 'center', child: Text('Center')),
                  DropdownMenuItem(value: 'right', child: Text('Right')),
                ],
                onChanged: (value) {
                  setState(() {
                    _selectedElement!.style['align'] = value;
                  });
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _saveTemplate() async {
    if (_template.name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Please enter a template name')),
      );
      return;
    }

    try {
      await widget.printerService.saveTemplate(_template);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Template saved successfully')),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error saving template: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Template Designer'),
        actions: [
          IconButton(
            onPressed: _saveTemplate,
            icon: Icon(Icons.save),
          ),
        ],
      ),
      body: Row(
        children: [
          // Design area with rulers
          Expanded(
            flex: 3,
            child: Container(
              color: Colors.grey[50],
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SingleChildScrollView(
                  scrollDirection: Axis.vertical,
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Vertical ruler space
                            SizedBox(width: 20, height: 20),
                            // Horizontal ruler
                            _buildRuler(isVertical: false, length: _template.pageWidth),
                          ],
                        ),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Vertical ruler
                            _buildRuler(isVertical: true, length: _template.pageHeight),
                            // Design area
                            _buildDesignArea(),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Properties panel
          Container(
            width: 300,
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: Colors.grey[300]!)),
              color: Colors.white,
            ),
            child: _buildElementPropertiesPanel(),
          ),
        ],
      ),
    );
  }
}

class RulerPainter extends CustomPainter {
  final bool isVertical;
  final double length;
  final double scale;
  final int majorTickInterval;
  final int minorTickInterval;

  RulerPainter({
    required this.isVertical,
    required this.length,
    required this.scale,
    required this.majorTickInterval,
    required this.minorTickInterval,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = 1;

    final textStyle = TextStyle(
      color: Colors.black,
      fontSize: 10,
    );

    for (int i = 0; i <= length; i++) {
      double position = i * scale;
      bool isMajorTick = i % majorTickInterval == 0;
      bool isMinorTick = i % minorTickInterval == 0;

      if (isMajorTick || isMinorTick) {
        double tickLength = isMajorTick ? 15 : 8;
        
        if (isVertical) {
          canvas.drawLine(
            Offset(20 - tickLength, position),
            Offset(20, position),
            paint,
          );
          
          if (isMajorTick && i > 0) {
            final textPainter = TextPainter(
              text: TextSpan(text: i.toString(), style: textStyle),
              textDirection: TextDirection.ltr,
            );
            textPainter.layout();
            textPainter.paint(canvas, Offset(2, position - textPainter.height / 2));
          }
        } else {
          canvas.drawLine(
            Offset(position, 20 - tickLength),
            Offset(position, 20),
            paint,
          );
          
          if (isMajorTick && i > 0) {
            final textPainter = TextPainter(
              text: TextSpan(text: i.toString(), style: textStyle),
              textDirection: TextDirection.ltr,
            );
            textPainter.layout();
            textPainter.paint(canvas, Offset(position - textPainter.width / 2, 2));
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class GridPainter extends CustomPainter {
  final double scale;

  GridPainter({required this.scale});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.grey[300]!
      ..strokeWidth = 0.5;

    // Draw vertical lines every 5mm
    for (double x = 0; x <= size.width; x += 5 * scale) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }

    // Draw horizontal lines every 5mm
    for (double y = 0; y <= size.height; y += 5 * scale) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
