#Requires -Version 5.1
<#
.SYNOPSIS
    Toolbox Tech v2.1 - Profils, dossiers connus et donnees de session cible; coffre uniquement en session standard.
.DESCRIPTION
    Windows PowerShell 5.1. Candidat a recette. UTF-8 BOM / CRLF.
#>

function Get-UsersLocalProfilesReport {
    [CmdletBinding()]
    param(
        [switch]$IncludeSystemProfiles
    )

    $ctx = Get-ToolboxContext
    $profiles = @(Get-ToolboxUserProfiles -IncludeSystemProfiles:$IncludeSystemProfiles)
    $summary = "$($profiles.Count) profil(s) repertorie(s) | Profil cible actif : $($ctx.TargetProfile.AccountName)"

    return (New-ToolboxResult -ToolName 'Users.ListProfiles' -Category 'Users' -Status 'OK' -Summary $summary -Commands @('Registry ProfileList', 'Get-InteractiveUserSids') -Details ([pscustomobject]@{ ActiveTargetSid = $ctx.TargetProfile.SID; Profiles = $profiles }))
}

function Select-UsersTargetProfileInteractive {
    [CmdletBinding()]
    param()

    $profiles = @(Get-ToolboxUserProfiles)
    if ($profiles.Count -eq 0) {
        return (New-ToolboxResult -ToolName 'Users.SelectTargetProfile' -Category 'Users' -Status 'WARNING' -Summary 'Aucun profil utilisateur standard detecte.')
    }

    Write-Host ''
    Write-Host '  Profils detectes :' -ForegroundColor Cyan
    for ($i = 0; $i -lt $profiles.Count; $i++) {
        $p = $profiles[$i]
        $tags = @()
        if ($p.IsInteractive) { $tags += 'ACTIF' }
        if ($p.IsLoaded) { $tags += 'RUCHE CHARGEE' }
        $tagStr = if ($tags.Count -gt 0) { ' [' + ($tags -join ', ') + ']' } else { '' }
        Write-Host ("  {0}. {1} ({2}){3} - {4}" -f ($i + 1), $p.AccountName, $p.AccountType, $tagStr, $p.ProfilePath)
    }
    Write-Host '  0. Annuler'

    $valid = @('0') + @(1..$profiles.Count | ForEach-Object { [string]$_ })
    $choice = Read-MenuChoice -ValidChoices $valid -Prompt 'Numero du profil cible'
    if ($choice -eq '0') {
        return (New-ToolboxResult -ToolName 'Users.SelectTargetProfile' -Category 'Users' -Status 'CANCELLED' -Summary 'Changement de profil cible annule.')
    }

    $chosen = $profiles[[int]$choice - 1]
    $ctx = Get-ToolboxContext
    if (-not (Test-ToolboxTargetSelection -IsAdmin $ctx.IsAdmin -ExecSid $ctx.ExecUserSid -TargetSid $chosen.SID)) {
        return (New-ToolboxResult -ToolName 'Users.SelectTargetProfile' -Category 'Users' -Status 'SKIPPED' -Summary 'Session standard : selection d un autre compte refusee. Cible precedente conservee.' -Warnings @('Pour un inventaire autorise du profil tiers, utiliser une instance installee et elevee.'))
    }
    try { $ctx = Set-ToolboxTargetProfile -Profile $chosen }
    catch {
        return (New-ToolboxResult -ToolName 'Users.SelectTargetProfile' -Category 'Users' -Status 'ERROR' -Summary 'Profil non accessible ou non valide. Cible precedente conservee.' -Errors @($_.Exception.Message))
    }
    $splitNote = if ($ctx.IsSplitAdminContext) { ' (contexte admin distinct actif)' } else { ' (meme compte que la session courante)' }

    return (New-ToolboxResult -ToolName 'Users.SelectTargetProfile' -Category 'Users' -Status 'OK' -Summary "Profil cible defini sur '$($chosen.AccountName)'$splitNote." -Details $chosen)
}

