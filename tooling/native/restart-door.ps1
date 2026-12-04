# The restart door that does not park the board. An immediate `shutdown -r now` sent over ssh has now taken userspace down
# without the kernel ever seeing a restart: at 2026-12-05 04:14 the console kept counting kernel uptime, the audio worker kept
# its counters, and 31,615 captured lines held no `Userspace teardown`, no `reboot: pid 1`, no `armed for the` and no
# `reboot_kernel`. A board alive without userspace answers to nothing - no ssh, no adb, no fastboot, and the console monitor
# is deaf in exactly this state - so the hand-free way out has to be a restart that reaches the kernel.
# The shape that does: launchd runs a timed /sbin/shutdown -r +1 as its own job, so the requester is not inside the session the
# teardown kills. cold-boot-round.ps1's -Mode detached is the same arrangement; this is the door the other rounds call.
function New-RestartCommand {
  param([string]$Tag = 'door', [int]$DelayMin = 1)
  $leaf = ((($Tag -replace '[^A-Za-z0-9._-]', '-') -replace '^-+', '') -replace '\s+', '-')
  if (-not $leaf) { $leaf = 'door' }
  return ('sync; launchctl submit -l com.unixnu.restart.' + $leaf + ' -- /sbin/shutdown -r +' + [Math]::Max(1, $DelayMin) + ' round-' + $leaf)
}
# -Send is how the caller puts the command on the wire (its own ssh wrapper, usually), which keeps this file free of keys,
# addresses and ports and lets the host test grade the command without a tablet.
function Ask-Restart {
  param([string]$Tag = 'door', [int]$DelayMin = 1, [scriptblock]$Send)
  $cmd = New-RestartCommand -Tag $Tag -DelayMin $DelayMin
  if (-not $Send) { return $cmd }
  return (& $Send $cmd)
}
