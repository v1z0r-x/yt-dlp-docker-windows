<#
  Test-Classification.ps1

  The failure classifier is the point of this project, so it gets tests. The regex
  chain is scraped out of Install-YTDownloader.ps1 rather than copied here, so these
  cases run against the patterns that actually ship - a copy would drift silently.

  Run:  powershell -ExecutionPolicy Bypass -File tests\Test-Classification.ps1
  Exits non-zero on failure.
#>
$ErrorActionPreference = 'Stop'
$repo  = Split-Path -Parent $PSScriptRoot
$src   = Join-Path $repo 'Install-YTDownloader.ps1'
if (-not (Test-Path $src)) { throw "cannot find $src" }
$lines = Get-Content $src

# Scrape only the classification chain: lines that test $probe AND assign $kind.
# ($isYouTube also tests $probe but assigns nothing, so it must not be picked up.)
$probeMarker = [char]36 + 'probe -match'
$kindMarker  = [char]36 + 'kind = '
$pats = @()
foreach ($ln in $lines) {
    if ($ln.Contains($probeMarker) -and $ln.Contains($kindMarker)) {
        $m = [regex]::Match($ln, "probe -match\s+'([^']*)'")
        if ($m.Success) { $pats += $m.Groups[1].Value }
    }
}

# order matters and is asserted: age before botwall before 429
$names = @('403','age','botwall','429','unavailable','extractor','filesystem','docker')

Write-Host ("patterns scraped: " + $pats.Count + " (expected " + $names.Count + ")")
if ($pats.Count -ne $names.Count) {
    Write-Host "  FAIL: chain length changed - update `$names in this file" -ForegroundColor Red
    exit 1
}

function Classify([string]$clean) {
    # mirrors Invoke-Download: prefer fatal ERROR lines, fall back to everything
    $fatal = (($clean -split "`n") | Where-Object { $_ -match '^\s*ERROR\b' }) -join "`n"
    $probe = if ($fatal.Trim()) { $fatal } else { $clean }
    for ($i = 0; $i -lt $pats.Count; $i++) { if ($probe -match $pats[$i]) { return $names[$i] } }
    return 'unknown'
}

$cases = @(
  @{ n='stale image 403';            want='403';         t="ERROR: unable to download video data: HTTP Error 403: Forbidden" }
  @{ n='age gate';                   want='age';         t="ERROR: [youtube] x: Sign in to confirm your age" }
  @{ n='bot wall';                   want='botwall';     t="ERROR: [youtube] x: Sign in to confirm you're not a bot. Use --cookies" }
  @{ n='bot wall, curly apostrophe'; want='botwall';     t="ERROR: [youtube] x: Sign in to confirm you" + [char]0x2019 + "re not a bot." }
  @{ n='plain 429';                  want='429';         t="ERROR: [youtube] x: HTTP Error 429: Too Many Requests" }
  @{ n='private';                    want='unavailable'; t="ERROR: [youtube] x: Private video" }
  @{ n='"Video unavailable"';        want='unavailable'; t="ERROR: [youtube] x: Video unavailable" }
  @{ n='"This video is unavailable"';want='unavailable'; t="ERROR: [youtube] x: This video is unavailable" }
  @{ n='members only';               want='unavailable'; t="ERROR: [youtube] x: Join this channel to get access to members-only content" }
  @{ n='nsig';                       want='extractor';   t="ERROR: [youtube] Unable to extract nsig function name" }
  @{ n='permissions';                want='filesystem';  t="ERROR: unable to open for writing: Permission denied" }
  @{ n='disk full';                  want='filesystem';  t="ERROR: No space left on device" }
  @{ n='docker down (no ERROR:)';    want='docker';      t="error during connect: Cannot connect to the Docker daemon" }
  @{ n='novel error';                want='unknown';     t="ERROR: something nobody has seen before" }

  # --- regressions, each one found by a real run -----------------------------
  # a recovered WARNING must not outrank the fatal ERROR
  @{ n='REG warn-429 + fatal unavailable'; want='unavailable'
     t="WARNING: [youtube] x: Unable to download webpage: HTTP Error 429: Too Many Requests`nERROR: [youtube] x: Video unavailable" }
  @{ n='REG warn-unavailable + fatal 403';  want='403'
     t="WARNING: [youtube] x: Video unavailable in your country`nERROR: unable to download video data: HTTP Error 403: Forbidden" }
  # the real-world shape: transient 429 warning, fatal bot wall. Must be botwall,
  # NOT 429 - the fixes differ (cookies vs wait), and IP-hopping does not solve it.
  @{ n='REG warn-429 + fatal bot wall';     want='botwall'
     t="WARNING: [youtube] x: Unable to download webpage: HTTP Error 429: Too Many Requests`nERROR: [youtube] x: Sign in to confirm you're not a bot. Use --cookies-from-browser" }
  # a 429 with no fatal line at all still reports 429
  @{ n='warn-429 only, no ERROR';           want='429'
     t="WARNING: [youtube] x: HTTP Error 429: Too Many Requests" }
)

$fail = 0
foreach ($c in $cases) {
    $got = Classify $c.t
    if ($got -eq $c.want) {
        Write-Host ("  ok   " + $c.n)
    } else {
        $fail++
        Write-Host ("  FAIL " + $c.n + "  got=" + $got + " want=" + $c.want) -ForegroundColor Red
    }
}
Write-Host ""
Write-Host (($cases.Count - $fail).ToString() + "/" + $cases.Count + " passed")
if ($fail) { exit 1 }
