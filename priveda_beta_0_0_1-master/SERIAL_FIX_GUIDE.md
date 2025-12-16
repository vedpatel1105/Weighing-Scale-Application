# Weight Scale Serial Communication Fix

## Problem Fixed
The app was unable to read live weight scale data from the serial port due to several issues:

1. **Incorrect dependency placement** - USB serial dependencies were in dev_dependencies
2. **Poor error handling** - No feedback when connections failed
3. **Limited device support** - Only supported one hardcoded VID/PID combination
4. **Weak data parsing** - Simple regex couldn't handle different weight formats
5. **No connection status** - Users couldn't see if scale was connected
6. **Missing permissions** - Android USB permissions were incomplete

## What Was Fixed

### 1. Dependencies Moved to Correct Section
- Moved `usb_serial`, `path_provider`, `csv`, `barcode`, `image`, and `shared_preferences` from `dev_dependencies` to `dependencies` in `pubspec.yaml`

### 2. Enhanced Serial Service (`lib/services/serial_service.dart`)
- **Multiple VID/PID support**: Added common USB-to-serial converter VID/PID combinations:
  - FTDI FT232 (0x0403, 0x6001)
  - FTDI FT231X (0x0403, 0x6015)
  - CH340 (0x1A86, 0x7523)
  - CP2102 (0x10C4, 0xEA60)
  - PL2303 (0x067B, 0x2303)
- **Automatic baud rate detection**: Tries common rates (9600, 19200, 38400, 57600, 115200)
- **Robust data parsing**: Multiple regex patterns to handle different weight formats
- **Connection monitoring**: Heartbeat mechanism to detect disconnections
- **Auto-reconnection**: Automatically attempts to reconnect when connection is lost
- **Better error handling**: Comprehensive error reporting and recovery

### 3. Updated Main Screen (`lib/screens/main_screen.dart`)
- **Connection status display**: Shows real-time connection status
- **Visual indicators**: Color-coded connection status (green = connected, red = disconnected)
- **Reconnect button**: Manual reconnection option
- **Real-time status updates**: Shows connection messages

### 4. Debug Screen (`lib/screens/debug_screen.dart`)
- **Device discovery**: Lists all USB devices with VID/PID information
- **Device testing**: Test individual devices to identify your scale
- **Raw data monitoring**: Shows unprocessed data from scale
- **Connection diagnostics**: Real-time status messages

### 5. Android Permissions (`android/app/src/main/AndroidManifest.xml`)
- **Enhanced USB permissions**: Added USB device attach/detach intent filters
- **USB host support**: Proper USB host feature declaration

## How to Use

### 1. First Time Setup
1. Connect your weight scale to the Android device via USB
2. Open the app and navigate to the **Debug** screen
3. Tap "Scan Devices" to see all connected USB devices
4. Identify your scale by its VID/PID values
5. Tap "Test" next to your scale device to see raw data

### 2. If Your Scale Uses Different VID/PID
If your scale doesn't appear in the supported devices list:
1. Note the VID/PID from the Debug screen
2. Add your scale's VID/PID to the `scaleDevices` list in `serial_service.dart`:
```dart
{'vid': 0xYOUR_VID, 'pid': 0xYOUR_PID}, // Your scale model
```

### 3. Understanding Weight Data Formats
The enhanced parser supports multiple formats:
- Simple decimals: `123.45`
- Prefixed formats: `ST, 123.45`
- Labeled formats: `WT: 123.45`
- Integer weights: `1234`

### 4. Troubleshooting Connection Issues
1. **Check USB connection**: Ensure cable is properly connected
2. **Review Debug screen**: Look for error messages and device detection
3. **Try reconnection**: Use the "Reconnect" button on main screen
4. **Check permissions**: Android may prompt for USB device permissions
5. **Verify scale compatibility**: Some scales may use proprietary protocols

### 5. Connection Status Indicators
- **Green status box**: Scale is connected and communicating
- **Red status box**: Scale is disconnected or not responding
- **Status messages**: Show detailed connection information

## Common Weight Scale Protocols

The app now supports common weight scale data formats:
- **Toledo format**: `ST,+000123.45kg\r\n`
- **Mettler format**: `S S +00123.45 kg\r\n`
- **Generic format**: `+123.45\r\n`
- **Simple format**: `123.45`

## Testing Your Scale

### Method 1: Use Debug Screen
1. Open Debug screen
2. Find your scale in device list
3. Tap "Test" to monitor raw data for 5 seconds
4. Check if weight data appears in status messages

### Method 2: Manual Testing
1. Connect scale and open main screen
2. Watch connection status box
3. Place weight on scale
4. Check if "Live Weight" updates

## Performance Improvements

### Data Processing
- **Buffered reading**: Handles partial data packets
- **Multiple parsing patterns**: Increases compatibility
- **Error recovery**: Continues operation despite occasional bad data

### Connection Management
- **Heartbeat monitoring**: Detects silent disconnections
- **Automatic reconnection**: Reduces manual intervention
- **Resource cleanup**: Proper disposal of connections

## Next Steps

1. **Test with your specific scale**: Use the Debug screen to verify compatibility
2. **Adjust parsing if needed**: Modify `_parseWeightData()` for custom formats
3. **Configure auto-logging**: Enable automatic weight logging when stable
4. **Monitor performance**: Check connection stability over extended use

## Common Issues and Solutions

### Issue: Scale not detected
**Solution**: Check VID/PID in Debug screen and add to supported devices list

### Issue: Getting partial or corrupted data
**Solution**: The new buffered reading should handle this automatically

### Issue: Connection drops frequently
**Solution**: Check USB cable quality and ensure stable power supply

### Issue: Weight parsing fails
**Solution**: Monitor raw data in Debug screen and adjust parsing patterns

The enhanced serial communication system should now successfully read weight data from most USB-connected weight scales. The Debug screen provides comprehensive tools for troubleshooting and device identification.
