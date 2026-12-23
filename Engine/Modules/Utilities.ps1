#Requires -Version 5.1
<#
.SYNOPSIS
    Toolbox Tech v2.1 - Menus et confirmations obligatoires, chemins locaux conservateurs.
.DESCRIPTION
    Windows PowerShell 5.1. Candidat a recette. UTF-8 BOM / CRLF.
#>

function Format-ByteSize {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][double]$Bytes
    )

    if ($Bytes -lt 0) { return '0 o' }
    if ($Bytes -ge 1TB) { return ('{0:N2} To' -f ($Bytes / 1TB)) }
    if ($Bytes -ge 1GB) { return ('{0:N2} Go' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:N2} Mo' -f ($Bytes / 1MB)) }
    if ($Bytes -ge 1KB) { return ('{0:N1} Ko' -f ($Bytes / 1KB)) }
    return ('{0:N0} o' -f $Bytes)
}

function Get-ToolboxStatusRank {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Status
    )

    switch ($Status) {
        'ERROR'     { return 4 }
        'WARNING'   { return 3 }
        'CANCELLED' { return 2 }
        'OK'        { return 1 }
        'SKIPPED'   { return 0 }
        default     { return 0 }
    }
}

function Resolve-ToolboxHostMode {
    param([string]$HostName,[bool]$UserInteractive,[bool]$InputRedirected)
    if (-not $UserInteractive) { return 'NonInteractive' }
    if ($HostName -eq 'Windows PowerShell ISE Host') { return 'ISE' }
    if ($HostName -ne 'ConsoleHost') { return 'Unsupported' }
    if ($InputRedirected) { return 'Redirected' }
    return 'Console'
}
function Get-ToolboxHostMode {
    $redirected=$true
    if ($Host.Name -eq 'ConsoleHost') {
        try { $redirected=[Console]::IsInputRedirected } catch { }
    }
    return (Resolve-ToolboxHostMode $Host.Name ([Environment]::UserInteractive) $redirected)
}
function ConvertTo-ToolboxDisplayText {
    param([AllowNull()]$Value)
    if ($null -eq $Value) { return 'Non disponible' }
    if ($Value -is [bool]) { if ($Value) { return 'True' } else { return 'False' } }
    $t=Protect-LogText ([string]$Value)
    $t=[regex]::Replace($t,'[\p{Cc}\p{Cf}]',' ')
    if ($t.Length -gt 300) { $t=$t.Substring(0,300)+' ...' }
    return $t
}
function Show-ToolboxDetails {
    param([AllowNull()]$Details)
    if ($null -eq $Details) { return }
    # Affichage local : n'écrit aucun champ de détail dans le journal.
    $safe=Protect-ToolboxObjectForLog $Details
    $budget=[pscustomobject]@{Remaining=100;Truncated=$false}
    function Write-DetailNode {
        param([AllowNull()]$Node,[string]$Label,[int]$Depth)
        if ($budget.Remaining -le 0 -or $Depth -gt 6) { $budget.Truncated=$true; return }
        $budget.Remaining--
        $prefix='  ' * ($Depth+1)
        $name=ConvertTo-ToolboxDisplayText $Label
        if ($null -eq $Node -or $Node -is [ValueType] -or $Node -is [string]) {
            Write-Host ("{0}{1} : {2}" -f $prefix,$name,(ConvertTo-ToolboxDisplayText $Node))
        } elseif ($Node -is [pscustomobject] -or $Node -is [System.Collections.IDictionary]) {
            if ($name) { Write-Host "$prefix$name" -ForegroundColor Cyan }
            if ($Node -is [System.Collections.IDictionary]) {
                foreach($k in $Node.Keys) { Write-DetailNode $Node[$k] ([string]$k) ($Depth+1) }
            } else {
                foreach($prop in $Node.PSObject.Properties) { Write-DetailNode $prop.Value $prop.Name ($Depth+1) }
            }
        } elseif ($Node -is [System.Collections.IEnumerable] -and $Node -isnot [string]) {
            if ($name) { Write-Host "$prefix$name" -ForegroundColor Cyan }
            $i=0
            foreach($item in $Node) {
                if ($i -ge 20 -or $budget.Remaining -le 0) { $budget.Truncated=$true; break }
                $i++
                Write-DetailNode $item ("[$i]") ($Depth+1)
            }
            if ($i -eq 0) { Write-Host "$prefix  Aucun élément" -ForegroundColor Gray }
        } else {
            Write-Host ("{0}{1} : {2}" -f $prefix,$name,(ConvertTo-ToolboxDisplayText $Node))
        }
    }
    Write-Host '  DÉTAILS LOCAUX' -ForegroundColor DarkCyan
    Write-DetailNode $safe 'Résultat' 0
    if ($budget.Truncated) { Write-Host '  Affichage limité (volume ou profondeur). Consulter un export détaillé dédié si disponible.' -ForegroundColor Yellow }
}

