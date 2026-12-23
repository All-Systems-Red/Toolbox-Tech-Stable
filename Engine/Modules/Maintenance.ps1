#Requires -Version 5.1
<#
.SYNOPSIS
    Toolbox Tech v2.1 - Maintenance Windows; reset WU suspendu; nettoyage TEMP standard limite.
.DESCRIPTION
    Windows PowerShell 5.1. Candidat a recette. UTF-8 BOM / CRLF.
#>

function Invoke-MaintenanceSfc {
    [CmdletBinding()]
    param()

    $ctx = Get-ToolboxContext
    if (-not $ctx.IsAdmin) {
        return (New-ToolboxResult -ToolName 'Maintenance.SfcScan' -Category 'Maintenance' -Status 'ERROR' -Summary 'Droits administrateur requis pour executer sfc /scannow.')
    }

    $ok = Confirm-SensitiveAction -Title 'Verification/reparation fichiers systeme (sfc /scannow)' -ScopeLabel 'Systeme Windows' -Consequences @('Peut prendre 5 a 20 minutes.', 'Tente de reparer les fichiers systeme proteges corrompus.')
    if (-not $ok) {
        return (New-ToolboxResult -ToolName 'Maintenance.SfcScan' -Category 'Maintenance' -Status 'CANCELLED' -Summary 'Execution SFC annulee.')
    }

    $res = Invoke-NativeCommand -FilePath 'sfc.exe' -Arguments '/scannow' -TimeoutSeconds 1800 -OutputEncoding ([System.Text.Encoding]::Unicode)
    $cleanOut = ([string]$res.StdOut -replace '\x00', '').Trim()
    if ($res.TimedOut) {
        return (New-ToolboxResult -ToolName 'Maintenance.SfcScan' -Category 'Maintenance' -Status 'ERROR' -Summary 'Timeout pendant sfc /scannow (1800 s).' -Commands @('sfc.exe /scannow') -ExitCode -1)
    }

    $status = if ($res.ExitCode -eq 0) { 'WARNING' } else { 'ERROR' }
    return (New-ToolboxResult -ToolName 'Maintenance.SfcScan' -Category 'Maintenance' -Status $status -Summary "sfc /scannow termine (code $($res.ExitCode)); verifier le diagnostic CBS." -Commands @('sfc.exe /scannow') -Details ([pscustomobject]@{ Output = $cleanOut }) -ExitCode $res.ExitCode)
}

function Invoke-MaintenanceDism {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][ValidateSet('CheckHealth','ScanHealth','RestoreHealth','StartComponentCleanup')][string]$Mode
    )

    $ctx = Get-ToolboxContext
    if (-not $ctx.IsAdmin) {
        return (New-ToolboxResult -ToolName "Maintenance.Dism.$Mode" -Category 'Maintenance' -Status 'ERROR' -Summary "Droits administrateur requis pour DISM /$Mode.")
    }

    if ($Mode -in @('RestoreHealth', 'StartComponentCleanup')) {
        $conseq = if ($Mode -eq 'RestoreHealth') {
            @('Telecharge potentiellement des fichiers de reparation via Windows Update.', 'Peut durer 10 a 30 minutes.')
        }
        else {
            @('Supprime les anciennes versions de composants Windows (WinSxS).', 'Rend impossible la desinstallation de certaines mises a jour anterieures.')
        }
        $ok = Confirm-SensitiveAction -Title "DISM /Online /Cleanup-Image /$Mode" -ScopeLabel 'Magasin de composants Windows' -Consequences $conseq
        if (-not $ok) {
            return (New-ToolboxResult -ToolName "Maintenance.Dism.$Mode" -Category 'Maintenance' -Status 'CANCELLED' -Summary "DISM /$Mode annule.")
        }
    }

    $argStr = "/Online /Cleanup-Image /$Mode"
    $timeoutSec = if ($Mode -in @('CheckHealth')) { 120 } else { 1800 }
    $res = Invoke-NativeCommand -FilePath 'dism.exe' -Arguments $argStr -TimeoutSeconds $timeoutSec

    if ($res.TimedOut) {
        return (New-ToolboxResult -ToolName "Maintenance.Dism.$Mode" -Category 'Maintenance' -Status 'ERROR' -Summary "Timeout pendant dism $argStr." -Commands @("dism.exe $argStr") -ExitCode -1)
    }

    $status = if ($res.ExitCode -eq 0) { 'OK' } elseif ($res.ExitCode -eq 3010) { 'WARNING' } else { 'ERROR' }
    $summary = "DISM /$Mode termine (code $($res.ExitCode))."
    $warnings = if ($res.ExitCode -eq 3010) { @('Redemarrage recommande pour finaliser la maintenance.') } else { @() }

    return (New-ToolboxResult -ToolName "Maintenance.Dism.$Mode" -Category 'Maintenance' -Status $status -Summary $summary -Commands @("dism.exe $argStr") -Details ([pscustomobject]@{ Output = ([string]$res.StdOut).Trim() }) -Warnings $warnings -ExitCode $res.ExitCode)
}

