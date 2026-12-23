#Requires -Version 5.1
<#
.SYNOPSIS
    Toolbox Tech v2.1 - Inventaire materiel et batterie; disponibilite des capteurs variable.
.DESCRIPTION
    Windows PowerShell 5.1. Candidat a recette. UTF-8 BOM / CRLF.
#>

function ConvertFrom-BatteryReportHtml {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$HtmlContent
    )

    $designMwh = $null
    $fullMwh = $null
    $cycles = $null

    if ([string]::IsNullOrWhiteSpace($HtmlContent)) {
        return [pscustomobject]@{
            DesignCapacityMWh = $null
            FullChargeMWh     = $null
            CycleCount        = $null
            HealthPercent     = $null
            Parsed            = $false
        }
    }

    $normalized = $HtmlContent -replace '(&nbsp;|&#160;|\u00A0)', ' '

    $designMatch = [regex]::Match($normalized, '(?is)(?:DESIGN CAPACITY|CAPACIT[\u00c9E] NOMINALE|CAPACITE NOMINALE).*?([\d\s\.,]+)\s*mWh')
    if ($designMatch.Success) {
        $digits = ($designMatch.Groups[1].Value -replace '[^\d]', '')
        if ($digits -match '^\d+$' -and [int64]$digits -gt 0) {
            $designMwh = [int64]$digits
        }
    }

    $fullMatch = [regex]::Match($normalized, '(?is)(?:FULL CHARGE CAPACITY|CAPACIT[\u00c9E] DE CHARGE COMPL[\u00c8E]TE|CAPACITE DE CHARGE COMPLETE).*?([\d\s\.,]+)\s*mWh')
    if ($fullMatch.Success) {
        $digits = ($fullMatch.Groups[1].Value -replace '[^\d]', '')
        if ($digits -match '^\d+$' -and [int64]$digits -gt 0) {
            $fullMwh = [int64]$digits
        }
    }

    $cycleMatch = [regex]::Match($normalized, '(?is)(?:CYCLE COUNT|NOMBRE DE CYCLES).*?<td[^>]*>\s*([\d\s]+)\s*</td>')
    if ($cycleMatch.Success) {
        $digits = ($cycleMatch.Groups[1].Value -replace '[^\d]', '')
        if ($digits -match '^\d+$') {
            $cycles = [int]$digits
        }
    }

    $healthPct = $null
    if ($null -ne $designMwh -and $designMwh -gt 0 -and $null -ne $fullMwh) {
        $healthPct = [Math]::Round(([double]$fullMwh / [double]$designMwh) * 100.0, 1)
    }

    return [pscustomobject]@{
        DesignCapacityMWh = $designMwh
        FullChargeMWh     = $fullMwh
        CycleCount        = $cycles
        HealthPercent     = $healthPct
        Parsed            = ($null -ne $designMwh -and $null -ne $fullMwh)
    }
}

