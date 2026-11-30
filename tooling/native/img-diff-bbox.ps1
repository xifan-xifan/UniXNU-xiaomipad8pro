param([string]$a, [string]$b, [int]$step = 8)
Add-Type -AssemblyName System.Drawing
$i1 = [Drawing.Bitmap]::FromFile($a)
$i2 = [Drawing.Bitmap]::FromFile($b)
$w = $i1.Width; $h = $i1.Height
$x0 = 99999; $y0 = 99999; $x1 = -1; $y1 = -1; $n = 0
for ($y = 0; $y -lt $h; $y += $step) {
  for ($x = 0; $x -lt $w; $x += $step) {
    if ($i1.GetPixel($x, $y) -ne $i2.GetPixel($x, $y)) {
      $n++
      if ($x -lt $x0) { $x0 = $x }
      if ($x -gt $x1) { $x1 = $x }
      if ($y -lt $y0) { $y0 = $y }
      if ($y -gt $y1) { $y1 = $y }
    }
  }
}
$top = [math]::Round(100.0 * $y0 / $h, 1)
$bot = [math]::Round(100.0 * $y1 / $h, 1)
Write-Output ("{0}x{1} changed={2} bbox=({3},{4})-({5},{6}) y_pct_top={7} y_pct_bottom={8}" -f $w, $h, $n, $x0, $y0, $x1, $y1, $top, $bot)
$i1.Dispose(); $i2.Dispose()