function Invoke-MaintenanceTempCleanup {
    [CmdletBinding()]
    param([switch]$DryRun)
    $ctx=Get-ToolboxContext
    if (-not (Assert-SplitContextAllowed -ActionLabel 'TEMP' -IsUserScopeWrite).Allowed) { return (New-ToolboxResult -ToolName 'Maintenance.TempCleanup' -Category 'Maintenance' -Status 'SKIPPED' -Summary 'Nettoyage limite a la session standard du compte cible.') }
    $dir=Join-Path $ctx.TargetProfile.ProfilePath 'AppData\Local\Temp'
    $dir=Assert-ToolboxLocalPath -Path $dir -Directory
    $cutoff=(Get-Date).AddDays(-$ctx.Settings.Thresholds.TempMinAgeDays)
    # Uniquement les fichiers directs, aucun parcours des sous-dossiers.
    $files=@(Get-ChildItem -LiteralPath $dir -File -Force -ErrorAction Stop | Where-Object { $_.LastWriteTime -lt $cutoff -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) })
    if (-not $DryRun -and -not (Confirm-SensitiveAction -Title 'Supprimer les anciens fichiers TEMP directs' -ScopeLabel "$dir ($($files.Count) fichiers)" -Consequences @('Suppression definitive; fermer les applications.') -RequireDoubleConfirm -ConfirmPhrase 'TEMP')) { return (New-ToolboxResult -ToolName 'Maintenance.TempCleanup' -Category 'Maintenance' -Status 'CANCELLED' -Summary 'Annule.') }
    $count=0; $warnings=@()
    foreach ($f in $files) {
        try {
            if (-not $DryRun) {
                Assert-ToolboxLocalPath -Path $f.FullName -File | Out-Null
                $now=Get-Item -LiteralPath $f.FullName -Force -ErrorAction Stop
                if ($now.LastWriteTime -ge $cutoff) { continue }
                Remove-Item -LiteralPath $now.FullName -ErrorAction Stop
            }
            $count++
        } catch { $warnings += 'Fichier inaccessible ou verrouille, ignore.' }
    }
    return (New-ToolboxResult -ToolName 'Maintenance.TempCleanup' -Category 'Maintenance' -Status $(if($warnings.Count){'WARNING'}else{'OK'}) -Summary "$(if($DryRun){'Simulation'}else{'Suppression'}) : $count fichier(s) directs." -Warnings $warnings)
}

function Invoke-MaintenanceWindowsUpdateReset {
    [CmdletBinding()]
    param()
    return (New-ToolboxResult -ToolName 'Maintenance.ResetWindowsUpdate' -Category 'Maintenance' -Status 'SKIPPED' -Summary 'Reset WU suspendu : utiliser la procedure Microsoft validee par le SI. Aucun service ou dossier modifie.')
}

