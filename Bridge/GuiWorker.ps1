#Requires -Version 5.1
# Protocole local JSONL ferme. Aucun code ni commande fournis par l'interface.
[CmdletBinding()]
param([switch]$EnableBackupRecipe)
$script:PreviewBackupRecipeEnabled=[bool]$EnableBackupRecipe
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Console]::InputEncoding = [Text.UTF8Encoding]::new($false)
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
function Send-PreviewResponse {
    param([Parameter(Mandatory=$true)]$Payload)
    $line = ConvertTo-Json -InputObject $Payload -Depth 12 -Compress
    [Console]::WriteLine('TBX:' + $line)
    [Console]::Out.Flush()
}
try {
    if ($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1 -or $PSVersionTable.PSEdition -ne 'Desktop' -or -not [Environment]::Is64BitProcess) { throw 'Windows PowerShell 5.1 natif 64 bits requis.' }
    $identity=[Security.Principal.WindowsIdentity]::GetCurrent()
    $principal=[Security.Principal.WindowsPrincipal]::new($identity)
    if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Le mode Portable refuse une session elevee.' }
    $root=Join-Path (Split-Path $PSScriptRoot -Parent) 'Engine'
    $moduleDir=Join-Path $root 'Modules'
    # Liste ferme verifiee avant dot-sourcing; la GUI compare aussi les empreintes des fichiers.
    foreach($path in @($PSScriptRoot,$root,$moduleDir,(Join-Path $root 'Config'),(Join-Path $root 'Config\Settings.json'),$MyInvocation.MyCommand.Path)) {
        if ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Dossier ou fichier redirige refuse.' }
    }
    $modules=@('Core','Utilities','Hardware','Diagnostic','Network','Drivers','Printers','Users','Microsoft365','Backup','Maintenance','Reports')
    foreach($mod in $modules) {
        $path=Join-Path $moduleDir ($mod+'.ps1')
        if ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Module redirige refuse.' }
    }
    foreach($mod in $modules) { . (Join-Path $moduleDir ($mod+'.ps1')) }
    $extra=Join-Path $PSScriptRoot 'LocalActions.ps1'
    if ((Get-Item -LiteralPath $extra -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Pont complementaire redirige refuse.' }
    . $extra
    $ctx=Initialize-ToolboxContext -BaseDir $root
    if ($ctx.IsAdmin -or $ctx.IsSplitAdminContext -or $ctx.ExecUserSid -ne $ctx.TargetProfile.SID) { throw 'Session standard du compte cible requise.' }
    Send-PreviewResponse ([pscustomobject]@{Kind='ready';EngineVersion=$ctx.Version;Computer=$env:COMPUTERNAME;User=$ctx.ExecUser;ReportFolder=$ctx.ReportsPath;SessionPath=$ctx.SessionPath;LocalRecipe=($script:PreviewBackupRecipeEnabled -and (Test-PreviewLocalTestAccount))})
} catch {
    Send-PreviewResponse ([pscustomobject]@{Kind='fatal';Message=$_.Exception.Message})
    exit 2
}
# Confirmation au moment exact de l'action, conservee dans le flux local, jamais dans le journal.
$script:PreviewConfirmAction=''
$script:PreviewConfirmRequest=''
$script:PreviewConfirmUsed=$false
function Confirm-SensitiveAction {
    param([Parameter(Mandatory=$true)][string]$Title,[string[]]$Consequences=@(),[string]$ScopeLabel='',[switch]$RequireDoubleConfirm,[string]$ConfirmPhrase='CONFIRMER')
    $expected=@{'hardware.battery'='CONFIRMER';'backup.copy'='SAUVEGARDER';'backup.restore'='RESTAURER'}
    if ($script:PreviewConfirmUsed -or -not $expected.ContainsKey($script:PreviewConfirmAction) -or $ConfirmPhrase -cne $expected[$script:PreviewConfirmAction]) { return $false }
    if ($script:PreviewConfirmAction -like 'backup.*' -and (-not $RequireDoubleConfirm -or -not $script:PreviewBackupRecipeEnabled -or -not (Test-PreviewLocalTestAccount))) { return $false }
    $script:PreviewConfirmUsed=$true
    $nonce=[guid]::NewGuid().ToString('N')
    Send-PreviewResponse ([pscustomobject]@{Kind='confirm';RequestId=$script:PreviewConfirmRequest;Nonce=$nonce;Title=$Title;Scope=$ScopeLabel;Consequences=$Consequences;Double=[bool]$RequireDoubleConfirm;Phrase=$ConfirmPhrase})
    try {
        $decision=[Console]::ReadLine()
        if ($null -eq $decision -or $decision.Length -gt 1024) {return $false}
        $answer=ConvertFrom-Json -InputObject $decision -ErrorAction Stop
        if($answer.Kind -cne 'confirmation' -or $answer.RequestId -cne $script:PreviewConfirmRequest -or $answer.Nonce -cne $nonce -or $answer.Accepted -isnot [bool] -or -not $answer.Accepted){return $false}
        if($RequireDoubleConfirm -and ($answer.Phrase -isnot [string] -or $answer.Phrase -cne $ConfirmPhrase)){return $false}
        return $true
    } catch {return $false}
}
while ($true) {
    $line=[Console]::ReadLine()
    if ($null -eq $line) { break }
    $requestId=''
    try {
        if ($line.Length -gt 4096) { throw 'Requete trop longue.' }
        $req=ConvertFrom-Json -InputObject $line -ErrorAction Stop
        if ($req -isnot [pscustomobject] -or $req.RequestId -isnot [string] -or $req.RequestId -notmatch '^[a-f0-9]{32}$' -or $req.ActionId -isnot [string]) { throw 'Requete invalide.' }
        $requestId=$req.RequestId
        if ($ctx.IsAdmin -or $ctx.IsSplitAdminContext -or $ctx.ExecUserSid -ne $ctx.TargetProfile.SID) { throw 'Contexte utilisateur non autorise.' }
        $action=$req.ActionId
        $script:PreviewConfirmAction=$action;$script:PreviewConfirmRequest=$requestId;$script:PreviewConfirmUsed=$false
        if ($action -ceq 'session.exit') { Send-PreviewResponse ([pscustomobject]@{Kind='bye';RequestId=$requestId}); break }
        $block=$null
        $tool='Preview.Rejected'
        $category='Preview'
        # Le moteur ne connait aucun dispatch par nom de fonction provenant de la GUI.
        switch -CaseSensitive ($action) {
            'hardware.inventory' { $tool='Hardware.SystemInventory';$category='Hardware';$block={Get-HardwareSystemInventory} }
            'hardware.storage' { $tool='Hardware.StorageHealth';$category='Hardware';$block={Get-HardwareStorageHealth} }
            'diagnostic.errors' { $tool='Diagnostic.RecentErrors';$category='Diagnostic';$block={Get-DiagnosticRecentErrors} }
            'diagnostic.crash' { $tool='Diagnostic.CrashHistory';$category='Diagnostic';$block={Get-DiagnosticCrashHistory} }
            'diagnostic.services' { $tool='Diagnostic.CoreServices';$category='Diagnostic';$block={Get-DiagnosticCoreServices} }
            'diagnostic.reboot' { $tool='Diagnostic.PendingReboot';$category='Diagnostic';$block={Get-DiagnosticPendingReboot} }
            'network.adapters' { $tool='Network.Adapters';$category='Network';$block={Get-NetworkAdapterOverview} }
            'network.tcp' {
                $tool='Network.TestTcpPort';$category='Network'
                if ($req.Confirmed -isnot [bool] -or -not $req.Confirmed) { throw 'Autorisation explicite du test TCP requise.' }
                if ($req.Target -isnot [string] -or $req.Target.Length -gt 253 -or $req.Port -isnot [string] -or $req.Port.Length -gt 5) { throw 'Hote ou port invalide.' }
                $target=$req.Target;$port=$req.Port
                $block={Test-NetworkTcpPort -TargetHost $target -Port $port -TimeoutMs 5000}
            }
            'network.wifi' { $tool='Network.WifiStatus';$category='Network';$block={Get-NetworkWifiStatus} }
            'network.wifi.profile' {
                $tool='Network.WifiProfileSecurity';$category='Network'
                if ($req.Target -isnot [string] -or $req.Target.Length -gt 128 -or $req.Target -notmatch '\A[\p{L}\p{N} _.-]+\z' -or [string]::IsNullOrWhiteSpace($req.Target)) { throw 'Nom de profil Wi-Fi invalide.' }
                $profileName=$req.Target
                $block={Get-NetworkWifiProfileSecurity -ProfileName $profileName}
            }
            'drivers.list' { $tool='Drivers.ThirdPartyList';$category='Drivers';$block={Get-DriversThirdPartyInventory} }
            'drivers.errors' { $tool='Drivers.ProblemDevices';$category='Drivers';$block={Get-DriversProblemDevices} }
            'printers.inventory' { $tool='Printers.Inventory';$category='Printers';$block={Get-PrintersInventory} }
            'users.list' { $tool='Users.ListProfiles';$category='Users';$block={Get-UsersLocalProfilesReport} }
            'users.folders' { $tool='Users.KnownFoldersOneDrive';$category='Users';$block={Get-UsersKnownFoldersAndOneDrive} }
            'users.drives' { $tool='Users.MappedDrives';$category='Users';$block={Get-UsersMappedDrives} }
            'm365.office' { $tool='M365.OfficeInstall';$category='Microsoft365';$block={Get-M365OfficeInstallInfo} }
            'm365.teams' { $tool='M365.TeamsDiag';$category='Microsoft365';$block={Get-M365TeamsDiagnostics} }
            'hardware.battery' { $tool='Hardware.BatteryReport';$category='Hardware';$block={Get-HardwareBatteryReport} }
            'maintenance.temp.plan' { $tool='Maintenance.TempCleanup';$category='Maintenance';$block={Invoke-MaintenanceTempCleanup -DryRun} }
            'network.proxy' { $tool='Network.ProxyVpn';$category='Network';$block={Get-PreviewProxyVpn} }
            'm365.outlook' { $tool='M365.OutlookDiag';$category='Microsoft365';$block={Get-PreviewOutlook} }
            'backup.plan' { $tool='Backup.Plan';$category='Backup';Assert-PreviewLocalRecipe;$block={Get-PreviewBackupPlan} }
            'backup.sim' {
                $tool='Backup.Robocopy.DryRun';$category='Backup'; Assert-PreviewLocalRecipe
                if($req.Target -isnot [string] -or $req.Target.Length -gt 240){throw 'Destination invalide.'}
                $dest=Get-PreviewRecipeDestination -Path $req.Target
                $block={Invoke-BackupRobocopy -DestinationRoot $dest -DryRun -RecipeMaxBytes 256MB -RecipeMaxFiles 2000 -RecipeTimeoutSeconds 90}
            }
            'backup.copy' {
                $tool='Backup.Robocopy';$category='Backup'; Assert-PreviewLocalRecipe
                if($req.Target -isnot [string] -or $req.Target.Length -gt 240){throw 'Destination invalide.'}
                $dest=Get-PreviewRecipeDestination -Path $req.Target
                if($req.Confirmed -isnot [bool] -or -not $req.Confirmed){throw 'Recette donnees factices non autorisee.'}
                $block={Invoke-BackupRobocopy -DestinationRoot $dest -RecipeMaxBytes 256MB -RecipeMaxFiles 2000 -RecipeTimeoutSeconds 90}
            }
            'backup.verify' {
                $tool='Backup.Restore.DryRun';$category='Backup';Assert-PreviewLocalRecipe
                if($req.Target -isnot [string] -or $req.Target.Length -gt 240 -or $req.Source -isnot [string] -or $req.Source.Length -gt 240){throw 'Chemins recette invalides.'}
                $dest=Get-PreviewRecipeDestination -Path $req.Target
                $source=Get-PreviewRecipeSource -Path $req.Source
                $block={Invoke-BackupRestore -BackupFolder $source -DestinationRoot $dest -DryRun -RecipeMaxBytes 256MB -RecipeMaxFiles 2000 -RecipeTimeoutSeconds 90}
            }
            'backup.restore' {
                $tool='Backup.Restore';$category='Backup';Assert-PreviewLocalRecipe
                if($req.Target -isnot [string] -or $req.Target.Length -gt 240 -or $req.Source -isnot [string] -or $req.Source.Length -gt 240){throw 'Chemins recette invalides.'}
                $dest=Get-PreviewRecipeDestination -Path $req.Target
                $source=Get-PreviewRecipeSource -Path $req.Source
                if($req.Confirmed -isnot [bool] -or -not $req.Confirmed){throw 'Recette donnees factices non autorisee.'}
                $block={Invoke-BackupRestore -BackupFolder $source -DestinationRoot $dest -RecipeMaxBytes 256MB -RecipeMaxFiles 2000 -RecipeTimeoutSeconds 90}
            }
            'reports.audit' { $tool='Reports.QuickGlobalAudit';$category='Reports';$block={Invoke-ReportsQuickGlobalAudit} }
            'reports.html' { $tool='Reports.ExportHtml';$category='Reports';$block={Export-ReportsSessionHtml} }
            'reports.markdown' { $tool='Reports.ExportMarkdown';$category='Reports';$block={Export-ReportsSessionMarkdown} }
            'reports.technician' { $tool='Reports.ExportTechnician';$category='Reports';$block={Export-ReportsSessionHtml -Technician} }
            default { throw 'Action non incluse dans cette version.' }
        }
        if ($category -eq 'Reports' -and ($req.Confirmed -isnot [bool] -or -not $req.Confirmed)) {
            throw 'Confirmation explicite de l export requise.'
        }
        $sw=[Diagnostics.Stopwatch]::StartNew()
        try {
            $raw=@(& $block)
            if ($action -eq 'backup.sim' -and $raw.Count -eq 1 -and $raw[0].ToolName -eq 'Backup.Robocopy' -and $raw[0].Status -eq 'SKIPPED') { $raw[0].ToolName=$tool }
            if ($raw.Count -ne 1 -or $null -eq $raw[0] -or $raw[0].ToolName -ne $tool -or $raw[0].Status -notin @('OK','WARNING','ERROR','SKIPPED','CANCELLED')) { throw 'Contrat de resultat invalide.' }
            $res=$raw[0]
        } catch {
            $res=New-ToolboxResult -ToolName $tool -Category $category -Status 'ERROR' -Summary 'Action interrompue.' -Errors @($_.Exception.Message)
        }
        $sw.Stop()
        $res.DurationMs=[int]$sw.ElapsedMilliseconds
        Write-ToolboxLog -Result $res
        # Les details restent dans l'interface locale; jamais dans le journal minimal.
        $safeDetails=Protect-ToolboxObjectForLog $res.Details
        $result=[pscustomobject]@{
            Kind='result';RequestId=$requestId;ToolName=$res.ToolName;Status=$res.Status
            FindingCode=$res.FindingCode;Summary=(Protect-LogText ([string]$res.Summary))
            Warnings=@($res.Warnings | ForEach-Object {Protect-LogText ([string]$_)})
            Errors=@($res.Errors | ForEach-Object {Protect-LogText ([string]$_)})
            Details=$safeDetails;DurationMs=$res.DurationMs;ReportPath=$res.ReportPath
            LoggingFailed=[bool]$ctx.LoggingFailed
        }
        # Ne pas envoyer un volume illimite de details au client.
        $measure=ConvertTo-Json -InputObject $result -Depth 12 -Compress
        if ($measure.Length -gt 500000) { $result.Details='Details trop volumineux : affichage non disponible.' }
        Send-PreviewResponse $result
    } catch {
        Send-PreviewResponse ([pscustomobject]@{Kind='rejected';RequestId=$requestId;Status='ERROR';Summary=(Protect-LogText $_.Exception.Message)})
    }
}
