param(
    [string]$ServerRoot = 'C:\MU ONLINE\MuServer_Season_6_Update_42',
    [string]$BackupRoot = 'C:\Tools\AternixResetSystemBackups'
)
. (Join-Path $PSScriptRoot 'Spolecne.ps1')
$statePath = Join-Path $PSScriptRoot 'stav-reset-system.json'
if (Test-Path -LiteralPath $statePath) { throw 'Balicek uz ma pripraveny stav. Pouzij Aktivovat.ps1 nebo Obnovit.ps1.' }
$dataRoot = Join-Path $ServerRoot 'Data'
if (-not (Test-Path -LiteralPath $dataRoot -PathType Container)) { throw "Nenalezena Data: $dataRoot" }
$manifest = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'package-hashes.json') -Raw | ConvertFrom-Json
foreach ($property in $manifest.PSObject.Properties) {
    $path = Join-Path $PSScriptRoot $property.Name
    if (-not (Test-Path -LiteralPath $path) -or (Get-Hash $path) -ne $property.Value) {
        throw "Nesedi obsah balicku: $($property.Name)"
    }
}
$patch = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'settings-patch.json') -Raw | ConvertFrom-Json
$destRoot = Join-Path $BackupRoot ((Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $destRoot -Force | Out-Null
$staged = Join-Path $destRoot 'prepared'
$original = Join-Path $destRoot 'original'
New-Item -ItemType Directory -Path $staged,$original -Force | Out-Null
$entries = New-Object 'System.Collections.Generic.List[object]'
function Stage-File([string]$Target,[byte[]]$Bytes) {
    $number = $entries.Count.ToString('000')
    $newPath = Join-Path $staged ($number + '.bin')
    $oldPath = Join-Path $original ($number + '.bin')
    $existed = Test-Path -LiteralPath $Target -PathType Leaf
    $beforeHash = $null
    if ($existed) { Copy-Item -LiteralPath $Target -Destination $oldPath; $beforeHash = Get-Hash $oldPath }
    [IO.File]::WriteAllBytes($newPath,$Bytes)
    $entries.Add([pscustomobject]@{
        Target=$Target; Existed=[bool]$existed; Backup=$oldPath; BeforeHash=$beforeHash
        Prepared=$newPath; AfterHash=(Get-Hash $newPath)
    })
}
# Latin-1 round trip preserves every original byte, including local Windows comments.
$encoding = [Text.Encoding]::GetEncoding(28591)
foreach ($server in @('GameServer','GameServerCS')) {
    foreach ($fileRule in $patch.PSObject.Properties) {
        $target = Join-Path (Join-Path $ServerRoot "$server\Data") $fileRule.Name
        if (-not (Test-Path -LiteralPath $target -PathType Leaf)) { throw "Chybi konfigurace: $target" }
        $text = $encoding.GetString([IO.File]::ReadAllBytes($target))
        foreach ($setting in $fileRule.Value.PSObject.Properties) {
            $pattern = '(?m)^([\t ]*' + [regex]::Escape($setting.Name) + '[\t ]*=[\t ]*)[^\r\n;]*'
            $count = [regex]::Matches($text,$pattern).Count
            if ($count -gt 1) { throw "Duplicitni klic $($setting.Name) v $target" }
            $replacementValue = [string]$setting.Value
            if ($count -eq 1) {
                $text = [regex]::Replace($text,$pattern,[Text.RegularExpressions.MatchEvaluator]{param($match) $match.Groups[1].Value + $replacementValue})
            } else {
                $header = '(?m)^\[GameServerInfo\][^\r\n]*'
                if ([regex]::Matches($text,$header).Count -ne 1) { throw "Chybi sekce GameServerInfo v $target" }
                $newLine = "`r`n" + $setting.Name + ' = ' + $replacementValue
                $text = [regex]::Replace($text,$header,[Text.RegularExpressions.MatchEvaluator]{param($match) $match.Value + $newLine})
            }
        }
        Stage-File $target ($encoding.GetBytes($text))
    }
}
foreach ($name in @('ResetTable.txt','MasterResetTable.txt','ExperienceTable.txt')) {
    $target = Get-UniqueDataFile $dataRoot $name
    Stage-File $target ([IO.File]::ReadAllBytes((Join-Path $PSScriptRoot "files\$name")))
}
$scriptRoot = Join-Path $dataRoot 'Script'
$mainPath = Join-Path $scriptRoot 'ScriptMain.lua'
$main = [IO.File]::ReadAllBytes($mainPath)
$text = $encoding.GetString($main)
if ($text -match 'AternixResetSystem') { throw 'Resetovy modul uz je v ScriptMain. Nebyla provedena aktivace.' }
if ($text -notmatch 'AternixTierJewels') { throw 'ScriptMain neobsahuje stavajici AternixTierJewels; posli aktualni verzi pred aktivaci.' }
foreach ($name in @('AternixResetPolicy.lua','AternixResetConfig.lua','AternixResetSystem.lua')) {
    $target = Join-Path $scriptRoot "Scripts\$name"
    if (Test-Path -LiteralPath $target) { throw "Novy modul uz existuje: $target" }
    $moduleBytes = [IO.File]::ReadAllBytes((Join-Path $PSScriptRoot "files\Script\Scripts\$name"))
    if ($name -eq 'AternixResetConfig.lua') {
        $moduleText = [Text.Encoding]::ASCII.GetString($moduleBytes)
        $logLua = (Join-Path $scriptRoot 'AternixResetSystem.log').Replace('\','\\').Replace("'","\'")
        $dirLua = ((Join-Path $scriptRoot 'AternixResetState') + [IO.Path]::DirectorySeparatorChar).Replace('\','\\').Replace("'","\'")
        $moduleText = [regex]::Replace($moduleText,"LogPath = '[^']*'",[Text.RegularExpressions.MatchEvaluator]{param($m) "LogPath = '$logLua'"})
        $moduleText = [regex]::Replace($moduleText,"StateDirectory = '[^']*'",[Text.RegularExpressions.MatchEvaluator]{param($m) "StateDirectory = '$dirLua'"})
        $moduleBytes = [Text.Encoding]::UTF8.GetBytes($moduleText)
    }
    Stage-File $target $moduleBytes
}
$append = [Text.Encoding]::ASCII.GetBytes("`r`nrequire('Scripts\\AternixResetSystem')`r`n")
$bytes = New-Object byte[] ($main.Length + $append.Length)
[Array]::Copy($main,0,$bytes,0,$main.Length)
[Array]::Copy($append,0,$bytes,$main.Length,$append.Length)
Stage-File $mainPath $bytes
$state = [ordered]@{
    Version=1; Mode='Prepared'; ServerRoot=$ServerRoot; BackupRoot=$destRoot
    StateDirectory=(Join-Path $scriptRoot 'AternixResetState'); Entries=@($entries.ToArray())
}
$state | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $statePath -Encoding UTF8
Write-Host 'PRIPRAVENO. Aktivni konfigurace zatim nebyla zmenena.' -ForegroundColor Green
Write-Host "Zaloha a pripravene soubory: $destRoot"
Write-Host 'Pro aktivaci ukonci GameServer i GameServerCS a spust Aktivovat.ps1.'
