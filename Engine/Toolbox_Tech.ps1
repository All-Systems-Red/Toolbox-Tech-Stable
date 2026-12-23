#Requires -Version 5.1
<#
.SYNOPSIS
    Point d'entree principal - Toolbox Tech v2.1 (Lots 1 a 5).
.DESCRIPTION
    Charge les modules dans l'ordre des dependances, initialise le contexte
    (Settings.json, droits admin, utilisateur cible vs admin distinct) et
    affiche le menu interactif complet avec elevation UAC contextuelle.
    Compatible Windows PowerShell 5.1 uniquement. Encodage : UTF-8 avec BOM.
#>
[CmdletBinding()]
param(
    [string]$ConfigPath = '',
    [string]$TargetUserSid = '',
    [switch]$Elevate,
    [switch]$NoMenu
)

$ErrorActionPreference = 'Stop'
$BaseDir = Split-Path -Path $MyInvocation.MyCommand.Path -Parent
if ($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1 -or $PSVersionTable.PSEdition -ne 'Desktop') { throw 'Windows PowerShell 5.1 requis.' }
if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) { throw 'Utiliser Windows PowerShell natif 64 bits.' }
# Cette garde reste dans le point d'entree, avant tout chargement de module.
function Assert-ToolboxAdministrativeAcl {
    param([Parameter(Mandatory=$true)]$Acl,[Parameter(Mandatory=$true)][string]$Path)
    $privileged = @('S-1-5-18','S-1-5-32-544','S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464')
    $ownerSid = $Acl.GetOwner([Security.Principal.SecurityIdentifier]).Value
    if ($ownerSid -notin $privileged) { throw "Proprietaire non administratif : $Path" }
    $descriptor = [Security.AccessControl.RawSecurityDescriptor]::new($Acl.GetSecurityDescriptorBinaryForm(),0)
    if ($null -eq $descriptor.DiscretionaryAcl) { throw "DACL absente/refusee : $Path" }
    # SID natifs : ne pas passer par la resolution des noms (AppContainer, SID orphelins).
    $rules = $Acl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier])
    # Les valeurs GENERIC_* ne figurent pas dans FileSystemRights.
    # Leur conversion vers cette enumeration echoue sous Windows PowerShell 5.1.
    # FileSystemRights est un Int32 signe ; conserver tous les bits du masque.
    [int]$forbiddenMask = 0x500D0156
    foreach ($ace in $rules) {
        if ($ace.AccessControlType -ne 'Allow' -or ($ace.PropagationFlags -band [Security.AccessControl.PropagationFlags]::InheritOnly)) { continue }
        $sid = $ace.IdentityReference.Value
        # Droits d'ecriture/suppression/ACL + GENERIC_WRITE et GENERIC_ALL.
        [int]$accessMask = $ace.FileSystemRights
        if ($sid -notin $privileged -and (($accessMask -band $forbiddenMask) -ne 0)) {
            throw "ACL d ecriture non administrative : $Path (SID $sid)"
        }
    }
}
function Assert-ToolboxInstalledItem {
    param([Parameter(Mandatory=$true)][string]$Path)
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw "Installation redirigee refusee : $Path" }
    Assert-ToolboxAdministrativeAcl -Acl (Get-Acl -LiteralPath $Path -ErrorAction Stop) -Path $Path
}
$principal = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
$isElevated = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if ($isElevated) {
    $expected = Join-Path ([Environment]::GetFolderPath('ProgramFiles')) 'ToolboxTech'
    if (-not $BaseDir.Equals($expected,[StringComparison]::OrdinalIgnoreCase)) { throw "Execution elevee refusee hors dossier installe : $expected" }
    foreach ($p in @((Split-Path $expected -Parent), $expected, (Join-Path $expected 'Modules'), (Join-Path $expected 'Config'), (Join-Path $expected 'Config\Settings.json'), $MyInvocation.MyCommand.Path)) {
        Assert-ToolboxInstalledItem -Path $p
    }
}
$ModulesDir = Join-Path -Path $BaseDir -ChildPath 'Modules' 

$moduleLoadOrder = @(
    'Core.ps1',
    'Utilities.ps1',
    'Users.ps1',
    'Hardware.ps1',
    'Diagnostic.ps1',
    'Network.ps1',
    'Maintenance.ps1',
    'Drivers.ps1',
    'Printers.ps1',
    'Microsoft365.ps1',
    'Backup.ps1',
    'Reports.ps1'
)