function Write-ToolboxHeader {
    [CmdletBinding()]
    param(
        [string]$SubTitle = ''
    )

    try { Clear-Host } catch { }
    $ctx = Get-ToolboxContext
    $adminText = if ($ctx.IsAdmin) { 'ADMIN ELEVE' } else { 'STANDARD (non eleve)' }
    $targetText = if ($null -ne $ctx.TargetProfile) { $ctx.TargetProfile.AccountName } else { 'Non defini' }
    $splitTag = if ($ctx.IsSplitAdminContext) { ' [ADMIN DISTINCT]' } else { '' }

    Write-Host '==========================================================================' -ForegroundColor DarkGray
    Write-Host "  TOOLBOX TECH v$($ctx.Version)  |  $env:COMPUTERNAME  |  $adminText" -ForegroundColor Cyan
    Write-Host "  Exec : $($ctx.ExecUser)  |  Cible : $targetText$splitTag" -ForegroundColor Gray
    Write-Host '==========================================================================' -ForegroundColor DarkGray
    if (-not [string]::IsNullOrWhiteSpace($SubTitle)) {
        Write-Host "  >> $SubTitle" -ForegroundColor White
        Write-Host '--------------------------------------------------------------------------' -ForegroundColor DarkGray
    }
    Write-Host ''
}

function Read-MenuChoice {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string[]]$ValidChoices,
        [string]$Prompt = 'Votre choix'
    )

    $upperValid = @($ValidChoices | ForEach-Object { $_.Trim().ToUpperInvariant() })
    while ($true) {
        $raw = Read-Host -Prompt $Prompt
        if ($null -eq $raw) { throw 'Entrée console indisponible.' }
        $normalized = $raw.Trim().ToUpperInvariant()
        if ($upperValid -contains $normalized) {
            return $normalized
        }
        Write-Host "  Choix invalide. Valeurs acceptees : $($ValidChoices -join ', ')" -ForegroundColor Yellow
    }
}

function Wait-ToolboxPause {
    [CmdletBinding()]
    param(
        [string]$Message = 'Appuyez sur Entree pour continuer...'
    )

    Write-Host ''
    [void](Read-Host -Prompt $Message)
}

function Show-ToolboxResult {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][pscustomobject]$Result
    )

    $color = switch ($Result.Status) {
        'OK'        { 'Green' }
        'WARNING'   { 'Yellow' }
        'ERROR'     { 'Red' }
        'SKIPPED'   { 'DarkGray' }
        'CANCELLED' { 'Magenta' }
        default     { 'White' }
    }

    Write-Host ''
    Write-Host ('--------------------------------------------------------------------------') -ForegroundColor DarkGray
    Write-Host ("  [{0}] {1} ({2} ms)" -f $Result.Status, $Result.ToolName, $Result.DurationMs) -ForegroundColor $color
    Write-Host ("  {0}" -f (Protect-LogText $Result.Summary)) -ForegroundColor White

    $finding=Resolve-ToolboxFindingCode $Result.Status $Result.FindingCode
    $description=(Get-ToolboxFindingCatalog)[$finding]
    Write-Host "  Motif : $($description[1]) [$finding]" -ForegroundColor Gray
    if ($Result.Status -ne 'OK') { Write-Host "  Conseil : $($description[2])" -ForegroundColor Gray }
    if ($Result.Warnings -and @($Result.Warnings).Count -gt 0) {
        foreach ($w in @($Result.Warnings)) {
            Write-Host "  ! AVERT. : $(Protect-LogText $w)" -ForegroundColor Yellow
        }
    }
    if ($Result.Errors -and @($Result.Errors).Count -gt 0) {
        foreach ($e in @($Result.Errors)) {
            Write-Host "  X ERREUR : $(Protect-LogText $e)" -ForegroundColor Red
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($Result.ReportPath)) {
        Write-Host "  Rapport : $($Result.ReportPath)" -ForegroundColor Cyan
    }
    Write-Host ('--------------------------------------------------------------------------') -ForegroundColor DarkGray
}

