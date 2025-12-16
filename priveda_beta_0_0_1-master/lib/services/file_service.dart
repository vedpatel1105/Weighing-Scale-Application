import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:csv/csv.dart';
import '../models/plu.dart';
import '../models/log_entry.dart';
import '../models/batch.dart';

class FileService {
  late Directory _dir;
  final String pluFile = 'pludata.csv';
  final String logFile = 'logdata.csv';
  final String batchFile = 'batchdata.csv';

  Future<void> init() async {
    _dir = await getApplicationDocumentsDirectory();
    await _ensureFileExists(pluFile, PLU(pluNo: '', pluCode: '', pluName: '', tare: 0.0, min: 0.0, max: 0.0).toMap().keys.toList());
    await _ensureFileExists(logFile, LogEntry(
      timestamp: '', recordNumber: 0, pluCode: '', pluName: '', pluNo: '',
      tare: 0, grossWeight: 0, netWeight: 0, minLimit: 0, maxLimit: 0,
      batchNo: '', batchTitle: '', productName: '', customFields: <String, String>{}, price: '',
    ).toMap().keys.toList());
    await _ensureFileExists(batchFile, Batch(
      batchNo: '', 
      timestamp: '', 
      batchTitle: '', 
      productNo: '',
      productCode: '',
      productName: '', 
      detail: '',
      description: '',
      price: '',
      size: '',
      customFields: <String, String>{},
    ).toMap().keys.toList());
    
    // Migrate batch file to ensure all columns are present
    await _migrateBatchFile();
  }

  Future<void> _ensureFileExists(String filename, List<String> headers) async {
    File file = File('${_dir.path}/$filename');
    if (!await file.exists()) {
      await file.writeAsString(ListToCsvConverter().convert([headers]));
    }
  }

  Future<List<PLU>> loadPLUs() async {
    File file = File('${_dir.path}/$pluFile');
    String content = await file.readAsString();
    List<List<dynamic>> rows = CsvToListConverter().convert(content);
    List<String> headers = rows[0].cast<String>();
    return rows.skip(1).map((row) {
      Map<String, String> map = {};
      for (int i = 0; i < headers.length; i++) {
        map[headers[i]] = row[i].toString();
      }
      return PLU.fromMap(map);
    }).toList();
  }

  Future<void> savePLU(PLU plu) async {
    File file = File('${_dir.path}/$pluFile');
    String content = await file.readAsString();
    List<List<dynamic>> rows = CsvToListConverter().convert(content);
    rows.add(plu.toMap().values.toList());
    await file.writeAsString(ListToCsvConverter().convert(rows));
  }

  Future<void> updatePLU(PLU oldPlu, PLU newPlu) async {
    File file = File('${_dir.path}/$pluFile');
    String content = await file.readAsString();
    List<List<dynamic>> rows = CsvToListConverter().convert(content);
    List<String> headers = rows[0].cast<String>();
    
    // Find the row to update
    for (int i = 1; i < rows.length; i++) {
      Map<String, String> map = {};
      for (int j = 0; j < headers.length; j++) {
        map[headers[j]] = rows[i][j].toString();
      }
      PLU plu = PLU.fromMap(map);
      
      // Match by PLU code and number
      if (plu.pluCode == oldPlu.pluCode && plu.pluNo == oldPlu.pluNo) {
        rows[i] = newPlu.toMap().values.toList();
        break;
      }
    }
    
    await file.writeAsString(ListToCsvConverter().convert(rows));
  }

  Future<void> deletePLU(PLU plu) async {
    File file = File('${_dir.path}/$pluFile');
    String content = await file.readAsString();
    List<List<dynamic>> rows = CsvToListConverter().convert(content);
    List<String> headers = rows[0].cast<String>();
    
    // Remove the matching row
    rows.removeWhere((row) {
      if (row == rows[0]) return false; // Don't remove headers
      Map<String, String> map = {};
      for (int j = 0; j < headers.length; j++) {
        map[headers[j]] = row[j].toString();
      }
      PLU existingPlu = PLU.fromMap(map);
      return existingPlu.pluCode == plu.pluCode && existingPlu.pluNo == plu.pluNo;
    });
    
    await file.writeAsString(ListToCsvConverter().convert(rows));
  }

