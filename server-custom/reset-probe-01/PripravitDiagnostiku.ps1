$ErrorActionPreference = 'Stop'
$serverRoot = 'C:\MU ONLINE\MuServer_Season_6_Update_42'
$mainPath = Join-Path $serverRoot 'Data\Script\ScriptMain.lua'
$modulePath = Join-Path $serverRoot 'Data\Script\Scripts\AternixResetProbe.lua'
$payloadPath = Join-Path $PSScriptRoot 'files\AternixResetProbe.lua'
$statePath = Join-Path $PSScriptRoot 'stav-diagnostiky.json'
if (Test-Path -LiteralPath $statePath) { throw 'Diagnostika uz ma stavovy soubor. Nejprve pouzij OdebratDiagnostiku.ps1.' }
foreach ($path in @($mainPath, $payloadPath)) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Soubor nenalezen: $path" }
}
if (Test-Path -LiteralPath $modulePath) { throw 'Modul AternixResetProbe.lua uz existuje; nebyl prepsan.' }
$mainBytes = [IO.File]::ReadAllBytes($mainPath)
$mainText = [Text.Encoding]::UTF8.GetString($mainBytes)
if ($mainText -match 'AternixResetProbe') { throw 'ScriptMain uz obsahuje AternixResetProbe; bez zmeny.' }
$backupRoot = Join-Path 'C:\Tools\AternixResetProbeBackups' ((Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
$backupMain = Join-Path $backupRoot 'ScriptMain.lua'
Copy-Item -LiteralPath $mainPath -Destination $backupMain
$appendBytes = [Text.Encoding]::ASCII.GetBytes("`r`nrequire('Scripts\\AternixResetProbe')`r`n")
$patchedBytes = New-Object byte[] ($mainBytes.Length + $appendBytes.Length)
[Array]::Copy($mainBytes, 0, $patchedBytes, 0, $mainBytes.Length)
[Array]::Copy($appendBytes, 0, $patchedBytes, $mainBytes.Length, $appendBytes.Length)
try {
    Copy-Item -LiteralPath $payloadPath -Destination $modulePath
    [IO.File]::WriteAllBytes($mainPath, $patchedBytes)
    $state = [ordered]@{
        MainPath = $mainPath
        ModulePath = $modulePath
        BackupMain = $backupMain
        BeforeHash = (Get-FileHash -LiteralPath $backupMain -Algorithm SHA256).Hash
        AfterHash = (Get-FileHash -LiteralPath $mainPath -Algorithm SHA256).Hash
        ModuleHash = (Get-FileHash -LiteralPath $modulePath -Algorithm SHA256).Hash
    }
    $state | ConvertTo-Json | Set-Content -LiteralPath $statePath -Encoding UTF8
} catch {
    Copy-Item -LiteralPath $backupMain -Destination $mainPath -Force
    if (Test-Path -LiteralPath $modulePath) { Remove-Item -LiteralPath $modulePath }
    throw
}
Write-Host 'DIAGNOSTIKA PRIPRAVENA. V beznem GameServeru proved Reload Script.' -ForegroundColor Green
Write-Host 'Resety, staty ani EXP se nezmenily.'
Write-Host "Zaloha: $backupRoot"
Write-Host "Potom spust: & '$PSScriptRoot\VypsatVysledek.ps1'"
