param(
    [string]$ServerRoot = 'C:\MU ONLINE\MuServer_Season_6_Update_42',
    [string]$InstallFolder = 'C:\Tools\AternixResetSystem01',
    [string]$BackupFolder = 'C:\Tools\AternixReset75Backups'
)
$ErrorActionPreference = 'Stop'
$statePath = Join-Path $InstallFolder 'stav-reset-system.json'
$oldState = [IO.File]::ReadAllBytes($statePath)
$state = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json
if ($state.Mode -ne 'Active') { throw 'Resetovy system neni Active. Nic se nemeni.' }
$policy = Join-Path $ServerRoot 'Data\Script\Scripts\AternixResetPolicy.lua'
$targets = @(
    $policy,
    (Join-Path $ServerRoot 'GameServer\Data\GameServerInfo - Command.dat'),
    (Join-Path $ServerRoot 'GameServerCS\Data\GameServerInfo - Command.dat')
)
$encoding = [Text.Encoding]::GetEncoding(28591)
$changes = New-Object 'System.Collections.Generic.List[object]'
foreach ($target in $targets) {
    $entry = @($state.Entries | Where-Object { $_.Target -eq $target })
    if ($entry.Count -ne 1) { throw "Soubor neni jednoznacne v instalacnim stavu: $target" }
    if ((Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -ne $entry[0].AfterHash) { throw "Soubor byl mezitim upraven: $target. Nic se nemeni." }
    $before = [IO.File]::ReadAllBytes($target)
    $text = $encoding.GetString($before)
    if ($target -eq $policy) {
        $pattern = '\[0\]\s*=\s*(50|75)\s*,\s*\[1\]\s*=\s*100'
        if ([regex]::Matches($text,$pattern).Count -ne 1) { throw 'Neocekavany format tabulky limitu. Nic se nemeni.' }
        $text = [regex]::Replace($text,$pattern,'[0]=75,[1]=100')
    } else {
        for ($al=0; $al -lt 4; $al++) {
            $pattern = '(?m)^([\t ]*CommandMasterResetReset_AL' + $al + '[\t ]*=[\t ]*)(50|75)([\t ]*)(?=\r?$|;)'
            if ([regex]::Matches($text,$pattern).Count -ne 1) { throw "Neocekavany pozadavek GR pro AL$al v $target. Nic se nemeni." }
            $text = [regex]::Replace($text,$pattern,[Text.RegularExpressions.MatchEvaluator]{param($m) $m.Groups[1].Value + '75' + $m.Groups[3].Value})
        }
    }
    $changes.Add([pscustomobject]@{Target=$target;Before=$before;After=$encoding.GetBytes($text);Entry=$entry[0]})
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
Write-Host 'NASTAVENO: prvni GR vyzaduje 75 resetu. Zaklad po 1 GR zustava 10000 bodu.' -ForegroundColor Green
Write-Host 'V obou serverech dej nejprve Reload Command a potom Reload Script.'
Write-Host 'Existujici GR, resety ani staty se nemenily. Obnovit.ps1 zustava pouzitelny.'
Write-Host "Zaloha: $backupRoot"