function Get-UsersKnownFoldersAndOneDrive {
    [CmdletBinding()]
    param()

    $ctx = Get-ToolboxContext
    $resolved = Resolve-UserKnownFolders -TargetProfile $ctx.TargetProfile
    $warnings = @()
    $folderList = @()
    $redirectedCount = 0

    foreach ($prop in $resolved.Folders.PSObject.Properties) {
        $f = $prop.Value
        $folderList += $f
        if ($f.IsOneDriveRedirected) { $redirectedCount++ }
    }

    if (-not $ctx.TargetProfile.IsLoaded -or $resolved.SourceNote -notmatch '^HKU') {
        $warnings += "La ruche HKU\$($ctx.TargetProfile.SID) n'est pas chargee : chemins deduits par defaut."
    }

    # Etat OneDrive cote utilisateur cible (lecture seule, sans jeton ni email secret)
    $odAccounts = @()
    $odRegBase = "Registry::HKEY_USERS\$($ctx.TargetProfile.SID)\Software\Microsoft\OneDrive\Accounts"
    if (Test-Path -LiteralPath $odRegBase) {
        try {
            foreach ($accKey in @(Get-ChildItem -LiteralPath $odRegBase -ErrorAction Stop)) {
                $ap = Get-ItemProperty -LiteralPath $accKey.PSPath -ErrorAction SilentlyContinue
                if ($null -ne $ap) {
                    $odAccounts += [pscustomobject]@{
                        AccountKey     = $accKey.PSChildName
                        UserFolder     = $ap.UserFolder
                        DisplayName    = $ap.DisplayName
                        Configured     = (-not [string]::IsNullOrWhiteSpace([string]$ap.ConfiguredTenantId) -or -not [string]::IsNullOrWhiteSpace([string]$ap.UserFolder))
                        ServiceEndPt   = if ($ap.Business -eq 1) { 'Professionnel / Entra' } else { 'Personnel / Indetermine' }
                    }
                }
            }
        }
        catch {
            $warnings += "Lecture limitee de la cle OneDrive\Accounts : $($_.Exception.Message)"
        }
    }

    $odRunning = $null
    if ((Assert-SplitContextAllowed -ActionLabel 'OneDrive').Allowed) {
        $mySession = [Diagnostics.Process]::GetCurrentProcess().SessionId
        $odRunning = @(Get-Process -Name 'OneDrive' -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $mySession }).Count -gt 0
    } else { $warnings += 'Processus OneDrive non verifie hors session utilisateur standard.' }
    $cloudPlaceholderCount = $null
    $finding=if ($warnings.Count -gt 0) { 'ONEDRIVE_PARTIAL' } else { 'CLOUD_NOT_CHECKED' }
    $warnings += 'Disponibilite hors ligne non verifiee; aucune exploration recursive du cloud.'
    $status = if ($warnings.Count -gt 0) { 'WARNING' } else { 'OK' }
    $summary = "Profil '$($ctx.TargetProfile.AccountName)' | $redirectedCount dossier(s) redirige(s) OneDrive | Processus OneDrive (session standard seulement) : $odRunning | Comptes detectes : $($odAccounts.Count)"

    $details = [pscustomobject]@{
        TargetUser            = $ctx.TargetProfile.AccountName
        SourceNote            = $resolved.SourceNote
        Folders               = $folderList
        OneDriveRunning       = $odRunning
        OneDriveAccounts      = $odAccounts
        CloudOnlySampleCount  = $cloudPlaceholderCount
    }

    return (New-ToolboxResult -ToolName 'Users.KnownFoldersOneDrive' -Category 'Users' -Status $status -FindingCode $finding -Summary $summary -Commands @('Resolve-UserKnownFolders', 'Registry HKU OneDrive', 'Get-Process OneDrive') -Details $details -Warnings $warnings)
}

function Get-UsersMappedDrives {
    [CmdletBinding()]
    param()

    $ctx = Get-ToolboxContext
    $sid = $ctx.TargetProfile.SID
    $warnings = @()
    $drives = @()
    $netKey = "Registry::HKEY_USERS\$sid\Network"

    if (Test-Path -LiteralPath $netKey) {
        try {
            foreach ($d in @(Get-ChildItem -LiteralPath $netKey -ErrorAction Stop)) {
                $props = Get-ItemProperty -LiteralPath $d.PSPath -ErrorAction SilentlyContinue
                $drives += [pscustomobject]@{
                    Letter     = ($d.PSChildName.ToUpperInvariant() + ':')
                    RemotePath = $props.RemotePath
                    UserName   = $props.UserName
                    Provider   = $props.ProviderName
                    Source     = "HKU\$sid\Network"
                }
            }
        }
        catch {
            $warnings += "Erreur lecture HKU\$sid\Network : $($_.Exception.Message)"
        }
    }
    else {
        if ($ctx.IsSplitAdminContext) {
            $warnings += "La ruche HKU\$sid\Network n'est pas accessible ou aucun lecteur persistant n'est mappe pour $($ctx.TargetProfile.AccountName)."
        }
    }

    $status = if ($warnings.Count -gt 0) { 'WARNING' } else { 'OK' }
    $summary = "$($drives.Count) lecteur(s) reseau persistant(s) trouve(s) pour '$($ctx.TargetProfile.AccountName)'."

    return (New-ToolboxResult -ToolName 'Users.MappedDrives' -Category 'Users' -Status $status -Summary $summary -Commands @("Registry HKU\$sid\Network") -Details ([pscustomobject]@{ Drives = $drives }) -Warnings $warnings)
}

