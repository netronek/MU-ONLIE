$ErrorActionPreference = 'Stop'
$script:UpdateRoot = 'C:\AternixUpdates'
$script:PatchHome = $PSScriptRoot
function Assert-Administrator {
    $who = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($who)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Spustte Windows PowerShell jako spravce.' }
}
function Get-Sha([string]$Path) { return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant() }
function Read-Json([string]$Path) { return (Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json) }
function Assert-RelativePath([string]$Path) {
    if ($Path -notmatch '^[A-Za-z0-9_./-]+$' -or $Path.Contains('\') -or $Path.StartsWith('/')) { throw "Nepovolena cesta: $Path" }
    foreach ($part in $Path.Split('/')) { if ($part -eq '' -or $part -eq '.' -or $part -eq '..') { throw "Nepovolena cesta: $Path" } }
}
function Local-Path([string]$Base, [string]$Relative) { Assert-RelativePath $Relative; return (Join-Path $Base $Relative.Replace('/', '\')) }
function Assert-Entry($Entry) {
    Assert-RelativePath ([string]$Entry.path)
    if ($Entry.sha256 -notmatch '^[a-fA-F0-9]{64}$' -or $null -eq $Entry.size -or [long]$Entry.size -lt 0) { throw "Neplatny zaznam: $($Entry.path)" }
}
function Assert-File([string]$Path, $Entry) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Chybi soubor: $Path" }
    if ((Get-Item -LiteralPath $Path).Length -ne [long]$Entry.size -or (Get-Sha $Path) -ne $Entry.sha256) { throw "Nesouhlasi velikost nebo SHA256: $Path" }
}
function Assert-Manifest($Manifest) {
    if ($null -eq $Manifest.version -or $null -eq $Manifest.ready -or @($Manifest.files).Count -eq 0) { throw 'Neplatny manifest launcheru.' }
    $seen = @{}
    foreach ($entry in $Manifest.files) {
        Assert-Entry $entry
        if ($seen.ContainsKey([string]$entry.path)) { throw "Duplicitni cesta: $($entry.path)" }
        $seen[[string]$entry.path] = $true
    }
}
function Write-JsonAtomic([string]$Path, $Object) {
    $tmp = $Path + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    try {
        $utf8 = New-Object System.Text.UTF8Encoding($false)
        [IO.File]::WriteAllText($tmp, ($Object | ConvertTo-Json -Depth 30), $utf8)
        if (Test-Path -LiteralPath $Path) {
            $swapBackup = $Path + '.' + [guid]::NewGuid().ToString('N') + '.swap-backup'
            [IO.File]::Replace($tmp, $Path, $swapBackup)
            Remove-Item -LiteralPath $swapBackup -Force -ErrorAction SilentlyContinue
        } else { [IO.File]::Move($tmp, $Path) }
    } finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force } }
}
function Copy-Atomic([string]$Source, [string]$Target) {
    $dir = Split-Path -Parent $Target
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $tmp = $Target + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    try {
        [IO.File]::Copy($Source, $tmp, $false)
        if (Test-Path -LiteralPath $Target) {
            $swapBackup = $Target + '.' + [guid]::NewGuid().ToString('N') + '.swap-backup'
            [IO.File]::Replace($tmp, $Target, $swapBackup)
            Remove-Item -LiteralPath $swapBackup -Force -ErrorAction SilentlyContinue
        } else { [IO.File]::Move($tmp, $Target) }
    } finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force } }
}
function Get-Package {
    $p = Read-Json (Join-Path $script:PatchHome 'patch-manifest.json')
    if ($p.version -ne 'tier-jewels-1' -or @($p.files).Count -ne 17) { throw 'Neocekavany patch.' }
    $seen = @{}
    foreach ($entry in $p.files) {
        Assert-Entry $entry
        if ($seen.ContainsKey([string]$entry.path)) { throw 'Duplicitni polozka balicku.' }
        $seen[[string]$entry.path] = $true
        Assert-File (Local-Path (Join-Path $script:PatchHome 'files') $entry.path) $entry
    }
    return $p
}
function Get-State {
    $state = Read-Json (Join-Path $script:PatchHome 'stav.json')
    if ($state.version -ne 'tier-jewels-1' -or $state.root -ne $script:UpdateRoot) { throw 'Neplatny stav pripravy.' }
    if ((Get-Sha (Join-Path $script:PatchHome 'patch-manifest.json')) -ne $state.packageHash) { throw 'Balicek se po priprave zmenil.' }
    if ((Get-Sha (Join-Path $state.backup 'manifest.before.json')) -ne $state.previousManifestHash) { throw 'Zaloha manifestu se zmenila.' }
    if ((Get-Sha (Join-Path $state.backup 'manifest.next.json')) -ne $state.nextManifestHash) { throw 'Pripraveny manifest se zmenil.' }
    return $state
}
function Assert-OldTargets($State) {
    foreach ($entry in $State.targets) {
        $path = Local-Path (Join-Path $script:UpdateRoot 'files') $entry.path
        if ($entry.existed) {
            Assert-File $path ([pscustomobject]@{size=$entry.oldSize;sha256=$entry.oldHash})
        } elseif (Test-Path -LiteralPath $path) { throw "Cil mezitim vznikl: $($entry.path)" }
    }
}
function Restore-Targets($State) {
    # Validate every backup and every current target before changing anything.
    foreach ($entry in $State.targets) {
        if ($entry.existed) { Assert-File (Local-Path (Join-Path $State.backup 'files') $entry.path) ([pscustomobject]@{size=$entry.oldSize;sha256=$entry.oldHash}) }
        $target = Local-Path (Join-Path $script:UpdateRoot 'files') $entry.path
        if (Test-Path -LiteralPath $target) {
            $hash = Get-Sha $target
            if ($hash -ne $entry.newHash -and (-not $entry.existed -or $hash -ne $entry.oldHash)) { throw "Cil obsahuje pozdejsi upravu, obnova zastavena: $($entry.path)" }
        } elseif ($entry.existed) { throw "Drive existujici cil chybi: $($entry.path)" }
    }
    foreach ($entry in $State.targets) {
        $target = Local-Path (Join-Path $script:UpdateRoot 'files') $entry.path
        if ($entry.existed) { Copy-Atomic (Local-Path (Join-Path $State.backup 'files') $entry.path) $target }
        elseif (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $target -Force }
    }
}
function Restore-PatchState($State) {
    $active = Join-Path $script:UpdateRoot 'manifest.json'
    $hash = Get-Sha $active
    if ($hash -ne $State.previousManifestHash -and $hash -ne $State.nextManifestHash -and $hash -ne $State.busyManifestHash) { throw 'Manifest obsahuje pozdejsi upravu. Obnova zastavena.' }
    # Validate restoration before pausing downloads.
    foreach ($entry in $State.targets) {
        if ($entry.existed) { Assert-File (Local-Path (Join-Path $State.backup 'files') $entry.path) ([pscustomobject]@{size=$entry.oldSize;sha256=$entry.oldHash}) }
        $target = Local-Path (Join-Path $script:UpdateRoot 'files') $entry.path
        if (Test-Path -LiteralPath $target) {
            $fileHash = Get-Sha $target
            if ($fileHash -ne $entry.newHash -and (-not $entry.existed -or $fileHash -ne $entry.oldHash)) { throw "Cil byl pozdeji zmenen: $($entry.path)" }
        } elseif ($entry.existed) { throw "Chybi cil: $($entry.path)" }
    }
    $busy = Read-Json (Join-Path $State.backup 'manifest.before.json'); $busy.ready = $false
    Write-JsonAtomic $active $busy
    $State.busyManifestHash = Get-Sha $active
    Write-JsonAtomic (Join-Path $script:PatchHome 'stav.json') $State
    Restore-Targets $State
    Copy-Atomic (Join-Path $State.backup 'manifest.before.json') $active
    if ((Get-Sha $active) -ne $State.previousManifestHash) { throw 'Nesouhlasi obnoveny manifest.' }
    $State.phase = 'rolledback'; Write-JsonAtomic (Join-Path $script:PatchHome 'stav.json') $State
}
