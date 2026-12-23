#Requires -Version 5.1
<#
.SYNOPSIS
    Toolbox Tech v2.1 - Inventaire, file et page de test locale; purge suspendue.
.DESCRIPTION
    Windows PowerShell 5.1. Candidat a recette. UTF-8 BOM / CRLF.
#>

function Get-PrintersInventory {
    [CmdletBinding()]
    param()

    $commands = @('Get-Printer', 'Get-PrinterPort')
    $warnings = @()
    $printersOut = @()
    $portsOut = @()

    try {
        $printers = @(Get-Printer -ErrorAction Stop)
        foreach ($p in $printers) {
            $printersOut += [pscustomobject]@{
                Name         = $p.Name
                DriverName   = $p.DriverName
                PortName     = $p.PortName
                Shared       = [bool]$p.Shared
                PrinterState = [string]$p.PrinterStatus
                JobCount     = $p.JobCount
            }
        }
    }
    catch {
        return (New-ToolboxResult -ToolName 'Printers.Inventory' -Category 'Printers' -Status 'ERROR' -Summary "Impossible d'interroger Get-Printer (spouleur arrete ?) : $($_.Exception.Message)" -Commands $commands -Errors @($_.Exception.Message))
    }

    try {
        $portsOut = @(Get-PrinterPort -ErrorAction Stop | ForEach-Object {
            [pscustomobject]@{
                Name        = $_.Name
                Description = $_.Description
                HostAddress = $_.PrinterHostAddress
            }
        })
    }
    catch {
        $warnings += "Get-PrinterPort partiel : $($_.Exception.Message)"
    }

    $spooler = Get-Service -Name 'Spooler' -ErrorAction SilentlyContinue
    $spoolState = if ($spooler) { [string]$spooler.Status } else { 'ABSENT' }
    if ($spoolState -ne 'Running') { $warnings += "Service Spooler actuellement : $spoolState." }

    $summary = "$($printersOut.Count) imprimante(s) | Spooler=$spoolState"
    return (New-ToolboxResult -ToolName 'Printers.Inventory' -Category 'Printers' -Status $(if ($warnings.Count -gt 0) { 'WARNING' } else { 'OK' }) -Summary $summary -Commands $commands -Details ([pscustomobject]@{ SpoolerStatus = $spoolState; Printers = $printersOut; Ports = $portsOut }) -Warnings $warnings)
}

function Get-PrintersQueueJobs {
    [CmdletBinding()]
    param()

    $jobsOut = @()
    $warnings = @()
    try {
        $printers = @(Get-Printer -ErrorAction Stop)
        foreach ($p in $printers) {
            try {
                $jobs = @(Get-PrintJob -PrinterName $p.Name -ErrorAction Stop)
                foreach ($j in $jobs) {
                    $jobsOut += [pscustomobject]@{
                        Printer       = $p.Name
                        JobId         = $j.Id
                        DocumentName  = $j.DocumentName
                        UserName      = $j.UserName
                        JobStatus     = [string]$j.JobStatus
                        SubmittedTime = $j.SubmittedTime
                        Size          = Format-ByteSize -Bytes ([double]$j.Size)
                    }
                }
            }
            catch {
                $warnings += "Lecture file '$($p.Name)' impossible."
            }
        }
    }
    catch {
        return (New-ToolboxResult -ToolName 'Printers.QueueJobs' -Category 'Printers' -Status 'ERROR' -Summary "Erreur interrogation files d'impression : $($_.Exception.Message)" -Errors @($_.Exception.Message))
    }

    $status = if ($jobsOut.Count -gt 0 -or $warnings.Count -gt 0) { 'WARNING' } else { 'OK' }
    $summary = "$($jobsOut.Count) travail/travaux en file d'attente."
    return (New-ToolboxResult -ToolName 'Printers.QueueJobs' -Category 'Printers' -Status $status -Summary $summary -Commands @('Get-PrintJob') -Details ([pscustomobject]@{ Jobs = $jobsOut }) -Warnings $warnings)
}

function Invoke-PrintersResetSpoolerQueue {
    [CmdletBinding()]
    param()
    return (New-ToolboxResult -ToolName 'Printers.ResetSpooler' -Category 'Printers' -Status 'SKIPPED' -Summary 'Purge globale suspendue : annuler les travaux dans la file Windows. Aucun service ou fichier modifie.')
}

