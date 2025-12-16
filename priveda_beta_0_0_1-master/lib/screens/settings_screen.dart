import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/batch.dart';
import '../services/serial_service.dart';

class SettingsScreen extends StatefulWidget {
  final SharedPreferences prefs;
  final Batch currentBatch;
  final SerialService? serialService;

  const SettingsScreen({
    required this.prefs, 
    required this.currentBatch, 
    this.serialService,
    Key? key
  }) : super(key: key);

  @override
  _SettingsScreenState createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with SingleTickerProviderStateMixin {
  final _controllers = <String, TextEditingController>{};
  late TabController _tabController;
  
  // Settings
  bool autoLogEnabled = false;
  bool logOnlyStable = true;
  String batchFormat = 'Manual Increment - Alphanumeric';
  int selectedBaudRate = 9600;
  double stabilityDelay = 2.0;
  double latency = 1.0;
  double ignoreWeightBelow = 0.1;
  String selectedLanguage = 'English';
  String weightUnit = 'kg';

  // Available options
  final List<int> baudRates = [9600, 19200, 38400, 57600, 115200];
  final List<String> batchFormats = [
    'Manual Increment - Alphanumeric',
    'Manual Increment - Numeric', 
    'Auto Increment - Alphanumeric',
    'Auto Increment - Numeric'
  ];
  final List<String> languages = ['English', 'Hindi', 'Gujarati'];
  final List<String> weightUnits = ['gm', 'kg'];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    
    autoLogEnabled = widget.prefs.getBool('auto_log') ?? false;
    logOnlyStable = widget.prefs.getBool('log_only_stable') ?? true;
    batchFormat = widget.prefs.getString('batch_format') ?? 'Manual Increment - Alphanumeric';
    selectedBaudRate = widget.prefs.getInt('baud_rate') ?? 9600;
    stabilityDelay = widget.prefs.getDouble('stability_delay') ?? 2.0;
    latency = widget.prefs.getDouble('latency') ?? 1.0;
    ignoreWeightBelow = widget.prefs.getDouble('ignore_weight_below') ?? 0.1;
    selectedLanguage = widget.prefs.getString('selected_language') ?? 'English';
    weightUnit = widget.prefs.getString('weight_unit') ?? 'kg';
    
    // Initialize controllers for other fields
    ['COM Port'].forEach((field) {
      _controllers[field] = TextEditingController(
        text: widget.prefs.getString(field.toLowerCase().replaceAll(' ', '_')) ?? ''
      );
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _controllers.values.forEach((c) => c.dispose());
    super.dispose();
  }

  Widget _buildGeneralSettingsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader('Logging Behavior', Icons.edit_note),
          const SizedBox(height: 16),
          
          _buildSwitchTile(
            title: 'Enable Auto Logging',
            subtitle: 'Automatically log weights when stable',
            value: autoLogEnabled,
            icon: Icons.auto_mode,
            onChanged: (value) => setState(() => autoLogEnabled = value),
          ),
          
          _buildSwitchTile(
            title: 'Log Only When Stable',
            subtitle: 'Wait for weight to stabilize before logging',
            value: logOnlyStable,
            icon: Icons.balance,
            onChanged: (value) => setState(() => logOnlyStable = value),
          ),
          
          const SizedBox(height: 24),
          _buildSectionHeader('Weight Display', Icons.monitor_weight),
          const SizedBox(height: 16),
          
          _buildDropdownField(
            title: 'Weight Unit',
            subtitle: 'Choose display unit for weights',
            value: weightUnit,
            items: weightUnits.map((unit) => DropdownMenuItem(
              value: unit,
              child: Text(unit),
            )).toList(),
            icon: Icons.straighten,
            onChanged: (value) => setState(() => weightUnit = value!),
          ),
          
          const SizedBox(height: 24),
          _buildSectionHeader('Weight Thresholds', Icons.scale),
          const SizedBox(height: 16),
          
          _buildNumberField(
            title: 'Stability Delay',
            subtitle: 'Seconds to wait for weight stability',
            value: stabilityDelay,
            suffix: 'seconds',
            icon: Icons.timer,
            onChanged: (value) => setState(() => stabilityDelay = value),
          ),
          
          const SizedBox(height: 16),
          
          _buildNumberField(
            title: 'Latency',
            subtitle: 'Delay between readings',
            value: latency,
            suffix: 'seconds',
            icon: Icons.schedule,
            onChanged: (value) => setState(() => latency = value),
          ),
          
          const SizedBox(height: 16),
          
          _buildNumberField(
            title: 'Ignore Weights Below',
            subtitle: 'Don\'t log weights below this value',
            value: ignoreWeightBelow,
            suffix: 'kg',
            icon: Icons.remove_circle_outline,
            onChanged: (value) => setState(() => ignoreWeightBelow = value),
          ),
        ],
      ),
    );
  }

  Widget _buildConnectionTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader('Serial Connection', Icons.usb),
          const SizedBox(height: 16),
          
          _buildTextField(
            controller: _controllers['COM Port']!,
            label: 'COM Port',
            hint: 'e.g., COM3, /dev/ttyUSB0',
            icon: Icons.settings_input_hdmi,
          ),
          
          const SizedBox(height: 16),
          
          _buildDropdownField(
            title: 'Baud Rate',
            subtitle: 'Serial communication speed',
            value: selectedBaudRate,
            items: baudRates.map((rate) => DropdownMenuItem(
              value: rate,
              child: Text('$rate bps'),
            )).toList(),
            icon: Icons.speed,
            onChanged: (value) {
              if (value != null) {
                setState(() => selectedBaudRate = value);
                widget.serialService?.setBaudRate(value);
              }
            },
          ),
          
          const SizedBox(height: 24),
          
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.blue.shade200),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Icon(Icons.info, color: Colors.blue.shade600),
                    const SizedBox(width: 8),
                    Text(
                      'Connection Tips',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.blue.shade800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '• Most scales work with 9600 bps\n'
                  '• Try 19200 or 38400 if 9600 doesn\'t work\n'
                  '• Check Debug screen for connection status\n'
                  '• Grant USB permissions when prompted',
                  style: TextStyle(color: Colors.blue.shade700),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBatchSettingsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader('Batch Configuration', Icons.inventory),
          const SizedBox(height: 16),
          
          _buildDropdownField(
            title: 'Batch Number Format',
            subtitle: 'How batch numbers should increment',
            value: batchFormat,
            items: batchFormats.map((format) => DropdownMenuItem(
              value: format,
              child: Text(format),
            )).toList(),
            icon: Icons.format_list_numbered,
            onChanged: (value) {
              if (value != null) {
                setState(() => batchFormat = value);
              }
            },
          ),
          
          const SizedBox(height: 24),
          
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.green.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.help_outline, color: Colors.green.shade600),
                    const SizedBox(width: 8),
                    Text(
                      'Batch Format Examples',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.green.shade800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _buildFormatExample('Manual Alphanumeric:', 'BATCH-A1 → BATCH-A2'),
                _buildFormatExample('Manual Numeric:', '001 → 002 → 003'),
                _buildFormatExample('Auto Alphanumeric:', 'A1 → A2 → A3 (automatic)'),
                _buildFormatExample('Auto Numeric:', '0001 → 0002 (automatic)'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormatExample(String title, String example) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: Colors.green.shade800,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            example,
            style: TextStyle(color: Colors.green.shade700),
          ),
        ],
      ),
    );
  }

  Widget _buildLanguageSettingsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Language Selection',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Colors.green[700],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Choose your preferred language for the app interface',
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey[600],
            ),
          ),
          const SizedBox(height: 24),
          
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey[300]!),
            ),
            child: Column(
              children: languages.map((language) {
                final isSelected = selectedLanguage == language;
                String subtitle;
                switch (language) {
                  case 'Hindi':
                    subtitle = 'हिंदी';
                    break;
                  case 'Gujarati':
                    subtitle = 'ગુજરાતી';
                    break;
                  default:
                    subtitle = 'English';
                }
                
                return Container(
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: languages.last != language ? Colors.grey[200]! : Colors.transparent,
                        width: 1,
                      ),
                    ),
                  ),
                  child: RadioListTile<String>(
                    title: Text(
                      language,
                      style: TextStyle(
                        fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                      ),
                    ),
                    subtitle: Text(
                      subtitle,
                      style: TextStyle(
                        color: Colors.grey[600],
                        fontSize: 12,
                      ),
                    ),
                    value: language,
                    groupValue: selectedLanguage,
                    activeColor: Colors.green[600],
                    onChanged: (value) {
                      setState(() {
                        selectedLanguage = value!;
                      });
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          
          const SizedBox(height: 24),
          
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.blue[50],
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.blue[200]!),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.info_outline, color: Colors.blue[700], size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'Language Support',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: Colors.blue[800],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '• The app interface will update based on your selected language\n'
                  '• All menus, buttons, and messages will be translated\n'
                  '• Data exports and reports will use the selected language\n'
                  '• Changes take effect immediately after saving',
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.blue[700],
                  ),
                ),
              ],
            ),
          ),
          
          const SizedBox(height: 24),
          
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.orange[50],
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.orange[200]!),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.construction, color: Colors.orange[700], size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'Coming Soon',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: Colors.orange[800],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Full localization for Hindi and Gujarati is currently in development. '
                  'You can select them now, and they will become available in future updates.',
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.orange[700],
                  ),
                ),
              ],
            ),
          ),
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

  Widget _buildSwitchTile({
    required String title,
    required String subtitle,
    required bool value,
    required IconData icon,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: SwitchListTile(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle, style: TextStyle(color: Colors.grey.shade600)),
        secondary: Icon(icon, color: Colors.blue.shade600),
        value: value,
        onChanged: onChanged,
        activeColor: Colors.blue.shade600,
      ),
    );
  }

  Widget _buildNumberField({
    required String title,
    required String subtitle,
    required double value,
    required String suffix,
    required IconData icon,
    required ValueChanged<double> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: Colors.blue.shade600),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(subtitle, style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(
            initialValue: value.toString(),
            keyboardType: TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              suffixText: suffix,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            onChanged: (text) {
              final newValue = double.tryParse(text);
              if (newValue != null) onChanged(newValue);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildDropdownField<T>({
    required String title,
    required String subtitle,
    required T value,
    required List<DropdownMenuItem<T>> items,
    required IconData icon,
    required ValueChanged<T?> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: Colors.blue.shade600),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(subtitle, style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<T>(
            value: value,
            items: items,
            onChanged: onChanged,
            decoration: InputDecoration(
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
  }) {
    return TextFormField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: Colors.blue.shade600),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        filled: true,
        fillColor: Colors.white,
      ),
    );
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: const Text('Settings'),
        backgroundColor: Colors.blue.shade600,
        foregroundColor: Colors.white,
        elevation: 0,
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          tabs: const [
            Tab(icon: Icon(Icons.tune), text: 'General'),
            Tab(icon: Icon(Icons.usb), text: 'Connection'),
            Tab(icon: Icon(Icons.inventory), text: 'Batch'),
            Tab(icon: Icon(Icons.language), text: 'Language'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildGeneralSettingsTab(),
          _buildConnectionTab(),
          _buildBatchSettingsTab(),
          _buildLanguageSettingsTab(),
        ],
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
        child: ElevatedButton(
          onPressed: _saveSettings,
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
              Text('Save Settings', style: TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      ),
    );
  }

  void _saveSettings() {
    widget.prefs.setBool('auto_log', autoLogEnabled);
    widget.prefs.setBool('log_only_stable', logOnlyStable);
    widget.prefs.setString('batch_format', batchFormat);
    widget.prefs.setInt('baud_rate', selectedBaudRate);
    widget.prefs.setDouble('stability_delay', stabilityDelay);
    widget.prefs.setDouble('latency', latency);
    widget.prefs.setDouble('ignore_weight_below', ignoreWeightBelow);
    widget.prefs.setString('selected_language', selectedLanguage);
    widget.prefs.setString('weight_unit', weightUnit);
    
    _controllers.forEach((key, ctrl) {
      widget.prefs.setString(key.toLowerCase().replaceAll(' ', '_'), ctrl.text);
    });
    
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(Icons.check_circle, color: Colors.white),
            SizedBox(width: 8),
            Text('Settings saved successfully!'),
          ],
        ),
        backgroundColor: Colors.green,
      ),
    );
  }
}