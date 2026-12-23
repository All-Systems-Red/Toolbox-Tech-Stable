#Requires -Version 5.1
<#
.SYNOPSIS
    Toolbox Tech v2.1 - Inventaire et renommage reversible de caches; reparation Office manuelle.
.DESCRIPTION
    Windows PowerShell 5.1. Candidat a recette. UTF-8 BOM / CRLF.
#>

function Get-M365OfficeInstallInfo {
    [CmdletBinding()]
    param()

    $commands = @('Lecture registre Office ClickToRun\Configuration & Uninstall')
    $warnings = @()
    $c2rKey = 'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration'
    $installs = @()

    if (Test-Path -LiteralPath $c2rKey) {
        try {
            $p = Get-ItemProperty -LiteralPath $c2rKey -ErrorAction Stop
            $installs += [pscustomobject]@{
                Type            = 'Click-to-Run'
                Version         = [string]$p.VersionToReport
                Platform        = [string]$p.Platform
                UpdateChannel   = [string]$p.UpdateChannel
                UpdatesEnabled  = [string]$p.UpdatesEnabled
                ProductReleases = [string]$p.ProductReleaseIds
                InstallPath     = [string]$p.InstallationPath
            }
        }
        catch {
            $warnings += "Lecture ClickToRun\Configuration limitee : $($_.Exception.Message)"
        }
    }

    # Recherche complementaire MSI / uninstall (sans cle produit)
    $uninstPaths = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    foreach ($up in $uninstPaths) {
        try {
            $found = @(Get-ItemProperty -Path $up -ErrorAction SilentlyContinue | Where-Object {
                $_.DisplayName -match '(?i)^(Microsoft 365|Microsoft Office|Office 16 Click-to-Run)' -and $_.DisplayName -notmatch '(?i)MUI|Proof|Language Pack|Update'
            })
            foreach ($item in $found) {
                $installs += [pscustomobject]@{
                    Type            = 'Uninstall Entry'
                    DisplayName     = [string]$item.DisplayName
                    Version         = [string]$item.DisplayVersion
                    Publisher       = [string]$item.Publisher
                    InstallLocation = [string]$item.InstallLocation
                }
            }
        }
        catch { }
    }

    if ($installs.Count -eq 0) {
        return (New-ToolboxResult -ToolName 'M365.OfficeInstall' -Category 'Microsoft365' -Status 'SKIPPED' -Summary 'Aucune installation Microsoft 365 / Office detectee sur ce poste.' -Commands $commands -Warnings $warnings)
    }

    $c2r = @($installs | Where-Object { $_.Type -eq 'Click-to-Run' }) | Select-Object -First 1
    $summary = if ($null -ne $c2r) {
        "Office Click-to-Run $($c2r.Version) ($($c2r.Platform)) | Produits : $($c2r.ProductReleases)"
    }
    else {
        "$($installs.Count) entree(s) Office detectee(s)."
    }

    return (New-ToolboxResult -ToolName 'M365.OfficeInstall' -Category 'Microsoft365' -Status $(if ($warnings.Count -gt 0) { 'WARNING' } else { 'OK' }) -Summary $summary -Commands $commands -Details ([pscustomobject]@{ Installations = $installs }) -Warnings $warnings)
}

