#Requires -Version 5.1
<#
.SYNOPSIS
    Toolbox Tech v2.1 - Evenements par metadonnees, services et redemarrage.
.DESCRIPTION
    Windows PowerShell 5.1. Candidat a recette. UTF-8 BOM / CRLF.
#>

function Get-DiagnosticRecentErrors {
    [CmdletBinding()]
    param(
        [int]$Days = 0,
        [int]$MaxItems = 0
    )

    $ctx = Get-ToolboxContext
    if ($Days -le 0)     { $Days     = [int]$ctx.Settings.Thresholds.EventLogDays }
    if ($MaxItems -le 0) { $MaxItems = [int]$ctx.Settings.Thresholds.EventLogMaxItems }

    $startTime = (Get-Date).AddDays(-$Days)
    $commands = @("Get-WinEvent System/Application (Level 1,2 depuis $Days j)")
    $warnings = @()
    $errors = @()
    $eventsOut = @()
    $topSources = @()

    $logs = @('System', 'Application')
    foreach ($logName in $logs) {
        try {
            $filter = @{
                LogName   = $logName
                Level     = @(1, 2)
                StartTime = $startTime
            }
            $ev = @(Get-WinEvent -FilterHashtable $filter -MaxEvents $MaxItems -ErrorAction Stop)
            foreach ($e in $ev) {
                $msg = '[Voir Observateur d evenements; message non collecte]'
                if ($msg.Length -gt 240) { $msg = $msg.Substring(0, 240) + '...' }
                $eventsOut += [pscustomobject]@{
                    TimeCreated = $e.TimeCreated.ToString('yyyy-MM-dd HH:mm:ss')
                    LogName     = $e.LogName
                    Level       = $e.LevelDisplayName
                    EventId     = $e.Id
                    Provider    = $e.ProviderName
                    Message     = $msg
                }
            }
        }
        catch {
            if ($_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*') {
                # Aucun evenement critique/erreur sur la periode
            }
            else {
                $warnings += "Lecture du journal '$logName' limitee : $($_.Exception.Message)"
            }
        }
    }

    if ($eventsOut.Count -gt 0) {
        $topSources = @($eventsOut | Group-Object -Property Provider, EventId | Sort-Object -Property Count -Descending | Select-Object -First 10 | ForEach-Object {
            [pscustomobject]@{
                SourceAndId = $_.Name
                Count       = $_.Count
            }
        })
    }

    $status = if ($eventsOut.Count -gt 0) {
        'WARNING'
    }
    elseif ($warnings.Count -gt 0) {
        'WARNING'
    }
    else {
        'OK'
    }

    $finding=if ($eventsOut.Count -gt 0) { 'EVENTS_FOUND' } elseif ($warnings.Count -gt 0) { 'EVENTS_PARTIAL' } else { 'OK' }
    if ($eventsOut.Count -gt 0) { $warnings += 'Des événements critiques ou des erreurs ont été recensés; ils ne constituent pas tous une panne actuelle.' }
    $summary = "$($eventsOut.Count) evenement(s) echantillonnes (max $MaxItems par journal) sur les $Days derniers jours (System + Application)."
    $details = [pscustomobject]@{
        PeriodDays = $Days
        TotalFound = $eventsOut.Count
        TopSources = $topSources
        Sample     = @($eventsOut | Select-Object -First 25)
    }

    return (New-ToolboxResult -ToolName 'Diagnostic.RecentErrors' -Category 'Diagnostic' -Status $status -FindingCode $finding -Summary $summary -Commands $commands -Details $details -Errors $errors -Warnings $warnings)
}