  Future<void> updateBatch(Batch oldBatch, Batch newBatch) async {
    File file = File('${_dir.path}/$batchFile');
    String content = await file.readAsString();
    List<List<dynamic>> rows = CsvToListConverter().convert(content);
    List<String> headers = rows[0].cast<String>();
    
    // Find the row to update
    for (int i = 1; i < rows.length; i++) {
      Map<String, String> map = {};
      for (int j = 0; j < headers.length; j++) {
        map[headers[j]] = rows[i][j].toString();
      }
      Batch batch = Batch.fromMap(map);
      
      if (batch.batchNo == oldBatch.batchNo) {
        rows[i] = newBatch.toMap().values.toList();
        break;
      }
    }
    
    await file.writeAsString(ListToCsvConverter().convert(rows));
  }

  Future<void> deleteBatch(String batchNo) async {
    // Delete batch record
    File batchFile = File('${_dir.path}/${this.batchFile}');
    String content = await batchFile.readAsString();
    List<List<dynamic>> rows = CsvToListConverter().convert(content);
    List<String> headers = rows[0].cast<String>();
    
    rows.removeWhere((row) {
      if (row == rows[0]) return false; // Don't remove headers
      Map<String, String> map = {};
      for (int j = 0; j < headers.length; j++) {
        map[headers[j]] = row[j].toString();
      }
      Batch batch = Batch.fromMap(map);
      return batch.batchNo == batchNo;
    });
    
    await batchFile.writeAsString(ListToCsvConverter().convert(rows));
    
    // Delete associated log entries
    await _deleteLogsForBatch(batchNo);
  }

  Future<void> _deleteLogsForBatch(String batchNo) async {
    File file = File('${_dir.path}/$logFile');
    String content = await file.readAsString();
    List<List<dynamic>> rows = CsvToListConverter().convert(content);
    List<String> headers = rows[0].cast<String>();
    
    int batchIndex = headers.indexOf('Batch No');
    if (batchIndex == -1) return;
    
    rows.removeWhere((row) {
      if (row == rows[0]) return false; // Don't remove headers
      return row[batchIndex].toString() == batchNo;
    });
    
    await file.writeAsString(ListToCsvConverter().convert(rows));
  }

  Future<File> exportPLUsToCsv() async {
    List<PLU> plus = await loadPLUs();
    
    List<List<dynamic>> csvData = [];
    csvData.add(['PLU Export - Generated: ${DateTime.now()}']);
    csvData.add([]);
    
    if (plus.isNotEmpty) {
      // Add headers
      csvData.add([
        'PLU Number',
        'PLU Code', 
        'PLU Name',
        'Tare (kg)',
        'Min Limit (kg)',
        'Max Limit (kg)',
        'Info Fields'
      ]);
      
      // Add PLU data
      for (PLU plu in plus) {
        String infoFields = plu.info.entries
            .where((entry) => entry.value.isNotEmpty)
            .map((entry) => '${entry.key}: ${entry.value}')
            .join('; ');
            
        csvData.add([
          plu.pluNo,
          plu.pluCode,
          plu.pluName,
          plu.tare.toStringAsFixed(3),
          plu.min.toStringAsFixed(3),
          plu.max.toStringAsFixed(3),
          infoFields,
        ]);
      }
    }
    
    String csvString = const ListToCsvConverter().convert(csvData);
    File exportFile = File('${_dir.path}/plu_export_${DateTime.now().millisecondsSinceEpoch}.csv');
    await exportFile.writeAsString(csvString);
    
    return exportFile;
  }

  Future<void> sharePLUsCsv() async {
    try {
      await downloadPLUsCsv();
    } catch (e) {
      throw Exception('Failed to share PLU data: $e');
    }
  }

