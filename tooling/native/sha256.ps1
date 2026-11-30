function Get-Sha256Lower {
  # SHA-256 of a file, lowercase hex. Get-FileHash is the obvious answer, but a Windows PowerShell that inherits
  # PowerShell 7's PSModulePath cannot load Microsoft.PowerShell.Utility and does not have the cmdlet at all, and an
  # unattended round must not decide an image identity on an empty string. The fallback streams the file through
  # the framework's own SHA256, so the digest is the same either way.
  param([Parameter(Mandatory = $true)][string]$Path)
  if (Get-Command Get-FileHash -ErrorAction SilentlyContinue) {
    $h = (Get-FileHash -Algorithm SHA256 -LiteralPath $Path).Hash
    if ($h) { return $h.ToLower() }
  }
  $fs = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
  try {
    $sha = [Security.Cryptography.SHA256]::Create()
    $hex = -join ($sha.ComputeHash($fs) | ForEach-Object { $_.ToString('x2') })
  } finally { $fs.Dispose(); $sha.Dispose() }
  return $hex
}