foreach ($mod in $moduleLoadOrder) {
    $modPath = Join-Path -Path $ModulesDir -ChildPath $mod
    if (-not (Test-Path -LiteralPath $modPath)) {
        Write-Host "[ERREUR FATALE] Module manquant : $modPath" -ForegroundColor Red
        exit 2
    }
    if ((Get-Item -LiteralPath $modPath -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Module redirige refuse.' }
    if ($isElevated) { Assert-ToolboxInstalledItem -Path $modPath }
}
foreach ($mod in $moduleLoadOrder) {
    . (Join-Path -Path $ModulesDir -ChildPath $mod)
}

if (-not $NoMenu) {
    $hostMode=Get-ToolboxHostMode
    if ($hostMode -ne 'Console') {
        Write-Host "Hôte non pris en charge : $($Host.Name) ($hostMode)." -ForegroundColor Yellow
        Write-Host 'Ouvrir Windows PowerShell 5.1 natif (powershell.exe) dans une console locale, pas ISE.'
        Write-Host 'Utiliser Toolbox_Tech.bat depuis l''Explorateur. Une entrée interactive est obligatoire.'
        exit 4
    }
}
$ctx = Initialize-ToolboxContext -BaseDir $BaseDir -ConfigPath $ConfigPath -TargetUserSid $TargetUserSid

# Elevation UAC contextuelle uniquement si demandee ou configuree explicitement
if ($Elevate) {
    if (-not $ctx.IsAdmin) {
        $elevRes = Request-ToolboxElevation -EntryScriptPath $MyInvocation.MyCommand.Path -ConfigPath $ctx.ConfigPath -TargetUserSid $ctx.TargetProfile.SID
        Write-ToolboxLog -Result $elevRes
        if ($elevRes.Status -eq 'OK') { exit 0 }
        Show-ToolboxResult -Result $elevRes
    }
}

if ($NoMenu) { Write-Host 'Initialisation terminee.'; exit 0 }
$winInfo = Get-WindowsVersionInfo

while ($true) {
    Write-ToolboxHeader -SubTitle "$($winInfo.ShortLabel) — MENU PRINCIPAL"
    Write-Host '  --- DIAGNOSTIC & RESEAU ---' -ForegroundColor DarkCyan
    Write-Host '  1. Diagnostic materiel (inventaire, disques/SMART, batterie)'
    Write-Host '  2. Diagnostic systeme & journaux (erreurs, crash, services, reboot)'
    Write-Host '  3. Reseau & connectivite (IP, ping/DNS/HTTP, TCP, Wi-Fi, VPN, Entra ID)'
    Write-Host ''
    Write-Host '  --- MAINTENANCE, PILOTES & IMPRESSION ---' -ForegroundColor DarkCyan
    Write-Host '  4. Maintenance Windows (SFC, DISM, TEMP, WU, CHKDSK, restauration)'
    Write-Host '  5. Pilotes & peripheriques (pnputil, export/import .inf)'
    Write-Host '  6. Imprimantes & spouleur (inventaire, files, purge, page de test)'
    Write-Host ''
    Write-Host '  --- UTILISATEURS, M365 & DONNEES ---' -ForegroundColor DarkCyan
    Write-Host '  7. Profils utilisateurs & OneDrive (cible, dossiers connus, lecteurs)'
    Write-Host '  8. Microsoft 365 & Office (versions, Outlook OST/PST, Teams, reparation)'
    Write-Host '  9. Sauvegarde & migration Robocopy (plan, copie verifiee, restauration distincte)'
    Write-Host ''
    Write-Host '  --- RAPPORTS & SESSION ---' -ForegroundColor DarkCyan
    Write-Host '  R. Rapports d''intervention & Audit global rapide (HTML/MD/ZIP)'
    Write-Host '  P. Parametres actifs (Config\Settings.json)'
    if (-not $ctx.IsAdmin) {
        Write-Host '  E. Instructions de lancement administrateur' -ForegroundColor Yellow
    }
    Write-Host '  0. Quitter'
    Write-Host ''

    $validChoices = @('0','1','2','3','4','5','6','7','8','9','R','P')
    if (-not $ctx.IsAdmin) { $validChoices += 'E' }

    $choice = Read-MenuChoice -ValidChoices $validChoices -Prompt 'Votre choix'
    switch ($choice) {
        '1' { Show-HardwareMenu }
        '2' { Show-DiagnosticMenu }
        '3' { Show-NetworkMenu }
        '4' { Show-MaintenanceMenu }
        '5' { Show-DriversMenu }
        '6' { Show-PrintersMenu }
        '7' { Show-UsersMenu }
        '8' { Show-Microsoft365Menu }
        '9' { Show-BackupMenu }
        'R' { Show-ReportsMenu }
        'P' {
            Write-ToolboxHeader -SubTitle 'PARAMETRES ACTIFS'
            Write-Host "  Fichier config : $($ctx.ConfigPath)" -ForegroundColor Cyan
            Write-Host "  Dossier logs   : $($ctx.LogsPath)" -ForegroundColor Gray
            Write-Host "  Dossier rapp.  : $($ctx.ReportsPath)" -ForegroundColor Gray
            Write-Host ''
            Show-ToolboxDetails -Details $ctx.Settings
            Wait-ToolboxPause
        }
        'E' {
            $elev = Request-ToolboxElevation -EntryScriptPath $MyInvocation.MyCommand.Path -ConfigPath $ctx.ConfigPath -TargetUserSid $ctx.TargetProfile.SID
            Write-ToolboxLog -Result $elev
            Show-ToolboxResult -Result $elev
            if ($elev.Status -eq 'OK') { exit 0 }
            Wait-ToolboxPause
        }
        '0' {
            Write-Host ''
            Write-Host "Journaux session : $($ctx.LogFilePath)" -ForegroundColor Gray
            Write-Host "JSONL session    : $($ctx.JsonLogPath)" -ForegroundColor Gray
            exit 0
        }
    }
}
