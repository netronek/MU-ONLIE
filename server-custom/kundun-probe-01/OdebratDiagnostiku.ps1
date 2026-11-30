$ErrorActionPreference = 'Stop'
$root = 'C:\MU ONLINE\MuServer_Season_6_Update_42\Data\Script'
$s = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'stav.json') -Raw | ConvertFrom-Json
$main = Join-Path $root 'ScriptMain.lua'
$probe = Join-Path $root 'Scripts\AternixKundunProbe.lua'
if ((Get-FileHash -LiteralPath $main -Algorithm SHA256).Hash -ne $s.mainHash) { throw 'ScriptMain byl pozdeji zmenen; automaticka obnova zastavena.' }
if ((Get-FileHash -LiteralPath $probe -Algorithm SHA256).Hash -ne $s.probeHash) { throw 'Diagnostika byla pozdeji zmenena.' }
Copy-Item -LiteralPath (Join-Path $s.backup 'ScriptMain.lua') -Destination $main -Force
if ($s.probeExisted) { Copy-Item -LiteralPath (Join-Path $s.backup 'AternixKundunProbe.lua') -Destination $probe -Force }
else { Remove-Item -LiteralPath $probe -Force }
Write-Host 'Diagnostika odebrana. Provedte Reload Script.' -ForegroundColor Green
