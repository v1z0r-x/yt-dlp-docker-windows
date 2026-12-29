<#
  Build-Downloader.ps1

  Install-YTDownloader.ps1 is the source of truth: it carries YT-Downloader.ps1
  inside a single-quoted here-string. This extracts that here-string and writes
  YT-Downloader.ps1, so the committed copy always matches what the installer
  would produce. Run it after editing anything inside the here-string, then run
  tests\Test-NoDrift.ps1.

  Written as ASCII with CRLF, matching what the installer itself writes.

  Run:  powershell -ExecutionPolicy Bypass -File tools\Build-Downloader.ps1
#>
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$src  = Join-Path $repo 'Install-YTDownloader.ps1'
$out  = Join-Path $repo 'YT-Downloader.ps1'

$lines    = Get-Content $src
$startIdx = ($lines | Select-String -Pattern '^\$DownloaderScript = @.$' | Select-Object -First 1).LineNumber
$endIdx   = ($lines | Select-String -Pattern "^'@" | Select-Object -First 1).LineNumber
if (-not $startIdx -or -not $endIdx) { throw 'could not locate the here-string in the installer' }

$body = ($lines[$startIdx..($endIdx-2)]) -join "`r`n"

$bad = @([System.Text.Encoding]::UTF8.GetBytes($body) | Where-Object { $_ -gt 127 })
if ($bad.Count) { throw ("here-string contains " + $bad.Count + " non-ASCII bytes; the script must stay pure ASCII") }

[System.IO.File]::WriteAllText($out, $body, [System.Text.Encoding]::ASCII)

$t = $null; $e = $null
[void][System.Management.Automation.Language.Parser]::ParseFile($out, [ref]$t, [ref]$e)
if ($e.Count) { throw ("generated script does not parse: " + $e[0].Message) }

Write-Host ("wrote " + $out + "  (" + (Get-Item $out).Length + " bytes, " + (($body -split "`r`n").Count) + " lines, ASCII, parses)")
