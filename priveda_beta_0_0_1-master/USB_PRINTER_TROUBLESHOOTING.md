# USB-C Printer Connection Troubleshooting Guide

## Problem: Printer Not Connecting via USB-C Port with Hub

### What's Been Fixed

1. **Enhanced USB Device Detection**:
   - Added comprehensive VID/PID list for major printer manufacturers
   - More permissive detection logic for USB hub scenarios
   - Better error reporting and device identification

2. **USB Hub Support**:
   - Improved detection for multiple devices on same hub
   - Automatic differentiation between weight scales and printers
   - Real-time device monitoring and status updates

3. **Android USB Permissions**:
   - Updated device filter to include more printer types
   - Added vendor-specific and class-based device filters
   - Enhanced permissions for USB host mode

### Testing Steps

#### Step 1: Use Debug Mode
1. Open **Printer Management** screen
2. Tap the **"Debug"** button (orange button next to Scan)
3. Check the status messages to see ALL USB devices detected
4. Look for your printer in the debug output

#### Step 2: Check Device Details
The debug output will show:
- Device name and manufacturer
- VID (Vendor ID) and PID (Product ID) in hex format
- Whether device can be used as serial port
- Any error messages during detection

#### Step 3: Verify USB Hub Setup
1. **Connect weight scale** to one USB port on hub
2. **Connect printer** to another USB port on hub
3. **Connect hub** to mobile device USB-C port
4. **Enable USB debugging** on Android device (if available)

#### Step 4: Try Different Connection Order
1. Connect hub to device first
2. Then connect weight scale
3. Then connect printer
4. Use Debug button to see all devices

### Common Issues and Solutions

#### Issue 1: "No devices found"
**Solution:**
- Check USB-C hub power - some hubs need external power
- Try connecting printer directly to device (bypass hub)
- Ensure Android USB debugging is enabled
- Check cable connections

#### Issue 2: "Device cannot be used as serial port"
**Solution:**
- Some printers use USB printer class instead of serial
- Try different printer model or brand
- Check if printer has serial/USB-B port option
- Consider USB-to-serial adapter

#### Issue 3: "Permission denied"
**Solution:**
- Restart app after connecting devices
- Clear app cache and restart
- Check Android USB permissions in system settings
- Try different USB-C cable

#### Issue 4: Device shows in debug but not in scan
**Solution:**
- Device might not match known printer patterns
- Check if device name contains "scale" or "weight" (will be filtered out)
- VID/PID might not be in known printer list

### Advanced Troubleshooting

#### Check Device VID/PID
If your printer appears in debug but not in scan results:

1. Note the VID/PID from debug output (e.g., VID:04b8 PID:0202)
2. Look up the manufacturer:
   - 04A9 = Canon
   - 03F0 = HP  
   - 04B8 = Epson
   - 04F9 = Brother
   - 0A5F = Zebra
   - etc.

#### Manual Device Addition
If your printer has an unknown VID/PID, it should still be detected as a "potential printer" in the enhanced logic.

### USB-C Hub Compatibility

#### Recommended Hub Features:
- **Powered hub** (with external power supply)
- **USB 3.0 or higher** support
- **Multiple ports** (minimum 2 for scale + printer)
- **Good quality cables** and connections

#### Known Working Setups:
- Weight scale + thermal printer on powered USB hub
- USB-C hub with individual device power indicators
- Hubs with per-port power switching

### Final Testing Protocol

1. **Install updated app** with enhanced USB detection
2. **Connect USB hub** to device
3. **Connect weight scale** to hub port 1
4. **Connect printer** to hub port 2
5. **Open Printer Management** screen
6. **Tap Debug button** - should show both devices
7. **Tap Scan button** - should find printer
8. **Try connecting** to printer
9. **Test print** functionality

### Expected Debug Output Example

```
DEBUG: Found 2 total USB devices:
DEBUG: Device 0: USB Scale | VID:1a86 | PID:7523 | Manufacturer:QinHeng Electronics
DEBUG: Device 0 can be used as serial port
DEBUG: Device 1: Thermal Printer | VID:04b8 | PID:0202 | Manufacturer:Epson
DEBUG: Device 1 can be used as serial port
```

### If Problems Persist

1. **Try different printer brand/model**
2. **Use direct USB connection** (no hub)
3. **Check printer manual** for USB/serial requirements
4. **Contact support** with debug output logs

The enhanced detection should now work with most USB-C hub setups. The Debug button will help identify exactly what devices are being detected and why a printer might not be recognized.