function Get-M365OutlookDiagnostics {
    [CmdletBinding()]
    param()

    $ctx = Get-ToolboxContext
    $sid = $ctx.TargetProfile.SID
    $profPath = $ctx.TargetProfile.ProfilePath
    $warnings = @()
    $profilesList = @()

    $outlookProfKey = "Registry::HKEY_USERS\$sid\Software\Microsoft\Office\16.0\Outlook\Profiles"
    if (Test-Path -LiteralPath $outlookProfKey) {
        try {
            $profilesList = @(Get-ChildItem -LiteralPath $outlookProfKey -ErrorAction Stop | Select-Object -ExpandProperty PSChildName)
        }
        catch {
            $warnings += "Lecture des profils Outlook (HKU\$sid) limitee."
        }
    }
    elseif ($ctx.IsSplitAdminContext -and -not $ctx.TargetProfile.IsLoaded) {
        $warnings += "Ruche HKU\$sid non chargee : profils registre Outlook non lisibles."
    }

    $dataFiles = @()
    $scanDirs = @(
        (Join-Path -Path $profPath -ChildPath 'AppData\Local\Microsoft\Outlook'),
        (Join-Path -Path $profPath -ChildPath 'Documents\Fichiers Outlook'),
        (Join-Path -Path $profPath -ChildPath 'Documents\Outlook Files')
    )

    foreach ($dir in $scanDirs) {
        if (-not (Test-Path -LiteralPath $dir)) { continue }
        try {
            $hits = @(Get-ChildItem -LiteralPath $dir -File -Recurse -Depth 2 -ErrorAction SilentlyContinue | Where-Object { $_.Extension.ToLowerInvariant() -in @('.ost', '.pst') })
            foreach ($f in $hits) {
                $sizeBytes = [double]$f.Length
                if ($sizeBytes -ge 45GB) {
                    $warnings += "Fichier Outlook volumineux ($($f.Name) : $(Format-ByteSize -Bytes $sizeBytes)) proche de la limite 50 Go par defaut."
                }
                $dataFiles += [pscustomobject]@{
                    Name          = $f.Name
                    Type          = $f.Extension.ToUpperInvariant().TrimStart('.')
                    Size          = Format-ByteSize -Bytes $sizeBytes
                    LastWriteTime = $f.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss')
                    Path          = $f.FullName
                }
            }
        }
        catch {
            $warnings += "Inspection '$dir' partielle."
        }
    }

    $outlookProcs = @(Get-Process -Name 'OUTLOOK' -ErrorAction SilentlyContinue)
    $summary = "Profil cible '$($ctx.TargetProfile.AccountName)' : $($profilesList.Count) profil(s) Outlook | $($dataFiles.Count) fichier(s) OST/PST | Outlook actif : $($outlookProcs.Count -gt 0)"
    return (New-ToolboxResult -ToolName 'M365.OutlookDiag' -Category 'Microsoft365' -Status $(if ($warnings.Count -gt 0) { 'WARNING' } else { 'OK' }) -Summary $summary -Commands @("HKU\$sid Outlook\Profiles", 'Scan OST/PST') -Details ([pscustomobject]@{ TargetUser = $ctx.TargetProfile.AccountName; OutlookRunning = ($outlookProcs.Count -gt 0); Profiles = $profilesList; DataFiles = $dataFiles }) -Warnings $warnings)
}

function Get-M365TeamsDiagnostics {
    [CmdletBinding()]
    param()

    $ctx = Get-ToolboxContext
    $profPath = $ctx.TargetProfile.ProfilePath

    $classicCache = Join-Path -Path $profPath -ChildPath 'AppData\Roaming\Microsoft\Teams'
    $newTeamsPkgDir = Join-Path -Path $profPath -ChildPath 'AppData\Local\Packages\MSTeams_8wekyb3d8bbwe\LocalCache\Microsoft\MSTeams'

    $classicExists = (Test-Path -LiteralPath $classicCache)
    $newExists = (Test-Path -LiteralPath $newTeamsPkgDir)

    $procs = @(Get-Process -Name 'Teams', 'ms-teams' -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name -Unique)

    $details = [pscustomobject]@{
        TargetUser          = $ctx.TargetProfile.AccountName
        ClassicTeamsPresent = $classicExists
        ClassicCachePath    = $classicCache
        NewTeamsPresent     = $newExists
        NewTeamsCachePath   = $newTeamsPkgDir
        RunningProcesses    = $procs
    }

    $summary = "Teams Classic=$classicExists | New Teams=$newExists | Processus actifs : $(if ($procs.Count -gt 0) { $procs -join ', ' } else { 'aucun' })"
    return (New-ToolboxResult -ToolName 'M365.TeamsDiag' -Category 'Microsoft365' -Status 'OK' -Summary $summary -Commands @('Inspection dossiers cache Teams', 'Get-Process Teams/ms-teams') -Details $details)
}