  // Download PLUs CSV to Downloads folder
  Future<void> downloadPLUsCsv() async {
    try {
      File csvFile = await exportPLUsToCsv();
      
      // Try to get Downloads directory
      Directory? downloadsDir;
      if (Platform.isAndroid) {
        downloadsDir = Directory('/storage/emulated/0/Download');
        if (!await downloadsDir.exists()) {
          // Fallback to external storage
          var externalDir = await getExternalStorageDirectory();
          downloadsDir = Directory('${externalDir?.path}/Download');
        }
      } else if (Platform.isWindows) {
        String userProfile = Platform.environment['USERPROFILE'] ?? '';
        downloadsDir = Directory('$userProfile\\Downloads');
      } else {
        // Fallback to app documents directory
        downloadsDir = _dir;
      }
      
      if (!await downloadsDir.exists()) {
        await downloadsDir.create(recursive: true);
      }
      
      String fileName = 'plu_export_${DateTime.now().millisecondsSinceEpoch}.csv';
      File downloadFile = File('${downloadsDir.path}/$fileName');
      await downloadFile.writeAsString(await csvFile.readAsString());
      
      // Clean up temporary file
      await csvFile.delete();
      
    } catch (e) {
      throw Exception('Failed to download PLU data: $e');
    }
  }

  Future<void> logWeight(LogEntry entry) async {
    File file = File('${_dir.path}/$logFile');
    String content = await file.readAsString();
    List<List<dynamic>> rows = CsvToListConverter().convert(content);
    
    // Get headers from first row to ensure correct order
    List<String> headers = rows[0].cast<String>();
    Map<String, String> entryMap = entry.toMap();
    
    // Build values list in the same order as headers
    List<dynamic> values = headers.map((header) => entryMap[header] ?? '').toList();
    
    rows.add(values);
    await file.writeAsString(ListToCsvConverter().convert(rows));
  }

  Future<List<Batch>> loadBatches() async {
    File file = File('${_dir.path}/$batchFile');
    String content = await file.readAsString();
    List<List<dynamic>> rows = CsvToListConverter().convert(content);
    List<String> headers = rows[0].cast<String>();
    return rows.skip(1).map((row) {
      Map<String, String> map = {};
      for (int i = 0; i < headers.length; i++) {
        map[headers[i]] = row[i].toString();
      }
      return Batch.fromMap(map);
    }).toList();
  }

  // loadLogFile
  Future<List<Map<String, String>>> loadLogFile() async {
    File file = File('${_dir.path}/$logFile');
    String content = await file.readAsString();
    List<List<dynamic>> rows = CsvToListConverter().convert(content);
    List<String> headers = rows[0].cast<String>();
    return rows.skip(1).map((row) {
      Map<String, String> map = {};
      for (int i = 0; i < headers.length; i++) {
        map[headers[i]] = row[i].toString();
      }
      return map;
    }).toList();
  }

  Future<void> saveBatch(Batch batch) async {
    File file = File('${_dir.path}/$batchFile');
    String content = await file.readAsString();
    List<List<dynamic>> rows = CsvToListConverter().convert(content);
    rows.add(batch.toMap().values.toList());
    await file.writeAsString(ListToCsvConverter().convert(rows));
  }

  // Load weight logs for a specific batch
  Future<List<LogEntry>> loadLogsForBatch(String batchNo) async {
    File file = File('${_dir.path}/$logFile');
    String content = await file.readAsString();
    List<List<dynamic>> rows = CsvToListConverter().convert(content);
    List<String> headers = rows[0].cast<String>();
    
    return rows.skip(1).where((row) {
      // Find the batchNo column index - check both 'Batch No' and 'batchNo'
      int batchIndex = headers.indexOf('Batch No');
      if (batchIndex == -1) {
        batchIndex = headers.indexOf('batchNo');
      }
      return batchIndex != -1 && row[batchIndex].toString() == batchNo;
    }).map((row) {
      Map<String, String> map = {};
      for (int i = 0; i < headers.length; i++) {
        map[headers[i]] = row[i].toString();
      }
      return LogEntry.fromMap(map);
    }).toList();
  }

  // Load all logs from log file
  Future<List<LogEntry>> loadLogs() async {
    try {
      final logData = await loadLogFile();
      return logData.map((row) => LogEntry.fromMap(row)).toList();
    } catch (e) {
      print('Error loading logs: $e');
      return [];
    }
  }

