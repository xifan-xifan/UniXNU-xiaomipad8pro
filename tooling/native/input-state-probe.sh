#!/bin/sh
# Read-only input-path state: HID services present, panel touch device alive, pointer activity.
echo "== hid services =="
ioreg -l -w0 | grep -oE '"(IOHIDInterface|AppleUserHIDEventService|IOHIDEventService|IOHIDPointerEventService|IOHIDDevice|HIDPointing)"' | sort | uniq -c
echo "== piano touch nodes =="
ioreg -l -w0 | grep -iE 'PianoTouch|hidtouchscreen|hidpointingdevice' | cut -c1-180 | head -12
echo "== kexts =="
kextstat 2>/dev/null | grep -i piano | cut -c1-150
echo "== recent input logs =="
log show --style compact --last 6m --predicate 'eventMessage CONTAINS "PianoTouch" OR eventMessage CONTAINS "digitizer" OR eventMessage CONTAINS "IOHID"' 2>/dev/null | tail -14
echo "== windowserver state =="
ps -axo pid=,pcpu=,stat=,comm= | grep -Ei "WindowServer|Finder|Dock.app" | grep -v grep
