# Name a page host that died before it could answer.
#
# The legs that need a rendered web page start /Users/Shared/piano-fs-loop or Safari and wait for output that never comes when
# the host aborts. On 2026-12-08 six legs were spent on that symptom while the report that named it sat on the unit: the harness
# aborts in Apple's GLDDeviceRec::initWithDisplayMask (the CGL Unknown GPU gate,
# docs/results-2026-12-08-the-metal-bundle-on-the-medium-stops-at-frontend-0014-so-every-cgl-client-hits-apples-unknown-gpu-assert.md),
# so every page host dies at once and the legs stacked behind it report their own symptom instead of that one cause.
#
#   . (Join-Path $PSScriptRoot 'harness-crash.ps1')
#   L ('page host: ' + (HarnessCrashLine { param($c) Board $c } 'piano-fs-loop' $started))
#
# $Run is the leg's own ssh wrapper (a [string] command in, its output back), $Name the process whose report to read, and $Since
# the launch time, so a report from an earlier round is not blamed on this one. Every remote command here is one word-argument
# list with no quotes of its own: the first version built a shell script with double quotes and PowerShell dropped them on the
# way to ssh, which is how the leg that needed this the most got `sh: -c: line 0: syntax error` instead (logs/ul185b-run.log,
# 19:56:23). The report is read back and parsed here, where the JSON has a parser.
$script:HarnessReportDirs = @('/Users/piano/Library/Logs/DiagnosticReports', '/Library/Logs/DiagnosticReports')
function HarnessCrashLine($Run, [string]$Name, $Since) {
  $epoch = [long]([DateTimeOffset]::new($Since.ToUniversalTime())).ToUnixTimeSeconds()
  foreach ($dir in $script:HarnessReportDirs) {
    $found = (((& $Run ('ls -t ' + $dir + '/' + $Name + '-*.ips 2>/dev/null | head -1')) -join '')).Trim()
    if (-not $found) { continue }
    $when = (((& $Run ('stat -f %m ' + $found)) -join '')).Trim()
    if ($when -notmatch '^\d+$') { return ($Name + ' report ' + (Split-Path $found -Leaf) + ': its timestamp could not be read') }
    if ([long]$when -lt $epoch) { return ('the newest ' + $Name + ' report (' + (Split-Path $found -Leaf) + ') predates this launch') }
    # An .ips is a one-line header over a one-line JSON body. Every leg's ssh wrapper joins the lines it gets with a space,
    # so asking for the body by line number and letting the join happen is the shape that survives: JSON does not care about
    # the whitespace, and the wrapper has already flattened the newline that separated the two objects.
    $raw = (((& $Run ('tail -n +2 ' + $found)) -join ' ')).Trim()
    if (-not $raw) { return ($Name + ' report ' + (Split-Path $found -Leaf) + ': nothing readable came back') }
    $body = $null
    try { $body = $raw | ConvertFrom-Json } catch { }
    if (-not $body) { return ($Name + ' report ' + (Split-Path $found -Leaf) + ': its body is not JSON this host can read') }
    $why = ''
    if ($body.exception) { $why = ('' + $body.exception.type + ' ' + $body.exception.signal) }
    if ($body.termination) { $why = ($why + ' ' + $body.termination.code + ' ' + $body.termination.namespace) }
    $frames = @()
    $thread = @($body.threads | Where-Object { $_.triggered } | Select-Object -First 1)
    if (-not $thread) { $thread = @($body.threads | Select-Object -First 1) }
    if ($thread) { $frames = @($thread[0].frames | Select-Object -First 6 | ForEach-Object { $_.symbol } | Where-Object { $_ }) }
    $leaf = Split-Path $found -Leaf
    return (($leaf + ' | ' + ($why -replace '\s+', ' ').Trim() + ' | ' + ($frames -join ' <- ')) -replace '\s+', ' ').Trim()
  }
  return ('no ' + $Name + ' report in ' + ($script:HarnessReportDirs -join ' '))
}
