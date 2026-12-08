# Asking a board whether it is answering has to survive PowerShell's own error text.
#
# `function Up { ((Board 'echo UP') -match 'UP') }` looks harmless and is not: when ssh fails, PowerShell writes an
# ErrorRecord, its display text quotes the line that failed, and that line contains the literal `echo UP`. `-match` is
# case-insensitive, so every failure prints the word it is being asked to look for, and a board that timed out for
# 30 seconds reads as "answering". The witness chains then run legs against nothing, which is how a table gets written
# about a board nobody can reach. Measured on this host, verbatim:
#
#   raw=[ssh : ssh: connect to host 192.168.31.98 port 2222: Connection timed out
#        At probe.ps1:3 char:8 + $r = ((ssh @SSH root@... 'echo UP' 2>&1) | Out-String) ...]   match=True
#
# So the marker is assembled by the board's own shell and never spelled out in the command we send, exactly like
# tooling/persist/maint-session.py's `__PIANO_DONE_<n>__` receipt.
#
#   $SSH = @('-n','-p',"$SshPort",'-i',$Key, ...); . (Join-Path $PSScriptRoot 'board-up.ps1')
#   function Up { (((ssh @SSH ('root@' + $Board) $script:UpMarkerAsk 2>&1) | Out-String) -match $script:UpPattern) }
# No quotes and no backslash, because Windows PowerShell 5.1 rebuilds a native command line itself: an ask carrying
# "PO%s\n" reaches the board as PO%sn, which prints PONGn, and every Up / Wait-Board built on this ask then reads a
# board that answered as a board that did not. It was measured on the unit on 2026-12-05 with ul113 already written and
# already booted: 48 tries in nine minutes, each one logged as 'the board said: PONGn'. printf without a format
# placeholder of its own and echo for the newline survive every quoting layer, and the marker is still assembled by the
# board: the word PONG never appears in what we send.
$script:UpMarkerAsk = 'printf PO%s NG; echo'
$script:UpPattern = '(?m)^PONG\s*$'

# Pure, so a test can grade it: what the board answered, and whether it is answering.
function Test-UpRead([string]$text) { return ($text -match $script:UpPattern) }

# The Wi-Fi address is a guess with a shelf life. It moves on every boot, and on 2026-12-08 this bench could not reach the
# unit's Wi-Fi client in either direction while the Mac on the same access point could (192.168.31.98: no ARP answer from
# this host, board-side ping of this host lost too), so a leg that trusts the literal default waits on an address that will
# never answer. The USB link-local address answers on every boot, so a guess that is not open on the ssh port is replaced by
# the live one. The probe is a bare TCP connect with its own deadline because Test-NetConnection takes tens of seconds here.
function Test-BoardPort([string]$addr, [int]$port) {
  if (-not $addr) { return $false }
  $c = New-Object Net.Sockets.TcpClient
  try { $c.ReceiveTimeout = 1500; return ($c.ConnectAsync($addr, $port).Wait(2000) -and $c.Connected) } catch { return $false } finally { $c.Close() }
}
function Get-LiveBoard([string]$guess, [int]$port = 2222) {
  if (Test-BoardPort $guess $port) { return $guess }
  $live = ((& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'board-address.ps1') -Address 2>&1 | ForEach-Object { "$_" }) | Where-Object { $_ -match '^\s*\d+\.\d+\.\d+\.\d+\s*$' } | Select-Object -First 1)
  if ($live) { return ([string]$live).Trim() }
  return $guess
}
