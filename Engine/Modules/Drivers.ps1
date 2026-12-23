#Requires -Version 5.1
<#
.SYNOPSIS
    Toolbox Tech v2.1 - Inventaire et export dans espace prive; installation suspendue.
.DESCRIPTION
    Windows PowerShell 5.1. Candidat a recette. UTF-8 BOM / CRLF.
#>

function Get-DriversThirdPartyInventory {
    [CmdletBinding()]
    param()

    $ctx = Get-ToolboxContext
    $timeoutSec = [int]$ctx.Settings.Network.CommandTimeoutSeconds
    $res = Invoke-NativeCommand -FilePath 'pnputil.exe' -Arguments '/enum-drivers' -TimeoutSeconds $timeoutSec

    if ($res.TimedOut -or $res.ExitCode -ne 0) {
        return (New-ToolboxResult -ToolName 'Drivers.ThirdPartyList' -Category 'Drivers' -Status 'ERROR' -Summary "Echec pnputil /enum-drivers (code=$($res.ExitCode))." -Commands @('pnputil.exe /enum-drivers') -Errors @($res.ErrorMessage, $res.StdErr) -ExitCode $res.ExitCode)
    }

    $drivers = @()
    $cur = $null
    foreach ($line in ([string]$res.StdOut -split "`r?`n")) {
        $trim = $line.Trim()
        if ($trim -match '^(Published Name|Nom publi.*)\s*:\s*(.+)$') {
            if ($null -ne $cur) { $drivers += [pscustomobject]$cur }
            $cur = [ordered]@{ PublishedName = $Matches[2].Trim(); OriginalName = ''; Provider = ''; ClassName = ''; Version = ''; Signer = '' }
        }
        elseif ($null -ne $cur -and $trim -match '^(Original Name|Nom d''origine)\s*:\s*(.+)$') {
            $cur.OriginalName = $Matches[2].Trim()
        }
        elseif ($null -ne $cur -and $trim -match '^(Provider Name|Nom du fournisseur)\s*:\s*(.+)$') {
            $cur.Provider = $Matches[2].Trim()
        }
        elseif ($null -ne $cur -and $trim -match '^(Class Name|Nom de la classe)\s*:\s*(.+)$') {
            $cur.ClassName = $Matches[2].Trim()
        }
        elseif ($null -ne $cur -and $trim -match '^(Driver Version|Version du pilote)\s*:\s*(.+)$') {
            $cur.Version = $Matches[2].Trim()
        }
        elseif ($null -ne $cur -and $trim -match '^(Signer Name|Nom du signataire)\s*:\s*(.+)$') {
            $cur.Signer = $Matches[2].Trim()
        }
    }
    if ($null -ne $cur) { $drivers += [pscustomobject]$cur }

    return (New-ToolboxResult -ToolName 'Drivers.ThirdPartyList' -Category 'Drivers' -Status $(if($drivers.Count){'OK'}else{'WARNING'}) -Summary "$($drivers.Count) pilote(s) interprete(s) (zero peut indiquer format non reconnu)." -Commands @('pnputil.exe /enum-drivers') -Details ([pscustomobject]@{ Count = $drivers.Count; Drivers = $drivers }) -ExitCode 0)
}

function Get-DriversProblemDevices {
    [CmdletBinding()]
    param()

    $problems = @()
    try {
        $devs = @(Get-CimInstance -ClassName 'Win32_PnPEntity' -Filter 'ConfigManagerErrorCode <> 0' -ErrorAction Stop)
        foreach ($d in $devs) {
            $problems += [pscustomobject]@{
                Name      = $d.Name
                DeviceID  = $d.DeviceID
                ErrorCode = $d.ConfigManagerErrorCode
                Status    = $d.Status
                Class     = $d.PNPClass
            }
        }
    }
    catch {
        return (New-ToolboxResult -ToolName 'Drivers.ProblemDevices' -Category 'Drivers' -Status 'ERROR' -Summary "Echec interrogation Win32_PnPEntity : $($_.Exception.Message)" -Errors @($_.Exception.Message))
    }

    $status = if ($problems.Count -gt 0) { 'WARNING' } else { 'OK' }
    $summary = if ($problems.Count -gt 0) { "$($problems.Count) peripherique(s) en erreur detecte(s)." } else { 'Aucun peripherique en erreur detecte.' }

    return (New-ToolboxResult -ToolName 'Drivers.ProblemDevices' -Category 'Drivers' -Status $status -Summary $summary -Commands @('Get-CimInstance Win32_PnPEntity') -Details ([pscustomobject]@{ Devices = $problems }))
}