function Invoke-M365ClearTeamsCache {
    [CmdletBinding()]
    param()
    $ctx=Get-ToolboxContext
    if (-not (Assert-SplitContextAllowed -ActionLabel 'Teams' -IsUserScopeWrite).Allowed) { return (New-ToolboxResult -ToolName 'M365.ClearTeamsCache' -Category 'Microsoft365' -Status 'SKIPPED' -Summary 'Session standard du compte cible requise.') }
    $paths=@('AppData\Roaming\Microsoft\Teams\Cache','AppData\Roaming\Microsoft\Teams\Code Cache','AppData\Roaming\Microsoft\Teams\GPUCache','AppData\Local\Packages\MSTeams_8wekyb3d8bbwe\LocalCache\Microsoft\MSTeams\EBWebView\Default\Cache','AppData\Local\Packages\MSTeams_8wekyb3d8bbwe\LocalCache\Microsoft\MSTeams\EBWebView\Default\Code Cache')
    $paths=@($paths | ForEach-Object { Join-Path $ctx.TargetProfile.ProfilePath $_ } | Where-Object {Test-Path -LiteralPath $_ -PathType Container})
    if (-not $paths.Count) { return (New-ToolboxResult -ToolName 'M365.ClearTeamsCache' -Category 'Microsoft365' -Status 'SKIPPED' -Summary 'Aucun cache eligible.') }
    if (@(Get-Process -Name 'Teams','ms-teams' -ErrorAction SilentlyContinue).Count) { return (New-ToolboxResult -ToolName 'M365.ClearTeamsCache' -Category 'Microsoft365' -Status 'WARNING' -Summary 'Quitter Teams avant intervention.') }
    if (-not (Confirm-SensitiveAction -Title 'Renommer les caches Teams' -ScopeLabel ($paths -join ' | ') -Consequences @('Pas de suppression; dossiers .bak conserves, restauration manuelle possible apres fermeture de Teams.'))) { return (New-ToolboxResult -ToolName 'M365.ClearTeamsCache' -Category 'Microsoft365' -Status 'CANCELLED' -Summary 'Annule.') }
    $changes=@(); $warnings=@()
    foreach ($p in $paths) {
        try {
            Assert-ToolboxLocalPath -Path $p -Directory | Out-Null
            if (@(Get-Process -Name 'Teams','ms-teams' -ErrorAction SilentlyContinue).Count) { throw 'Teams redemarre.' }
            $new=(Split-Path $p -Leaf)+'.bak_'+[guid]::NewGuid().ToString('N')
            Rename-Item -LiteralPath $p -NewName $new -ErrorAction Stop
            $changes += [pscustomobject]@{Original=$p;Backup=(Join-Path (Split-Path $p -Parent) $new)}
        } catch { $warnings += $_.Exception.Message }
    }
    return (New-ToolboxResult -ToolName 'M365.ClearTeamsCache' -Category 'Microsoft365' -Status $(if($warnings.Count){'WARNING'}else{'OK'}) -Summary "$($changes.Count) cache(s) renommes, aucun effacement." -Details $changes -Warnings $warnings)
}

function Start-M365OfficeRepair {
    [CmdletBinding()]
    param([ValidateSet('Quick','Online')][string]$RepairType='Quick')
    return (New-ToolboxResult -ToolName 'M365.OfficeRepair' -Category 'Microsoft365' -Status 'SKIPPED' -Summary 'Utiliser Parametres Windows > Applications > Microsoft 365 > Modifier. Reparation non lancee.')
}

function Show-Microsoft365Menu {
    [CmdletBinding()]
    param()

    while ($true) {
        Write-ToolboxHeader -SubTitle 'MICROSOFT 365 & OFFICE (Lot 4)'
        Write-Host '  1. Details installation Office (Click-to-Run / version / canal)'
        Write-Host '  2. Diagnostic Outlook du profil cible (profils + taille OST/PST)'
        Write-Host '  3. Diagnostic Microsoft Teams (Classic / New Teams)'
        Write-Host '  4. Renommer les caches Microsoft Teams (standard, confirm.)'
        Write-Host '  5. Reparation rapide Office (procedure manuelle)'
        Write-Host '  6. Reparation en ligne Office (procedure manuelle)'
        Write-Host '  0. Retour au menu principal'
        Write-Host ''

        $choice = Read-MenuChoice -ValidChoices @('0','1','2','3','4','5','6') -Prompt 'Votre choix'
        if ($choice -eq '0') { return }

        $result = $null
        switch ($choice) {
            '1' { $result = Invoke-ToolboxAction -ToolName 'M365.OfficeInstall'   -Category 'Microsoft365' -ScriptBlock { Get-M365OfficeInstallInfo } }
            '2' { $result = Invoke-ToolboxAction -ToolName 'M365.OutlookDiag'     -Category 'Microsoft365' -ScriptBlock { Get-M365OutlookDiagnostics } }
            '3' { $result = Invoke-ToolboxAction -ToolName 'M365.TeamsDiag'       -Category 'Microsoft365' -ScriptBlock { Get-M365TeamsDiagnostics } }
            '4' { $result = Invoke-ToolboxAction -ToolName 'M365.ClearTeamsCache' -Category 'Microsoft365' -ScriptBlock { Invoke-M365ClearTeamsCache } }
            '5' { $result = Invoke-ToolboxAction -ToolName 'M365.OfficeRepair'    -Category 'Microsoft365' -ScriptBlock { Start-M365OfficeRepair -RepairType 'Quick' } }
            '6' { $result = Invoke-ToolboxAction -ToolName 'M365.OfficeRepair'    -Category 'Microsoft365' -ScriptBlock { Start-M365OfficeRepair -RepairType 'Online' } }
        }

        if ($null -ne $result -and $null -ne $result.Details) {
            Write-Host ''
            Show-ToolboxDetails -Details $result.Details
        }
        Wait-ToolboxPause -Message 'Appuyez sur Entree pour revenir au menu Microsoft 365...'
    }
}
