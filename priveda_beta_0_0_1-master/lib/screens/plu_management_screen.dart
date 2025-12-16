import 'package:flutter/material.dart';
import '../models/plu.dart';
import '../services/file_service.dart';
import 'plu_create_screen.dart';

class PLUManagementScreen extends StatefulWidget {
  final FileService fileService;

  const PLUManagementScreen({required this.fileService, Key? key}) : super(key: key);

  @override
  _PLUManagementScreenState createState() => _PLUManagementScreenState();
}

class _PLUManagementScreenState extends State<PLUManagementScreen> {
  List<PLU> plus = [];
  bool isLoading = true;
  String searchQuery = '';
  String sortBy = 'pluCode'; // Default sort by PLU Code
  bool sortAscending = true;

  @override
  void initState() {
    super.initState();
    _loadPLUs();
  }

  Future<void> _loadPLUs() async {
    setState(() => isLoading = true);
    try {
      plus = await widget.fileService.loadPLUs();
      setState(() => isLoading = false);
    } catch (e) {
      setState(() => isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error loading PLUs: $e'))
      );
    }
  }

  List<PLU> get filteredPLUs {
    List<PLU> filtered = plus;
    
    // Apply search filter
    if (searchQuery.isNotEmpty) {
      filtered = plus.where((plu) =>
        plu.pluCode.toLowerCase().contains(searchQuery.toLowerCase()) ||
        plu.pluName.toLowerCase().contains(searchQuery.toLowerCase()) ||
        plu.pluNo.toLowerCase().contains(searchQuery.toLowerCase())
      ).toList();
    }
    
    // Apply sorting
    filtered.sort((a, b) {
      int result = 0;
      switch (sortBy) {
        case 'pluCode':
          result = a.pluCode.compareTo(b.pluCode);
          break;
        case 'pluName':
          result = a.pluName.compareTo(b.pluName);
          break;
        case 'pluNo':
          result = a.pluNo.compareTo(b.pluNo);
          break;
        case 'tare':
          result = a.tare.compareTo(b.tare);
          break;
        case 'min':
          result = a.min.compareTo(b.min);
          break;
        case 'max':
          result = a.max.compareTo(b.max);
          break;
        default:
          result = a.pluCode.compareTo(b.pluCode);
      }
      return sortAscending ? result : -result;
    });
    
    return filtered;
  }

