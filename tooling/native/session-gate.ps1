# Is there an Aqua session on the unit right now, and should a leg that draws a web page run at all?
# A leg that opens a page measures nothing without one: with no console user launchd has no gui/<uid> domain, so
# `launchctl asuser 501 open -a Safari file:///...` answers RBSRequestErrorDomain Code=5 over OSLaunchdErrorDomain
# Code=125 "Domain does not support specified action", and a harness that asks CoreVideo for a display link is refused
# (-6661). Both look like the thing under test. Every page leg of the ul185 round of 2026-12-08 19:56-20:14 measured
# one of those two and graded the boot anyway: WindowServer had died at 19:56 and loginwindow had fallen back to the
# login panel. See the dated results file for 2026-12-08 about the copied-buffer scan.
# The read is one ssh call and carries no quotes, because a quoted remote command loses them on the way through
# PowerShell (docs/results-2026-12-08-the-console-backlog-answers-for-the-early-lines-and-our-own-power-handover-cancels-level-7s-join.md
# names the class of bug).
#
#   . (Join-Path $PSScriptRoot 'session-gate.ps1')
#   if (-not (Test-AquaSession { param($c) Board $c } { param($m) L $m })) { exit 6 }

function Get-AquaSession {
  param([Parameter(Mandatory = $true)][scriptblock]$Run)
  # A leg's own board helper hands back one joined string (Out-String), so the two answers can arrive inside a single
  # pipeline item, and a leg that joins with a space (fullscreen-leg Str) hands back "piano 1259": match tokens, or both
  # answers fail an anchored ^...$ and a good desktop reads as unreadable.
  $lines = @()
  foreach ($r in @(& $Run 'stat -f %Su /dev/console; pgrep -x Finder | head -1' 2>&1)) {
    foreach ($tok in (("$r") -split "[`r`n`t ]+")) { if ($tok) { $lines += $tok } }
  }
  $user = ''
  $finder = ''
  foreach ($ln in $lines) {
    if ($ln.Length -eq 0) { continue }
    if ($ln -match '^[0-9]+$') { if (-not $finder) { $finder = $ln } }
    elseif (-not $user -and $ln -match '^[A-Za-z0-9._-]+$') { $user = $ln }
  }
  $ok = ($user -eq 'piano') -and ($finder -match '^[0-9]+$')
  return [pscustomobject]@{ User = $user; Finder = $finder; Ok = [bool]$ok }
}

function Format-AquaSession {
  param([Parameter(Mandatory = $true)]$Session)
  if ($Session.Ok) { return 'console=' + $Session.User + ' finder=' + $Session.Finder + ': an unlocked desktop is up, so a page leg can grade' }
  if (-not $Session.User) { return 'unreadable: the console read came back as neither a user name nor a pid, so a page leg would grade nothing' }
  if ($Session.User -ne 'piano') {
    return ('console=' + $Session.User + ': no Aqua session. loginwindow holds the console, so gui/501 does not exist: open is refused 125 and CoreVideo refuses the display link (-6661). Read why the session died before blaming the driver: tooling/native/harness-crash.ps1')
  }
  return 'console=piano with no Finder: a session without a desktop (a locked screen, or a loginwindow half torn down) grades nothing'
}

function Test-AquaSession {
  param([Parameter(Mandatory = $true)][scriptblock]$Run, [scriptblock]$Report)
  $s = Get-AquaSession $Run
  if ($Report) { & $Report ('session: ' + (Format-AquaSession $s)) | Out-Null }
  return [bool]$s.Ok
}