function Invoke-MaintenanceChkdskScan {
    [CmdletBinding()]
    param(
        [string]$DriveLetter = $env:SystemDrive
    )

    $ctx = Get-ToolboxContext
    if (-not $ctx.IsAdmin) {
        return (New-ToolboxResult -ToolName 'Maintenance.ChkdskScan' -Category 'Maintenance' -Status 'ERROR' -Summary 'Droits administrateur requis pour chkdsk /scan.')
    }

    $dl = $DriveLetter.Trim().ToUpperInvariant()
    if ($dl -notmatch '^[A-Z]:$') {
        return (New-ToolboxResult -ToolName 'Maintenance.ChkdskScan' -Category 'Maintenance' -Status 'ERROR' -Summary "Lettre de lecteur invalide : '$DriveLetter' (format attendu ex. C:).")
    }

    $volume = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$dl'" -ErrorAction Stop
    if (-not $volume -or $volume.FileSystem -ne 'NTFS' -or $volume.DriveType -ne 3) { return (New-ToolboxResult -ToolName 'Maintenance.ChkdskScan' -Category 'Maintenance' -Status 'SKIPPED' -Summary 'Volume fixe NTFS requis.') }
    $res = Invoke-NativeCommand -FilePath 'chkdsk.exe' -Arguments "$dl /scan" -TimeoutSeconds 900
    if ($res.TimedOut) {
        return (New-ToolboxResult -ToolName 'Maintenance.ChkdskScan' -Category 'Maintenance' -Status 'ERROR' -Summary "Timeout pendant chkdsk $dl /scan." -Commands @("chkdsk.exe $dl /scan") -ExitCode -1)
    }

    $status = if ($res.ExitCode -eq 0) { 'OK' } elseif ($res.ExitCode -eq 1 -or $res.ExitCode -eq 2) { 'WARNING' } else { 'ERROR' }
    return (New-ToolboxResult -ToolName 'Maintenance.ChkdskScan' -Category 'Maintenance' -Status $status -Summary "chkdsk $dl /scan termine (code $($res.ExitCode))." -Commands @("chkdsk.exe $dl /scan") -Details ([pscustomobject]@{ Output = ([string]$res.StdOut).Trim() }) -ExitCode $res.ExitCode)
}

function Invoke-MaintenanceRestorePoint {
    [CmdletBinding()]
    param(
        [string]$Description = 'Toolbox Tech v2.1 - Point pre-intervention'
    )

    $ctx = Get-ToolboxContext
    if (-not $ctx.IsAdmin) {
        return (New-ToolboxResult -ToolName 'Maintenance.RestorePoint' -Category 'Maintenance' -Status 'ERROR' -Summary 'Droits administrateur requis pour creer un point de restauration.')
    }

    try {
        Checkpoint-Computer -Description $Description -RestorePointType 'MODIFY_SETTINGS' -ErrorAction Stop
        return (New-ToolboxResult -ToolName 'Maintenance.RestorePoint' -Category 'Maintenance' -Status 'OK' -Summary "Point de restauration cree : '$Description'." -Commands @('Checkpoint-Computer'))
    }
    catch {
        return (New-ToolboxResult -ToolName 'Maintenance.RestorePoint' -Category 'Maintenance' -Status 'WARNING' -Summary "Point de restauration non cree (protection desactivee ou limite 24h) : $($_.Exception.Message)" -Commands @('Checkpoint-Computer') -Warnings @($_.Exception.Message))
    }
}

function Get-MaintenanceVolumeOptimizationReport {
    [CmdletBinding()]
    param()

    $ctx = Get-ToolboxContext
    if (-not $ctx.IsAdmin) {
        return (New-ToolboxResult -ToolName 'Maintenance.OptimizeAnalyze' -Category 'Maintenance' -Status 'ERROR' -Summary 'Droits administrateur requis pour Optimize-Volume -Analyze.')
    }

    $rows = @()
    $warnings = @()
    try {
        $vols = @(Get-Volume -ErrorAction Stop | Where-Object { $_.DriveLetter -and $_.DriveType -eq 'Fixed' -and $_.FileSystem -eq 'NTFS' })
        foreach ($v in $vols) {
            try {
                $res = Optimize-Volume -DriveLetter $v.DriveLetter -Analyze -Verbose:$false -ErrorAction Stop 4>&1
                $rows += [pscustomobject]@{ Drive = ($v.DriveLetter + ':'); Size = Format-ByteSize -Bytes ([double]$v.Size); Status = 'Analyse terminee'; Note = 'Utilisez defrag/TRIM uniquement si recommande' }
            }
            catch {
                $warnings += "Analyse $($v.DriveLetter): impossible : $($_.Exception.Message)"
            }
        }
    }
    catch {
        return (New-ToolboxResult -ToolName 'Maintenance.OptimizeAnalyze' -Category 'Maintenance' -Status 'ERROR' -Summary "Enumeration des volumes impossible : $($_.Exception.Message)" -Errors @($_.Exception.Message))
    }

    return (New-ToolboxResult -ToolName 'Maintenance.OptimizeAnalyze' -Category 'Maintenance' -Status $(if ($warnings.Count -gt 0) { 'WARNING' } else { 'OK' }) -Summary "$($rows.Count) volume(s) NTFS analyse(s)." -Commands @('Optimize-Volume -Analyze') -Details ([pscustomobject]@{ Volumes = $rows }) -Warnings $warnings)
}

