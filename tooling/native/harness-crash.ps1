# Name a page host that died before it could answer.
#
# The legs that need a rendered web page start /Users/Shared/piano-fs-loop and wait for its `fs: done`. When that line never
# lands the leg can only say INCONCLUSIVE, and INCONCLUSIVE reads the same whether the panel was busy, the window never
# appeared, or the host aborted a second after launch. On 2026-12-08 six legs were spent on the third case while the report
# that named it sat in the DiagnosticReports directory: the harness aborts in Apple's GLDDeviceRec::initWithDisplayMask (the
# CGL Unknown GPU gate, docs/results-2026-12-08-the-metal-bundle-on-the-medium-stops-at-frontend-0014-so-every-cgl-client-hits-apples-unknown-gpu-assert.md),
# so every WKWebView host dies at once and the legs stacked behind it go blind one after another.
#
#   . (Join-Path $PSScriptRoot 'harness-crash.ps1')
#   L ('page host: ' + (HarnessCrashLine { param($c) Board $c } 'piano-fs-loop' $started))
#
# $Run is the leg's own ssh wrapper (a [string] command in, its output back), $Name the process whose report to read, and
# $Since the launch time, so a report from an earlier round is not blamed on this one.
$script:HarnessReportDirs = '/Users/piano/Library/Logs/DiagnosticReports /Library/Logs/DiagnosticReports'
function HarnessCrashLine($Run, [string]$Name, $Since) {
  $epoch = [long]([DateTimeOffset]::new($Since.ToUniversalTime())).ToUnixTimeSeconds()
  $cmd = 'for d in ' + $script:HarnessReportDirs + '; do f=$(ls -t $d/' + $Name + '-*.ips 2>/dev/null | head -1); [ -n "$f" ] && break; done; ' +
         'if [ -z "$f" ]; then echo "no ' + $Name + ' report in ' + $script:HarnessReportDirs + '"; exit 0; fi; ' +
         'm=$(stat -f %m "$f"); if [ "$m" -lt ' + $epoch + ' ]; then echo "the newest report ("$(basename $f)") predates this launch"; exit 0; fi; ' +
         'e=$(grep -o "\"exception\":{[^}]*}" "$f" | head -1); ' +
         't=$(grep -o "\"termination\":{[^}]*}" "$f" | head -1); ' +
         's=$(sed -n "2,\$p" "$f" | tr "," "\n" | grep -o "\"symbol\":\"[^\"]*\"" | head -6 | tr "\n" " "); ' +
         'echo "$(basename $f) | $e $t | $s"'
  $out = ((& $Run $cmd) -join ' ')
  return (($out -replace '\s+', ' ').Trim())
}