function Invoke-PrintersPrintTestPage {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$PrinterName
    )

    if ([string]::IsNullOrWhiteSpace($PrinterName)) {
        return (New-ToolboxResult -ToolName 'Printers.TestPage' -Category 'Printers' -Status 'ERROR' -Summary 'Nom d''imprimante vide.')
    }

    try {
        $wmiPrinter = Get-CimInstance -ClassName 'Win32_Printer' -ErrorAction Stop | Where-Object { $_.Name -eq $PrinterName } | Select-Object -First 1
        if ($null -eq $wmiPrinter) {
            return (New-ToolboxResult -ToolName 'Printers.TestPage' -Category 'Printers' -Status 'WARNING' -Summary "Imprimante '$PrinterName' introuvable.")
        }
        if ($wmiPrinter.Network -eq $true -or $wmiPrinter.Local -ne $true) { return (New-ToolboxResult -ToolName 'Printers.TestPage' -Category 'Printers' -Status 'SKIPPED' -Summary 'File non locale : utiliser Windows.') }
        if (-not (Confirm-SensitiveAction -Title 'Imprimer une page de test' -ScopeLabel $PrinterName)) { return (New-ToolboxResult -ToolName 'Printers.TestPage' -Category 'Printers' -Status 'CANCELLED' -Summary 'Annule.') }
        $ret = Invoke-CimMethod -InputObject $wmiPrinter -MethodName 'PrintTestPage' -ErrorAction Stop
        if ($ret.ReturnValue -eq 0) {
            return (New-ToolboxResult -ToolName 'Printers.TestPage' -Category 'Printers' -Status 'OK' -Summary "Page de test envoyee vers '$PrinterName'." -Commands @('Win32_Printer.PrintTestPage'))
        }
        return (New-ToolboxResult -ToolName 'Printers.TestPage' -Category 'Printers' -Status 'WARNING' -Summary "Code retour PrintTestPage : $($ret.ReturnValue)." -ExitCode ([int]$ret.ReturnValue))
    }
    catch {
        return (New-ToolboxResult -ToolName 'Printers.TestPage' -Category 'Printers' -Status 'ERROR' -Summary "Echec envoi page de test : $($_.Exception.Message)" -Errors @($_.Exception.Message))
    }
}

function Export-PrintersInventory {
    [CmdletBinding()]
    param()

    if (-not (Confirm-SensitiveAction -Title 'Exporter le rapport detaille local' -Consequences @('Contient potentiellement des identifiants, noms, chemins et informations internes. Stockage local uniquement; ne pas diffuser sans relecture.'))) { return (New-ToolboxResult -ToolName 'Printers.ExportInventory' -Category 'Printers' -Status 'CANCELLED' -Summary 'Export annule.') }
    $ctx = Get-ToolboxContext
    $inv = Get-PrintersInventory
    $stamp = ((Get-Date -Format 'yyyyMMdd_HHmmss')+'_'+[guid]::NewGuid().ToString('N'))
    $jsonPath = Join-Path -Path $ctx.ReportsPath -ChildPath "PrintersInventory_$($env:COMPUTERNAME)_$stamp.json"

    try {
        Write-ToolboxUtf8File -Path $jsonPath -Content ((Protect-ToolboxObjectForLog $inv) | ConvertTo-Json -Depth 8)
        return (New-ToolboxResult -ToolName 'Printers.ExportInventory' -Category 'Printers' -Status $inv.Status -Summary "Inventaire imprimantes exporte." -Details $inv.Details -Warnings $inv.Warnings -ReportPath $jsonPath)
    }
    catch {
        return (New-ToolboxResult -ToolName 'Printers.ExportInventory' -Category 'Printers' -Status 'ERROR' -Summary "Echec export JSON : $($_.Exception.Message)" -Errors @($_.Exception.Message))
    }
}

function Show-PrintersMenu {
    [CmdletBinding()]
    param()

    while ($true) {
        Write-ToolboxHeader -SubTitle 'IMPRIMANTES & SPOULEUR (Lot 3)'
        Write-Host '  1. Inventaire des imprimantes et ports'
        Write-Host '  2. Lister les travaux en file d''attente'
        Write-Host '  3. Purge globale du spouleur (suspendue, procedure manuelle)'
        Write-Host '  4. Envoyer une page de test'
        Write-Host '  5. Exporter l''inventaire imprimantes (JSON)'
        Write-Host '  0. Retour au menu principal'
        Write-Host ''

        $choice = Read-MenuChoice -ValidChoices @('0','1','2','3','4','5') -Prompt 'Votre choix'
        if ($choice -eq '0') { return }

        $result = $null
        switch ($choice) {
            '1' { $result = Invoke-ToolboxAction -ToolName 'Printers.Inventory'       -Category 'Printers' -ScriptBlock { Get-PrintersInventory } }
            '2' { $result = Invoke-ToolboxAction -ToolName 'Printers.QueueJobs'       -Category 'Printers' -ScriptBlock { Get-PrintersQueueJobs } }
            '3' { $result = Invoke-ToolboxAction -ToolName 'Printers.ResetSpooler'    -Category 'Printers' -ScriptBlock { Invoke-PrintersResetSpoolerQueue } }
            '4' {
                $pName = Read-Host 'Nom exact de l''imprimante'
                $result = Invoke-ToolboxAction -ToolName 'Printers.TestPage' -Category 'Printers' -ScriptBlock { Invoke-PrintersPrintTestPage -PrinterName $pName }
            }
            '5' { $result = Invoke-ToolboxAction -ToolName 'Printers.ExportInventory' -Category 'Printers' -ScriptBlock { Export-PrintersInventory } }
        }

        if ($null -ne $result -and $null -ne $result.Details) {
            Write-Host ''
            Show-ToolboxDetails -Details $result.Details
        }
        Wait-ToolboxPause -Message 'Appuyez sur Entree pour revenir au menu Imprimantes...'
    }
}