  // Get count of logs for a specific batch
  Future<int> getLogCountForBatch(String batchNo) async {
    List<LogEntry> logs = await loadLogsForBatch(batchNo);
    return logs.length;
  }

  // Diagnostic method to verify log file structure
  Future<Map<String, dynamic>> diagnoseLogs() async {
    try {
      File file = File('${_dir.path}/$logFile');
      if (!await file.exists()) {
        return {'error': 'Log file does not exist'};
      }
      
      String content = await file.readAsString();
      List<List<dynamic>> rows = CsvToListConverter().convert(content);
      
      if (rows.isEmpty) {
        return {'error': 'Log file is empty'};
      }
      
      List<String> headers = rows[0].cast<String>();
      int totalLogs = rows.length - 1;
      
      // Group logs by batch
      Map<String, int> batchCounts = {};
      for (int i = 1; i < rows.length; i++) {
        if (i >= rows.length) continue;
        var row = rows[i];
        
        int batchIndex = headers.indexOf('Batch No');
        if (batchIndex == -1) {
          batchIndex = headers.indexOf('batchNo');
        }
        
        if (batchIndex != -1 && batchIndex < row.length) {
          String batchNo = row[batchIndex].toString();
          batchCounts[batchNo] = (batchCounts[batchNo] ?? 0) + 1;
        }
      }
      
      return {
        'headers': headers,
        'totalLogs': totalLogs,
        'batchCounts': batchCounts,
        'filePath': file.path,
      };
    } catch (e) {
      return {'error': 'Exception: $e'};
    }
  }

