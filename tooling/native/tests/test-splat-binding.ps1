# Splatting an array binds positionally: `& some.ps1 @('-Board', $Board, '-SshPort', $SshPort)` hands the Board string to the
# script's second parameter and the call still exits 0. Two A/B arms were built that way (fullscreen-leg -GlassAB and
# element-fullscreen-round -GlassAB), and both were destined to print two arms that were never the same round with one switch
# moved. The repo's own switch-round already passes a hashtable to wifi-verify, and wifi-verify's comment records the earlier
# version of this accident, where a round was called PASS because the marker never reached the verifier. A callee named
# through $PSCommandPath (how the element round re-enters itself) is just as in-process as one spelled with a path, so the
# scan treats it as one. This scans every leg
# for a call made in this process and refuses an array where the callee takes named parameters.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tooling/native/tests/test-splat-binding.ps1
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..\..')
$bad = @()
foreach ($file in (Get-ChildItem 'tooling/native' -Filter '*.ps1')) {
  $text = [IO.File]::ReadAllText($file.FullName) -replace "`r`n", "`n"
  $lines = $text -split "`n"
  for ($i = 0; $i -lt $lines.Count; $i++) {
    $m = [regex]::Match($lines[$i], '^\s*&[^\r\n]*@(\w+)\b')
    if (-not $m.Success) { continue }
    $var = $m.Groups[1].Value
    # An argument array built for `-File` is fine: the child parses the command line, so '-Name' words are names there.
    if ($lines[$i] -match '-File\s') { continue }
    # A native command takes argv, so an array is the right shape there: `& D:\python3\python.exe @a` is how the android
    # half of a switch round is run, and its '--read' words are parsed by python, not by PowerShell.
    $calleeScript = ($lines[$i] -match '\.ps1') -or ($lines[$i] -match [regex]::Escape('$PSCommandPath')) -or ($lines[$i] -match [regex]::Escape('$MyInvocation'))
    if (-not $calleeScript) { continue }
    $def = @($lines[0..$i] | Where-Object { $_ -match ('(?m)^\s*\$' + [regex]::Escape($var) + '\s*=\s*@\(') })
    $hash = @($lines[0..$i] | Where-Object { $_ -match ('(?m)^\s*\$' + [regex]::Escape($var) + '\s*=\s*@\{') })
    if ($def.Count -and -not $hash.Count) {
      $bad += ($file.Name + ':' + ($i + 1) + ' splats $' + $var + ', which is an array, so the call binds positionally')
    }
    if (-not $def.Count -and -not $hash.Count) {
      $bad += ($file.Name + ':' + ($i + 1) + ' splats $' + $var + ', whose definition this test cannot find')
    }
  }
}
if ($bad) { throw ('in-process calls must splat a hashtable:`n' + ($bad -join "`n")) }
# The two arms this rule was found in stay named, so a rewrite that quietly drops one of them is visible.
foreach ($pair in @(@('fullscreen-leg.ps1', '@splat2'), @('fullscreen-leg.ps1', '@splat3'), @('element-fullscreen-round.ps1', '@splat'))) {
  $t = [IO.File]::ReadAllText((Join-Path 'tooling/native' $pair[0]))
  if (-not $t.Contains($pair[1])) { throw ($pair[0] + ' no longer splats ' + $pair[1] + ' into its own arms') }
}
Write-Output 'splat binding: all checks passed'
