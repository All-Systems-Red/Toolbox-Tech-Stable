#Requires -Version 5.1
<#
.SYNOPSIS
    Verification statique AST Windows PowerShell 5.1 et encodage UTF-8 BOM.
#>
[CmdletBinding()]
param()

if ($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1 -or $PSVersionTable.PSEdition -ne 'Desktop') { throw 'Windows PowerShell 5.1 requis.' }
$root = Split-Path -Path (Split-Path -Path $MyInvocation.MyCommand.Path -Parent) -Parent
# Cible ferme : 1 point d'entree + 12 modules + 2 scripts de tests.
# Ne pas parcourir recursivement Downloads ni des copies d'autres versions.
$expected = @(
    'Toolbox_Tech.ps1',
    'Modules\Core.ps1',
    'Modules\Utilities.ps1',
    'Modules\Users.ps1',
    'Modules\Hardware.ps1',
    'Modules\Diagnostic.ps1',
    'Modules\Network.ps1',
    'Modules\Maintenance.ps1',
    'Modules\Drivers.ps1',
    'Modules\Printers.ps1',
    'Modules\Microsoft365.ps1',
    'Modules\Backup.ps1',
    'Modules\Reports.ps1',
    'Tests\Toolbox_Tech.Tests.ps1',
    'Tests\Verify-StaticSyntax.ps1'
)
$errorsFound = 0
Write-Host "Racine controlee : $root"
$expectedPaths = @($expected | ForEach-Object { Join-Path $root $_ })
$ps1Files = @(foreach ($path in $expectedPaths) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        Write-Host "[MANQUANT] $path" -ForegroundColor Red
        $errorsFound++
        continue
    }
    Get-Item -LiteralPath $path -ErrorAction Stop
})
# Les scripts directs inattendus sont signales, pas executes ni analyses.
foreach ($dir in @($root, (Join-Path $root 'Modules'), (Join-Path $root 'Tests'))) {
    if (-not (Test-Path -LiteralPath $dir -PathType Container)) { continue }
    foreach ($extra in @(Get-ChildItem -LiteralPath $dir -Filter '*.ps1' -File -ErrorAction Stop)) {
        if ($extra.FullName -notin $expectedPaths) {
            Write-Host "[NON ATTENDU] $($extra.FullName)" -ForegroundColor Red
            $errorsFound++
        }
    }
}
Write-Host "Scripts attendus : $($expected.Count) ; trouves : $($ps1Files.Count)"


foreach ($file in $ps1Files) {
    $bytes = [System.IO.File]::ReadAllBytes($file.FullName)
    $hasBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
    if (-not $hasBom) {
        Write-Host "[BOM MANQUANT] $($file.FullName)" -ForegroundColor Yellow
        $errorsFound++
    }

    $tokens = $null
    $parseErrors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$parseErrors)
    if ($parseErrors -and $parseErrors.Count -gt 0) {
        Write-Host "[ERREUR AST] $($file.FullName)" -ForegroundColor Red
        foreach ($pe in $parseErrors) {
            Write-Host "   L$($pe.Extent.StartLineNumber): $($pe.Message)" -ForegroundColor Red
            $errorsFound++
        }
    }
    elseif ($hasBom) {
        Write-Host "[OK] $($file.Name) (AST + BOM)" -ForegroundColor Green
    }
}

$settingsPath = Join-Path -Path (Join-Path -Path $root -ChildPath 'Config') -ChildPath 'Settings.json'
try {
    [void](Get-Content -LiteralPath $settingsPath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop)
    Write-Host "[OK] Config\Settings.json valide" -ForegroundColor Green
}
catch {
    Write-Host "[ERREUR JSON] $settingsPath : $($_.Exception.Message)" -ForegroundColor Red
    $errorsFound++
}

if (Get-Module -ListAvailable -Name 'PSScriptAnalyzer') {
    Write-Host "`n--- PSScriptAnalyzer ---" -ForegroundColor Cyan
    $psa = @(Invoke-ScriptAnalyzer -Path (Join-Path -Path $root -ChildPath 'Modules') -Severity Error, Warning)
    $errorsFound += @($psa | Where-Object { $_.Severity -eq 'Error' }).Count
    $psa | Format-Table -AutoSize
}

if (-not (Get-Module -ListAvailable -Name 'PSScriptAnalyzer')) { Write-Warning 'PSScriptAnalyzer absent : analyse non realisee.' }
if ($errorsFound -gt 0) {
    Write-Host "`nECHEC : $errorsFound anomalie(s) detectee(s)." -ForegroundColor Red
    exit 1
}
Write-Host "`nSUCCES : Aucune erreur AST / BOM / JSON detectee." -ForegroundColor Green
exit 0