function Get-HardwareSystemInventory {
    [CmdletBinding()]
    param()

    $errors = @()
    $warnings = @()
    $commands = @('Get-CimInstance Win32_ComputerSystem', 'Win32_BIOS', 'Win32_Processor', 'Win32_PhysicalMemory', 'Win32_VideoController', 'Win32_BaseBoard')

    $winInfo = Get-WindowsVersionInfo
    $errors += $winInfo.Errors

    $cs = $null
    $bios = $null
    $board = $null
    $cpus = @()
    $ramModules = @()
    $gpus = @()
    $uptime = $null
    $osBoot = $null
    $secureBoot = 'Inconnu'
    $tpmInfo = 'Non verifie (droits admin requis ou absent)'

    try { $cs = Get-CimInstance -ClassName 'Win32_ComputerSystem' -ErrorAction Stop }
    catch { $errors += "Win32_ComputerSystem inaccessible : $($_.Exception.Message)" }

    try {
        $osObj = Get-CimInstance -ClassName 'Win32_OperatingSystem' -ErrorAction Stop
        $osBoot = $osObj.LastBootUpTime
        if ($null -ne $osBoot) {
            $span = (Get-Date) - $osBoot
            $uptime = ('{0} j {1} h {2} min' -f $span.Days, $span.Hours, $span.Minutes)
        }
    }
    catch {
        $errors += "Win32_OperatingSystem (uptime) inaccessible : $($_.Exception.Message)"
    }

    try { $bios = Get-CimInstance -ClassName 'Win32_BIOS' -ErrorAction Stop }
    catch { $warnings += "Win32_BIOS inaccessible : $($_.Exception.Message)" }

    try { $board = Get-CimInstance -ClassName 'Win32_BaseBoard' -ErrorAction Stop }
    catch { $warnings += "Win32_BaseBoard inaccessible : $($_.Exception.Message)" }

    try { $cpus = @(Get-CimInstance -ClassName 'Win32_Processor' -ErrorAction Stop) }
    catch { $errors += "Win32_Processor inaccessible : $($_.Exception.Message)" }

    try { $ramModules = @(Get-CimInstance -ClassName 'Win32_PhysicalMemory' -ErrorAction Stop) }
    catch { $warnings += "Win32_PhysicalMemory inaccessible : $($_.Exception.Message)" }

    try { $gpus = @(Get-CimInstance -ClassName 'Win32_VideoController' -ErrorAction Stop) }
    catch { $warnings += "Win32_VideoController inaccessible : $($_.Exception.Message)" }

    try {
        $sb = Confirm-SecureBootUEFI -ErrorAction Stop
        $secureBoot = if ($sb) { 'Active' } else { 'Desactive' }
    }
    catch {
        $secureBoot = 'Non disponible (BIOS Legacy, VM ou droits insuffisants)'
    }

    $ctx = Get-ToolboxContext
    if ($ctx.IsAdmin) {
        $commands += 'Get-Tpm'
        try {
            $tpm = Get-Tpm -ErrorAction Stop
            $tpmInfo = "Present=$($tpm.TpmPresent), Pret=$($tpm.TpmReady), Active=$($tpm.TpmActivated)"
        }
        catch {
            $tpmInfo = "Inaccessible ($($_.Exception.Message))"
        }
    }

    $totalRamBytes = 0.0
    $ramDetails = @()
    foreach ($m in $ramModules) {
        $cap = [double]$m.Capacity
        $totalRamBytes += $cap
        $ramDetails += [pscustomobject]@{
            Slot         = $m.DeviceLocator
            Capacity     = Format-ByteSize -Bytes $cap
            SpeedMHz     = $m.Speed
            Manufacturer = $m.Manufacturer
            PartNumber   = if ($m.PartNumber) { $m.PartNumber.Trim() } else { '' }
        }
    }
    if ($totalRamBytes -eq 0 -and $null -ne $cs -and $cs.TotalPhysicalMemory) {
        $totalRamBytes = [double]$cs.TotalPhysicalMemory
    }

    $biosDate = ''
    if ($null -ne $bios -and $bios.ReleaseDate) {
        try { $biosDate = ([datetime]$bios.ReleaseDate).ToString('yyyy-MM-dd') } catch { $biosDate = [string]$bios.ReleaseDate }
    }

    $details = [pscustomobject]@{
        ComputerName   = $env:COMPUTERNAME
        Manufacturer   = if ($cs) { $cs.Manufacturer } else { 'Inconnu' }
        Model          = if ($cs) { $cs.Model } else { 'Inconnu' }
        SerialNumber   = if ($bios) { $bios.SerialNumber } else { 'Inconnu' }
        BIOSVersion    = if ($bios) { ($bios.SMBIOSBIOSVersion) } else { 'Inconnu' }
        BIOSDate       = $biosDate
        Motherboard    = if ($board) { "$($board.Manufacturer) $($board.Product)".Trim() } else { 'Inconnu' }
        OS             = $winInfo.ShortLabel
        LastBoot       = if ($osBoot) { $osBoot.ToString('yyyy-MM-dd HH:mm:ss') } else { 'Inconnu' }
        Uptime         = if ($uptime) { $uptime } else { 'Inconnu' }
        Domain         = if ($cs) { $cs.Domain } else { '' }
        PartOfDomain   = if ($cs) { [bool]$cs.PartOfDomain } else { $false }
        SecureBoot     = $secureBoot
        TPM            = $tpmInfo
        Processors     = @($cpus | ForEach-Object {
            [pscustomobject]@{
                Name      = ($_.Name -replace '\s+', ' ').Trim()
                Cores     = $_.NumberOfCores
                Logical   = $_.NumberOfLogicalProcessors
                MaxMHz    = $_.MaxClockSpeed
            }
        })
        TotalRAM       = Format-ByteSize -Bytes $totalRamBytes
        RAMModules     = $ramDetails
        GPUs           = @($gpus | ForEach-Object {
            [pscustomobject]@{
                Name          = $_.Name
                DriverVersion = $_.DriverVersion
                Resolution    = if ($_.CurrentHorizontalResolution -and $_.CurrentVerticalResolution) { "$($_.CurrentHorizontalResolution)x$($_.CurrentVerticalResolution)" } else { 'N/A' }
            }
        })
    }

    $status = if ($errors.Count -gt 0 -and $null -eq $cs) {
        'ERROR'
    }
    elseif ($errors.Count -gt 0 -or $warnings.Count -gt 0) {
        'WARNING'
    }
    else {
        'OK'
    }

    $cpuSummary = if ($cpus.Count -gt 0) { ($cpus[0].Name -replace '\s+', ' ').Trim() } else { 'CPU inconnu' }
    $summary = "$($details.Manufacturer) $($details.Model) | $cpuSummary | RAM $($details.TotalRAM) | $($winInfo.ShortLabel)"

    return (New-ToolboxResult -ToolName 'Hardware.SystemInventory' -Category 'Hardware' -Status $status -Summary $summary -Commands $commands -Details $details -Errors $errors -Warnings $warnings)
}

