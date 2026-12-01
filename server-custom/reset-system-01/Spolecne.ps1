$ErrorActionPreference = 'Stop'
function Get-Hash([string]$Path) { (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash }
function Get-UniqueDataFile([string]$Root,[string]$Name) {
    $found = @(Get-ChildItem -LiteralPath $Root -Recurse -File -Filter $Name)
    if ($found.Count -ne 1) { throw "Ocekavan prave jeden soubor $Name pod $Root; nalezeno $($found.Count)." }
    $found[0].FullName
}
function Assert-ServersStopped([string]$Root) {
    if ($env:OS -ne 'Windows_NT') { return }
    $prefix = $Root.TrimEnd('\') + '\'
    $running = @(Get-CimInstance Win32_Process | Where-Object {
        $_.Name -like 'GameServer*.exe' -and (
            -not $_.ExecutablePath -or $_.ExecutablePath.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase)
        )
    })
    if ($running.Count -gt 0) {
        throw 'Pred aktivaci/obnovenim odhlas hrace a standardne ukonci GameServer i GameServerCS. Skript procesy sam nevypina.'
    }
}
function Restore-Entry($Entry) {
    if ($Entry.Existed) {
        Copy-Item -LiteralPath $Entry.Backup -Destination $Entry.Target -Force
    } elseif (Test-Path -LiteralPath $Entry.Target) {
        Remove-Item -LiteralPath $Entry.Target
    }
}
