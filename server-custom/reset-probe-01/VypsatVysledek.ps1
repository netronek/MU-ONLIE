$ErrorActionPreference = 'Stop'
$dataRoot = 'C:\MU ONLINE\MuServer_Season_6_Update_42\Data'
$logPath = Join-Path $dataRoot 'Script\AternixResetProbe.log'
if (-not (Test-Path -LiteralPath $logPath)) { throw 'Log jeste neni vytvoren. Proved Reload Script v beznem GameServeru.' }
Get-Content -LiteralPath $logPath
Write-Host '--- SOUBORY S DEFINICI PRIKAZU A ZAKLADU CLASS ---'
Get-ChildItem -LiteralPath $dataRoot -Recurse -File |
    Where-Object { $_.Name -in @('Command.txt', 'DefaultClassInfo.txt') } |
    Select-Object -ExpandProperty FullName
Write-Host '--- NASTAVENI BODU ZA LEVEL (POUZE CTENI) ---'
Get-ChildItem -LiteralPath $dataRoot -Recurse -File |
    Where-Object { $_.Extension -in @('.txt', '.dat') -and $_.Length -lt 262144 } |
    Select-String -Pattern '\bLevelUpPoint(?:DW|DK|FE|MG|DL|SU|RF)?\b|\bPlusStatPoint\b' |
    Select-Object Path, LineNumber, Line |
    Format-List