function Confirm-SensitiveAction {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$Title,[string[]]$Consequences=@(),[string]$ScopeLabel='',[switch]$RequireDoubleConfirm,[string]$ConfirmPhrase='CONFIRMER')
    try {
        if ((Get-ToolboxHostMode) -ne 'Console') { return $false }
        Write-Host "ACTION : $Title" -ForegroundColor Yellow
        if ($ScopeLabel) { Write-Host "PERIMETRE : $ScopeLabel" }
        foreach ($c in $Consequences) { Write-Host " - $c" }
        $first=Read-Host 'Confirmer ? (O/N, Entree = non)'
        if ($first -notin @('O','OUI')) { return $false }
        if ($RequireDoubleConfirm) {
            $second=Read-Host "Taper exactement $ConfirmPhrase"
            if ($second -cne $ConfirmPhrase) { return $false }
        }
        return $true
    } catch { return $false }
}

function Test-SafeTargetPath {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][AllowEmptyString()][string]$RawPath,[string[]]$SourcePaths=@(),[switch]$AllowDriveRoot,[switch]$RejectSystemPaths,[int64]$RequiredFreeBytes=0)
    $full=''
    try {
        $full=Assert-ToolboxLocalPath -Path $RawPath -Directory -AllowMissing
        $root=[IO.Path]::GetPathRoot($full)
        $dest=$full.TrimEnd('\')
        if (-not $AllowDriveRoot -and $dest -eq $root.TrimEnd('\')) { throw 'Racine de lecteur interdite.' }
        $cmp=[StringComparison]::OrdinalIgnoreCase
        $blocked=@($env:SystemRoot,$env:ProgramFiles,${env:ProgramFiles(x86)},$env:ProgramData, (Join-Path $env:SystemDrive 'Users'))
        if ($RejectSystemPaths) {
            foreach ($b in $blocked) {
                if (-not $b) { continue }
                $bp=$b.TrimEnd('\')
                if ($dest.Equals($bp,$cmp) -or $dest.StartsWith($bp+'\',$cmp) -or $bp.StartsWith($dest+'\',$cmp)) { throw 'Chemin systeme/profil protege.' }
            }
        }
        foreach ($source in $SourcePaths) {
            $src=(Assert-ToolboxLocalPath -Path $source -Directory).TrimEnd('\')
            if ($dest.Equals($src,$cmp) -or $dest.StartsWith($src+'\',$cmp) -or $src.StartsWith($dest+'\',$cmp)) { throw 'Chevauchement source/destination.' }
        }
        if ($RequiredFreeBytes -lt 0) { throw 'Taille requise invalide.' }
        if ($RequiredFreeBytes -gt 0) {
            $drive=[IO.DriveInfo]::new($root)
            if (-not $drive.IsReady -or $drive.AvailableFreeSpace -lt $RequiredFreeBytes) { throw 'Espace libre insuffisant ou inconnu.' }
        }
        return [pscustomobject]@{IsSafe=$true;NormalizedPath=$full;Reason='OK'}
    } catch { return [pscustomobject]@{IsSafe=$false;NormalizedPath=$full;Reason=$_.Exception.Message} }
}