function Get-HardwareStorageHealth {
    [CmdletBinding()]
    param()

    $ctx = Get-ToolboxContext
    $warnPct = [double]$ctx.Settings.Thresholds.DiskFreeWarnPercent
    $critPct = [double]$ctx.Settings.Thresholds.DiskFreeCritPercent

    $errors = @()
    $warnings = @()
    $commands = @('Get-PhysicalDisk', 'Get-StorageReliabilityCounter', 'Get-CimInstance Win32_LogicalDisk')

    $diskList = @()
    $hasCritical = $false
    $hasWarning = $false

    try {
        $physDisks = @(Get-PhysicalDisk -ErrorAction Stop)
        foreach ($d in $physDisks) {
            $health = [string]$d.HealthStatus
            $opStatus = (@($d.OperationalStatus) -join ', ')
            $tempC = $null
            $wear = $null
            $powerOnHours = $null
            $readErrors = $null
            $writeErrors = $null
            $relNote = 'Non disponible'

            try {
                $rel = $d | Get-StorageReliabilityCounter -ErrorAction Stop
                if ($null -ne $rel -and @($rel).Count -eq 1) {
                    $tempC = $rel.Temperature
                    $wear = $rel.Wear
                    $powerOnHours = $rel.PowerOnHours
                    $readErrors = $rel.ReadErrorsUncorrected
                    $writeErrors = $rel.WriteErrorsUncorrected
                    $relNote = if ($null -ne $tempC -or $null -ne $wear -or $null -ne $readErrors -or $null -ne $writeErrors -or $null -ne $powerOnHours) { 'Compteurs partiels accessibles' } else { 'Compteurs non exposes' }
                }
            }
            catch {
                $relNote = if (-not $ctx.IsAdmin) { 'Non disponible (droits admin requis)' } else { 'Non supporte par le controleur/VM/USB' }
            }

            if ($health -eq 'Unhealthy') {
                $hasCritical = $true
                $warnings += "Disque '$($d.FriendlyName)' signale UNHEALTHY ($opStatus)."
            }
            elseif ($health -ne 'Healthy') {
                $hasWarning = $true
                $warnings += "Disque '$($d.FriendlyName)' etat non confirme ($health / $opStatus)."
            }

            if ($null -ne $wear -and [int]$wear -ge 80) {
                $hasWarning = $true
                $warnings += "Usure SSD elevee sur '$($d.FriendlyName)' : $wear %."
            }
            if ($null -ne $tempC -and [int]$tempC -ge 55) {
                $hasWarning = $true
                $warnings += "Temperature elevee sur '$($d.FriendlyName)' : $tempC C."
            }
            if (($null -ne $readErrors -and [int64]$readErrors -gt 0) -or ($null -ne $writeErrors -and [int64]$writeErrors -gt 0)) {
                $hasWarning = $true
                $warnings += "Erreurs non corrigees detectees sur '$($d.FriendlyName)' (Lecture=$readErrors, Ecriture=$writeErrors)."
            }

            $diskList += [pscustomobject]@{
                FriendlyName       = $d.FriendlyName
                SerialNumber       = $d.SerialNumber
                MediaType          = [string]$d.MediaType
                BusType            = [string]$d.BusType
                Size               = Format-ByteSize -Bytes ([double]$d.Size)
                HealthStatus       = $health
                OperationalStatus  = $opStatus
                TemperatureC       = $tempC
                WearPercent        = $wear
                PowerOnHours       = $powerOnHours
                ReadErrorsUncorr   = $readErrors
                WriteErrorsUncorr  = $writeErrors
                SmartNote          = $relNote
            }
        }
    }
    catch {
        $warnings += "Get-PhysicalDisk indisponible ($($_.Exception.Message)). Repli sur Win32_DiskDrive."
        $commands += 'Get-CimInstance Win32_DiskDrive'
        try {
            $fallbackDisks = @(Get-CimInstance -ClassName 'Win32_DiskDrive' -ErrorAction Stop)
            foreach ($fd in $fallbackDisks) {
                if ($fd.Status -and $fd.Status -ne 'OK') { $hasWarning = $true }
                $diskList += [pscustomobject]@{
                    FriendlyName      = $fd.Model
                    SerialNumber      = $fd.SerialNumber
                    MediaType         = $fd.MediaType
                    BusType           = $fd.InterfaceType
                    Size              = Format-ByteSize -Bytes ([double]$fd.Size)
                    HealthStatus      = $fd.Status
                    OperationalStatus = 'Fallback Win32_DiskDrive'
                    TemperatureC      = $null
                    WearPercent       = $null
                    PowerOnHours      = $null
                    ReadErrorsUncorr  = $null
                    WriteErrorsUncorr = $null
                    SmartNote         = 'SMART etendu non disponible via Win32_DiskDrive'
                }
            }
        }
        catch {
            $errors += "Win32_DiskDrive inaccessible : $($_.Exception.Message)"
        }
    }

    $volList = @()
    try {
        $vols = @(Get-CimInstance -ClassName 'Win32_LogicalDisk' -Filter 'DriveType = 3' -ErrorAction Stop)
        foreach ($v in $vols) {
            $total = [double]$v.Size
            $free = [double]$v.FreeSpace
            $freePct = if ($total -gt 0) { [Math]::Round(($free / $total) * 100.0, 1) } else { $null }
            $volState = 'OK'
            if ($null -eq $freePct -or $null -eq $v.FreeSpace) { $volState='UNKNOWN'; $hasWarning=$true; $warnings += 'Espace volume non determine.' }
            elseif ($freePct -le $critPct) {
                $volState = 'CRITICAL'
                $hasCritical = $true
                $warnings += "Volume $($v.DeviceID) critique : $freePct % libre ($(Format-ByteSize -Bytes $free))."
            }
            elseif ($freePct -le $warnPct) {
                $volState = 'WARNING'
                $hasWarning = $true
                $warnings += "Volume $($v.DeviceID) faible espace : $freePct % libre ($(Format-ByteSize -Bytes $free))."
            }

            $volList += [pscustomobject]@{
                Drive       = $v.DeviceID
                Label       = $v.VolumeName
                FileSystem  = $v.FileSystem
                TotalSize   = Format-ByteSize -Bytes $total
                FreeSpace   = Format-ByteSize -Bytes $free
                FreePercent = $freePct
                State       = $volState
            }
        }
    }
    catch {
        $errors += "Win32_LogicalDisk inaccessible : $($_.Exception.Message)"
    }

    $status = if ($hasCritical -or ($errors.Count -gt 0 -and $diskList.Count -eq 0 -and $volList.Count -eq 0)) {
        'ERROR'
    }
    elseif ($hasWarning -or $errors.Count -gt 0 -or $warnings.Count -gt 0) {
        'WARNING'
    }
    else {
        'OK'
    }

    $details = [pscustomobject]@{
        PhysicalDisks = $diskList
        LogicalDisks  = $volList
        Thresholds    = [pscustomobject]@{ WarnPercent = $warnPct; CritPercent = $critPct }
    }

    $summary = "$($diskList.Count) disque(s) physique(s), $($volList.Count) volume(s) fixe(s) analyse(s)."
    return (New-ToolboxResult -ToolName 'Hardware.StorageHealth' -Category 'Hardware' -Status $status -Summary $summary -Commands $commands -Details $details -Errors $errors -Warnings $warnings)
}

