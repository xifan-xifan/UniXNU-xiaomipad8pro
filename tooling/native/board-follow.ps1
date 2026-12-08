# Adopt the address the tablet answers right now, so a leg handed a link-local address from a boot that is gone stops
# ringing it. Every boot picks a new link-local address (tooling/native/board-address.ps1), and on this host a connect to
# one that is gone costs the full 21 s default - nine daily legs, each paying it, is how the ul182acc pass of 2026-12-08
# 18:06-18:22 measured nothing about the boot it claimed to grade. The last address that answered is cached in
# logs\.board-address, so a leg that runs after another leg does not need the root pipe at all.
#
#   . "$PSScriptRoot\board-follow.ps1"
#   $live = Resolve-LiveBoard $Board $SshPort          # the hint if the hint answers, else the cache, else the root pipe
#
# It never fails: with nothing answering it hands back the hint and the caller's own reachability check still decides.
function Test-BoardPort([string]$a, [int]$port) {
  if (-not $a) { return $false }
  $c = New-Object Net.Sockets.TcpClient
  try { if ($c.ConnectAsync($a, $port).Wait(3000)) { $c.Close(); return $true } } catch { }
  try { $c.Close() } catch { }
  return $false
}

function Resolve-LiveBoard([string]$hint, [int]$port = 2222) {
  $root = Split-Path $PSScriptRoot | Split-Path
  $pin = Join-Path $root 'logs\.board-address'
  $cands = @($hint)
  if (Test-Path $pin) { $cands += @((Get-Content $pin -ErrorAction SilentlyContinue | ForEach-Object { "$_".Trim() })) }
  foreach ($c in ($cands | Where-Object { $_ -and $_ -ne ' ' } | Select-Object -Unique)) {
    if (Test-BoardPort $c $port) {
      Set-Content -Path $pin -Value $c -Encoding ascii -ErrorAction SilentlyContinue
      return $c
    }
  }
  $ask = ((& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'board-address.ps1') -Address 2>&1) |
          ForEach-Object { "$_".Trim() } | Where-Object { $_ -match '^\d+\.\d+\.\d+\.\d+$' } | Select-Object -First 1)
  if ($ask -and (Test-BoardPort $ask $port)) {
    Set-Content -Path $pin -Value $ask -Encoding ascii -ErrorAction SilentlyContinue
    return $ask
  }
  return $hint
}
