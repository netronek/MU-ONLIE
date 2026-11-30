$ErrorActionPreference = 'Stop'
$who = [Security.Principal.WindowsIdentity]::GetCurrent()
$p = New-Object Security.Principal.WindowsPrincipal($who)
if (-not $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Spustte PowerShell jako spravce.' }
$root = 'C:\MU ONLINE\MuServer_Season_6_Update_42\Data\Script'
$main = Join-Path $root 'ScriptMain.lua'
$probe = Join-Path $root 'Scripts\AternixKundunProbe.lua'
$source = Join-Path $PSScriptRoot 'AternixKundunProbe.lua'
$expected = 'd65e68688681f4604d9b37598f8ad5a55128dec1fa91125872b38188358946bc'
if ((Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash -ne $expected) { throw 'Nesouhlasi diagnosticky soubor.' }
$mainBytes = [IO.File]::ReadAllBytes($main)
$mainText = [Text.Encoding]::ASCII.GetString($mainBytes)
if (-not $mainText.Contains('ScriptCore')) { throw 'Neocekavany ScriptMain.lua. Nic nebylo zmeneno.' }
if ($mainText.Contains('AternixKundunProbe')) {
    if ((Test-Path -LiteralPath $probe) -and (Get-FileHash -LiteralPath $probe -Algorithm SHA256).Hash -eq $expected) { Write-Host 'Diagnostika uz je pripravena. Provedte Reload Script.' -ForegroundColor Green; return }
    throw 'Existuje jina verze diagnostiky; nic nebylo zmeneno.'
}
if (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'stav.json')) { throw 'Tato slozka uz byla pouzita.' }
$backup = Join-Path 'C:\Tools\AternixKundunProbeBackups' ((Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $backup -Force | Out-Null
Copy-Item -LiteralPath $main -Destination (Join-Path $backup 'ScriptMain.lua')
$probeExisted = Test-Path -LiteralPath $probe
if ($probeExisted) { Copy-Item -LiteralPath $probe -Destination (Join-Path $backup 'AternixKundunProbe.lua') }
$line = "`r`nrequire('Scripts\\AternixKundunProbe')`r`n"
try {
    Copy-Item -LiteralPath $source -Destination $probe -Force
    [IO.File]::WriteAllBytes($main, [byte[]]($mainBytes + [Text.Encoding]::ASCII.GetBytes($line)))
    @{backup=$backup;probeExisted=$probeExisted;mainHash=(Get-FileHash -LiteralPath $main -Algorithm SHA256).Hash;probeHash=$expected} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $PSScriptRoot 'stav.json') -Encoding UTF8
} catch {
    Copy-Item -LiteralPath (Join-Path $backup 'ScriptMain.lua') -Destination $main -Force
    if ($probeExisted) { Copy-Item -LiteralPath (Join-Path $backup 'AternixKundunProbe.lua') -Destination $probe -Force }
    elseif (Test-Path -LiteralPath $probe) { Remove-Item -LiteralPath $probe -Force }
    throw
}
Write-Host 'DIAGNOSTIKA PRIPRAVENA. V beznem GameServeru provedte Reload Script.' -ForegroundColor Green
Write-Host "Zaloha: $backup"
Write-Host 'Po zabiti Kunduna vyfotte hlasku KUNDUN DIAG ve hre.'
