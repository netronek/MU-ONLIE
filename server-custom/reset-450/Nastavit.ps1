param(
    [string]$ServerRoot = 'C:\MU ONLINE\MuServer_Season_6_Update_42',
    [string]$InstallFolder = 'C:\Tools\AternixResetSystem01',
    [string]$BackupFolder = 'C:\Tools\AternixReset450Backups'
)
$ErrorActionPreference = 'Stop'
$statePath = Join-Path $InstallFolder 'stav-reset-system.json'
$oldState = [IO.File]::ReadAllBytes($statePath)
$state = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json
if ($state.Mode -ne 'Active') { throw 'Resetovy system neni Active. Nic se nemeni.' }
$hashes = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'payload-hashes.json') -Raw | ConvertFrom-Json
foreach ($p in $hashes.PSObject.Properties) {
    $path = Join-Path (Join-Path $PSScriptRoot 'files') $p.Name
    if (-not (Test-Path -LiteralPath $path) -or (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $p.Value) { throw "Nesedi obsah balicku: $($p.Name)" }
}
$scriptRoot = Join-Path $ServerRoot 'Data\Script\Scripts'
$policy = Join-Path $scriptRoot 'AternixResetPolicy.lua'
$module = Join-Path $scriptRoot 'AternixResetSystem.lua'
$targets = @($policy,$module,
    (Join-Path $ServerRoot 'GameServer\Data\GameServerInfo - Command.dat'),
    (Join-Path $ServerRoot 'GameServerCS\Data\GameServerInfo - Command.dat'))
$encoding = [Text.Encoding]::GetEncoding(28591)
$changes = New-Object 'System.Collections.Generic.List[object]'
foreach ($target in $targets) {
    $entry = @($state.Entries | Where-Object { $_.Target -eq $target })
    if ($entry.Count -ne 1) { throw "Soubor neni jednoznacne v instalacnim stavu: $target" }
    if ((Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -ne $entry[0].AfterHash) { throw "Soubor byl mezitim upraven: $target. Nic se nemeni." }
    $before = [IO.File]::ReadAllBytes($target)
    if ($target -eq $policy -or $target -eq $module) {
        $after = [IO.File]::ReadAllBytes((Join-Path (Join-Path $PSScriptRoot 'files') ([IO.Path]::GetFileName($target))))
    } else {
        $text = $encoding.GetString($before)
        for ($al=0; $al -lt 4; $al++) {
            foreach ($rule in @(
                @{Key="CommandMasterResetReset_AL$al"; Old='50|75'; New='75'},
                @{Key="CommandResetLimit_AL$al"; Old='150|200'; New='150'}
            )) {
                $pattern = '(?m)^([\t ]*' + [regex]::Escape($rule.Key) + '[\t ]*=[\t ]*)(' + $rule.Old + ')([\t ]*)(?=\r?$|;)'
                if ([regex]::Matches($text,$pattern).Count -ne 1) { throw "Neocekavany klic $($rule.Key) v $target. Nic se nemeni." }
                $value = $rule.New
                $text = [regex]::Replace($text,$pattern,[Text.RegularExpressions.MatchEvaluator]{param($m) $m.Groups[1].Value + $value + $m.Groups[3].Value})
            }
        }
        $after = $encoding.GetBytes($text)
    }
    $changes.Add([pscustomobject]@{Target=$target;Before=$before;After=$after;Entry=$entry[0]})
}
$backupRoot = Join-Path $BackupFolder ((Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
[IO.File]::WriteAllBytes((Join-Path $backupRoot 'stav-before.json'),$oldState)
for ($i=0; $i -lt $changes.Count; $i++) {
    [IO.File]::WriteAllBytes((Join-Path $backupRoot ($i.ToString('000') + '-before.bin')),$changes[$i].Before)
}
try {
    foreach ($change in $changes) {
        [IO.File]::WriteAllBytes($change.Target,$change.After)
        $change.Entry.AfterHash = (Get-FileHash -LiteralPath $change.Target -Algorithm SHA256).Hash
    }
    $state | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $statePath -Encoding UTF8
} catch {
    foreach ($change in $changes) { [IO.File]::WriteAllBytes($change.Target,$change.Before) }
    [IO.File]::WriteAllBytes($statePath,$oldState)
    throw
}
Write-Host 'NASTAVENO: 75 / 100 / 125 / 150 resetu, celkem 450.' -ForegroundColor Green
Write-Host 'Body za reset: 300 pri 0-2 GR, 400 pri 3 GR. Zaklady: 10000 / 20000 / 40000.'
Write-Host 'Full: 3 GR + 150 resetu = 100000 bodu. EXP pravidla zustala stejna.'
Write-Host 'V obou serverech dej nejprve Reload Command a potom Reload Script. Behem toho neresetuj.'
Write-Host 'Existujici pocitadla a staty nebyly prepsany. Obnovit.ps1 zustava pouzitelny.'
Write-Host "Zaloha: $backupRoot"