  // Export batch data as CSV with improved format
  Future<File> exportBatchToCsv(String batchNo) async {
    // Get batch info
    List<Batch> batches = await loadBatches();
    Batch? batch = batches.cast<Batch?>().firstWhere((b) => b?.batchNo == batchNo, orElse: () => null);
    
    // Get weight logs for this batch
    List<LogEntry> logs = await loadLogsForBatch(batchNo);
    
    // Create CSV content
    List<List<dynamic>> csvData = [];
    
    // Add main header
    csvData.add(['BATCH EXPORT REPORT']);
    csvData.add(['Generated on: ${DateTime.now().toString()}']);
    csvData.add(['']);
    
    // Add batch information section
    csvData.add(['BATCH INFORMATION']);
    csvData.add(['Field', 'Value']);
    csvData.add(['Batch Number', batch?.batchNo ?? '']);
    csvData.add(['Batch Title', batch?.batchTitle ?? '']);
    csvData.add(['Product Number', batch?.productNo ?? '']);
    csvData.add(['Product Code', batch?.productCode ?? '']);
    csvData.add(['Product Name', batch?.productName ?? '']);
    csvData.add(['Detail', batch?.detail ?? '']);
    csvData.add(['Price', batch?.price ?? '']);
    csvData.add(['Description', batch?.description ?? '']);
    csvData.add(['Size', batch?.size ?? '']);
    csvData.add(['Created Date', batch?.timestamp ?? '']);
    csvData.add(['Total Weight Records', logs.length.toString()]);
    csvData.add(['']);
    
    // Add custom fields if any
    if (batch != null && batch.customFields.isNotEmpty) {
      csvData.add(['CUSTOM FIELDS']);
      csvData.add(['Field', 'Value']);
      batch.customFields.forEach((key, value) {
        if (value.isNotEmpty) {
          csvData.add([key, value]);
        }
      });
      csvData.add(['']);
    }
    
    // Add weight logs section
    if (logs.isNotEmpty) {
      csvData.add(['WEIGHT RECORDS']);
      csvData.add([
        'Record #',
        'Timestamp',
        'PLU Code',
        'PLU Name',
        'PLU Number',
        'Tare (kg)',
        'Gross Weight (kg)',
        'Net Weight (kg)',
        'Min Limit (kg)',
        'Max Limit (kg)',
        'Status',
        'Product Name',
        'Price',
        'Batch-PLU Association',
        'PLU Range Info',
        'Custom Info'
      ]);
      
      // Add weight log data
      for (LogEntry log in logs) {
        String status = 'In Range';
        if (log.netWeight < log.minLimit) status = 'Below Minimum';
        if (log.netWeight > log.maxLimit) status = 'Above Maximum';
        
        String customInfo = log.customFields.entries
            .where((entry) => entry.value.isNotEmpty)
            .map((entry) => '${entry.key}: ${entry.value}')
            .join('; ');
        
        String pluAssociation = 'Batch ${log.batchNo} uses PLU ${log.pluCode} (${log.pluName})';
        String pluRangeInfo = 'Range: ${log.minLimit.toStringAsFixed(2)}-${log.maxLimit.toStringAsFixed(2)}kg, Tare: ${log.tare.toStringAsFixed(3)}kg';
        
        csvData.add([
          log.recordNumber.toString(),
          log.timestamp,
          log.pluCode,
          log.pluName,
          log.pluNo,
          log.tare.toStringAsFixed(3),
          log.grossWeight.toStringAsFixed(3),
          log.netWeight.toStringAsFixed(3),
          log.minLimit.toStringAsFixed(3),
          log.maxLimit.toStringAsFixed(3),
          status,
          log.productName,
          log.price,
          pluAssociation,
          pluRangeInfo,
          customInfo,
        ]);
      }
      
      // Add summary statistics
      if (logs.isNotEmpty) {
        csvData.add(['']);
        csvData.add(['SUMMARY STATISTICS']);
        csvData.add(['Field', 'Value']);
        
        double totalNetWeight = logs.fold(0.0, (sum, log) => sum + log.netWeight);
        double avgNetWeight = totalNetWeight / logs.length;
        double minNetWeight = logs.map((log) => log.netWeight).reduce((a, b) => a < b ? a : b);
        double maxNetWeight = logs.map((log) => log.netWeight).reduce((a, b) => a > b ? a : b);
        int inRangeCount = logs.where((log) => log.netWeight >= log.minLimit && log.netWeight <= log.maxLimit).length;
        
        // PLU usage statistics
        Map<String, int> pluUsage = {};
        for (LogEntry log in logs) {
          String pluKey = '${log.pluCode} - ${log.pluName}';
          pluUsage[pluKey] = (pluUsage[pluKey] ?? 0) + 1;
        }
        
        csvData.add(['Total Records', logs.length.toString()]);
        csvData.add(['Records In Range', inRangeCount.toString()]);
        csvData.add(['Records Out of Range', (logs.length - inRangeCount).toString()]);
        csvData.add(['Total Net Weight (kg)', totalNetWeight.toStringAsFixed(3)]);
        csvData.add(['Average Net Weight (kg)', avgNetWeight.toStringAsFixed(3)]);
        csvData.add(['Minimum Net Weight (kg)', minNetWeight.toStringAsFixed(3)]);
        csvData.add(['Maximum Net Weight (kg)', maxNetWeight.toStringAsFixed(3)]);
        csvData.add(['']);
        csvData.add(['PLU USAGE IN THIS BATCH']);
        csvData.add(['PLU', 'Records Count']);
        pluUsage.forEach((plu, count) {
          csvData.add([plu, count.toString()]);
        });
      }
    } else {
      csvData.add(['WEIGHT RECORDS']);
      csvData.add(['No weight records found for this batch']);
    }
    
    // Write to file
    String csvString = const ListToCsvConverter().convert(csvData);
    String fileName = 'batch_${batchNo}_${DateTime.now().millisecondsSinceEpoch}.csv';
    File exportFile = File('${_dir.path}/$fileName');
    await exportFile.writeAsString(csvString);
    
    return exportFile;
  }

