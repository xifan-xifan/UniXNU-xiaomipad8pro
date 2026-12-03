# Pixel-diff two scanout stills taken with gop-shot, and say WHERE they differ. A healthy pair of shots of a still
# desktop differs nowhere; a frame that reached the panel half-drawn or a surface that came back round the ring shows
# up as a band, and the bounding box says whether it is the cursor's swept rectangle or the whole panel.
#   tooling/native/panel-shot-diff.ps1 -A logs\shots\s01.png -B logs\shots\s02.png
param([Parameter(Mandatory=$true)][string]$A,[Parameter(Mandatory=$true)][string]$B)
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @"
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
public static class PanelDiff {
  public static string Compare(string a, string b) {
    using (var ba = new Bitmap(a)) using (var bb = new Bitmap(b)) {
      if (ba.Width != bb.Width || ba.Height != bb.Height) return "size mismatch";
      Rectangle r = new Rectangle(0, 0, ba.Width, ba.Height);
      BitmapData da = ba.LockBits(r, ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
      BitmapData db = bb.LockBits(r, ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
      int n = da.Height * da.Stride;
      byte[] x = new byte[n]; byte[] y = new byte[n];
      Marshal.Copy(da.Scan0, x, 0, n); Marshal.Copy(db.Scan0, y, 0, n);
      long diff = 0; int minx = int.MaxValue, miny = int.MaxValue, maxx = -1, maxy = -1;
      for (int row = 0; row < da.Height; row++) {
        int off = row * da.Stride;
        for (int col = 0; col < da.Width; col++) {
          int i = off + col * 4;
          if (x[i] != y[i] || x[i + 1] != y[i + 1] || x[i + 2] != y[i + 2]) {
            diff++; if (col < minx) minx = col; if (col > maxx) maxx = col;
            if (row < miny) miny = row; if (row > maxy) maxy = row;
          }
        }
      }
      if (maxx < 0) return "diff=0";
      return "diff=" + diff + " of " + (da.Width * (long)da.Height) + " bbox=" + minx + "," + miny + ".." + maxx + "," + maxy +
             " (" + (maxx - minx + 1) + "x" + (maxy - miny + 1) + ")";
    }
  }
}
"@
foreach ($p in @($A, $B)) { if (-not (Test-Path $p)) { throw "no such file: $p" } }
[PanelDiff]::Compare((Resolve-Path $A).Path, (Resolve-Path $B).Path)
