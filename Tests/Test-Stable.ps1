#Requires -Version 5.1
# Smoke test: local read-only checks, empty/invalid TCP input, and minimal local report.
[CmdletBinding()]
param([switch]$EnableBackupRecipe)
$ErrorActionPreference='Stop'
$script:diagnosticErrors=0
if ($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSEdition -ne 'Desktop') { throw 'Windows PowerShell 5.1 requis.' }
$principal=[Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Exécuter sans élévation.' }
$root=Split-Path -Parent $PSScriptRoot
$bridge=Join-Path $root 'Bridge\GuiWorker.ps1'
$psi=[Diagnostics.ProcessStartInfo]::new()
$psi.FileName=Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
$psi.Arguments='-NoLogo -NoProfile -NonInteractive -File "'+$bridge+'"'
if($EnableBackupRecipe){$psi.Arguments+=' -EnableBackupRecipe'}
$psi.UseShellExecute=$false
$psi.CreateNoWindow=$true
$psi.RedirectStandardInput=$true
$psi.RedirectStandardOutput=$true
$psi.RedirectStandardError=$true
$psi.StandardOutputEncoding=[Text.UTF8Encoding]::new($false)
$psi.StandardErrorEncoding=[Text.UTF8Encoding]::new($false)
$p=[Diagnostics.Process]::new();$p.StartInfo=$psi
function Read-Response {
    $sw=[Diagnostics.Stopwatch]::StartNew()
    do {
        $task=$p.StandardOutput.ReadLineAsync()
        $remaining=[int][Math]::Max(1,180000-$sw.ElapsedMilliseconds)
        if (-not $task.Wait($remaining)) {throw 'Délai moteur dépassé.'}
        $line=$task.Result
        if ($null -eq $line) {throw 'Moteur arrêté. Vérifier stratégie et provenance.'}
        if ($line.StartsWith('TBX:')) {return ($line.Substring(4)|ConvertFrom-Json)}
    } while ($sw.ElapsedMilliseconds -lt 180000)
    throw 'Réponse absente.'
}
function Invoke-Request([string]$Action,[bool]$Confirm=$false,[string]$Target='',[string]$Port='') {
    $id=[guid]::NewGuid().ToString('N')
    $json=ConvertTo-Json -Compress -InputObject @{RequestId=$id;ActionId=$Action;Confirmed=$Confirm;Target=$Target;Port=$Port}
    $p.StandardInput.WriteLine($json);$p.StandardInput.Flush()
    $res=Read-Response
    if ($res.RequestId -cne $id) {throw 'Identifiant de réponse invalide.'}
    if ($res.Kind -eq 'confirm') {
        if ($res.Nonce -notmatch '^[a-f0-9]{32}$') {throw 'Nonce invalide.'}
        $answer=ConvertTo-Json -Compress -InputObject @{Kind='confirmation';RequestId=$id;Nonce=$res.Nonce;Accepted=$false;Phrase=''}
        $p.StandardInput.WriteLine($answer);$p.StandardInput.Flush()
        $res=Read-Response
        if ($res.RequestId -cne $id) {throw 'Identifiant de confirmation invalide.'}
    }
    return $res
}
function Assert-Test([string]$Label,[bool]$Condition) {
    if (-not $Condition) {throw "[FAIL] $Label"}
    Write-Host "[PASS] $Label" -ForegroundColor Green
}
try {
    [void]$p.Start()
    $stderr=$p.StandardError.ReadToEndAsync()
    $ready=Read-Response
    if ($ready.Kind -ne 'ready') {throw ('Initialisation refusée : '+$ready.Message)}
    Assert-Test 'Moteur RC4a standard' ($ready.EngineVersion -eq '2.1 RC4a')
    if(-not $EnableBackupRecipe){Assert-Test 'Sauvegarde inactive au lancement normal' (-not $ready.LocalRecipe)}
    if($EnableBackupRecipe -and -not $ready.LocalRecipe){Write-Warning 'Mode recette non disponible sur ce compte ; tests de refus effectues.'}
    $r=Invoke-Request 'entra.status'
    Assert-Test 'Entra ID refusé' ($r.Kind -eq 'rejected')
    $r=Invoke-Request 'off.temp.run'
    Assert-Test 'Action destructive refusée' ($r.Kind -eq 'rejected')
    $r=Invoke-Request 'hardware.battery'
    Assert-Test 'Refus export batterie' ($r.Kind -eq 'result' -and $r.Status -eq 'CANCELLED' -and -not $r.ReportPath)
    if (-not $ready.LocalRecipe) {
        foreach ($action in @('backup.plan','backup.sim','backup.copy','backup.verify','backup.restore')) {
            $r=Invoke-Request $action
            Assert-Test "Recette hors compte local refusee : $action" (($r.Kind -eq 'rejected') -or ($r.Kind -eq 'result' -and $r.Status -eq 'ERROR'))
        }
    }
    if ($ready.LocalRecipe) {
        $r=Invoke-Request 'backup.sim' $false ($env:SystemDrive+'\')
        Assert-Test 'Racine de lecteur recette explicitement refusee' ($r.Kind -eq 'rejected')
    }
    $r=Invoke-Request 'reports.html'
    Assert-Test 'Export sans consentement refusé' ($r.Kind -eq 'rejected')
    $r=Invoke-Request 'network.tcp' $false '127.0.0.1' '1'
    Assert-Test 'TCP sans consentement refusé' ($r.Kind -eq 'rejected')
    $r=Invoke-Request 'network.tcp' $true '127.0.0.1' '65536'
    Assert-Test 'Port hors plage, aucune connexion' ($r.Kind -eq 'result' -and $r.FindingCode -eq 'TCP_INPUT_INVALID')
    $listener=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
    try {
        $listener.Start()
        $r=Invoke-Request 'network.tcp' $true '127.0.0.1' ([string]$listener.LocalEndpoint.Port)
        Assert-Test 'TCP boucle locale ouverte' ($r.Kind -eq 'result' -and $r.Status -eq 'OK' -and $r.FindingCode -eq 'TCP_OPEN')
    } finally { $listener.Stop() }
    $r=Invoke-Request 'diagnostic.services'
    Assert-Test 'Contrat diagnostic services' ($r.Kind -eq 'result' -and $r.ToolName -eq 'Diagnostic.CoreServices' -and $r.Status -in @('OK','WARNING') -and -not $r.LoggingFailed)
    foreach ($action in @('off.users.credentials','off.users.target','off.print.jobs','off.teams.cache','off.backup.copy','off.entra','entra.configure')) {
        $r=Invoke-Request $action
        Assert-Test "Action inactive refusée : $action" ($r.Kind -eq 'rejected')
    }
    $r=Invoke-Request 'network.wifi.profile' $false 'INVALIDE " /' ''
    Assert-Test 'Nom Wi-Fi hors format refusé' ($r.Kind -eq 'rejected')
    $newActions=[ordered]@{
        'hardware.inventory'='Hardware.SystemInventory'
        'hardware.storage'='Hardware.StorageHealth'
        'diagnostic.errors'='Diagnostic.RecentErrors'
        'diagnostic.crash'='Diagnostic.CrashHistory'
        'diagnostic.reboot'='Diagnostic.PendingReboot'
        'network.adapters'='Network.Adapters'
        'network.wifi'='Network.WifiStatus'
        'drivers.list'='Drivers.ThirdPartyList'
        'drivers.errors'='Drivers.ProblemDevices'
        'printers.inventory'='Printers.Inventory'
        'users.list'='Users.ListProfiles'
        'users.folders'='Users.KnownFoldersOneDrive'
        'users.drives'='Users.MappedDrives'
        'm365.office'='M365.OfficeInstall'
        'm365.teams'='M365.TeamsDiag'
        'maintenance.temp.plan'='Maintenance.TempCleanup'
        'network.proxy'='Network.ProxyVpn'
        'm365.outlook'='M365.OutlookDiag'
    }
    foreach ($action in $newActions.Keys) {
        $r=Invoke-Request $action
        Assert-Test "Contrat $action (statut $($r.Status))" ($r.Kind -eq 'result' -and $r.ToolName -eq $newActions[$action] -and $r.Status -in @('OK','WARNING','SKIPPED','ERROR') -and -not $r.LoggingFailed)
        if ($r.Status -eq 'ERROR') { Write-Warning "Le contrat est valide mais le diagnostic $action a échoué sur ce poste. Recette fonctionnelle non validée." ; $script:diagnosticErrors++ }
    }
    $r=Invoke-Request 'reports.html' $true
    Assert-Test 'Rapport local créé' ($r.Kind -eq 'result' -and $r.Status -eq 'OK' -and (Test-Path -LiteralPath $r.ReportPath -PathType Leaf))
    Assert-Test 'Titre Stable' ((Get-Content -LiteralPath $r.ReportPath -Raw -Encoding UTF8).Contains('Toolbox Tech v2.2 Portable Stable'))
    foreach ($action in @('reports.markdown','reports.technician','reports.audit')) {
        $r=Invoke-Request $action
        Assert-Test "Export $action sans accord refuse" ($r.Kind -eq 'rejected')
        $r=Invoke-Request $action $true
        Assert-Test "Export $action avec accord" ($r.Kind -eq 'result' -and $r.Status -in @('OK','WARNING','SKIPPED') -and -not $r.LoggingFailed -and (Test-Path -LiteralPath $r.ReportPath -PathType Leaf))
    }
    $r=Invoke-Request 'session.exit'
    Assert-Test 'Fermeture de session' ($r.Kind -eq 'bye')
    if (-not $p.WaitForExit(5000)) {throw 'Le moteur reste actif.'}
    if ($script:diagnosticErrors -gt 0) { throw ('Recette diagnostic incomplète : '+$script:diagnosticErrors+' contrôle(s) en erreur. Consulter les détails locaux.') }
    Write-Host 'Smoke test terminé. Données de test conservées dans la session locale.'
} finally {
    try { if (-not $p.HasExited) { $p.Kill() } } catch {}
    $p.Dispose()
}