function Export-DriversWithPnpUtil {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$DestinationDir
    )

    $ctx = Get-ToolboxContext
    if (-not $ctx.IsAdmin) {
        return (New-ToolboxResult -ToolName 'Drivers.Export' -Category 'Drivers' -Status 'ERROR' -Summary 'Droits administrateur requis pour pnputil /export-driver.')
    }

    $dest = Join-Path $ctx.ReportsPath ('DriversExport_'+[guid]::NewGuid().ToString('N'))
    $check = Test-SafeTargetPath -RawPath $dest -RequiredFreeBytes (512MB)
    if (-not $check.IsSafe) {
        return (New-ToolboxResult -ToolName 'Drivers.Export' -Category 'Drivers' -Status 'ERROR' -Summary "Destination invalide : $($check.Reason)")
    }

    $dest = $check.NormalizedPath
    $ok = Confirm-SensitiveAction -Title "Exporter les pilotes tiers vers '$dest'" -ScopeLabel $dest -Consequences @('Execute pnputil /export-driver * "<destination>".', 'Peut occuper plusieurs centaines de Mo a quelques Go.')
    if (-not $ok) {
        return (New-ToolboxResult -ToolName 'Drivers.Export' -Category 'Drivers' -Status 'CANCELLED' -Summary 'Export des pilotes annule.')
    }

    if (Test-Path -LiteralPath $dest) { throw 'Destination existe deja.' }
    [void][IO.Directory]::CreateDirectory($dest)
    Assert-ToolboxLocalPath -Path $dest -Directory | Out-Null

    $res = Invoke-NativeCommand -FilePath 'pnputil.exe' -ArgumentVector @('/export-driver','*',$dest) -TimeoutSeconds 600
    if ($res.TimedOut) {
        return (New-ToolboxResult -ToolName 'Drivers.Export' -Category 'Drivers' -Status 'ERROR' -Summary 'Timeout pendant export des pilotes.' -Commands @("pnputil.exe /export-driver * `"$dest`"") -ExitCode -1)
    }

    $interp = Get-NativeExitCodeInterpretation -Tool 'pnputil' -ExitCode $res.ExitCode
    $infCount = @(Get-ChildItem -LiteralPath $dest -Filter '*.inf' -Recurse -ErrorAction Stop).Count
    if ($infCount -eq 0 -and $interp.Status -eq 'OK') { $interp.Status='WARNING'; $interp.Meaning='Aucun paquet INF trouve.' }

    return (New-ToolboxResult -ToolName 'Drivers.Export' -Category 'Drivers' -Status $interp.Status -Summary "$($interp.Meaning) | $infCount paquet(s) .inf present(s) dans '$dest'." -Commands @("pnputil.exe /export-driver * `"$dest`"") -Details ([pscustomobject]@{ Destination = $dest; InfCount = $infCount; Output = ([string]$res.StdOut).Trim() }) -ExitCode $res.ExitCode -ReportPath $dest)
}

function Import-DriversInfPackage {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$InfPath)
    return (New-ToolboxResult -ToolName 'Drivers.ImportInf' -Category 'Drivers' -Status 'SKIPPED' -Summary 'Installation suspendue : utiliser le gestionnaire de peripheriques et un pilote approuve.')
}

function Show-DriversMenu {
    [CmdletBinding()]
    param()

    while ($true) {
        Write-ToolboxHeader -SubTitle 'PILOTES & PERIPHERIQUES (Lot 3)'
        Write-Host '  1. Lister les pilotes tiers installes (pnputil /enum-drivers)'
        Write-Host '  2. Detecter les peripheriques en erreur (ConfigManagerErrorCode)'
        Write-Host '  3. Exporter tous les pilotes tiers (pnputil /export-driver, admin)'
        Write-Host '  4. Installation pilote (suspendue, procedure manuelle)'
        Write-Host '  0. Retour au menu principal'
        Write-Host ''

        $choice = Read-MenuChoice -ValidChoices @('0','1','2','3','4') -Prompt 'Votre choix'
        if ($choice -eq '0') { return }

        $result = $null
        switch ($choice) {
            '1' { $result = Invoke-ToolboxAction -ToolName 'Drivers.ThirdPartyList' -Category 'Drivers' -ScriptBlock { Get-DriversThirdPartyInventory } }
            '2' { $result = Invoke-ToolboxAction -ToolName 'Drivers.ProblemDevices' -Category 'Drivers' -ScriptBlock { Get-DriversProblemDevices } }
            '3' {
                $ctx = Get-ToolboxContext
                $defaultDest = Join-Path -Path $ctx.ReportsPath -ChildPath ("DriversExport_" + $env:COMPUTERNAME + "_" + (Get-Date -Format 'yyyyMMdd'))
                $destInput = $defaultDest
                $result = Invoke-ToolboxAction -ToolName 'Drivers.Export' -Category 'Drivers' -ScriptBlock { Export-DriversWithPnpUtil -DestinationDir $destInput }
            }
            '4' {
                $infInput = 'non utilise'
                $result = Invoke-ToolboxAction -ToolName 'Drivers.ImportInf' -Category 'Drivers' -ScriptBlock { Import-DriversInfPackage -InfPath $infInput }
            }
        }

        if ($null -ne $result -and $null -ne $result.Details) {
            Write-Host ''
            Show-ToolboxDetails -Details $result.Details
        }
        Wait-ToolboxPause -Message 'Appuyez sur Entree pour revenir au menu Pilotes...'
    }
}
