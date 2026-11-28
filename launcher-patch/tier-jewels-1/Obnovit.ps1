. (Join-Path $PSScriptRoot 'Spolecne.ps1')
Assert-Administrator
$null = Get-Package
$state = Get-State
if ($state.phase -eq 'rolledback') { Write-Host 'Patch uz byl obnoven.'; return }
if (@('prepared','activating','active') -notcontains $state.phase) { throw 'Neznamy stav patche.' }
Restore-PatchState $state
Write-Host 'PREDCHOZI PATCH OBNOVEN. Hraci znovu spusti launcher.' -ForegroundColor Green
