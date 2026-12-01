$ErrorActionPreference = 'Stop'
$root = 'C:\MU ONLINE\MuServer_Season_6_Update_42'
$module = Join-Path $root 'Data\Script\Scripts\AternixResetSystem.lua'
$statePath = 'C:\Tools\AternixResetSystem01\stav-reset-system.json'
$oldState = [IO.File]::ReadAllBytes($statePath)
$state = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json
if ($state.Mode -ne 'Active') { throw 'Resetovy balicek neni Active; nic se nemeni.' }
$entry = @($state.Entries | Where-Object { $_.Target -eq $module })
if ($entry.Count -ne 1) { throw 'Modul nenalezen v instalacnim stavu.' }
if ((Get-FileHash -LiteralPath $module -Algorithm SHA256).Hash -ne $entry[0].AfterHash) { throw 'Modul se mezitim zmenil; nic se nemeni.' }
$old = [IO.File]::ReadAllBytes($module)
if ([Text.Encoding]::UTF8.GetString($old).Contains('ATERNIX_LOAD_TRACE_01')) { throw 'Load trace uz je pripraven. Dej Reload Script.' }
$backupDir = 'C:\Tools\AternixResetRuntimeBackups'
New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
$backup = Join-Path $backupDir ((Get-Date -Format 'yyyyMMdd-HHmmss') + '-LoadTrace-AternixResetSystem.lua')
Copy-Item -LiteralPath $module -Destination $backup
$text = [Text.Encoding]::UTF8.GetString($old)
$prefix = @'
-- ATERNIX_LOAD_TRACE_01: report initialization errors through the server logger.
if type(LogColor)=='function' then LogColor(3,'[RESET LOAD] BEGIN') end
local AternixLoadOk,AternixLoadError=pcall(function()
'@
$suffix = @'

if type(LogColor)=='function' then
 LogColor(3,'[RESET LOAD] BODY COMPLETED ready='..tostring(ready))
 LogColor(3,'[RESET LOAD] logPath='..tostring(cfg.LogPath))
 local f,e=io.open(cfg.LogPath,'a')
 LogColor(3,'[RESET LOAD] io.open='..tostring(f)..' error='..tostring(e))
 if f then f:write('LOAD TRACE ready='..tostring(ready)..'\n');f:close() end
end
end)
if type(LogColor)=='function' then
 if AternixLoadOk then LogColor(3,'[RESET LOAD] OK')
 else LogColor(2,'[RESET LOAD] ERROR: '..tostring(AternixLoadError)) end
end
'@
$bytes = [Text.Encoding]::UTF8.GetBytes($prefix + "`r`n" + $text + "`r`n" + $suffix)
try {
    [IO.File]::WriteAllBytes($module,$bytes)
    $entry[0].AfterHash = (Get-FileHash -LiteralPath $module -Algorithm SHA256).Hash
    $state | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $statePath -Encoding UTF8
} catch {
    [IO.File]::WriteAllBytes($module,$old)
    [IO.File]::WriteAllBytes($statePath,$oldState)
    throw
}
Write-Host 'TRACE PRIPRAVEN. Dej Reload Script a vyfot radky [RESET LOAD] primo v okne GameServeru.' -ForegroundColor Green
Write-Host 'Herni pravidla zustala stejna. Obnovit.ps1 zustava pouzitelny.'
