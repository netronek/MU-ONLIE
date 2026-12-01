$ErrorActionPreference = 'Stop'
$statePath = Join-Path $PSScriptRoot 'stav-diagnostiky.json'
if (-not (Test-Path -LiteralPath $statePath)) { throw 'Stavovy soubor nebyl nalezen; nic se nemeni.' }
$state = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json
if (-not (Test-Path -LiteralPath $state.BackupMain)) { throw 'Chybi zaloha; nic se nemeni.' }
if ((Get-FileHash -LiteralPath $state.BackupMain -Algorithm SHA256).Hash -ne $state.BeforeHash) { throw 'Zaloha byla zmenena; nic se nemeni.' }
if ((Get-FileHash -LiteralPath $state.MainPath -Algorithm SHA256).Hash -ne $state.AfterHash) { throw 'ScriptMain byl mezitim upraven. Posli jeho aktualni verzi; nic se nemeni.' }
if (Test-Path -LiteralPath $state.ModulePath) {
    if ((Get-FileHash -LiteralPath $state.ModulePath -Algorithm SHA256).Hash -ne $state.ModuleHash) { throw 'Diagnosticky modul byl zmenen; nic se nemeni.' }
}
Copy-Item -LiteralPath $state.BackupMain -Destination $state.MainPath -Force
if (Test-Path -LiteralPath $state.ModulePath) { Remove-Item -LiteralPath $state.ModulePath }
Remove-Item -LiteralPath $statePath
Write-Host 'Diagnostika odebrana. Proved Reload Script.' -ForegroundColor Green