function Get-UsersStoredCredentialsList {
    [CmdletBinding()]
    param()

    $ctx = Get-ToolboxContext
    $timeout = if ($null -ne $ctx.Settings.Network.CommandTimeoutSeconds) { [int]$ctx.Settings.Network.CommandTimeoutSeconds } else { 15 }
    $warnings = @()

    if (-not (Assert-SplitContextAllowed -ActionLabel 'cmdkey').Allowed) {
        return (New-ToolboxResult -ToolName 'Users.StoredCredentials' -Category 'Users' -Status 'SKIPPED' -Summary 'Consulter le coffre uniquement depuis la session standard du compte cible.')
    }

    $cmd = Invoke-NativeCommand -FilePath 'cmdkey.exe' -Arguments '/list' -TimeoutSeconds $timeout
    if ($cmd.TimedOut -or $cmd.ExitCode -ne 0) {
        return (New-ToolboxResult -ToolName 'Users.StoredCredentials' -Category 'Users' -Status 'WARNING' -Summary "Impossible d'interroger cmdkey /list (code=$($cmd.ExitCode))." -Commands @('cmdkey.exe /list') -Warnings $warnings -ExitCode $cmd.ExitCode)
    }

    # On extrait uniquement les cibles et types (jamais de mot de passe)
    $targets = @()
    $current = $null
    foreach ($line in ([string]$cmd.StdOut -split "`r?`n")) {
        if ($line -match '^\s*(Target|Cible)\s*:\s*(.+)$') {
            if ($null -ne $current) { $targets += [pscustomobject]$current }
            $current = [ordered]@{ Target = $Matches[2].Trim(); Type = ''; User = '' }
        }
        elseif ($null -ne $current -and $line -match '^\s*(Type)\s*:\s*(.+)$') {
            $current.Type = $Matches[2].Trim()
        }
        elseif ($null -ne $current -and $line -match '^\s*(User|Utilisateur)\s*:\s*(.+)$') {
            $current.User = '[non collecte]'
        }
    }
    if ($null -ne $current) { $targets += [pscustomobject]$current }

    if ($targets.Count -eq 0) { $warnings += 'Aucune entree interpretee : coffre vide ou format non reconnu.' }
    $status = if ($warnings.Count -gt 0) { 'WARNING' } else { 'OK' }
    $summary = "$($targets.Count) entree(s) dans le Gestionnaire d'identification ($($ctx.ExecUser))."

    return (New-ToolboxResult -ToolName 'Users.StoredCredentials' -Category 'Users' -Status $status -Summary $summary -Commands @('cmdkey.exe /list') -Details ([pscustomobject]@{ Account = $ctx.ExecUser; Entries = $targets }) -Warnings $warnings -ExitCode $cmd.ExitCode)
}

function Show-UsersMenu {
    [CmdletBinding()]
    param()

    while ($true) {
        Write-ToolboxHeader -SubTitle 'PROFILS UTILISATEURS & ONEDRIVE (Lot 1)'
        Write-Host '  1. Lister les profils locaux'
        Write-Host '  2. Selectionner le profil utilisateur cible'
        Write-Host '  3. Dossiers connus et diagnostic OneDrive (redirections + etat)'
        Write-Host '  4. Lecteurs reseau persistants du profil cible'
        Write-Host '  5. Identifiants stockes (cmdkey /list - sans secrets)'
        Write-Host '  0. Retour au menu principal'
        Write-Host ''

        $choice = Read-MenuChoice -ValidChoices @('0','1','2','3','4','5') -Prompt 'Votre choix'
        if ($choice -eq '0') { return }

        $result = $null
        switch ($choice) {
            '1' { $result = Invoke-ToolboxAction -ToolName 'Users.ListProfiles'           -Category 'Users' -ScriptBlock { Get-UsersLocalProfilesReport } }
            '2' { $result = Invoke-ToolboxAction -ToolName 'Users.SelectTargetProfile'    -Category 'Users' -ScriptBlock { Select-UsersTargetProfileInteractive } }
            '3' { $result = Invoke-ToolboxAction -ToolName 'Users.KnownFoldersOneDrive'   -Category 'Users' -ScriptBlock { Get-UsersKnownFoldersAndOneDrive } }
            '4' { $result = Invoke-ToolboxAction -ToolName 'Users.MappedDrives'           -Category 'Users' -ScriptBlock { Get-UsersMappedDrives } }
            '5' { $result = Invoke-ToolboxAction -ToolName 'Users.StoredCredentials'      -Category 'Users' -ScriptBlock { Get-UsersStoredCredentialsList } }
        }

        if ($null -ne $result -and $null -ne $result.Details) {
            Write-Host ''
            Show-ToolboxDetails -Details $result.Details
        }
        Wait-ToolboxPause -Message 'Appuyez sur Entree pour revenir au menu Utilisateurs...'
    }
}
