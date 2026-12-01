$ErrorActionPreference = 'Stop'
$root = 'C:\MU ONLINE\MuServer_Season_6_Update_42'
$module = Join-Path $root 'Data\Script\Scripts\AternixResetSystem.lua'
$statePath = 'C:\Tools\AternixResetSystem01\stav-reset-system.json'
$payload = Join-Path $PSScriptRoot 'files\AternixResetSystem.lua'
$expected = '7bca27f7b7b1ad200060e2902fe40f6de2261726e3a1c1ab94ea268f93a016b5'
if (-not (Test-Path -LiteralPath $payload)) { throw 'Chybi soubor opravy.' }
if ((Get-FileHash -LiteralPath $payload -Algorithm SHA256).Hash -ne $expected) { throw 'Nesedi kontrolni soucet opravy.' }
$oldState = [IO.File]::ReadAllBytes($statePath)
$state = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json
if ($state.Mode -ne 'Active') { throw 'Instalacni stav neni Active. Nic se nemeni.' }
$entry = @($state.Entries | Where-Object { $_.Target -eq $module })
if ($entry.Count -ne 1) { throw 'Modul nenalezen v instalacnim stavu.' }
if ((Get-FileHash -LiteralPath $module -Algorithm SHA256).Hash -ne $entry[0].AfterHash) { throw 'Modul byl mezitim zmenen mimo instalacni stav. Nic se nemeni.' }
$oldModule = [IO.File]::ReadAllBytes($module)
$backupRoot = Join-Path 'C:\Tools\AternixResetFixBackups' ((Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
[IO.File]::WriteAllBytes((Join-Path $backupRoot 'AternixResetSystem-before.lua'),$oldModule)
[IO.File]::WriteAllBytes((Join-Path $backupRoot 'stav-before.json'),$oldState)
New-Item -ItemType Directory -Path (Join-Path $root 'Data\Script\AternixResetState') -Force | Out-Null
try {
    [IO.File]::WriteAllBytes($module,[IO.File]::ReadAllBytes($payload))
    $hash = (Get-FileHash -LiteralPath $module -Algorithm SHA256).Hash
    if ($hash -ne $expected) { throw 'Zapis modulu neprosel overenim.' }
    $entry[0].AfterHash = $hash
    $state | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $statePath -Encoding UTF8
} catch {
    [IO.File]::WriteAllBytes($module,$oldModule)
    [IO.File]::WriteAllBytes($statePath,$oldState)
    throw
}
Write-Host 'OPRAVA 02 NAHRANA. V beznem GameServeru dej Reload Script.' -ForegroundColor Green
Write-Host 'Neprovadej reset, dokud log neukaze ready=true.'
Write-Host 'Obnovit.ps1 zustava pouzitelny. Ceny, EXP, body, GP ani pocitadla nebyly touto opravou zmeneny.'
Write-Host "Zaloha modulu: $backupRoot"