  Future<void> _showEditPLUDialog(PLU plu) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PLUEditScreen(
          fileService: widget.fileService,
          plu: plu,
          onSave: _loadPLUs,
        ),
      ),
    );
    if (result == true) {
      _loadPLUs();
    }
  }

  Future<void> _deletePLU(PLU plu) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete PLU'),
        content: Text('Are you sure you want to delete PLU "${plu.pluCode} - ${plu.pluName}"?\n\nThis action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await widget.fileService.deletePLU(plu);
        _loadPLUs();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('PLU deleted successfully'),
            backgroundColor: Colors.green,
          ),
        );
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error deleting PLU: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _exportPLUs() async {
    try {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 12),
              Text('Preparing PLU data for download...'),
            ],
          ),
        ),
      );
      
      await widget.fileService.downloadPLUsCsv();
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('PLU data downloaded successfully!'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error downloading PLU data: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('PLU Management'),
        backgroundColor: Colors.blue[700],
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            onPressed: _exportPLUs,
            icon: Icon(Icons.download),
            tooltip: 'Export PLUs to CSV',
          ),
          IconButton(
            onPressed: _loadPLUs,
            icon: Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: Column(
        children: [
          // Search and Sort Row
          Container(
            padding: EdgeInsets.all(16),
            child: Column(
              children: [
                // Search bar
                TextField(
                  onChanged: (value) => setState(() => searchQuery = value),
                  decoration: InputDecoration(
                    hintText: 'Search PLUs by code, name, or number...',
                    prefixIcon: Icon(Icons.search),
                    suffixIcon: searchQuery.isNotEmpty 
                        ? IconButton(
                            onPressed: () => setState(() => searchQuery = ''),
                            icon: Icon(Icons.clear),
                          )
                        : null,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    filled: true,
                    fillColor: Colors.grey[50],
                  ),
                ),
                SizedBox(height: 12),
                // Sort controls
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.grey[300]!),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: DropdownButton<String>(
                          value: sortBy,
                          isExpanded: true,
                          underline: SizedBox(),
                          onChanged: (String? newValue) {
                            setState(() {
                              sortBy = newValue!;
                            });
                          },
                          items: [
                            DropdownMenuItem(value: 'pluCode', child: Text('Sort by PLU Code')),
                            DropdownMenuItem(value: 'pluName', child: Text('Sort by PLU Name')),
                            DropdownMenuItem(value: 'pluNo', child: Text('Sort by PLU Number')),
                            DropdownMenuItem(value: 'tare', child: Text('Sort by Tare Weight')),
                            DropdownMenuItem(value: 'min', child: Text('Sort by Min Weight')),
                            DropdownMenuItem(value: 'max', child: Text('Sort by Max Weight')),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(width: 12),
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.blue[50],
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.blue[200]!),
                      ),
                      child: IconButton(
                        onPressed: () {
                          setState(() {
                            sortAscending = !sortAscending;
                          });
                        },
                        icon: Icon(
                          sortAscending ? Icons.arrow_upward : Icons.arrow_downward,
                          color: Colors.blue[700],
                        ),
                        tooltip: sortAscending ? 'Sort Ascending' : 'Sort Descending',
                      ),
                    ),
                    SizedBox(width: 8),
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.orange[50],
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.orange[200]!),
                      ),
                      child: IconButton(
                        onPressed: () {
                          setState(() {
                            searchQuery = '';
                            sortBy = 'pluCode';
                            sortAscending = true;
                          });
                        },
                        icon: Icon(
                          Icons.refresh,
                          color: Colors.orange[700],
                        ),
                        tooltip: 'Reset Filters',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          
          // PLU count info
          Container(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Icon(Icons.info_outline, size: 16, color: Colors.blue[600]),
                SizedBox(width: 8),
                Text(
                  '${filteredPLUs.length} of ${plus.length} PLUs',
                  style: TextStyle(
                    color: Colors.blue[600],
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          
          // PLU list
          Expanded(
            child: isLoading
                ? Center(child: CircularProgressIndicator())
                : filteredPLUs.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.qr_code, size: 64, color: Colors.grey[400]),
                            SizedBox(height: 16),
                            Text(
                              searchQuery.isEmpty ? 'No PLUs found' : 'No PLUs match your search',
                              style: TextStyle(
                                fontSize: 18,
                                color: Colors.grey[600],
                              ),
                            ),
                            if (searchQuery.isEmpty) ...[
                              SizedBox(height: 8),
                              Text(
                                'Create your first PLU to get started',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.grey[500],
                                ),
                              ),
                            ],
                          ],
                        ),
                      )
                    : ListView.builder(
                        itemCount: filteredPLUs.length,
                        padding: EdgeInsets.all(16),
                        itemBuilder: (context, index) {
                          PLU plu = filteredPLUs[index];
                          return Card(
                            elevation: 2,
                            margin: EdgeInsets.only(bottom: 12),
                            child: Padding(
                              padding: EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '${plu.pluCode} - ${plu.pluName}',
                                              style: TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.blue[700],
                                              ),
                                            ),
                                            Text(
                                              'PLU No: ${plu.pluNo}',
                                              style: TextStyle(
                                                fontSize: 14,
                                                color: Colors.grey[600],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      PopupMenuButton<String>(
                                        onSelected: (value) {
                                          switch (value) {
                                            case 'edit':
                                              _showEditPLUDialog(plu);
                                              break;
                                            case 'delete':
                                              _deletePLU(plu);
                                              break;
                                          }
                                        },
                                        itemBuilder: (context) => [
                                          PopupMenuItem(
                                            value: 'edit',
                                            child: Row(
                                              children: [
                                                Icon(Icons.edit, size: 20, color: Colors.blue),
                                                SizedBox(width: 8),
                                                Text('Edit'),
                                              ],
                                            ),
                                          ),
                                          PopupMenuItem(
                                            value: 'delete',
                                            child: Row(
                                              children: [
                                                Icon(Icons.delete, size: 20, color: Colors.red),
                                                SizedBox(width: 8),
                                                Text('Delete'),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  SizedBox(height: 12),
                                  Row(
                                    children: [
                                      _buildInfoChip('Tare', '${plu.tare.toStringAsFixed(2)} kg', Colors.orange),
                                      SizedBox(width: 8),
                                      _buildInfoChip('Min', '${plu.min.toStringAsFixed(2)} kg', Colors.red),
                                      SizedBox(width: 8),
                                      _buildInfoChip('Max', '${plu.max.toStringAsFixed(2)} kg', Colors.green),
                                    ],
                                  ),
                                  if (plu.info.isNotEmpty) ...[
                                    SizedBox(height: 12),
                                    Text(
                                      'Additional Info:',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.grey[700],
                                      ),
                                    ),
                                    SizedBox(height: 4),
                                    Wrap(
                                      spacing: 4,
                                      runSpacing: 4,
                                      children: plu.info.entries
                                          .where((entry) => entry.value.isNotEmpty)
                                          .map((entry) => Chip(
                                                label: Text(
                                                  '${entry.key}: ${entry.value}',
                                                  style: TextStyle(fontSize: 10),
                                                ),
                                                backgroundColor: Colors.blue[50],
                                                side: BorderSide(color: Colors.blue[200]!),
                                              ))
                                          .toList(),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PLUCreateScreen(fileService: widget.fileService, onSave: _loadPLUs),
          ),
        ),
        icon: Icon(Icons.add),
        label: Text('Create PLU'),
        backgroundColor: Colors.blue[700],
        foregroundColor: Colors.white,
      ),
    );
  }

  Widget _buildInfoChip(String label, String value, Color color) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(
          fontSize: 12,
          color: color.withOpacity(0.8),
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class PLUEditScreen extends StatefulWidget {
  final FileService fileService;
  final PLU plu;
  final VoidCallback onSave;

  const PLUEditScreen({
    required this.fileService,
    required this.plu,
    required this.onSave,
    Key? key,
  }) : super(key: key);

  @override
  _PLUEditScreenState createState() => _PLUEditScreenState();
}

class _PLUEditScreenState extends State<PLUEditScreen> with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  late TabController _tabController;
  
  // Main PLU fields
  late final TextEditingController _pluNoController;
  late final TextEditingController _pluCodeController;
  late final TextEditingController _pluNameController;
  late final TextEditingController _tareController;
  late final TextEditingController _minController;
  late final TextEditingController _maxController;
  
  // Info fields controllers
  final Map<String, TextEditingController> _infoControllers = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    
    // Initialize controllers with existing PLU data
    _pluNoController = TextEditingController(text: widget.plu.pluNo);
    _pluCodeController = TextEditingController(text: widget.plu.pluCode);
    _pluNameController = TextEditingController(text: widget.plu.pluName);
    _tareController = TextEditingController(text: widget.plu.tare.toString());
    _minController = TextEditingController(text: widget.plu.min.toString());
    _maxController = TextEditingController(text: widget.plu.max.toString());
    
    // Initialize info field controllers
    for (int i = 1; i <= 15; i++) {
      String key = 'Info$i';
      _infoControllers[key] = TextEditingController(text: widget.plu.info[key] ?? '');
    }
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

  Future<void> _savePLU() async {
    if (_formKey.currentState!.validate()) {
      try {
        // Create updated PLU
        Map<String, String> infoFields = {};
        _infoControllers.forEach((key, controller) {
          if (controller.text.isNotEmpty) {
            infoFields[key] = controller.text;
          }
        });

        PLU updatedPLU = PLU(
          pluNo: _pluNoController.text,
          pluCode: _pluCodeController.text,
          pluName: _pluNameController.text,
          tare: double.parse(_tareController.text),
          min: double.parse(_minController.text),
          max: double.parse(_maxController.text),
          info: infoFields,
        );

        await widget.fileService.updatePLU(widget.plu, updatedPLU);
        widget.onSave();
        Navigator.pop(context, true);
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('PLU updated successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error updating PLU: $e'),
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
        title: Text('Edit PLU'),
        backgroundColor: Colors.blue[700],
        foregroundColor: Colors.white,
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: 'Basic Info', icon: Icon(Icons.info_outline)),
            Tab(text: 'Extended Info', icon: Icon(Icons.extension)),
          ],
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
        ),
        actions: [
          TextButton(
            onPressed: _savePLU,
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
                  _buildTextField(_pluNoController, 'PLU Number', Icons.numbers, true),
                  SizedBox(height: 16),
                  _buildTextField(_pluCodeController, 'PLU Code', Icons.qr_code, true),
                  SizedBox(height: 16),
                  _buildTextField(_pluNameController, 'PLU Name', Icons.label, true),
                  SizedBox(height: 24),
                  Text('Weight Settings', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Colors.blue[700])),
                  SizedBox(height: 16),
                  _buildNumberField(_tareController, 'Tare Weight (kg)', Icons.scale, true),
                  SizedBox(height: 16),
                  _buildNumberField(_minController, 'Minimum Weight (kg)', Icons.keyboard_arrow_down, true),
                  SizedBox(height: 16),
                  _buildNumberField(_maxController, 'Maximum Weight (kg)', Icons.keyboard_arrow_up, true),
                ],
              ),
            ),
            
            // Extended Info Tab
            SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Additional Information Fields', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Colors.blue[700])),
                  SizedBox(height: 16),
                  ...List.generate(15, (index) {
                    String key = 'Info${index + 1}';
                    return Padding(
                      padding: EdgeInsets.only(bottom: 16),
                      child: _buildTextField(_infoControllers[key]!, 'Info ${index + 1}', Icons.info, false),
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

  Widget _buildTextField(TextEditingController controller, String label, IconData icon, bool required) {
    return TextFormField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label + (required ? ' *' : ''),
        prefixIcon: Icon(icon, color: Colors.blue[600]),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Colors.grey[50],
      ),
      validator: required ? (value) {
        if (value == null || value.isEmpty) {
          return '$label is required';
        }
        return null;
      } : null,
    );
  }

  Widget _buildNumberField(TextEditingController controller, String label, IconData icon, bool required) {
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label + (required ? ' *' : ''),
        prefixIcon: Icon(icon, color: Colors.blue[600]),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Colors.grey[50],
      ),
      validator: required ? (value) {
        if (value == null || value.isEmpty) {
          return '$label is required';
        }
        if (double.tryParse(value) == null) {
          return 'Please enter a valid number';
        }
        return null;
      } : null,
    );
  }
}
