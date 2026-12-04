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
$script:UpMarkerAsk = 'printf "PO%s\n" NG'
$script:UpPattern = '(?m)^PONG\s*$'

# Pure, so a test can grade it: what the board answered, and whether it is answering.
function Test-UpRead([string]$text) { return ($text -match $script:UpPattern) }
