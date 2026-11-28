. (Join-Path $PSScriptRoot 'Spolecne.ps1')
Assert-Administrator
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$package = Get-Package
$state = Get-State
if ($state.phase -ne 'prepared') { throw "Patch neni ve stavu prepared: $($state.phase)" }
$activePath = Join-Path $script:UpdateRoot 'manifest.json'
if ((Get-Sha $activePath) -ne $state.previousManifestHash) { throw 'Aktivni manifest se po priprave zmenil.' }
Assert-OldTargets $state
$before = Read-Json (Join-Path $state.backup 'manifest.before.json')
foreach ($entry in $before.files) { Assert-File (Local-Path (Join-Path $script:UpdateRoot 'files') $entry.path) $entry }
$next = Read-Json (Join-Path $state.backup 'manifest.next.json')
Assert-Manifest $next
$changed = @{}
foreach ($entry in $package.files) { $changed[[string]$entry.path] = $true; Assert-File (Local-Path $state.stage $entry.path) $entry }
$temp = Join-Path ([IO.Path]::GetTempPath()) ('aternix-verify-' + [guid]::NewGuid().ToString('N') + '.bin')
try {
    # Download every future entry through IIS. Changed entries use staging URLs.
    foreach ($entry in $next.files) {
        $relative = [string]$entry.path
        if ($changed.ContainsKey($relative)) { $relative = $state.stageRelative + '/' + $relative }
        $escaped = (($relative.Split('/') | ForEach-Object { [Uri]::EscapeDataString($_) }) -join '/')
        $url = 'https://patch.aternixmu.eu/files/' + $escaped + '?verify=' + [guid]::NewGuid().ToString('N')
        Invoke-WebRequest -Uri $url -OutFile $temp -UseBasicParsing -TimeoutSec 30
        Assert-File $temp $entry
        Write-Host "HTTPS OK: $($entry.path)" -ForegroundColor Green
    }
} finally { if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Force } }
# No public activation has occurred yet. Check again after network verification.
if ((Get-Sha $activePath) -ne $state.previousManifestHash) { throw 'Manifest se behem HTTPS kontroly zmenil.' }
Assert-OldTargets $state
foreach ($entry in $package.files) { Assert-File (Local-Path $state.stage $entry.path) $entry }
foreach ($entry in $before.files) { Assert-File (Local-Path (Join-Path $script:UpdateRoot 'files') $entry.path) $entry }
$state.phase = 'activating'; Write-JsonAtomic (Join-Path $PSScriptRoot 'stav.json') $state
try {
    # The launcher honors ready=false; pause new downloads during the short switch.
    $busy = Read-Json (Join-Path $state.backup 'manifest.before.json'); $busy.ready = $false
    Write-JsonAtomic $activePath $busy
    $state.busyManifestHash = Get-Sha $activePath
    Write-JsonAtomic (Join-Path $PSScriptRoot 'stav.json') $state
    foreach ($entry in $package.files) {
        Copy-Atomic (Local-Path $state.stage $entry.path) (Local-Path (Join-Path $script:UpdateRoot 'files') $entry.path)
    }
    foreach ($entry in $next.files) { Assert-File (Local-Path (Join-Path $script:UpdateRoot 'files') $entry.path) $entry }
    if ((Get-Sha $activePath) -ne $state.busyManifestHash) { throw 'Manifest byl behem aktivace zmenen jinym procesem.' }
    Copy-Atomic (Join-Path $state.backup 'manifest.next.json') $activePath
    if ((Get-Sha $activePath) -ne $state.nextManifestHash) { throw 'Nesouhlasi aktivovany manifest.' }
    $state.phase = 'active'; Write-JsonAtomic (Join-Path $PSScriptRoot 'stav.json') $state
} catch {
    $originalError = $_
    try { Restore-PatchState $state; Write-Host 'Pri chybe byl obnoven predchozi patch.' -ForegroundColor Yellow }
    catch { Write-Host "Automaticka obnova se zastavila: $($_.Exception.Message). Zaloha: $($state.backup). Pouzijte Obnovit.ps1 po kontrole." -ForegroundColor Red }
    throw $originalError
}
Write-Host "PATCH AKTIVNI: $($next.version), $(@($next.files).Count) souboru v manifestu." -ForegroundColor Green
Write-Host 'Na domacim PC ted spustte launcher. Druha aktualizace ma stahnout 0 souboru.'