function Show-MaintenanceMenu {
    [CmdletBinding()]
    param()

    while ($true) {
        Write-ToolboxHeader -SubTitle 'MAINTENANCE SYSTEME WINDOWS (Lot 3)'
        Write-Host '  1. Creer un point de restauration systeme (admin)'
        Write-Host '  2. SFC /scannow (admin)'
        Write-Host '  3. DISM CheckHealth (admin)'
        Write-Host '  4. DISM ScanHealth (admin)'
        Write-Host '  5. DISM RestoreHealth (admin, confirm.)'
        Write-Host '  6. DISM StartComponentCleanup (admin, confirm.)'
        Write-Host '  7. Nettoyage TEMP - Simulation (Dry-Run)'
        Write-Host '  8. Nettoyage TEMP - Execution (confirm.)'
        Write-Host '  9. Reset Windows Update (procedure manuelle, suspendu)'
        Write-Host '  A. CHKDSK /scan en ligne (admin, non destructif)'
        Write-Host '  B. Analyser les volumes NTFS (Optimize-Volume -Analyze, admin)'
        Write-Host '  0. Retour au menu principal'
        Write-Host ''

        $choice = Read-MenuChoice -ValidChoices @('0','1','2','3','4','5','6','7','8','9','A','B') -Prompt 'Votre choix'
        if ($choice -eq '0') { return }

        $result = $null
        switch ($choice) {
            '1' { $result = Invoke-ToolboxAction -ToolName 'Maintenance.RestorePoint'        -Category 'Maintenance' -ScriptBlock { Invoke-MaintenanceRestorePoint } }
            '2' { $result = Invoke-ToolboxAction -ToolName 'Maintenance.SfcScan'             -Category 'Maintenance' -ScriptBlock { Invoke-MaintenanceSfc } }
            '3' { $result = Invoke-ToolboxAction -ToolName 'Maintenance.Dism.CheckHealth'    -Category 'Maintenance' -ScriptBlock { Invoke-MaintenanceDism -Mode 'CheckHealth' } }
            '4' { $result = Invoke-ToolboxAction -ToolName 'Maintenance.Dism.ScanHealth'     -Category 'Maintenance' -ScriptBlock { Invoke-MaintenanceDism -Mode 'ScanHealth' } }
            '5' { $result = Invoke-ToolboxAction -ToolName 'Maintenance.Dism.RestoreHealth'  -Category 'Maintenance' -ScriptBlock { Invoke-MaintenanceDism -Mode 'RestoreHealth' } }
            '6' { $result = Invoke-ToolboxAction -ToolName 'Maintenance.Dism.Cleanup'        -Category 'Maintenance' -ScriptBlock { Invoke-MaintenanceDism -Mode 'StartComponentCleanup' } }
            '7' { $result = Invoke-ToolboxAction -ToolName 'Maintenance.TempCleanup.DryRun'  -Category 'Maintenance' -ScriptBlock { Invoke-MaintenanceTempCleanup -DryRun } }
            '8' { $result = Invoke-ToolboxAction -ToolName 'Maintenance.TempCleanup'         -Category 'Maintenance' -ScriptBlock { Invoke-MaintenanceTempCleanup } }
            '9' { $result = Invoke-ToolboxAction -ToolName 'Maintenance.ResetWindowsUpdate'  -Category 'Maintenance' -ScriptBlock { Invoke-MaintenanceWindowsUpdateReset } }
            'A' {
                $drv = Read-Host 'Lettre du lecteur (ex. C:)'
                if ([string]::IsNullOrWhiteSpace($drv)) { $drv = $env:SystemDrive }
                $result = Invoke-ToolboxAction -ToolName 'Maintenance.ChkdskScan' -Category 'Maintenance' -ScriptBlock { Invoke-MaintenanceChkdskScan -DriveLetter $drv }
            }
            'B' { $result = Invoke-ToolboxAction -ToolName 'Maintenance.OptimizeAnalyze' -Category 'Maintenance' -ScriptBlock { Get-MaintenanceVolumeOptimizationReport } }
        }

        if ($null -ne $result -and $null -ne $result.Details) {
            Write-Host ''
            Show-ToolboxDetails -Details $result.Details
        }
        Wait-ToolboxPause -Message 'Appuyez sur Entree pour revenir au menu Maintenance...'
    }
}
