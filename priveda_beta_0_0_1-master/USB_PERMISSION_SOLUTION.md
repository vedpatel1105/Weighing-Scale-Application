# USB Permission Issues - SOLUTION GUIDE

## Problem Identified ✅
**Root Cause**: USB permission denied by Android system
**Error**: `SecurityException: User has not given permission to access device`

## How Android USB Permissions Work

When your app tries to access a USB device for the first time, Android shows a permission dialog asking:
```
"Allow [App Name] to access the USB device?"
[ ] Use by default for this USB device
[Cancel] [OK]
```

**You must tap [OK]** to grant permission!

## Step-by-Step Solution

### Step 1: Connect Your Printer
1. Connect printer to USB-C port (directly or via hub)
2. Wait for Android to detect the device

### Step 2: Open Printer Management
1. Open your app
2. Go to Printer Management screen
3. Tap "Scan" button

### Step 3: Try to Connect
1. When a printer device appears, tap to connect
2. **Android will show USB permission dialog**
3. **Important**: Tap "OK" to allow access
4. Check "Use by default" to avoid future prompts

### Step 4: If No Dialog Appears
If you don't see the permission dialog:

1. **Check notification panel** - permission request might be there
2. **Restart the app** and try again
3. **Unplug and reconnect** the USB device
4. **Try connecting directly** (bypass USB hub)

## Common Issues & Solutions

### Issue 1: "Permission denied" error
**Solution**: 
- Look for Android permission dialog
- Tap "OK" when it appears
- If no dialog, restart app and try again

### Issue 2: "Device not found"
**Solution**:
- Use "Debug" button to see all devices
- Check if your device appears in debug list
- If yes, try connecting to it

### Issue 3: Dialog doesn't appear
**Solution**:
- Check Android notification panel
- Restart app
- Reconnect USB device
- Try different USB cable/port

### Issue 4: Multiple devices on hub
**Solution**:
- Connect devices one at a time
- Grant permission for each device
- Use "Debug" to identify which is which

## What to Expect

### First Time Connection:
1. Tap connect → Permission dialog appears
2. Tap "OK" → Permission granted
3. Connection proceeds → Success!

### Subsequent Connections:
- If you checked "Use by default": Auto-connects
- If not: Permission dialog appears again

## Troubleshooting Commands

### If Permission Dialog Doesn't Show:
1. **Restart app completely**
2. **Unplug all USB devices**
3. **Reconnect printer only**
4. **Try connecting again**

### If Still Issues:
1. Go to Android Settings → Apps → [Your App] → Permissions
2. Check if USB permission is listed and enabled
3. Clear app cache if needed
4. Restart device

## Expected Behavior After Fix

### ✅ Working Flow:
```
1. Connect printer → Device detected
2. Tap "Scan" → Printer found
3. Tap "Connect" → Permission dialog
4. Tap "OK" → Connected successfully
5. Ready to print!
```

## Testing Steps

1. **Disconnect all USB devices**
2. **Connect only your printer**
3. **Open app → Printer Management**
4. **Tap "Scan"** 
5. **Tap "Connect" on found device**
6. **WATCH FOR PERMISSION DIALOG**
7. **TAP "OK" IN DIALOG**
8. **Verify connection success**

The permission dialog is the key - make sure to grant it when prompted!
