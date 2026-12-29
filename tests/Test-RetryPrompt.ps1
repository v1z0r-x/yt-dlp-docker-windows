<#
  Test-RetryPrompt.ps1

  The retry prompt is supposed to follow the diagnosis rather than offer a blind
  "try again". These tests stub out the download and the menu, then drive the real
  Start-Download for each failure kind and assert what it offers.

  Run:  powershell -ExecutionPolicy Bypass -File tests\Test-RetryPrompt.ps1
  Exits non-zero on failure.
#>
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$gen  = Get-Content (Join-Path $repo 'YT-Downloader.ps1')

# load only the function definitions, not the interactive main loop
$mainIdx = ($gen | Select-String -Pattern '^# ---- main loop' | Select-Object -First 1).LineNumber
$funcs = Join-Path $env:TEMP ('ytfuncs-test-' + [guid]::NewGuid().ToString('N') + '.ps1')
[System.IO.File]::WriteAllText($funcs, (($gen[0..($mainIdx-2)]) -join "`r`n"), [System.Text.Encoding]::ASCII)
. $funcs

# --- stubs -----------------------------------------------------------------
$script:SimKind = 'unknown'
$script:Offered = $null
function Invoke-Download { param([string]$Url,[string[]]$FmtArgs); $script:LastKind = $script:SimKind }
function Read-Menu {
    param([string]$Title,[string[]]$Options,[string]$Default,[string[]]$Hints = @())
    $script:Offered = [pscustomobject]@{ Options = $Options; Default = $Default; Hints = $Hints }
    for ($i = 0; $i -lt $Options.Count; $i++) { if ($Options[$i] -eq 'Back to menu') { return [string]($i+1) } }
    return $Default
}
function docker { $global:LASTEXITCODE = 0 }

$PULL  = 'Update image, then retry'
$RETRY = 'Retry now'
$MENU  = 'Back to menu'

$fail = 0
foreach ($kind in @('403','extractor','unknown','429','botwall','filesystem','docker','age','unavailable')) {
    $script:SimKind = $kind
    $script:Offered = $null
    Start-Download -Url 'https://example.invalid/x' -FmtArgs @('-f','140')
    $o = $script:Offered
    if (-not $o) { Write-Host ("  FAIL " + $kind + ": no prompt shown") -ForegroundColor Red; $fail++; continue }

    $defLabel = $o.Options[[int]$o.Default - 1]
    $retryIdx = [array]::IndexOf($o.Options, $RETRY)
    $pullIdx  = [array]::IndexOf($o.Options, $PULL)
    $errs = @()

    # always an escape hatch, never a duplicate option
    if ($o.Options -notcontains $MENU) { $errs += 'no escape hatch' }
    if ($o.Options.Count -ne ($o.Options | Select-Object -Unique).Count) { $errs += 'duplicate option' }

    # retry can never succeed for these, so it must not be offered at all
    if ($kind -in @('age','unavailable') -and $retryIdx -ge 0) { $errs += 'offers a retry that cannot work' }

    # a stale image is the likely cause: pull must be first AND preselected
    if ($kind -in @('403','extractor','unknown')) {
        if ($pullIdx -ne 0)      { $errs += 'pull not first' }
        if ($o.Default -ne '1')  { $errs += 'pull not preselected' }
    }

    # retrying these makes things worse / cannot help: must back off by default
    # and must say so on the retry option rather than presenting it neutrally
    if ($kind -in @('429','botwall')) {
        if ($defLabel -ne $MENU) { $errs += 'does not default to backing off' }
        if ($retryIdx -lt 0) { $errs += 'retry missing' }
        elseif ($o.Hints[$retryIdx] -notmatch 'NOT recommended') { $errs += 'retry not flagged' }
    }

    if ($errs.Count) {
        Write-Host ("  FAIL " + $kind.PadRight(12) + ($errs -join ', ')) -ForegroundColor Red
        $fail++
    } else {
        Write-Host ("  ok   " + $kind.PadRight(12) + "default=[" + $o.Default + "] " + $defLabel)
    }
}

Remove-Item $funcs -Force -ErrorAction SilentlyContinue
Write-Host ""
if ($fail) { Write-Host ("$fail failing") -ForegroundColor Red; exit 1 }
Write-Host "all retry-prompt cases passed"
