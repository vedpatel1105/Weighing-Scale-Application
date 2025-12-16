import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/file_service.dart';
import '../models/batch.dart';
import '../models/log_entry.dart';
import 'batch_edit_screen.dart';
import 'batch_create_screen.dart';

class BatchOverviewScreen extends StatefulWidget {
  final FileService fileService;

  const BatchOverviewScreen({required this.fileService, Key? key}) : super(key: key);

  @override
  _BatchOverviewScreenState createState() => _BatchOverviewScreenState();
}

class _BatchOverviewScreenState extends State<BatchOverviewScreen> with WidgetsBindingObserver {
  List<Batch> batches = [];
  Map<String, int> logCounts = {};
  bool isLoading = true;
  String _weightUnit = 'kg'; // Default weight unit
  String searchQuery = '';
  String sortBy = 'batchNo'; // Default sort by Batch Number
  bool sortAscending = false; // Default descending (newest first)

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadWeightUnit();
    _loadData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Refresh data when app comes back to foreground
      _loadData();
    }
  }

  Future<void> _loadWeightUnit() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    setState(() {
      _weightUnit = prefs.getString('weight_unit') ?? 'kg';
    });
  }

  Future<void> _loadData() async {
    setState(() => isLoading = true);
    
    try {
      batches = await widget.fileService.loadBatches();
      
      // Load log counts for each batch
      for (Batch batch in batches) {
        int count = await widget.fileService.getLogCountForBatch(batch.batchNo);
        logCounts[batch.batchNo] = count;
      }
      
      setState(() => isLoading = false);
    } catch (e) {
      setState(() => isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error loading batch data: $e'))
      );
    }
  }

  List<Batch> get filteredBatches {
    List<Batch> filtered = batches;
    
    // Apply search filter
    if (searchQuery.isNotEmpty) {
      filtered = batches.where((batch) =>
        batch.batchNo.toLowerCase().contains(searchQuery.toLowerCase()) ||
        batch.batchTitle.toLowerCase().contains(searchQuery.toLowerCase()) ||
        batch.productName.toLowerCase().contains(searchQuery.toLowerCase()) ||
        batch.price.toLowerCase().contains(searchQuery.toLowerCase())
      ).toList();
    }
    
    // Apply sorting
    filtered.sort((a, b) {
      int result = 0;
      switch (sortBy) {
        case 'batchNo':
          result = a.batchNo.compareTo(b.batchNo);
          break;
        case 'batchTitle':
          result = a.batchTitle.compareTo(b.batchTitle);
          break;
        case 'productName':
          result = a.productName.compareTo(b.productName);
          break;
        case 'price':
          result = a.price.compareTo(b.price);
          break;
        case 'timestamp':
          result = a.timestamp.compareTo(b.timestamp);
          break;
        case 'logCount':
          int countA = logCounts[a.batchNo] ?? 0;
          int countB = logCounts[b.batchNo] ?? 0;
          result = countA.compareTo(countB);
          break;
        default:
          result = a.batchNo.compareTo(b.batchNo);
      }
      return sortAscending ? result : -result;
    });
    
    return filtered;
  }

  Future<void> _showBatchLogs(String batchNo) async {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _buildLogBottomSheet(batchNo),
    );
  }

  Widget _buildLogBottomSheet(String batchNo) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.8,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(20),
          topRight: Radius.circular(20),
        ),
      ),
      child: Column(
        children: [
          // Header
          Container(
            padding: EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.blue[50],
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.assessment, color: Colors.blue[700], size: 24),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Weight Logs',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.blue[800],
                        ),
                      ),
                      Text(
                        'Batch: $batchNo',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.blue[600],
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close, color: Colors.blue[700]),
                ),
              ],
            ),
          ),
          // Logs list
          Expanded(
            child: FutureBuilder<List<LogEntry>>(
              future: widget.fileService.loadLogsForBatch(batchNo),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return Center(child: CircularProgressIndicator());
                }
                
                if (snapshot.hasError) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.error, size: 64, color: Colors.red[300]),
                        SizedBox(height: 16),
                        Text('Error loading logs: ${snapshot.error}'),
                      ],
                    ),
                  );
                }
                
                List<LogEntry> logs = snapshot.data ?? [];
                
                if (logs.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.inbox, size: 64, color: Colors.grey[400]),
                        SizedBox(height: 16),
                        Text(
                          'No weight logs found',
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.grey[600],
                          ),
                        ),
                        Text(
                          'Weight records will appear here once logged',
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey[500],
                          ),
                        ),
                      ],
                    ),
                  );
                }
                
                return ListView.builder(
                  itemCount: logs.length,
                  padding: EdgeInsets.all(16),
                  itemBuilder: (context, index) {
                    LogEntry log = logs[index];
                    bool isInRange = log.netWeight >= log.minLimit && log.netWeight <= log.maxLimit;
                    
                    return Card(
                      margin: EdgeInsets.only(bottom: 12),
                      elevation: 2,
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    'Record #${log.recordNumber}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                      color: Colors.blue[700],
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: isInRange ? Colors.green[100] : Colors.red[100],
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    isInRange ? 'In Range' : 'Out of Range',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isInRange ? Colors.green[700] : Colors.red[700],
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 8),
                            // PLU Information
                            Container(
                              padding: EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.blue[50],
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.blue[200]!),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(Icons.qr_code, size: 16, color: Colors.blue[600]),
                                      SizedBox(width: 4),
                                      Text(
                                        'PLU: ${log.pluCode} - ${log.pluName}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          color: Colors.blue[700],
                                          fontSize: 14,
                                        ),
                                      ),
                                    ],
                                  ),
                                  SizedBox(height: 4),
                                  Text(
                                    'PLU No: ${log.pluNo} | Range: ${_formatRange(log.minLimit, log.maxLimit)}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.blue[600],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(height: 8),
                            // Weight Information
                            Row(
                              children: [
                                _buildWeightInfo('Gross', log.grossWeight, Colors.blue),
                                SizedBox(width: 16),
                                _buildWeightInfo('Net', log.netWeight, isInRange ? Colors.green : Colors.red),
                                SizedBox(width: 16),
                                _buildWeightInfo('Tare', log.tare, Colors.orange),
                              ],
                            ),
                            SizedBox(height: 8),
                            // Batch and Custom Info
                            if (log.customFields.isNotEmpty) ...[
                              Container(
                                padding: EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Colors.grey[50],
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: Colors.grey[300]!),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(Icons.info_outline, size: 16, color: Colors.grey[600]),
                                        SizedBox(width: 4),
                                        Text(
                                          'Additional Information',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            color: Colors.grey[700],
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                    SizedBox(height: 4),
                                    ...log.customFields.entries.map((entry) => 
                                      Padding(
                                        padding: EdgeInsets.only(bottom: 2),
                                        child: Text(
                                          '${entry.key}: ${entry.value}',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.grey[600],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(height: 8),
                            ],
                            // Timestamp
                            Row(
                              children: [
                                Icon(Icons.access_time, size: 14, color: Colors.grey[500]),
                                SizedBox(width: 4),
                                Text(
                                  log.timestamp,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey[500],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWeightInfo(String label, double value, Color color) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey[600],
            fontWeight: FontWeight.w500,
          ),
        ),
        Text(
          _formatWeight(value),
          style: TextStyle(
            fontSize: 14,
            color: color,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Future<void> _downloadBatchData(String batchNo) async {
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
              Text('Preparing batch data for download...'),
            ],
          ),
        ),
      );
      
      await widget.fileService.downloadBatchCsv(batchNo);
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Batch data downloaded successfully!'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error downloading batch data: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _editBatch(Batch batch) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BatchEditScreen(
          fileService: widget.fileService,
          batch: batch,
          onSave: _loadData,
        ),
      ),
    );
    if (result == true) {
      _loadData();
    }
  }

  Future<void> _deleteBatch(Batch batch) async {
    final logCount = logCounts[batch.batchNo] ?? 0;
    
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete Batch'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Are you sure you want to delete batch "${batch.batchNo}"?'),
            SizedBox(height: 12),
            if (logCount > 0) ...[
              Container(
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange[50],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange[200]!),
                ),
                child: Row(
                  children: [
                    Icon(Icons.warning, color: Colors.orange[700], size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'This will also delete $logCount associated weight records.',
                        style: TextStyle(
                          color: Colors.orange[700],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 12),
            ],
            Text(
              'This action cannot be undone.',
              style: TextStyle(
                color: Colors.red[600],
                fontWeight: FontWeight.w500,
              ),
            ),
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
            child: Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await widget.fileService.deleteBatch(batch.batchNo);
        _loadData();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Batch and associated logs deleted successfully'),
            backgroundColor: Colors.green,
          ),
        );
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error deleting batch: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _exportAllBatches() async {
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
              Text('Preparing all batches data for export...'),
            ],
          ),
        ),
      );
      
      await widget.fileService.downloadAllBatchesCsv();
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('All batches data downloaded successfully!'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error downloading all batches data: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  String _formatWeight(double weight) {
    if (_weightUnit == 'gm') {
      return '${(weight * 1000).toStringAsFixed(3)} gm';
    } else {
      return '${weight.toStringAsFixed(3)} kg';
    }
  }

  String _formatRange(double min, double max) {
    if (_weightUnit == 'gm') {
      return '${(min * 1000).toStringAsFixed(3)} - ${(max * 1000).toStringAsFixed(3)} gm';
    } else {
      return '${min.toStringAsFixed(3)} - ${max.toStringAsFixed(3)} kg';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Batch Overview'),
        backgroundColor: Colors.blue[700],
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            onPressed: _exportAllBatches,
            icon: Icon(Icons.cloud_download),
            tooltip: 'Export All Batches',
          ),
          IconButton(
            onPressed: _loadData,
            icon: Icon(Icons.refresh),
            tooltip: 'Refresh Data',
          ),
        ],
      ),
      body: isLoading
          ? Center(child: CircularProgressIndicator())
          : Column(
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
                          hintText: 'Search batches by number, title, product, or price...',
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
                                  DropdownMenuItem(value: 'batchNo', child: Text('Sort by Batch Number')),
                                  DropdownMenuItem(value: 'batchTitle', child: Text('Sort by Batch Title')),
                                  DropdownMenuItem(value: 'productName', child: Text('Sort by Product Name')),
                                  DropdownMenuItem(value: 'price', child: Text('Sort by Price')),
                                  DropdownMenuItem(value: 'timestamp', child: Text('Sort by Date Created')),
                                  DropdownMenuItem(value: 'logCount', child: Text('Sort by Record Count')),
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
                                  sortBy = 'batchNo';
                                  sortAscending = false;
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
                
                // Batch count info
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline, size: 16, color: Colors.blue[600]),
                      SizedBox(width: 8),
                      Text(
                        '${filteredBatches.length} of ${batches.length} batches',
                        style: TextStyle(
                          color: Colors.blue[600],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 16),
                
                // Batches list
                Expanded(
                  child: filteredBatches.isEmpty
                      ? RefreshIndicator(
                          onRefresh: _loadData,
                          child: ListView(
                            physics: AlwaysScrollableScrollPhysics(),
                            children: [
                              Container(
                                height: MediaQuery.of(context).size.height * 0.4,
                                child: Center(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.inventory_2, size: 64, color: Colors.grey[400]),
                                      SizedBox(height: 16),
                                      Text(
                                        searchQuery.isNotEmpty ? 'No batches match your search' : 'No batches found',
                                        style: TextStyle(
                                          fontSize: 18,
                                          color: Colors.grey[600],
                                        ),
                                      ),
                                      Text(
                                        searchQuery.isNotEmpty ? 'Try adjusting your search terms' : 'Create a batch to get started',
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: Colors.grey[500],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _loadData,
                          child: ListView.builder(
                            itemCount: filteredBatches.length,
                            padding: EdgeInsets.all(16),
                            itemBuilder: (context, index) {
                    Batch batch = filteredBatches[index];
                    int logCount = logCounts[batch.batchNo] ?? 0;
                    
                    return Card(
                      elevation: 3,
                      margin: EdgeInsets.only(bottom: 16),
                      child: InkWell(
                        onTap: () => _showBatchLogs(batch.batchNo),
                        borderRadius: BorderRadius.circular(8),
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
                                        batch.batchNo,
                                        style: TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.blue[700],
                                        ),
                                      ),
                                      if (batch.batchTitle.isNotEmpty)
                                        Text(
                                          batch.batchTitle,
                                          style: TextStyle(
                                            fontSize: 14,
                                            color: Colors.grey[600],
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                Row(
                                  children: [
                                    Container(
                                      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: Colors.orange[100],
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      child: Text(
                                        '$logCount records',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.orange[700],
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    SizedBox(width: 8),
                                    PopupMenuButton<String>(
                                      onSelected: (value) {
                                        switch (value) {
                                          case 'edit':
                                            _editBatch(batch);
                                            break;
                                          case 'delete':
                                            _deleteBatch(batch);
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
                                              Text('Edit Batch'),
                                            ],
                                          ),
                                        ),
                                        PopupMenuItem(
                                          value: 'delete',
                                          child: Row(
                                            children: [
                                              Icon(Icons.delete, size: 20, color: Colors.red),
                                              SizedBox(width: 8),
                                              Text('Delete Batch'),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            SizedBox(height: 12),
                            if (batch.productName.isNotEmpty) ...[
                              Row(
                                children: [
                                  Icon(Icons.inventory, size: 16, color: Colors.grey[600]),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      batch.productName,
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: Colors.grey[700],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: 4),
                            ],
                            if (batch.price.isNotEmpty) ...[
                              Row(
                                children: [
                                  Icon(Icons.attach_money, size: 16, color: Colors.grey[600]),
                                  SizedBox(width: 8),
                                  Text(
                                    batch.price,
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: Colors.grey[700],
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: 4),
                            ],
                            Row(
                              children: [
                                Icon(Icons.access_time, size: 16, color: Colors.grey[600]),
                                SizedBox(width: 8),
                                Text(
                                  batch.timestamp,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey[500],
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 16),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                _buildActionButton(
                                  icon: Icons.visibility,
                                  label: 'View Logs',
                                  color: Colors.blue,
                                  onPressed: () => _showBatchLogs(batch.batchNo),
                                ),
                                _buildActionButton(
                                  icon: Icons.download,
                                  label: 'Download CSV',
                                  color: Colors.green,
                                  onPressed: () => _downloadBatchData(batch.batchNo),
                                ),
                              ],
                            ),
                          ],
                        ),
                        ),
                      ),
                    );
                  },
                ),
                        ),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          final result = await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => BatchCreateScreen(
              fileService: widget.fileService,
              onSave: _loadData,
            )),
          );
          if (result == true) {
            _loadData();
          }
        },
        backgroundColor: Colors.blue[700],
        foregroundColor: Colors.white,
        tooltip: 'Create New Batch',
        child: Icon(Icons.add),
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onPressed,
  }) {
    return Expanded(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 4),
        child: ElevatedButton.icon(
          onPressed: onPressed,
          icon: Icon(icon, size: 18),
          label: Text(label),
          style: ElevatedButton.styleFrom(
            backgroundColor: color.withOpacity(0.1),
            foregroundColor: color,
            elevation: 0,
            padding: EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: BorderSide(color: color.withOpacity(0.3)),
            ),
          ),
        ),
      ),
    );
  }
}