  // Download batch CSV to Downloads folder
  Future<void> downloadBatchCsv(String batchNo) async {
    try {
      File csvFile = await exportBatchToCsv(batchNo);
      
      // Try to get Downloads directory
      Directory? downloadsDir;
      if (Platform.isAndroid) {
        downloadsDir = Directory('/storage/emulated/0/Download');
        if (!await downloadsDir.exists()) {
          // Fallback to external storage
          var externalDir = await getExternalStorageDirectory();
          downloadsDir = Directory('${externalDir?.path}/Download');
        }
      } else if (Platform.isWindows) {
        String userProfile = Platform.environment['USERPROFILE'] ?? '';
        downloadsDir = Directory('$userProfile\\Downloads');
      } else {
        // Fallback to app documents directory
        downloadsDir = _dir;
      }
      
      if (!await downloadsDir.exists()) {
        await downloadsDir.create(recursive: true);
      }
      
      String fileName = 'batch_${batchNo}_export_${DateTime.now().millisecondsSinceEpoch}.csv';
      File downloadFile = File('${downloadsDir.path}/$fileName');
      await downloadFile.writeAsString(await csvFile.readAsString());
      
      // Clean up temporary file
      await csvFile.delete();
      
    } catch (e) {
      throw Exception('Failed to download batch data: $e');
    }
  }

  // Export all batches as improved CSV
  Future<File> exportAllBatchesToCsv() async {
    List<Batch> batches = await loadBatches();
    
    // Create CSV content
    List<List<dynamic>> csvData = [];
    
    // Add main header
    csvData.add(['ALL BATCHES EXPORT REPORT']);
    csvData.add(['Generated on: ${DateTime.now().toString()}']);
    csvData.add(['Total Batches: ${batches.length}']);
    csvData.add(['']);
    
    // Add summary section
    csvData.add(['SUMMARY']);
    int totalLogs = 0;
    for (Batch batch in batches) {
      int count = await getLogCountForBatch(batch.batchNo);
      totalLogs += count;
    }
    csvData.add(['Total Weight Records Across All Batches', totalLogs.toString()]);
    csvData.add(['']);
    
    // Add detailed batch information
    csvData.add(['BATCH DETAILS']);
    csvData.add([
      'Batch Number',
      'Batch Title', 
      'Product Number',
      'Product Code',
      'Product Name',
      'Detail',
      'Price',
      'Description',
      'Size',
      'Created Date',
      'Weight Records Count',
      'Custom Field 1',
      'Custom Field 2',
      'Custom Field 3',
      'Custom Field 4',
      'Custom Field 5',
      'Custom Field 6',
      'Custom Field 7',
      'Custom Field 8',
      'Custom Field 9',
      'Custom Field 10',
    ]);
    
    // Add batch data
    for (Batch batch in batches) {
      int logCount = await getLogCountForBatch(batch.batchNo);
      
      csvData.add([
        batch.batchNo,
        batch.batchTitle,
        batch.productNo,
        batch.productCode,
        batch.productName,
        batch.detail,
        batch.price,
        batch.description,
        batch.size,
        batch.timestamp,
        logCount.toString(),
        batch.customFields['custom1'] ?? '',
        batch.customFields['custom2'] ?? '',
        batch.customFields['custom3'] ?? '',
        batch.customFields['custom4'] ?? '',
        batch.customFields['custom5'] ?? '',
        batch.customFields['custom6'] ?? '',
        batch.customFields['custom7'] ?? '',
        batch.customFields['custom8'] ?? '',
        batch.customFields['custom9'] ?? '',
        batch.customFields['custom10'] ?? '',
      ]);
    }
    
    // Add detailed weight records for each batch
    for (Batch batch in batches) {
      List<LogEntry> logs = await loadLogsForBatch(batch.batchNo);
      if (logs.isNotEmpty) {
        csvData.add(['']);
        csvData.add(['WEIGHT RECORDS FOR BATCH: ${batch.batchNo}']);
        csvData.add([
          'Record #',
          'Timestamp',
          'PLU Code',
          'PLU Name',
          'PLU Number', 
          'Net Weight (kg)',
          'Status',
          'Batch-PLU Association',
          'PLU Range',
          'Custom Info'
        ]);
        
        for (LogEntry log in logs) {
          String status = 'In Range';
          if (log.netWeight < log.minLimit) status = 'Below Minimum';
          if (log.netWeight > log.maxLimit) status = 'Above Maximum';
          
          String customInfo = log.customFields.entries
              .where((entry) => entry.value.isNotEmpty)
              .map((entry) => '${entry.key}: ${entry.value}')
              .join('; ');
          
          String pluAssociation = 'Batch ${log.batchNo} → PLU ${log.pluCode}';
          String pluRange = '${log.minLimit.toStringAsFixed(2)}-${log.maxLimit.toStringAsFixed(2)}kg';
          
          csvData.add([
            log.recordNumber.toString(),
            log.timestamp,
            log.pluCode,
            log.pluName,
            log.pluNo,
            log.netWeight.toStringAsFixed(3),
            status,
            pluAssociation,
            pluRange,
            customInfo,
          ]);
        }
      }
    }
    
    // Save to temporary file
    String csvContent = ListToCsvConverter().convert(csvData);
    String fileName = 'all_batches_detailed_${DateTime.now().millisecondsSinceEpoch}.csv';
    File csvFile = File('${_dir.path}/$fileName');
    await csvFile.writeAsString(csvContent);
    
    return csvFile;
  }

