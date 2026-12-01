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
if ([Text.Encoding]::UTF8.GetString($old).Contains('ATERNIX_RUNTIME_CHECK_01')) { throw 'Runtime kontrola uz je pripravena. Dej Reload Script.' }
$backupDir = 'C:\Tools\AternixResetRuntimeBackups'
New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
$backup = Join-Path $backupDir ((Get-Date -Format 'yyyyMMdd-HHmmss') + '-AternixResetSystem.lua')
Copy-Item -LiteralPath $module -Destination $backup
$append = @'

-- ATERNIX_RUNTIME_CHECK_01: read-only initialization report; no native functions called.
pcall(function()
 local lines={'ATERNIX RESET RUNTIME CHECK 01','ready='..tostring(ready)}
 local function put(k,v) lines[#lines+1]=k..'='..tostring(v) end
 put('LogPath',string.format('%q',tostring(cfg.LogPath)))
 put('StateDirectory',string.format('%q',tostring(cfg.StateDirectory)))
 put('os',type(os))
 put('os.date',type(os)=='table' and type(os.date) or 'missing')
 put('os.remove',type(os)=='table' and type(os.remove) or 'missing')
 put('os.rename',type(os)=='table' and type(os.rename) or 'missing')
 for _,name in ipairs(required) do
  if type(_G[name])~='function' then put('MISSING_API',name) end
 end
 local f,err,code=io.open(cfg.LogPath,'a')
 put('configured_log_open',f and 'OK' or err)
 put('configured_log_error_code',code)
 if f then f:write('RUNTIME CHECK ready='..tostring(ready)..'\n');f:close() end
 local stateFile,stateErr,stateCode=io.open(cfg.StateDirectory..'_runtime_check.tmp','w')
 put('state_open',stateFile and 'OK' or stateErr)
 put('state_error_code',stateCode)
 if stateFile then stateFile:write('read-only initialization check\n');stateFile:close() end
 for _,destination in ipairs({
  'C:/MU ONLINE/MuServer_Season_6_Update_42/Data/Script/AternixResetRuntime.log',
  'C:/Tools/AternixResetRuntime.log'
 }) do
  local report=io.open(destination,'w')
  if report then report:write(table.concat(lines,'\n'),'\n');report:close() end
 end
end)
'@
$extra = [Text.Encoding]::ASCII.GetBytes($append)
$bytes = New-Object byte[] ($old.Length + $extra.Length)
[Array]::Copy($old,0,$bytes,0,$old.Length)
[Array]::Copy($extra,0,$bytes,$old.Length,$extra.Length)
try {
    [IO.File]::WriteAllBytes($module,$bytes)
    $entry[0].AfterHash = (Get-FileHash -LiteralPath $module -Algorithm SHA256).Hash
    $state | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $statePath -Encoding UTF8
} catch {
    [IO.File]::WriteAllBytes($module,$old)
    [IO.File]::WriteAllBytes($statePath,$oldState)
    throw
}
Write-Host 'KONTROLA PRIPRAVENA. V beznem GameServeru dej Reload Script.' -ForegroundColor Green
Write-Host 'Herni pravidla, body, pocitadla, Zen ani GP se nemenily. Obnovit.ps1 zustava pouzitelny.'
Write-Host 'Pak posli Data\Script\AternixResetRuntime.log, pripadne C:\Tools\AternixResetRuntime.log.'