function Get-DiagnosticCrashHistory {
    [CmdletBinding()]
    param(
        [int]$Days = 30
    )

    $startTime = (Get-Date).AddDays(-$Days)
    $commands = @('Get-WinEvent Kernel-Power 41 / EventLog 6008 / WER-SystemErrorReporting 1001', 'Inspection C:\Windows\Minidump')
    $warnings = @()
    $crashes = @()

    $eventSpecs = @(
        @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-Power'; Id = 41; Label = 'Arret brutal / Redemarrage inattendu (KP41)' },
        @{ LogName = 'System'; ProviderName = 'EventLog'; Id = 6008; Label = 'Arret precedent non planifie (6008)' },
        @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-WER-SystemErrorReporting'; Id = 1001; Label = 'BugCheck / Ecran bleu (1001)' }
    )

    foreach ($spec in $eventSpecs) {
        try {
            $filter = @{
                LogName      = $spec.LogName
                ProviderName = $spec.ProviderName
                Id           = $spec.Id
                StartTime    = $startTime
            }
            $hits = @(Get-WinEvent -FilterHashtable $filter -MaxEvents 50 -ErrorAction Stop)
            foreach ($h in $hits) {
                $msg = '[Voir Observateur d evenements; message non collecte]'
                if ($msg.Length -gt 200) { $msg = $msg.Substring(0, 200) + '...' }
                $crashes += [pscustomobject]@{
                    TimeCreated = $h.TimeCreated.ToString('yyyy-MM-dd HH:mm:ss')
                    Type        = $spec.Label
                    EventId     = $h.Id
                    Message     = $msg
                }
            }
        }
        catch {
            if ($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*') {
                $warnings += "Lecture $($spec.ProviderName)/$($spec.Id) impossible : $($_.Exception.Message)"
            }
        }
    }

    $minidumpDir = Join-Path -Path $env:SystemRoot -ChildPath 'Minidump'
    $dumps = @()
    if (Test-Path -LiteralPath $minidumpDir) {
        try {
            $dumps = @(Get-ChildItem -LiteralPath $minidumpDir -Filter '*.dmp' -ErrorAction Stop | Sort-Object -Property LastWriteTime -Descending | Select-Object -First 20 | ForEach-Object {
                [pscustomobject]@{
                    Name          = $_.Name
                    LastWriteTime = $_.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss')
                    Size          = Format-ByteSize -Bytes ([double]$_.Length)
                }
            })
        }
        catch {
            $warnings += 'Acces au dossier Minidump refuse (droits admin requis).'
        }
    }

    $status = if ($crashes.Count -gt 0 -or $dumps.Count -gt 0 -or $warnings.Count -gt 0) { 'WARNING' } else { 'OK' }
    $summary = "$($crashes.Count) evenement(s) de crash/arret brutal sur $Days j | $($dumps.Count) fichier(s) Minidump."

    $details = [pscustomobject]@{
        PeriodDays = $Days
        Events     = @($crashes | Sort-Object -Property TimeCreated -Descending)
        Minidumps  = $dumps
    }

    return (New-ToolboxResult -ToolName 'Diagnostic.CrashHistory' -Category 'Diagnostic' -Status $status -Summary $summary -Commands $commands -Details $details -Warnings $warnings)
}

function Get-DiagnosticCoreServices {
    [CmdletBinding()]
    param()

    $serviceSpecs = @(
        @{ Name = 'wuauserv';     Label = 'Windows Update';                ExpectRunning = $false },
        @{ Name = 'bits';         Label = 'Transfert intelligent (BITS)';  ExpectRunning = $false },
        @{ Name = 'Spooler';      Label = 'Spouleur d''impression';        ExpectRunning = $true  },
        @{ Name = 'Winmgmt';      Label = 'Instrumentation WMI';           ExpectRunning = $true  },
        @{ Name = 'EventLog';     Label = 'Journal d''evenements';         ExpectRunning = $true  },
        @{ Name = 'Dhcp';         Label = 'Client DHCP';                   ExpectRunning = $true  },
        @{ Name = 'Dnscache';     Label = 'Client DNS';                    ExpectRunning = $true  },
        @{ Name = 'WinDefend';    Label = 'Microsoft Defender Antivirus';  ExpectRunning = $true  },
        @{ Name = 'CryptSvc';     Label = 'Services de chiffrement';       ExpectRunning = $true  },
        @{ Name = 'TimeBrokerSvc'; Label = 'Time Broker';                  ExpectRunning = $false },
        @{ Name = 'W32Time';      Label = 'Temps Windows';                 ExpectRunning = $false }
    )

    $rows = @()
    $warnings = @()
    foreach ($spec in $serviceSpecs) {
        $svc = Get-Service -Name $spec.Name -ErrorAction SilentlyContinue
        if ($null -eq $svc) {
            $rows += [pscustomobject]@{
                Name      = $spec.Name
                Label     = $spec.Label
                Status    = 'ABSENT'
                StartType = 'N/A'
                Note      = 'Service introuvable sur cette edition Windows'
            }
            continue
        }

        $note = 'OK'
        if ($spec.ExpectRunning -and $svc.Status -ne 'Running') {
            $note = 'Devrait etre demarre'
            $warnings += "Service '$($spec.Label)' ($($spec.Name)) actuellement $($svc.Status)."
        }

        $rows += [pscustomobject]@{
            Name      = $svc.Name
            Label     = $spec.Label
            Status    = [string]$svc.Status
            StartType = [string]$svc.StartType
            Note      = $note
        }
    }

    $status = if ($warnings.Count -gt 0) { 'WARNING' } else { 'OK' }
    $summary = "$($rows.Count) service(s) essentiel(s) verifie(s) | $($warnings.Count) alerte(s)."

    return (New-ToolboxResult -ToolName 'Diagnostic.CoreServices' -Category 'Diagnostic' -Status $status -Summary $summary -Commands @('Get-Service') -Details ([pscustomobject]@{ Services = $rows }) -Warnings $warnings)
}

