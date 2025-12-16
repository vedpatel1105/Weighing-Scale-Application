import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/plu.dart';
import '../services/file_service.dart';
import '../services/barcode_service.dart';

class PLUCreateScreen extends StatefulWidget {
  final FileService fileService;
  final VoidCallback onSave;

  const PLUCreateScreen({
    required this.fileService,
    required this.onSave,
    Key? key,
  }) : super(key: key);

  @override
  _PLUCreateScreenState createState() => _PLUCreateScreenState();
}

class _PLUCreateScreenState extends State<PLUCreateScreen> with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  late TabController _tabController;
  
  // Main PLU fields
  final _pluNoController = TextEditingController();
  final _pluCodeController = TextEditingController();
  final _pluNameController = TextEditingController();
  final _tareController = TextEditingController(text: '0.0');
  final _minController = TextEditingController(text: '0.0');
  final _maxController = TextEditingController(text: '100.0');
  
  // Info fields controllers (Info1-Info15)
  final Map<String, TextEditingController> _infoControllers = {};
  final Map<String, String> _infoLabels = {};
  
  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    
    // Initialize info field controllers and default labels
    for (int i = 1; i <= 15; i++) {
      _infoControllers['Info$i'] = TextEditingController();
      _infoLabels['Info$i'] = _getDefaultInfoLabel(i);
    }
  }

  String _getDefaultInfoLabel(int index) {
    const defaultLabels = [
      'Category', 'Origin', 'Brand', 'Supplier', 'Barcode',
      'Color', 'Size', 'Material', 'Expiry Date', 'Batch Code',
      'Storage Temp', 'Notes', 'Allergens', 'Nutrition Info', 'Other'
    ];
    return defaultLabels[index - 1];
  }

  @override
  void dispose() {
    _tabController.dispose();
    _pluNoController.dispose();
    _pluCodeController.dispose();
    _pluNameController.dispose();
    _tareController.dispose();
    _minController.dispose();
    _maxController.dispose();
    _infoControllers.values.forEach((controller) => controller.dispose());
    super.dispose();
  }

  Widget _buildBasicInfoTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader('PLU Information', Icons.inventory_2),
          const SizedBox(height: 20),
          
          _buildTextField(
            controller: _pluNoController,
            label: 'PLU Number',
            hint: 'e.g., 001, 002, 003',
            icon: Icons.numbers,
            validator: (value) => value?.isEmpty == true ? 'PLU Number is required' : null,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          
          const SizedBox(height: 16),
          
          _buildTextField(
            controller: _pluCodeController,
            label: 'PLU Code',
            hint: 'e.g., APPLE-RED, BANANA-ORG',
            icon: Icons.qr_code,
            validator: (value) => value?.isEmpty == true ? 'PLU Code is required' : null,
          ),
          
          const SizedBox(height: 16),
          
          _buildTextField(
            controller: _pluNameController,
            label: 'PLU Name',
            hint: 'e.g., Red Apple, Organic Banana',
            icon: Icons.label,
            validator: (value) => value?.isEmpty == true ? 'PLU Name is required' : null,
          ),
          
          const SizedBox(height: 32),
          
          _buildSectionHeader('Weight Settings', Icons.scale),
          const SizedBox(height: 20),
          
          Row(
            children: [
              Expanded(
                child: _buildTextField(
                  controller: _tareController,
                  label: 'Tare Weight',
                  hint: '0.0',
                  icon: Icons.remove_circle_outline,
                  keyboardType: TextInputType.numberWithOptions(decimal: true),
                  validator: _validateDecimal,
                  suffix: 'kg',
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildTextField(
                  controller: _minController,
                  label: 'Min Weight',
                  hint: '0.0',
                  icon: Icons.keyboard_arrow_down,
                  keyboardType: TextInputType.numberWithOptions(decimal: true),
                  validator: _validateDecimal,
                  suffix: 'kg',
                ),
              ),
            ],
          ),
          
          const SizedBox(height: 16),
          
          _buildTextField(
            controller: _maxController,
            label: 'Max Weight',
            hint: '100.0',
            icon: Icons.keyboard_arrow_up,
            keyboardType: TextInputType.numberWithOptions(decimal: true),
            validator: _validateDecimal,
            suffix: 'kg',
          ),
        ],
      ),
    );
  }

  Widget _buildAdditionalInfoTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader('Additional Information', Icons.info_outline),
          const SizedBox(height: 20),
          
          ...List.generate(15, (index) {
            final key = 'Info${index + 1}';
            return Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _buildTextField(
                controller: _infoControllers[key]!,
                label: _infoLabels[key]!,
                hint: 'Optional information',
                icon: Icons.note_add,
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
            color: Colors.blue.shade100,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: Colors.blue.shade700),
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
    String? suffix,
  }) {
    return TextFormField(
      controller: controller,
      validator: validator,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        suffixText: suffix,
        prefixIcon: Icon(icon, color: Colors.blue.shade600),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.blue.shade600, width: 2),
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

  String? _validateDecimal(String? value) {
    if (value == null || value.isEmpty) return 'This field is required';
    if (double.tryParse(value) == null) return 'Enter a valid number';
    return null;
  }

  void _savePLU() async {
    if (_formKey.currentState!.validate()) {
      try {
        // Validate weight logic
        final tare = double.parse(_tareController.text);
        final min = double.parse(_minController.text);
        final max = double.parse(_maxController.text);
        
        if (min >= max) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Min weight must be less than Max weight'),
              backgroundColor: Colors.red,
            ),
          );
          return;
        }

        // Collect info fields
        final infoFields = <String, String>{};
        _infoControllers.forEach((key, controller) {
          if (controller.text.isNotEmpty) {
            infoFields[_infoLabels[key]!] = controller.text;
          }
        });

        final plu = PLU(
          pluNo: _pluNoController.text,
          pluCode: _pluCodeController.text,
          pluName: _pluNameController.text,
          tare: tare,
          min: min,
          max: max,
          info: infoFields,
        );

        await widget.fileService.savePLU(plu);
        await BarcodeService().generateBarcode(plu.pluCode);
        widget.onSave();
        
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                Icon(Icons.check_circle, color: Colors.white),
                SizedBox(width: 8),
                Text('PLU "${plu.pluName}" created successfully!'),
              ],
            ),
            backgroundColor: Colors.green,
          ),
        );
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving PLU: $e'),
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
        title: const Text('Create New PLU'),
        backgroundColor: Colors.blue.shade600,
        foregroundColor: Colors.white,
        elevation: 0,
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          tabs: const [
            Tab(
              icon: Icon(Icons.inventory_2),
              text: 'Basic Info',
            ),
            Tab(
              icon: Icon(Icons.info_outline),
              text: 'Additional Info',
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
            _buildAdditionalInfoTab(),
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
                onPressed: _savePLU,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue.shade600,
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
                    Text('Save PLU', style: TextStyle(fontWeight: FontWeight.bold)),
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