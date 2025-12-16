class PLU {
  final String pluNo;
  final String pluCode;
  final String pluName;
  final double tare;
  final double min;
  final double max;
  final Map<String, String> info;

  PLU({
    required this.pluNo,
    required this.pluCode,
    required this.pluName,
    required this.tare,
    required this.min,
    required this.max,
    this.info = const {},
  });

  Map<String, String> toMap() {
    final map = {
      'PLU No': pluNo,
      'PLU Code': pluCode,
      'PLU Name': pluName,
      'Tare': tare.toString(),
      'Min': min.toString(),
      'Max': max.toString(),
    };
    info.forEach((key, value) => map[key] = value);
    return map;
  }

  factory PLU.fromMap(Map<String, String> map) {
    final info = Map<String, String>.from(map);
    info.removeWhere((key, _) => ['PLU No', 'PLU Code', 'PLU Name', 'Tare', 'Min', 'Max'].contains(key));
    return PLU(
      pluNo: map['PLU No'] ?? '',
      pluCode: map['PLU Code'] ?? '',
      pluName: map['PLU Name'] ?? '',
      tare: double.tryParse(map['Tare'] ?? '0') ?? 0,
      min: double.tryParse(map['Min'] ?? '0') ?? 0,
      max: double.tryParse(map['Max'] ?? '0') ?? 0,
      info: info,
    );
  }
}