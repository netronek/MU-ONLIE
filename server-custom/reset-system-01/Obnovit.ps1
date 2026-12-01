. (Join-Path $PSScriptRoot 'Spolecne.ps1')
$statePath = Join-Path $PSScriptRoot 'stav-reset-system.json'
$state = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json
if ($state.Mode -eq 'Restored') { throw 'Konfigurace uz byla obnovena.' }
if ($state.Mode -eq 'Prepared') {
    $state.Mode = 'Restored'
    $state | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $statePath -Encoding UTF8
    Write-Host 'Priprava zrusena; aktivni konfigurace nebyla zmenena.'
    return
}
Assert-ServersStopped $state.ServerRoot
foreach ($entry in $state.Entries) {
    if (-not (Test-Path -LiteralPath $entry.Target) -or (Get-Hash $entry.Target) -ne $entry.AfterHash) { throw "Soubor byl po instalaci upraven; obnoveni zastaveno: $($entry.Target)" }
    if ($entry.Existed -and (Get-Hash $entry.Backup) -ne $entry.BeforeHash) { throw "Nesedi zaloha: $($entry.Backup)" }
}
foreach ($entry in $state.Entries) { Restore-Entry $entry }
$state.Mode = 'Restored'
$state | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $statePath -Encoding UTF8
Write-Host 'Puvodni konfigurace obnovena. Spust GameServer a GameServerCS.' -ForegroundColor Green
Write-Host 'Jiz provedene resety/GR ani body postav se tim NEVRACEJI. Herni stavove zaznamy zustaly zachovany.'
