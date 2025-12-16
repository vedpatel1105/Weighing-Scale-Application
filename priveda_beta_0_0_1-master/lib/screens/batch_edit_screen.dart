import 'package:flutter/material.dart';
import '../models/batch.dart';
import '../services/file_service.dart';

class BatchEditScreen extends StatefulWidget {
  final FileService fileService;
  final Batch batch;
  final VoidCallback onSave;

  const BatchEditScreen({
    required this.fileService,
    required this.batch,
    required this.onSave,
    Key? key,
  }) : super(key: key);

  @override
  _BatchEditScreenState createState() => _BatchEditScreenState();
}

class _BatchEditScreenState extends State<BatchEditScreen> with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  late TabController _tabController;
  
  // Main batch fields
  late final TextEditingController _batchNoController;
  late final TextEditingController _batchTitleController;
  late final TextEditingController _productNoController;
  late final TextEditingController _productCodeController;
  late final TextEditingController _productNameController;
  late final TextEditingController _detailController;
  late final TextEditingController _priceController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _sizeController;
  
  // Custom fields controllers
  final Map<String, TextEditingController> _customControllers = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    
    // Initialize controllers with existing batch data
    _batchNoController = TextEditingController(text: widget.batch.batchNo);
    _batchTitleController = TextEditingController(text: widget.batch.batchTitle);
    _productNoController = TextEditingController(text: widget.batch.productNo);
    _productCodeController = TextEditingController(text: widget.batch.productCode);
    _productNameController = TextEditingController(text: widget.batch.productName);
    _detailController = TextEditingController(text: widget.batch.detail);
    _priceController = TextEditingController(text: widget.batch.price);
    _descriptionController = TextEditingController(text: widget.batch.description);
    _sizeController = TextEditingController(text: widget.batch.size);
    
    // Initialize custom field controllers
    for (int i = 1; i <= 10; i++) {
      String key = 'custom$i';
      _customControllers[key] = TextEditingController(text: widget.batch.customFields[key] ?? '');
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _batchNoController.dispose();
    _batchTitleController.dispose();
    _productNoController.dispose();
    _productCodeController.dispose();
    _productNameController.dispose();
    _detailController.dispose();
    _priceController.dispose();
    _descriptionController.dispose();
    _sizeController.dispose();
    _customControllers.values.forEach((controller) => controller.dispose());
    super.dispose();
  }

  Future<void> _saveBatch() async {
    if (_formKey.currentState!.validate()) {
      try {
        // Create updated batch
        Map<String, String> customFields = {};
        _customControllers.forEach((key, controller) {
          if (controller.text.isNotEmpty) {
            customFields[key] = controller.text;
          }
        });

        Batch updatedBatch = Batch(
          batchNo: _batchNoController.text,
          timestamp: widget.batch.timestamp, // Keep original timestamp
          batchTitle: _batchTitleController.text,
          productNo: _productNoController.text,
          productCode: _productCodeController.text,
          productName: _productNameController.text,
          detail: _detailController.text,
          price: _priceController.text,
          description: _descriptionController.text,
          size: _sizeController.text,
          customFields: customFields,
        );

        await widget.fileService.updateBatch(widget.batch, updatedBatch);
        widget.onSave();
        Navigator.pop(context, true);
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Batch updated successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error updating batch: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Edit Batch'),
        backgroundColor: Colors.orange[700],
        foregroundColor: Colors.white,
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: 'Basic Info', icon: Icon(Icons.inventory_2)),
            Tab(text: 'Custom Fields', icon: Icon(Icons.extension)),
          ],
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
        ),
        actions: [
          TextButton(
            onPressed: _saveBatch,
            child: Text('SAVE', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: TabBarView(
          controller: _tabController,
          children: [
            // Basic Info Tab
            SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildTextField(_batchNoController, 'Batch Number', Icons.inventory, true, enabled: false),
                  SizedBox(height: 16),
                  _buildTextField(_batchTitleController, 'Batch Title', Icons.title, false),
                  SizedBox(height: 24),
                  Text('Product Information', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Colors.orange[700])),
                  SizedBox(height: 16),
                  _buildTextField(_productNoController, 'Product Number', Icons.numbers, false),
                  SizedBox(height: 16),
                  _buildTextField(_productCodeController, 'Product Code', Icons.qr_code, false),
                  SizedBox(height: 16),
                  _buildTextField(_productNameController, 'Product Name', Icons.inventory_2, false),
                  SizedBox(height: 16),
                  _buildTextField(_priceController, 'Price', Icons.attach_money, false),
                  SizedBox(height: 16),
                  _buildTextField(_detailController, 'Details', Icons.description, false, maxLines: 3),
                  SizedBox(height: 16),
                  _buildTextField(_descriptionController, 'Description', Icons.notes, false, maxLines: 3),
                  SizedBox(height: 16),
                  _buildTextField(_sizeController, 'Size', Icons.straighten, false),
                ],
              ),
            ),
            
            // Custom Fields Tab
            SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Custom Fields', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Colors.orange[700])),
                  SizedBox(height: 8),
                  Text('Add additional information specific to your batch requirements.', style: TextStyle(color: Colors.grey[600])),
                  SizedBox(height: 16),
                  ...List.generate(10, (index) {
                    String key = 'custom${index + 1}';
                    return Padding(
                      padding: EdgeInsets.only(bottom: 16),
                      child: _buildTextField(_customControllers[key]!, 'Custom Field ${index + 1}', Icons.extension, false),
                    );
                  }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTextField(TextEditingController controller, String label, IconData icon, bool required, {int maxLines = 1, bool enabled = true}) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      enabled: enabled,
      decoration: InputDecoration(
        labelText: label + (required ? ' *' : ''),
        prefixIcon: Icon(icon, color: enabled ? Colors.orange[600] : Colors.grey),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: enabled ? Colors.grey[50] : Colors.grey[100],
      ),
      validator: required ? (value) {
        if (value == null || value.isEmpty) {
          return '$label is required';
        }
        return null;
      } : null,
    );
  }
}
