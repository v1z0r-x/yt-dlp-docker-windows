<#
  Test-NoDrift.ps1

  Install-YTDownloader.ps1 carries YT-Downloader.ps1 inside a single-quoted
  here-string, and both files are committed. Edit one without regenerating the
  other and they diverge silently - the installer would then write a different
  script than the one in the repo. This asserts they match.

  Also asserts both files are pure ASCII. That is not cosmetic: the installer
  writes with -Encoding ASCII, and PowerShell 5.1 reads a BOM-less UTF-8 file as
  ANSI, so a stray non-ASCII byte turns into mojibake or a parse error.

  Run:  powershell -ExecutionPolicy Bypass -File tests\Test-NoDrift.ps1
  Exits non-zero on failure. Regenerate with tools\Build-Downloader.ps1.
#>
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$src  = Join-Path $repo 'Install-YTDownloader.ps1'
$gen  = Join-Path $repo 'YT-Downloader.ps1'
$fail = 0

foreach ($f in @($src, $gen)) {
    $bad = @([System.IO.File]::ReadAllBytes($f) | Where-Object { $_ -gt 127 })
    $name = Split-Path $f -Leaf
    if ($bad.Count) {
        Write-Host ("  FAIL " + $name + ": " + $bad.Count + " non-ASCII bytes") -ForegroundColor Red
        $fail++
    } else {
        Write-Host ("  ok   " + $name + " is pure ASCII")
    }
    $t = $null; $e = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($f, [ref]$t, [ref]$e)
    if ($e.Count) {
        Write-Host ("  FAIL " + $name + " parse: " + $e[0].Message) -ForegroundColor Red
        $fail++
    } else {
        Write-Host ("  ok   " + $name + " parses")
    }
}

$lines    = Get-Content $src
$startIdx = ($lines | Select-String -Pattern '^\$DownloaderScript = @.$' | Select-Object -First 1).LineNumber
$endIdx   = ($lines | Select-String -Pattern "^'@" | Select-Object -First 1).LineNumber
if (-not $startIdx -or -not $endIdx) {
    Write-Host "  FAIL could not locate the here-string in the installer" -ForegroundColor Red
    exit 1
}
$embedded = ($lines[$startIdx..($endIdx-2)]) -join "`n"
$onDisk   = ((Get-Content $gen) -join "`n")

if ($embedded -ne $onDisk) {
    Write-Host "  FAIL YT-Downloader.ps1 has drifted from the installer's here-string" -ForegroundColor Red
    $a = $embedded -split "`n"; $b = $onDisk -split "`n"
    Write-Host ("       embedded: " + $a.Count + " lines, on disk: " + $b.Count + " lines")
    for ($i = 0; $i -lt [Math]::Max($a.Count, $b.Count); $i++) {
        if ($a[$i] -ne $b[$i]) {
            Write-Host ("       first difference at line " + ($i+1))
            Write-Host ("         installer: " + $a[$i])
            Write-Host ("         on disk  : " + $b[$i])
            break
        }
    }
    Write-Host "       regenerate with: powershell -File tools\Build-Downloader.ps1"
    $fail++
} else {
    Write-Host "  ok   YT-Downloader.ps1 matches the installer's here-string"
}

Write-Host ""
if ($fail) { Write-Host ("$fail failing") -ForegroundColor Red; exit 1 }
Write-Host "no drift"
