. (Join-Path $PSScriptRoot 'Spolecne.ps1')
Assert-Administrator
if (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'stav.json')) { throw 'Tato slozka uz byla pouzita. Pouzijte Aktivovat.ps1 nebo novou rozbalenou slozku.' }
$package = Get-Package
$activePath = Join-Path $script:UpdateRoot 'manifest.json'
$beforeHash = Get-Sha $activePath
$current = Read-Json $activePath
Assert-Manifest $current
if ($current.ready -ne $true) { throw 'Aktualizace uz jsou pozastavene. Nejdrive zkontrolujte aktivni manifest.' }
foreach ($entry in $current.files) { Assert-File (Local-Path (Join-Path $script:UpdateRoot 'files') $entry.path) $entry }
$oldByPath = @{}
foreach ($entry in $current.files) { $oldByPath[[string]$entry.path] = $entry }
if (-not $oldByPath.ContainsKey('main.premium')) { throw 'Aktivni manifest neobsahuje ocekavany main.premium. Nutna kontrola.' }
foreach ($entry in $package.files) {
    if ($oldByPath.ContainsKey([string]$entry.path)) {
        $allowed = $package.allowedPreviousHashes.PSObject.Properties[[string]$entry.path].Value
        if (@($allowed) -notcontains $oldByPath[[string]$entry.path].sha256) { throw "Neznama novejsi verze ciloveho souboru: $($entry.path)" }
    }
}
$backup = Join-Path 'C:\Tools\AternixPatchBackups' ('tier-jewels-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $backup -Force | Out-Null
Copy-Item -LiteralPath $activePath -Destination (Join-Path $backup 'manifest.before.json')
$stageRelative = '_tier-jewels-1-' + [guid]::NewGuid().ToString('N')
$stage = Local-Path (Join-Path $script:UpdateRoot 'files') $stageRelative
$targets = @()
foreach ($entry in $package.files) {
    $target = Local-Path (Join-Path $script:UpdateRoot 'files') $entry.path
    $existed = Test-Path -LiteralPath $target -PathType Leaf
    $oldHash = $null; $oldSize = $null
    if ($existed) {
        $oldHash = Get-Sha $target; $oldSize = (Get-Item -LiteralPath $target).Length
        $saved = Local-Path (Join-Path $backup 'files') $entry.path
        Copy-Atomic $target $saved
    }
    $targets += [pscustomobject]@{path=$entry.path;existed=[bool]$existed;oldHash=$oldHash;oldSize=$oldSize;newHash=$entry.sha256;newSize=$entry.size}
    Copy-Atomic (Local-Path (Join-Path $PSScriptRoot 'files') $entry.path) (Local-Path $stage $entry.path)
    Assert-File (Local-Path $stage $entry.path) $entry
}
# Merge into the actual current manifest, preserving unknown unrelated entries and metadata.
$newByPath = @{}
foreach ($entry in $package.files) { $newByPath[[string]$entry.path] = $entry }
$merged = @()
foreach ($entry in $current.files) {
    if ($newByPath.ContainsKey([string]$entry.path)) { $merged += $newByPath[[string]$entry.path]; $newByPath.Remove([string]$entry.path) }
    else { $merged += $entry }
}
foreach ($entry in $package.files) { if ($newByPath.ContainsKey([string]$entry.path)) { $merged += $entry } }
$current.files = $merged; $current.version = $package.version; $current.ready = $true
Assert-Manifest $current
$nextPath = Join-Path $backup 'manifest.next.json'
Write-JsonAtomic $nextPath $current
if ((Get-Sha $activePath) -ne $beforeHash -or (Get-Sha (Join-Path $backup 'manifest.before.json')) -ne $beforeHash) { throw 'Manifest se behem pripravy zmenil. Nic nebylo aktivovano.' }
$state = [pscustomobject]@{version=$package.version;root=$script:UpdateRoot;backup=$backup;stage=$stage;stageRelative=$stageRelative;packageHash=(Get-Sha (Join-Path $PSScriptRoot 'patch-manifest.json'));previousManifestHash=$beforeHash;nextManifestHash=(Get-Sha $nextPath);phase='prepared';busyManifestHash=$null;targets=$targets}
Assert-OldTargets $state
Write-JsonAtomic (Join-Path $PSScriptRoot 'stav.json') $state
Write-Host "PRIPRAVENO: $(@($package.files).Count) payloadu, novy manifest $(@($merged).Count) souboru." -ForegroundColor Green
Write-Host 'Aktivni manifest a aktivni soubory zustaly beze zmeny.'
Write-Host "Zaloha: $backup"
Write-Host 'Dalsi krok: Aktivovat.ps1 ze stejne slozky.'