function Get-DiagnosticPendingReboot {
    [CmdletBinding()]
    param()

    $indicators = @()
    $warnings = @()
    $checks = @(
        @{ Label = 'CBS RebootPending'; Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'; Mode = 'Key' },
        @{ Label = 'Windows Update RebootRequired'; Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'; Mode = 'Key' },
        @{ Label = 'PendingFileRenameOperations'; Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager'; Value = 'PendingFileRenameOperations'; Mode = 'Value' }
    )

    foreach ($c in $checks) {
        $detected = $null
        try {
            if ($c.Mode -eq 'Key') { $detected = Test-Path -LiteralPath $c.Path -ErrorAction Stop }
            else {
                $item=Get-Item -LiteralPath $c.Path -ErrorAction Stop
                $val=$item.GetValue($c.Value,$null)
                $detected=($null -ne $val -and @($val).Count -gt 0)
            }
        } catch { $warnings += "Indicateur non vérifié : $($c.Label)." }
        $indicators += [pscustomobject]@{Indicator=$c.Label;Detected=$detected}
    }

    $active = @($indicators | Where-Object { $_.Detected -eq $true })
    $unknown = @($indicators | Where-Object { $null -eq $_.Detected })
    $finding = if ($active.Count -gt 0) { 'REBOOT_PENDING' } elseif ($unknown.Count -gt 0) { 'REBOOT_UNVERIFIED' } else { 'OK' }
    $status = if ($finding -eq 'OK') { 'OK' } else { 'WARNING' }
    $summary = if ($active.Count -gt 0) { "Redémarrage en attente : $($active.Count) indicateur(s) actif(s)." } elseif ($unknown.Count -gt 0) { 'Lecture partielle : état de redémarrage indéterminé.' } else { 'Aucun redémarrage en attente détecté par les indicateurs consultés.' }
    if ($active.Count -gt 0) { $warnings += 'Redémarrage à planifier avec accord utilisateur et sauvegarde du travail.' }
    $pending=if ($active.Count -gt 0) { $true } elseif ($unknown.Count -gt 0) { $null } else { $false }
    return (New-ToolboxResult -ToolName 'Diagnostic.PendingReboot' -Category 'Diagnostic' -Status $status -FindingCode $finding -Summary $summary -Commands @('Lecture indicateurs registre CBS/WU/PendingFileRenameOperations') -Details ([pscustomobject]@{Indicators=$indicators;RebootPending=$pending}) -Warnings $warnings)

}

function Export-DiagnosticSummary {
    [CmdletBinding()]
    param()

    if (-not (Confirm-SensitiveAction -Title 'Exporter le rapport detaille local' -Consequences @('Contient potentiellement des identifiants, noms, chemins et informations internes. Stockage local uniquement; ne pas diffuser sans relecture.'))) { return (New-ToolboxResult -ToolName 'Diagnostic.ExportSummary' -Category 'Diagnostic' -Status 'CANCELLED' -Summary 'Export annule.') }
    $ctx = Get-ToolboxContext
    $rErr  = Get-DiagnosticRecentErrors
    $rCrsh = Get-DiagnosticCrashHistory
    $rSvc  = Get-DiagnosticCoreServices
    $rReb  = Get-DiagnosticPendingReboot

    $stamp = ((Get-Date -Format 'yyyyMMdd_HHmmss')+'_'+[guid]::NewGuid().ToString('N'))
    $jsonPath = Join-Path -Path $ctx.ReportsPath -ChildPath "DiagnosticSummary_$($env:COMPUTERNAME)_$stamp.json"

    $warnings = @()
    $errors = @()
    $overallStatus = 'OK'
    $highestRank = 0
    foreach ($sub in @($rErr, $rCrsh, $rSvc, $rReb)) {
        $warnings += $sub.Warnings
        $errors += $sub.Errors
        $rank = Get-ToolboxStatusRank -Status $sub.Status
        if ($rank -gt $highestRank) {
            $highestRank = $rank
            $overallStatus = $sub.Status
        }
    }

    $bundle = [pscustomobject]@{
        GeneratedAt   = (Get-Date).ToString('o')
        ComputerName  = $env:COMPUTERNAME
        RecentErrors  = $rErr
        CrashHistory  = $rCrsh
        CoreServices  = $rSvc
        PendingReboot = $rReb
    }

    try {
        Write-ToolboxUtf8File -Path $jsonPath -Content ((Protect-ToolboxObjectForLog $bundle) | ConvertTo-Json -Depth 10)
    }
    catch {
        return (New-ToolboxResult -ToolName 'Diagnostic.ExportSummary' -Category 'Diagnostic' -Status 'ERROR' -Summary "Echec ecriture rapport diagnostic : $($_.Exception.Message)" -Errors @($_.Exception.Message))
    }

    return (New-ToolboxResult -ToolName 'Diagnostic.ExportSummary' -Category 'Diagnostic' -Status $overallStatus -Summary "Synthese diagnostic exportee (statut global : $overallStatus)." -Details $bundle -Errors $errors -Warnings $warnings -ReportPath $jsonPath)
}

function Show-DiagnosticMenu {
    [CmdletBinding()]
    param()

    while ($true) {
        Write-ToolboxHeader -SubTitle 'DIAGNOSTIC SYSTEME & JOURNAUX (Lot 2)'
        Write-Host '  1. Erreurs et evenements critiques recents (System / Application)'
        Write-Host '  2. Historique des arrets inattendus / BSOD / Minidump (30 jours)'
        Write-Host '  3. Etat des services Windows essentiels'
        Write-Host '  4. Verification redemarrage en attente (Pending Reboot)'
        Write-Host '  5. Exporter la synthese diagnostic complete (JSON)'
        Write-Host '  0. Retour au menu principal'
        Write-Host ''

        $choice = Read-MenuChoice -ValidChoices @('0','1','2','3','4','5') -Prompt 'Votre choix'
        if ($choice -eq '0') { return }

        $result = $null
        switch ($choice) {
            '1' { $result = Invoke-ToolboxAction -ToolName 'Diagnostic.RecentErrors'  -Category 'Diagnostic' -ScriptBlock { Get-DiagnosticRecentErrors } }
            '2' { $result = Invoke-ToolboxAction -ToolName 'Diagnostic.CrashHistory'  -Category 'Diagnostic' -ScriptBlock { Get-DiagnosticCrashHistory } }
            '3' { $result = Invoke-ToolboxAction -ToolName 'Diagnostic.CoreServices'  -Category 'Diagnostic' -ScriptBlock { Get-DiagnosticCoreServices } }
            '4' { $result = Invoke-ToolboxAction -ToolName 'Diagnostic.PendingReboot' -Category 'Diagnostic' -ScriptBlock { Get-DiagnosticPendingReboot } }
            '5' { $result = Invoke-ToolboxAction -ToolName 'Diagnostic.ExportSummary' -Category 'Diagnostic' -ScriptBlock { Export-DiagnosticSummary } }
        }

        if ($null -ne $result -and $null -ne $result.Details) {
            Write-Host ''
            Show-ToolboxDetails -Details $result.Details
        }
        Wait-ToolboxPause -Message 'Appuyez sur Entree pour revenir au menu Diagnostic...'
    }
}
