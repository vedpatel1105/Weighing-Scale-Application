import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/batch.dart';
import '../services/file_service.dart';

class BatchCreateScreen extends StatefulWidget {
  final FileService fileService;
  final VoidCallback onSave;

  const BatchCreateScreen({
    required this.fileService,
    required this.onSave,
    Key? key,
  }) : super(key: key);

  @override
  _BatchCreateScreenState createState() => _BatchCreateScreenState();
}

class _BatchCreateScreenState extends State<BatchCreateScreen> with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  late TabController _tabController;
  
  // Main batch fields
  final _batchNoController = TextEditingController();
  final _batchTitleController = TextEditingController();
  final _productNoController = TextEditingController();
  final _productCodeController = TextEditingController();
  final _productNameController = TextEditingController();
  final _detailController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _priceController = TextEditingController();
  final _sizeController = TextEditingController();
  
  // Custom fields controllers (Custom Field 1-10)
  final Map<String, TextEditingController> _customControllers = {};
  final Map<String, String> _customLabels = {};
  
  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    
    // Auto-fill timestamp and generate batch number
    _generateBatchNumber();
    
    // Initialize custom field controllers and default labels
    for (int i = 1; i <= 10; i++) {
      _customControllers['Custom$i'] = TextEditingController();
      _customLabels['Custom$i'] = _getDefaultCustomLabel(i);
    }
  }

  String _getDefaultCustomLabel(int index) {
    const defaultLabels = [
      'Department', 'Supplier Code', 'Location', 'Operator', 'Quality Grade',
      'Lot Number', 'Expiry Date', 'Storage Condition', 'Special Notes', 'Reference'
    ];
    return defaultLabels[index - 1];
  }

  void _generateBatchNumber() {
    // Generate batch number based on current date/time
    final now = DateTime.now();
    final batchNo = 'BATCH${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    _batchNoController.text = batchNo;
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
    _descriptionController.dispose();
    _priceController.dispose();
    _sizeController.dispose();
    _customControllers.values.forEach((controller) => controller.dispose());
    super.dispose();
  }

  Widget _buildBasicInfoTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader('Batch Information', Icons.inventory),
          const SizedBox(height: 20),
          
          _buildTextField(
            controller: _batchNoController,
            label: 'Batch Number',
            hint: 'Auto-generated batch number',
            icon: Icons.tag,
            validator: (value) => value?.isEmpty == true ? 'Batch Number is required' : null,
          ),
          
          const SizedBox(height: 16),
          
          _buildTextField(
            controller: _batchTitleController,
            label: 'Batch Title',
            hint: 'e.g., Morning Production Run',
            icon: Icons.title,
          ),
          
          const SizedBox(height: 32),
          
          _buildSectionHeader('Product Information', Icons.shopping_bag),
          const SizedBox(height: 20),
          
          Row(
            children: [
              Expanded(
                child: _buildTextField(
                  controller: _productNoController,
                  label: 'Product Number',
                  hint: 'e.g., P001',
                  icon: Icons.numbers,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildTextField(
                  controller: _productCodeController,
                  label: 'Product Code',
                  hint: 'e.g., APPL-RED-001',
                  icon: Icons.qr_code_2,
                ),
              ),
            ],
          ),
          
          const SizedBox(height: 16),
          
          _buildTextField(
            controller: _productNameController,
            label: 'Product Name',
            hint: 'e.g., Red Apples Premium Grade',
            icon: Icons.label_outline,
          ),
          
          const SizedBox(height: 16),
          
          _buildTextField(
            controller: _detailController,
            label: 'Product Detail',
            hint: 'Additional product details',
            icon: Icons.description,
            maxLines: 2,
          ),
          
          const SizedBox(height: 16),
          
          _buildTextField(
            controller: _descriptionController,
            label: 'Description',
            hint: 'Batch description and notes',
            icon: Icons.notes,
            maxLines: 3,
          ),
          
          const SizedBox(height: 16),
          
          Row(
            children: [
              Expanded(
                child: _buildTextField(
                  controller: _priceController,
                  label: 'Price',
                  hint: '0.00',
                  icon: Icons.attach_money,
                  keyboardType: TextInputType.numberWithOptions(decimal: true),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildTextField(
                  controller: _sizeController,
                  label: 'Size/Weight',
                  hint: 'e.g., 1kg, Large',
                  icon: Icons.straighten,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCustomFieldsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader('Custom Fields', Icons.extension),
          const SizedBox(height: 20),
          
          ...List.generate(10, (index) {
            final key = 'Custom${index + 1}';
            return Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _buildTextField(
                controller: _customControllers[key]!,
                label: _customLabels[key]!,
                hint: 'Optional custom field',
                icon: Icons.edit_attributes,
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.green.shade100,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: Colors.green.shade700),
        ),
        const SizedBox(width: 12),
        Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.black87,
          ),
        ),
      ],
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    String? Function(String?)? validator,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    int maxLines = 1,
  }) {
    return TextFormField(
      controller: controller,
      validator: validator,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: Colors.green.shade600),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.green.shade600, width: 2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        filled: true,
        fillColor: Colors.grey.shade50,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      ),
    );
  }

  void _saveBatch() async {
    if (_formKey.currentState!.validate()) {
      try {
        // Collect custom fields
        final customFields = <String, String>{};
        _customControllers.forEach((key, controller) {
          if (controller.text.isNotEmpty) {
            customFields[_customLabels[key]!] = controller.text;
          }
        });

        final batch = Batch(
          batchNo: _batchNoController.text,
          timestamp: DateTime.now().toString(),
          batchTitle: _batchTitleController.text,
          productNo: _productNoController.text,
          productCode: _productCodeController.text,
          productName: _productNameController.text,
          detail: _detailController.text,
          description: _descriptionController.text,
          price: _priceController.text,
          size: _sizeController.text,
          customFields: customFields,
        );

        await widget.fileService.saveBatch(batch);
        widget.onSave();
        
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                Icon(Icons.check_circle, color: Colors.white),
                SizedBox(width: 8),
                Text('Batch "${batch.batchNo}" created successfully!'),
              ],
            ),
            backgroundColor: Colors.green,
          ),
        );
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving batch: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: const Text('Create New Batch'),
        backgroundColor: Colors.green.shade600,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            onPressed: _generateBatchNumber,
            icon: Icon(Icons.refresh),
            tooltip: 'Generate New Batch Number',
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          tabs: const [
            Tab(
              icon: Icon(Icons.info_outline),
              text: 'Basic Info',
            ),
            Tab(
              icon: Icon(Icons.extension),
              text: 'Custom Fields',
            ),
          ],
        ),
      ),
      body: Form(
        key: _formKey,
        child: TabBarView(
          controller: _tabController,
          children: [
            _buildBasicInfoTab(),
            _buildCustomFieldsTab(),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.grey.shade300,
              blurRadius: 4,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Cancel'),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 2,
              child: ElevatedButton(
                onPressed: _saveBatch,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green.shade600,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 2,
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.save),
                    SizedBox(width: 8),
                    Text('Create Batch', style: TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
