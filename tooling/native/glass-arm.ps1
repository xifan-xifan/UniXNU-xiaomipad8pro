# Reduce Transparency as an arm that has to prove it moved something.
#
# Four legs flip the system's translucency to answer the owner's guess that the invisible white controls are the glass
# effect. `defaults write` changes what the preference says; whether the process that composites the page ever looks at it
# again is a separate question, and an arm that never landed turns an A/B into the same measurement twice - the same class of
# mistake as the ul49 defer arm, whose boot argument did reach the kext but was overwritten before the counter was read. So a
# glass arm now has to say, in one shared line, whether anything on the panel actually changed.
#
#   . (Join-Path $PSScriptRoot 'glass-arm.ps1')
#   $before = GlassPrefRead $Run
#   GlassPrefApply $Run 1 | ForEach-Object { L $_ }
#   ... shoot the panel before and after, then:
#   L (GlassLandingLine $before (GlassPrefRead $Run) (GlassPixelDiff $shotA $shotB))
#   GlassPrefRestore $Run $before | ForEach-Object { L $_ }
#
# $Board is the leg's own ssh wrapper (a [string] command in, the joined output back), so each leg keeps its own key, port
# and line-joining rules.
$script:GlassPrefDomain = 'com.apple.universalaccess'
$script:GlassPrefKey = 'reduceTransparency'
$script:GlassDiffScript = Join-Path $PSScriptRoot 'img-diff-bbox.ps1'
$script:GlassLandedText = 'glass arm landed'
$script:GlassStillText = 'glass arm did not land'

function GlassPrefRead($Run) {
  $v = ((& $Run ('launchctl asuser 501 sudo -u piano defaults read ' + $script:GlassPrefDomain + ' ' + $script:GlassPrefKey + ' 2>&1 | tail -1')) -join '')
  return ($v -replace '\s+', ' ').Trim()
}

# Write the arm, nudge the daemons that a normal toggle would nudge, and read the value back. `defaults notify` is how a
# running cfprefsd client hears about a change it did not make itself; an older macOS without the verb just says so, which
# is why the landing verdict is taken from the panel and not from this line.
function GlassPrefApply($Run, [int]$on) {
  $flag = if ($on) { '-bool true' } else { '-bool false' }
  $w = ((& $Run ('launchctl asuser 501 sudo -u piano defaults write ' + $script:GlassPrefDomain + ' ' + $script:GlassPrefKey + ' ' + $flag + '; launchctl asuser 501 sudo -u piano defaults notify ' + $script:GlassPrefDomain + ' 2>&1 | tail -1')) -join ' ')
  $after = GlassPrefRead $Run
  return @(('glass: write ' + $on + ' (' + (($w -replace '\s+', ' ').Trim()) + '); pref reads ' + $after))
}

function GlassPrefRestore($Run, [string]$before) {
  if ($before -match '^[01]$') {
    return @((('glass: restored to ' + ((& $Run ('launchctl asuser 501 sudo -u piano defaults write ' + $script:GlassPrefDomain + ' ' + $script:GlassPrefKey + ' -int ' + $before)) -join ' ')).Trim()))
  }
  return @((('glass: cleared again, the session had no prior value (' + $before + '): ' + ((& $Run ('launchctl asuser 501 sudo -u piano defaults delete ' + $script:GlassPrefDomain + ' ' + $script:GlassPrefKey)) -join ' ')).Trim()))
}

# The panel's own answer: how much of the frame did the flip actually move? A still, paused page is the honest pair - if the
# chrome's translucency changed, the menu bar, the Dock and any frosted bar differ; if every sampled pixel matches, the two
# arms measured the same setting.
function GlassPixelDiff([string]$shotBefore, [string]$shotAfter, [int]$step = 4) {
  if (-not (Test-Path $shotBefore) -or -not (Test-Path $shotAfter)) {
    return [pscustomobject]@{ Changed = -1; Line = 'no pair of shots to compare' }
  }
  $out = ((& $script:GlassDiffScript $shotBefore $shotAfter -step $step 2>&1) -join ' ')
  if ($out -match 'changed=(\d+)') {
    return [pscustomobject]@{ Changed = [int] $Matches[1]; Line = ($out -replace '\s+', ' ').Trim() }
  }
  return [pscustomobject]@{ Changed = -1; Line = ($out -replace '\s+', ' ').Trim() }
}

function GlassLandingLine([string]$before, [string]$after, $diff) {
  if ($diff.Changed -lt 0) { return ($script:GlassStillText + ': the panel could not be compared (' + $diff.Line + ')') }
  $moved = 'pref ' + $before + ' -> ' + $after + ', ' + $diff.Changed + ' sampled pixels differ (' + $diff.Line + ')'
  if ($diff.Changed -eq 0) { return ($script:GlassStillText + ': nothing on the panel moved, so these two arms measured the same setting (' + $moved + ')') }
  return ($script:GlassLandedText + ': ' + $moved)
}





# An A/B has two arms, and the second arm reads the value the first one wrote: restoring that reads an override back as if the
# owner had set it, and the desktop keeps Reduce Transparency on after the experiment. The pair ends by clearing it.
function GlassPrefClear([string]$BoardIp, [int]$Port = 2222) {
  $key = 'retained\\backups\\usb-dev-key\\dev2'; $ukh = Join-Path $env:TEMP 'piano-known-hosts'
  $cmd = 'launchctl asuser 501 sudo -u piano defaults delete ' + $script:GlassPrefDomain + ' ' + $script:GlassPrefKey + ' 2>&1 | tail -1'
  $out = ((& ssh -n -p $Port -i $key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$ukh -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 ('root@' + $BoardIp) $cmd 2>&1) -join ' ').Trim()
  return @('glass: override cleared for the next reader (' + $out + ')')
}
