class Batch {
  final String batchNo;
  final String timestamp;
  final String batchTitle;
  final String productNo;
  final String productCode;
  final String productName;
  final String detail;
  final String description;
  final String price;
  final String size;
  
  // Custom fields 1-10
  final Map<String, String> customFields;

  Batch({
    required this.batchNo,
    required this.timestamp,
    this.batchTitle = '',
    this.productNo = '',
    this.productCode = '',
    this.productName = '',
    this.detail = '',
    this.description = '',
    this.price = '',
    this.size = '',
    Map<String, String>? customFields,
  }) : customFields = customFields ?? {};

  Map<String, String> toMap() {
    final map = {
      'Batch No': batchNo,
      'Timestamp': timestamp,
      'Batch Title': batchTitle,
      'Product No': productNo,
      'Product Code': productCode,
      'Product Name': productName,
      'Detail': detail,
      'Description': description,
      'Price': price,
      'Size': size,
    };
    
    // Add custom fields
    customFields.forEach((key, value) => map[key] = value);
    return map;
  }

  factory Batch.fromMap(Map<String, String> map) {
    final customFields = Map<String, String>.from(map);
    // Remove standard fields from custom fields
    customFields.removeWhere((key, _) => [
      'Batch No', 'Timestamp', 'Batch Title', 'Product No', 'Product Code',
      'Product Name', 'Detail', 'Description', 'Price', 'Size'
    ].contains(key));
    
    return Batch(
      batchNo: map['Batch No'] ?? '',
      timestamp: map['Timestamp'] ?? '',
      batchTitle: map['Batch Title'] ?? '',
      productNo: map['Product No'] ?? '',
      productCode: map['Product Code'] ?? '',
      productName: map['Product Name'] ?? '',
      detail: map['Detail'] ?? '',
      description: map['Description'] ?? '',
      price: map['Price'] ?? '',
      size: map['Size'] ?? '',
      customFields: customFields,
    );
  }
}