function ConvertTo-HardwareBatteryRuntime {
    param([AllowNull()]$Minutes)
    # Valeur observee pour une estimation indisponible (0xFFFFFFFF secondes / 60).
    # Valeurs negatives, hors plage ou non numeriques : pas d'estimation.
    if ($null -eq $Minutes) { return $null }
    $value = 0L
    if (-not [long]::TryParse([string]$Minutes,[ref]$value) -or $value -lt 0 -or $value -ge 71582788) { return $null }
    return $value
}

function Get-HardwareBatteryReport {
    [CmdletBinding()]
    param()

    if (-not (Confirm-SensitiveAction -Title 'Exporter le rapport detaille local' -Consequences @('Contient potentiellement des identifiants, noms, chemins et informations internes. Stockage local uniquement; ne pas diffuser sans relecture.'))) { return (New-ToolboxResult -ToolName 'Hardware.BatteryReport' -Category 'Hardware' -Status 'CANCELLED' -Summary 'Export annule.') }
    $ctx = Get-ToolboxContext
    $warnHealth = [double]$ctx.Settings.Thresholds.BatteryHealthWarnPercent
    $commands = @('Get-CimInstance Win32_Battery')
    $warnings = @()
    $errors = @()

    $batteries = @()
    try {
        $batteries = @(Get-CimInstance -ClassName 'Win32_Battery' -ErrorAction Stop)
    }
    catch {
        $warnings += "Win32_Battery inaccessible : $($_.Exception.Message)"
    }

    if ($batteries.Count -eq 0) {
        return (New-ToolboxResult -ToolName 'Hardware.BatteryReport' -Category 'Hardware' -Status 'SKIPPED' -Summary 'Aucune batterie detectee (poste fixe ou machine virtuelle).' -Commands $commands -Warnings $warnings)
    }

    $batSummary = @()
    foreach ($b in $batteries) {
        $batSummary += [pscustomobject]@{
            Name                 = $b.Name
            Status               = $b.Status
            EstimatedChargePct   = $b.EstimatedChargeRemaining
            EstimatedRunTimeMin  = ConvertTo-HardwareBatteryRuntime $b.EstimatedRunTime
            BatteryStatusCode    = $b.BatteryStatus
        }
    }

    $stamp = ((Get-Date -Format 'yyyyMMdd_HHmmss')+'_'+[guid]::NewGuid().ToString('N'))
    $reportPath = Join-Path -Path $ctx.ReportsPath -ChildPath "BatteryReport_$($env:COMPUTERNAME)_$stamp.html"
    $commands += "powercfg.exe /batteryreport /output `"$reportPath`""

    $timeoutSec = [int]$ctx.Settings.Network.CommandTimeoutSeconds
    $cmdRes = Invoke-NativeCommand -FilePath 'powercfg.exe' -ArgumentVector @('/batteryreport','/output',$reportPath) -TimeoutSeconds $timeoutSec

    $parsed = [pscustomobject]@{
        DesignCapacityMWh = $null
        FullChargeMWh     = $null
        CycleCount        = $null
        HealthPercent     = $null
        Parsed            = $false
    }

    if ($cmdRes.TimedOut -or $cmdRes.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $reportPath)) {
        $errText = if ($cmdRes.ErrorMessage) { $cmdRes.ErrorMessage } elseif ($cmdRes.StdErr) { $cmdRes.StdErr.Trim() } else { "Code $($cmdRes.ExitCode)" }
        $warnings += "powercfg /batteryreport a echoue : $errText"
        if (-not $ctx.IsAdmin) { $warnings += 'Si Windows refuse les droits, relancer uniquement depuis l installation administrateur autorisee. Inventaire de batterie limite aux donnees CIM; aucune elevation automatique.' }
        $reportPath = $null
    }
    else {
        try {
            $html = Get-Content -LiteralPath $reportPath -Raw -Encoding UTF8 -ErrorAction Stop
            if ($batteries.Count -eq 1) { $parsed = ConvertFrom-BatteryReportHtml -HtmlContent $html } else { $warnings += 'Plusieurs batteries : calcul automatique non fiable, rapport HTML a consulter.' }
            if (-not $parsed.Parsed) {
                $warnings += 'Rapport HTML genere mais capacites mWh non reconnues automatiquement.'
            }
        }
        catch {
            $warnings += "Lecture du rapport HTML impossible : $($_.Exception.Message)"
        }
    }

    $status = 'OK'
    if ($null -ne $parsed.HealthPercent -and $parsed.HealthPercent -lt $warnHealth) {
        $status = 'WARNING'
        $warnings += "Sante batterie inferieure au seuil ($($parsed.HealthPercent) % < $warnHealth %)."
    }
    elseif ($warnings.Count -gt 0) {
        $status = 'WARNING'
    }

    $healthLabel = if ($null -ne $parsed.HealthPercent) { "$($parsed.HealthPercent) %" } else { 'Indeterminee' }
    $summary = "$($batteries.Count) batterie(s) detectee(s) | Sante estimee : $healthLabel"

    $details = [pscustomobject]@{
        Batteries       = $batSummary
        Metrics         = $parsed
        HealthThreshold = $warnHealth
    }

    return (New-ToolboxResult -ToolName 'Hardware.BatteryReport' -Category 'Hardware' -Status $status -Summary $summary -Commands $commands -Details $details -Errors $errors -Warnings $warnings -ExitCode $cmdRes.ExitCode -ReportPath $reportPath)
}

function Export-HardwareSummary {
    [CmdletBinding()]
    param(
        [pscustomobject]$InventoryResult = $null,
        [pscustomobject]$StorageResult = $null,
        [pscustomobject]$BatteryResult = $null
    )

    if (-not (Confirm-SensitiveAction -Title 'Exporter le rapport detaille local' -Consequences @('Contient potentiellement des identifiants, noms, chemins et informations internes. Stockage local uniquement; ne pas diffuser sans relecture.'))) { return (New-ToolboxResult -ToolName 'Hardware.ExportSummary' -Category 'Hardware' -Status 'CANCELLED' -Summary 'Export annule.') }
    $ctx = Get-ToolboxContext
    if ($null -eq $InventoryResult) { $InventoryResult = Get-HardwareSystemInventory }
    if ($null -eq $StorageResult)   { $StorageResult   = Get-HardwareStorageHealth }
    if ($null -eq $BatteryResult)   { $BatteryResult   = Get-HardwareBatteryReport }

    $stamp = ((Get-Date -Format 'yyyyMMdd_HHmmss')+'_'+[guid]::NewGuid().ToString('N'))
    $jsonPath = Join-Path -Path $ctx.ReportsPath -ChildPath "HardwareSummary_$($env:COMPUTERNAME)_$stamp.json"

    $bundle = [pscustomobject]@{
        GeneratedAt  = (Get-Date).ToString('o')
        ComputerName = $env:COMPUTERNAME
        ExecUser     = $ctx.ExecUser
        TargetUser   = $ctx.TargetProfile.AccountName
        Inventory    = $InventoryResult
        Storage      = $StorageResult
        Battery      = $BatteryResult
    }

    $warnings = @()
    $errors = @()
    $overallStatus = 'OK'
    $highestRank = 0
    foreach ($sub in @($InventoryResult, $StorageResult, $BatteryResult)) {
        $warnings += $sub.Warnings
        $errors += $sub.Errors
        $rank = Get-ToolboxStatusRank -Status $sub.Status
        if ($rank -gt $highestRank) {
            $highestRank = $rank
            $overallStatus = $sub.Status
        }
    }

    try {
        $json = (Protect-ToolboxObjectForLog $bundle) | ConvertTo-Json -Depth 10
        Write-ToolboxUtf8File -Path $jsonPath -Content $json
    }
    catch {
        return (New-ToolboxResult -ToolName 'Hardware.ExportSummary' -Category 'Hardware' -Status 'ERROR' -Summary "Echec ecriture rapport JSON : $($_.Exception.Message)" -Errors @($_.Exception.Message))
    }

    return (New-ToolboxResult -ToolName 'Hardware.ExportSummary' -Category 'Hardware' -Status $overallStatus -Summary "Synthese materielle exportee (statut global : $overallStatus)." -Details $bundle -Errors $errors -Warnings $warnings -ReportPath $jsonPath)
}

function Show-HardwareMenu {
    [CmdletBinding()]
    param()

    while ($true) {
        Write-ToolboxHeader -SubTitle 'DIAGNOSTIC MATERIEL (Lot 2)'
        Write-Host '  1. Inventaire systeme complet (modele, BIOS, CPU, RAM, GPU, SecureBoot/TPM)'
        Write-Host '  2. Sante disques physiques (SMART si disponible) & espace libre'
        Write-Host '  3. Rapport batterie (powercfg /batteryreport + sante)'
        Write-Host '  4. Exporter la synthese materielle complete (JSON + HTML batterie)'
        Write-Host '  0. Retour au menu principal'
        Write-Host ''

        $choice = Read-MenuChoice -ValidChoices @('0','1','2','3','4') -Prompt 'Votre choix'
        if ($choice -eq '0') { return }

        $result = $null
        switch ($choice) {
            '1' { $result = Invoke-ToolboxAction -ToolName 'Hardware.SystemInventory' -Category 'Hardware' -ScriptBlock { Get-HardwareSystemInventory } }
            '2' { $result = Invoke-ToolboxAction -ToolName 'Hardware.StorageHealth'   -Category 'Hardware' -ScriptBlock { Get-HardwareStorageHealth } }
            '3' { $result = Invoke-ToolboxAction -ToolName 'Hardware.BatteryReport'   -Category 'Hardware' -ScriptBlock { Get-HardwareBatteryReport } }
            '4' { $result = Invoke-ToolboxAction -ToolName 'Hardware.ExportSummary'   -Category 'Hardware' -ScriptBlock { Export-HardwareSummary } }
        }

        if ($null -ne $result -and $null -ne $result.Details) {
            Write-Host ''
            Show-ToolboxDetails -Details $result.Details
        }
        Wait-ToolboxPause -Message 'Appuyez sur Entree pour revenir au menu Materiel...'
    }
}
