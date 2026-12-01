. (Join-Path $PSScriptRoot 'Spolecne.ps1')
$statePath = Join-Path $PSScriptRoot 'stav-reset-system.json'
$state = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json
if ($state.Mode -ne 'Prepared') { throw 'Stav neni Prepared; nic se nemeni.' }
Assert-ServersStopped $state.ServerRoot
foreach ($entry in $state.Entries) {
    if ((Get-Hash $entry.Prepared) -ne $entry.AfterHash) { throw "Pripraveny soubor byl zmenen: $($entry.Prepared)" }
    if ($entry.Existed) {
        if (-not (Test-Path -LiteralPath $entry.Target) -or (Get-Hash $entry.Target) -ne $entry.BeforeHash) { throw "Aktivni soubor byl mezitim zmenen: $($entry.Target)" }
        if ((Get-Hash $entry.Backup) -ne $entry.BeforeHash) { throw "Zaloha byla zmenena: $($entry.Backup)" }
    } elseif (Test-Path -LiteralPath $entry.Target) { throw "Cil mezitim vznikl: $($entry.Target)" }
}
$applied = New-Object 'System.Collections.Generic.List[object]'
try {
    New-Item -ItemType Directory -Path $state.StateDirectory -Force | Out-Null
    foreach ($entry in $state.Entries) {
        # Include the target in rollback even if a write fails halfway through.
        $applied.Add($entry)
        [IO.File]::WriteAllBytes($entry.Target,[IO.File]::ReadAllBytes($entry.Prepared))
        if ((Get-Hash $entry.Target) -ne $entry.AfterHash) { throw "Overeni zapisu selhalo: $($entry.Target)" }
    }
    $state.Mode = 'Active'
    $state | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $statePath -Encoding UTF8
} catch {
    for ($i=$applied.Count-1; $i -ge 0; $i--) { Restore-Entry $applied[$i] }
    throw
}
Write-Host 'AKTIVOVANO. Spust znovu GameServer a GameServerCS.' -ForegroundColor Green
Write-Host 'Over log Data\Script\AternixResetSystem.log: ready=true.'
Write-Host 'Prvni test proved na testovaci postave: /reset, stav bodu, odhlaseni a opetovne prihlaseni.'
