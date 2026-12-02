echo "== boottime: $(sysctl -n kern.boottime)"
echo "== hold: $(sysctl -n machdep.piano_gpu_hold 2>&1)"
echo "== gpu state: $(sysctl -n machdep.piano_gpu_state 2>&1 | head -2)"
echo "== processes:"; ps -axo pid,pcpu,etime,comm | egrep "WindowServer|loginwindow|Dock|sshd" | head -8
echo "== bundle:"; ls -l /Library/GPUBundles/NativeAdrenoMetal.bundle/Contents/MacOS/
echo "== plugin CDHash: $(codesign -dvvv /Library/GPUBundles/NativeAdrenoMetal.bundle/Contents/MacOS/NativeAdrenoMetal 2>&1 | sed -n s/^CDHash=//p)"
echo "== accelerator:"; ioreg -c AGXAccelerator -l 2>&1 | head -4
echo "== ws state: $(launchctl print system/com.apple.WindowServer 2>&1 | egrep "state|last exit|spawns" | head -5)"
echo "== reports:"; ls -lT /Library/Logs/DiagnosticReports 2>&1 | tail -10
echo "== panics:"; ls -l /Library/Logs/DiagnosticReports/ 2>&1 | egrep -i "panic|WindowServer" | tail -5