  // Download all batches CSV to Downloads folder
  Future<void> downloadAllBatchesCsv() async {
    try {
      File csvFile = await exportAllBatchesToCsv();
      
      // Try to get Downloads directory
      Directory? downloadsDir;
      if (Platform.isAndroid) {
        downloadsDir = Directory('/storage/emulated/0/Download');
        if (!await downloadsDir.exists()) {
          // Fallback to external storage
          var externalDir = await getExternalStorageDirectory();
          downloadsDir = Directory('${externalDir?.path}/Download');
        }
      } else if (Platform.isWindows) {
        String userProfile = Platform.environment['USERPROFILE'] ?? '';
        downloadsDir = Directory('$userProfile\\Downloads');
      } else {
        // Fallback to app documents directory
        downloadsDir = _dir;
      }
      
      if (!await downloadsDir.exists()) {
        await downloadsDir.create(recursive: true);
      }
      
      String fileName = 'all_batches_export_${DateTime.now().millisecondsSinceEpoch}.csv';
      File downloadFile = File('${downloadsDir.path}/$fileName');
      await downloadFile.writeAsString(await csvFile.readAsString());
      
      // Clean up temporary file
      await csvFile.delete();
      
    } catch (e) {
      throw Exception('Failed to download all batches data: $e');
    }
  }

  Future<void> _migrateBatchFile() async {
    try {
      File file = File('${_dir.path}/$batchFile');
      if (!await file.exists()) return;
      
      String content = await file.readAsString();
      List<List<dynamic>> rows = CsvToListConverter().convert(content);
      if (rows.isEmpty) return;
      
      List<String> currentHeaders = rows[0].cast<String>();
      
      // Expected headers from a complete Batch object
      List<String> expectedHeaders = Batch(
        batchNo: '', 
        timestamp: '', 
        batchTitle: '', 
        productNo: '',
        productCode: '',
        productName: '', 
        detail: '',
        description: '',
        price: '',
        size: '',
        customFields: <String, String>{},
      ).toMap().keys.toList();
      
      // Check if migration is needed
      bool needsMigration = false;
      for (String header in expectedHeaders) {
        if (!currentHeaders.contains(header)) {
          needsMigration = true;
          break;
        }
      }
      
      if (!needsMigration) return;
      
      // Perform migration
      List<List<dynamic>> newRows = [];
      newRows.add(expectedHeaders); // New headers
      
      // Migrate existing data
      for (int i = 1; i < rows.length; i++) {
        List<dynamic> currentRow = rows[i];
        List<dynamic> newRow = [];
        
        for (String header in expectedHeaders) {
          int index = currentHeaders.indexOf(header);
          if (index != -1 && index < currentRow.length) {
            newRow.add(currentRow[index]);
          } else {
            newRow.add(''); // Default empty value for missing columns
          }
        }
        newRows.add(newRow);
      }
      
      // Write migrated data back to file
      await file.writeAsString(ListToCsvConverter().convert(newRows));
      
    } catch (e) {
      // If migration fails, continue with existing file
      // print('Batch file migration failed: $e');
    }
  }
}