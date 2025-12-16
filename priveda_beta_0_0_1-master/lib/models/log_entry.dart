class LogEntry {
  final String timestamp;
  final int recordNumber;
  final String pluCode;
  final String pluName;
  final String pluNo;
  final double tare;
  final double grossWeight;
  final double netWeight;
  final double minLimit;
  final double maxLimit;
  final String batchNo;
  final String batchTitle;
  final String productName;
  final String price;
  final Map<String, String> customFields;

  LogEntry({
    required this.timestamp,
    required this.recordNumber,
    required this.pluCode,
    required this.pluName,
    required this.pluNo,
    required this.tare,
    required this.grossWeight,
    required this.netWeight,
    required this.minLimit,
    required this.maxLimit,
    required this.batchNo,
    required this.batchTitle,
    required this.productName,
    required this.price,
    required this.customFields
  });

  Map<String, String> toMap() {
    return {
      'Timestamp': timestamp,
      'Record #': recordNumber.toString(),
      'PLU Code': pluCode,
      'PLU Name': pluName,
      'PLU No': pluNo,
      'Tare': tare.toStringAsFixed(3),
      'Gross Weight': grossWeight.toStringAsFixed(3),
      'Net Weight': netWeight.toStringAsFixed(3),
      'Min Limit': minLimit.toStringAsFixed(3),
      'Max Limit': maxLimit.toStringAsFixed(3),
      'Batch No': batchNo,
      'Batch Title': batchTitle,
      'Product Name': productName,
      'Price': price,
      ...customFields.map((key, value) => MapEntry('Custom_$key', value)),
    };
  }

  factory LogEntry.fromMap(Map<String, String> map) {
    // Extract custom fields
    Map<String, String> customFields = {};
    map.forEach((key, value) {
      if (key.startsWith('Custom_')) {
        customFields[key.substring(7)] = value;
      }
    });

    return LogEntry(
      timestamp: map['Timestamp'] ?? '',
      recordNumber: int.tryParse(map['Record #'] ?? '0') ?? 0,
      pluCode: map['PLU Code'] ?? '',
      pluName: map['PLU Name'] ?? '',
      pluNo: map['PLU No'] ?? '',
      tare: double.tryParse(map['Tare'] ?? '0') ?? 0.0,
      grossWeight: double.tryParse(map['Gross Weight'] ?? '0') ?? 0.0,
      netWeight: double.tryParse(map['Net Weight'] ?? '0') ?? 0.0,
      minLimit: double.tryParse(map['Min Limit'] ?? '0') ?? 0.0,
      maxLimit: double.tryParse(map['Max Limit'] ?? '0') ?? 0.0,
      batchNo: map['Batch No'] ?? '',
      batchTitle: map['Batch Title'] ?? '',
      productName: map['Product Name'] ?? '',
      price: map['Price'] ?? '',
      customFields: customFields,
    );
  }
}