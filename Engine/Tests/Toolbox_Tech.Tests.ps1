#Requires -Version 5.1
[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
if ($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1 -or $PSVersionTable.PSEdition -ne 'Desktop') { throw 'Windows PowerShell 5.1 requis.' }
$root=Split-Path $PSScriptRoot -Parent
foreach($mod in @('Core','Utilities','Hardware','Network','Backup','Reports')) { . (Join-Path $root "Modules\$mod.ps1") }
if (Test-IsAdministrator) { throw 'Executer ces tests dans une session standard.' }
$script:pass=0; $script:fail=0
function Assert-True {
    param([bool]$Condition,[string]$Label)
    if($Condition){$script:pass++;Write-Host "[PASS] $Label"}else{$script:fail++;Write-Host "[FAIL] $Label"}
}
# RC4 : tester la fonction exacte du point d'entree sans lancer le menu ni modifier des ACL reelles.
$entryTokens=$null
$entryErrors=$null
$entryAst=[System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'Toolbox_Tech.ps1'),[ref]$entryTokens,[ref]$entryErrors)
if ($entryErrors.Count -gt 0) { throw 'AST du point d entree invalide.' }
$aclAst=$entryAst.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Assert-ToolboxAdministrativeAcl'},$true)
if ($null -eq $aclAst) { throw 'Fonction de garde ACL introuvable.' }
. ([scriptblock]::Create($aclAst.Extent.Text))
function Test-RC4AclFixture {
    param([string]$Sddl,[string]$ExpectedRejection='')
    $fixture=[Security.AccessControl.DirectorySecurity]::new()
    $fixture.SetSecurityDescriptorSddlForm($Sddl)
    try {
        Assert-ToolboxAdministrativeAcl -Acl $fixture -Path 'ACL factice en memoire'
        if ($ExpectedRejection) { Write-Host "  ACL : refus attendu absent ($ExpectedRejection)" -ForegroundColor Yellow; return $false }
        return $true
    } catch {
        # Un refus n'est valide que si le message exact attendu est emis par la garde.
        # Ne PAS accepter une exception quelconque (cast enum, lecture ACL, etc.).
        $actual=$_.Exception.Message
        if ($ExpectedRejection -and $actual -ceq $ExpectedRejection) { return $true }
        Write-Host "  ACL : exception inattendue : $actual" -ForegroundColor Yellow
        return $false
    }
}
Assert-True ((Test-RC4AclFixture 'O:BAG:BAD:P(A;;FA;;;BA)(A;;0x1200a9;;;S-1-15-2-2)') -and (Test-RC4AclFixture 'O:BAG:BAD:P(A;;FA;;;BA)(A;;0xa0000000;;;S-1-15-2-2)')) 'RC4a ACL AppContainer lecture admise (specifique et generique)'
Assert-True (Test-RC4AclFixture 'O:BAG:BAD:P(A;;FA;;;BA)(A;;0x1200a9;;;S-1-5-21-1234567-2345678-3456789-9999)') 'RC4a SID inconnu lecture admise'
Assert-True (Test-RC4AclFixture 'O:BAG:BAD:P(A;;FA;;;BA)(A;;0x00000002;;;S-1-15-2-2)' -ExpectedRejection 'ACL d ecriture non administrative : ACL factice en memoire (SID S-1-15-2-2)') 'RC4a SID non privilegie ecriture refusee'
Assert-True (Test-RC4AclFixture 'O:BAG:BAD:P(A;;FA;;;BA)(A;;0x40000000;;;BU)' -ExpectedRejection 'ACL d ecriture non administrative : ACL factice en memoire (SID S-1-5-32-545)') 'RC4a GENERIC_WRITE refuse'
Assert-True (Test-RC4AclFixture 'O:BAG:BAD:P(A;;FA;;;BA)(A;;0x10000000;;;BU)' -ExpectedRejection 'ACL d ecriture non administrative : ACL factice en memoire (SID S-1-5-32-545)') 'RC4a GENERIC_ALL refuse'
Assert-True (Test-RC4AclFixture 'O:BUG:BAD:P(A;;FA;;;BA)' -ExpectedRejection 'Proprietaire non administratif : ACL factice en memoire') 'RC4a proprietaire non administratif refuse'
Assert-True (Test-RC4AclFixture 'O:BAG:BAD:P(A;;FA;;;BA)(A;OICIIO;GA;;;CO)') 'RC4a ACE heritage seul non applicable'
$rc4SidA='S-1-5-21-123456-789012-345678-1001'
$rc4SidB='S-1-5-21-123456-789012-345678-1002'
Assert-True ((Test-ToolboxTargetSelection $false $rc4SidA $rc4SidA) -and -not (Test-ToolboxTargetSelection $false $rc4SidA $rc4SidB) -and (Test-ToolboxTargetSelection $true $rc4SidA $rc4SidB)) 'RC4 choix profil selon contexte'
$rc4Aliases=@{}
$rc4AliasA=Get-ToolboxSessionTargetAlias $rc4Aliases $rc4SidA
$rc4AliasB=Get-ToolboxSessionTargetAlias $rc4Aliases $rc4SidB
Assert-True ($rc4AliasA -eq 'Cible-1' -and $rc4AliasB -eq 'Cible-2' -and (Get-ToolboxSessionTargetAlias $rc4Aliases $rc4SidA) -eq $rc4AliasA -and $rc4Aliases.Count -eq 2) 'RC4 alias stable par SID'
$rc4Display=(Show-ToolboxDetails ([pscustomobject]@{Exists=$false;IsLoaded=$true}) 6>&1 | Out-String)
Assert-True ($rc4Display -match 'Exists\s*:\s*False' -and $rc4Display -match 'IsLoaded\s*:\s*True') 'RC4 booleens affiches'
Assert-True ((ConvertTo-HardwareBatteryRuntime 120) -eq 120 -and $null -eq (ConvertTo-HardwareBatteryRuntime 71582788) -and $null -eq (ConvertTo-HardwareBatteryRuntime $null)) 'RC4 autonomie sentinelle ignoree'
Assert-True ((ConvertTo-NetworkWifiSecurityDisplay 'WPA2┬á-┬áPersonnel') -ceq 'WPA2 - Personnel') 'RC4 separateur Wi-Fi FR corrige'
Assert-True (Test-ValidSid 'S-1-5-21-123456-789012-345678-1001') 'SID valide'
Assert-True (-not (Test-ValidSid 'BAD')) 'SID invalide'
$defaults=Get-ToolboxDefaultSettings
$bad='{"Security":{"AllowWifiPasswordReveal":true},"Network":{"PingCount":1000,"CommandTimeoutSeconds":"1"},"Thresholds":{"DiskFreeCritPercent":50,"DiskFreeWarnPercent":10},"Paths":{"LogsDir":"C:\\"}}' | ConvertFrom-Json
$m=Merge-ToolboxSettingsObject $defaults $bad
Assert-True (-not $m.Security.AllowWifiPasswordReveal) 'securite non surchargeable'
Assert-True ($m.Network.PingCount -eq 2 -and $m.Network.CommandTimeoutSeconds -eq 30) 'bornes et types JSON'
Assert-True ($m.Thresholds.DiskFreeCritPercent -lt $m.Thresholds.DiskFreeWarnPercent) 'ordre des seuils'
Assert-True ($m.Paths.LogsDir -eq 'Logs') 'chemin arbitraire ignore'
Assert-True ((Expand-TargetUserPath '%USERPROFILE%\Documents' 'C:\Users\A$1') -ceq 'C:\Users\A$1\Documents') 'expansion litterale dollar'
Assert-True ((Expand-TargetUserPath '%APPDATA%\test' 'C:\Users\A') -eq '') 'variable inconnue non substituee'
$secret=Protect-LogText "Contenu de la cle : abc123`n<keyMaterial>def456</keyMaterial>`nAuthorization: Bearer xyz"
Assert-True ($secret -notmatch 'abc123|def456|xyz') 'masquage textuel'
$nested=Protect-ToolboxObjectForLog ([pscustomobject]@{AccessToken='abc123';Details=@{keyMaterial='def456'}})
Assert-True (($nested|ConvertTo-Json -Depth 8) -notmatch 'abc123|def456') 'masquage structure'
Assert-True ((ConvertTo-ToolboxNativeArgument 'E:\Test\') -ceq '"E:\Test\\"') 'quoting antislash final'
Assert-True ((ConvertTo-ToolboxNativeArgument 'a"b') -ceq '"a\"b"') 'quoting guillemet'
Assert-True ((Get-NativeExitCodeInterpretation robocopy 7).Status -eq 'WARNING') 'robocopy 7'
Assert-True ((Get-NativeExitCodeInterpretation robocopy 8).Status -eq 'ERROR') 'robocopy 8'
Assert-True ((Get-NativeExitCodeInterpretation pnputil 3010).Status -eq 'WARNING') 'pnputil reboot'
Assert-True (-not (Test-SafeTargetPath -RawPath "$env:SystemDrive\").IsSafe) 'racine refusee'
Assert-True (-not (Test-SafeTargetPath -RawPath '\\server\share').IsSafe) 'UNC refuse'
Assert-True (-not (Test-SafeTargetPath -RawPath "$env:SystemDrive\foo:bar").IsSafe) 'ADS refuse'
Assert-True (-not (Test-SafeTargetPath -RawPath "$env:SystemDrive\foo\..\bar").IsSafe) 'traversal refuse'
Assert-True (-not (Test-SafeTargetPath -RawPath "$env:SystemRoot\Temp" -RejectSystemPaths).IsSafe) 'systeme refuse'
Assert-True ((Resolve-ToolboxHostMode 'ConsoleHost' $true $false) -eq 'Console') 'console interactive'
Assert-True ((Resolve-ToolboxHostMode 'ConsoleHost' $true $true) -eq 'Redirected') 'console redirigee refusee'
Assert-True ((Resolve-ToolboxHostMode 'Windows PowerShell ISE Host' $true $true) -eq 'ISE') 'ISE identifie'
Assert-True ((Resolve-ToolboxHostMode 'ConsoleHost' $false $false) -eq 'NonInteractive') 'non interactif refuse'
Assert-True ((Resolve-ToolboxHostMode 'Autre' $true $false) -eq 'Unsupported') 'hote inconnu refuse'
Assert-True ((Get-NetworkTcpExceptionCode ([Net.Sockets.SocketException]::new(10061))) -eq 'TCP_REFUSED') 'socket refuse'
Assert-True ((Get-NetworkTcpExceptionCode ([Net.Sockets.SocketException]::new(10060))) -eq 'TCP_TIMEOUT') 'socket timeout'
Assert-True ((Get-NetworkTcpExceptionCode ([Net.Sockets.SocketException]::new(11001))) -eq 'TCP_DNS') 'socket DNS'
Assert-True ((Get-NetworkTcpExceptionCode ([Net.Sockets.SocketException]::new(10065))) -eq 'TCP_UNREACHABLE') 'socket hote inaccessible'
$inner=[Net.Sockets.SocketException]::new(10061)
Assert-True ((Get-NetworkTcpExceptionCode ([Exception]::new('wrapper',$inner))) -eq 'TCP_REFUSED') 'socket imbrique'
Assert-True ((Get-NetworkTcpExceptionCode ([Exception]::new('test'))) -eq 'TCP_INTERNAL') 'exception non socket'
Assert-True ((Test-NetworkTcpPort -TargetHost '' -Port '1').FindingCode -eq 'TCP_INPUT_INVALID') 'hote vide refuse'
Assert-True ((Test-NetworkTcpPort -TargetHost '127.0.0.1' -Port '65536').FindingCode -eq 'TCP_INPUT_INVALID') 'port hors borne'
Assert-True ((Test-NetworkTcpPort -TargetHost '127.0.0.1' -Port 'abc').FindingCode -eq 'TCP_INPUT_INVALID') 'port texte refuse'
Assert-True ((Resolve-ToolboxFindingCode 'ERROR' 'TCP_OPEN') -eq 'ERROR_REVIEW') 'motif incompatible refuse'
Assert-True ((Resolve-ToolboxFindingCode 'WARNING' 'CANARY_SECRET') -eq 'WARNING_REVIEW') 'motif libre refuse'
$listener=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
try {
    $listener.Start()
    $localResult=Test-NetworkTcpPort -TargetHost '127.0.0.1' -Port ([string]$listener.LocalEndpoint.Port)
    Assert-True ($localResult.Status -eq 'OK' -and $localResult.FindingCode -eq 'TCP_OPEN') 'TCP boucle locale ecoute temporaire'
} finally { $listener.Stop() }
$dir=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) ('ToolboxTest_'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($dir)
$src=Join-Path $dir 'Source'
[void][IO.Directory]::CreateDirectory($src)
$f=Join-Path $src 'fichier accent é.txt'
try {
    Write-ToolboxUtf8File -Path $f -Content 'original'
    $refused=$false
    try { Write-ToolboxUtf8File -Path $f -Content 'ecrasement' } catch { $refused=$true }
    Assert-True ($refused -and (Get-Content -LiteralPath $f -Raw) -eq 'original') 'non ecrasement'
    Assert-True (-not (Test-SafeTargetPath -RawPath (Join-Path $src 'child') -SourcePaths @($src)).IsSafe) 'destination incluse'
    Assert-True (-not (Test-SafeTargetPath -RawPath $dir -SourcePaths @($src)).IsSafe) 'destination parente'
    $a=@(Get-BackupManifestFiles $src -Hash)
    Assert-True (Compare-BackupFileSets $a $a) 'manifest identique'
    [IO.File]::AppendAllText($f,'mutation')
    Assert-True (-not (Compare-BackupFileSets $a @(Get-BackupManifestFiles $src -Hash))) 'mutation detectee'
    # RC3 : tout le jeu de donnees et la jonction sont crees dans le dossier du test.
    $link=Join-Path $src 'Ma musique'
    $outside=Join-Path $dir 'Temoin'
    $witness=Join-Path $outside 'ne-pas-copier.txt'
    $copy=Join-Path $dir 'Copie'
    $copiedFile=Join-Path $copy (Split-Path -Path $f -Leaf)
    try {
        [void][IO.Directory]::CreateDirectory($outside)
        [IO.File]::WriteAllText($witness,'TEMOIN_RC3')
        New-Item -ItemType Junction -Path $link -Target $outside -ErrorAction Stop | Out-Null
        $inv=Get-BackupInventory -Path $src -Hash -ExcludeReparsePoints
        Assert-True ($inv.Files.Count -eq 1 -and $inv.Files[0].RelativePath -eq (Split-Path -Path $f -Leaf)) 'RC3 fichier Documents conserve'
        Assert-True ($inv.Exclusions.Count -eq 1 -and $inv.Exclusions[0].RelativePath -eq 'Ma musique' -and $inv.Exclusions[0].Reason -eq 'REPARSE_POINT') 'RC3 exclusion individuelle jonction'
        $strict=$false
        try { [void]@(Get-BackupManifestFiles $src -Hash) } catch { $strict=$true }
        Assert-True $strict 'RC3 inventaire restauration strict'
        $av=@(New-BackupCopyArguments -Source $src -Destination $copy -Exclusions @($inv.Exclusions))
        Assert-True (($av -contains '/XD') -and ($av -contains '/XF') -and (@($av | Where-Object { $_ -eq $link }).Count -eq 2) -and ($av -contains '/XJ')) 'RC3 exclusions explicites Robocopy'
        Assert-True ((Compare-BackupExclusions @($inv.Exclusions) @($inv.Exclusions)) -and -not (Compare-BackupExclusions @($inv.Exclusions) @())) 'RC3 changement exclusions detecte'
        $cr=Invoke-NativeCommand -FilePath 'robocopy.exe' -ArgumentVector $av -TimeoutSeconds 60
        Assert-True (-not $cr.TimedOut -and $cr.ExitCode -in @(0,1)) 'RC3 copie Robocopy sur donnees factices'
        Assert-True ((Compare-BackupFileSets @($inv.Files) @(Get-BackupManifestFiles $copy -Hash)) -and -not (Test-Path -LiteralPath (Join-Path $copy 'Ma musique'))) 'RC3 copie sans jonction ni fichier temoin'
        Assert-True (([IO.File]::Exists($witness)) -and ([IO.File]::ReadAllText($witness) -eq 'TEMOIN_RC3')) 'RC3 cible jonction intacte'
    } catch { Assert-True $false ('RC3 erreur de recette jonction : '+$_.Exception.Message) }
    finally {
        # Suppression non recursive des seuls objets de test connus. Si un objet inattendu
        # subsiste, la suppression echoue au lieu de parcourir un lien ou un autre dossier.
        try {
            $li=Get-Item -LiteralPath $link -Force -ErrorAction SilentlyContinue
            if ($null -ne $li -and ([int]$li.Attributes -band 0x400)) { [IO.Directory]::Delete($link,$false) }
            if ([IO.Directory]::Exists($copy)) {
                Assert-ToolboxLocalPath -Path $copy -Directory | Out-Null
                if ([IO.File]::Exists($copiedFile)) { Assert-ToolboxLocalPath -Path $copiedFile -File | Out-Null; [IO.File]::Delete($copiedFile) }
                [IO.Directory]::Delete($copy,$false)
            }
            if ([IO.File]::Exists($witness)) { Assert-ToolboxLocalPath -Path $witness -File | Out-Null; [IO.File]::Delete($witness) }
            if ([IO.Directory]::Exists($outside)) { [IO.Directory]::Delete($outside,$false) }
        } catch { Assert-True $false ('RC3 nettoyage non recursif incomplet dans '+$dir+': '+$_.Exception.Message) }
    }
    Assert-True ((Resolve-ToolboxFindingCode 'WARNING' 'BACKUP_PARTIAL') -eq 'BACKUP_PARTIAL') 'RC3 motif sauvegarde partielle'
    Assert-True ((Invoke-NativeCommand -FilePath 'fake.exe').ExitCode -eq -1) 'executable non autorise'
    $wlan=ConvertFrom-NetworkWlanOutput "Nom : Wi-Fi`nEtat : connecte`nSSID : Test`nSignal : 88%"
    Assert-True ($wlan.SSID -eq 'Test' -and $wlan.SignalPercent -eq '88%') 'parse WLAN FR'
    $bat=ConvertFrom-BatteryReportHtml '<tr><td>DESIGN CAPACITY</td><td>50,000 mWh</td><td>FULL CHARGE CAPACITY</td><td>40,000 mWh</td></tr>'
    Assert-True ($bat.Parsed -and $bat.HealthPercent -eq 80) 'batterie 80%'
    $script:ToolboxContext=[pscustomobject]@{
        SessionId='test-session';TargetAlias='Cible-1';LoggingFailed=$false;ReportsPath=$dir
        JsonLogPath=(Join-Path $dir 'Session.jsonl');LogFilePath=(Join-Path $dir 'Session.log')
    }
    $fake=New-ToolboxResult -ToolName 'Test.Safe' -Category 'Test' -Status 'OK' -Summary 'SECRET_CANARY' -Details @{Password='SECRET_CANARY'}
    Write-ToolboxLog $fake
    $log=Get-Content -LiteralPath $script:ToolboxContext.JsonLogPath -Raw
    Assert-True ($log -notmatch 'SECRET_CANARY' -and @((Get-ReportsSessionEntries)).Count -eq 1) 'metadata journal sans secret et schema valide'
    $entry=@(Get-ReportsSessionEntries)[0]
    Assert-True ($entry.FindingCode -eq 'OK' -and $entry.Motif -eq (Get-ToolboxFindingCatalog)['OK'][1]) 'motif partage par catalogue'
    $htmlReport=Export-ReportsSessionHtml
    $mdReport=Export-ReportsSessionMarkdown
    $techReport=Export-ReportsSessionHtml -Technician
    $htmlText=Get-Content -LiteralPath $htmlReport.ReportPath -Raw -Encoding UTF8
    $mdText=Get-Content -LiteralPath $mdReport.ReportPath -Raw -Encoding UTF8
    $techText=Get-Content -LiteralPath $techReport.ReportPath -Raw -Encoding UTF8
    # Les cellules dynamiques sont encodees par WebUtility.HtmlEncode.
    # Decodage en memoire pour comparer les libelles, jamais dans le fichier HTML.
    # Conserver la detection du secret dans le texte brut ET le texte decode.
    $htmlDecoded=[Net.WebUtility]::HtmlDecode($htmlText)
    $techDecoded=[Net.WebUtility]::HtmlDecode($techText)
    Assert-True ($htmlDecoded.Contains('<td>Contrôle réussi</td>') -and $htmlText -notmatch 'SECRET_CANARY' -and $htmlDecoded -notmatch 'SECRET_CANARY|Suite conseillée') 'HTML minimal avec motif sans detail'
    Assert-True ($mdText -match 'Contrôle réussi' -and $mdText -notmatch 'SECRET_CANARY') 'Markdown minimal avec motif'
    Assert-True ($techDecoded.Contains('<th>Suite conseillée</th>') -and $techDecoded.Contains('<td>Contrôle réussi</td>') -and $techDecoded -match '<td>Aucune action déduite' -and $techText -notmatch 'SECRET_CANARY' -and $techDecoded -notmatch 'SECRET_CANARY') 'HTML technicien avec conseil'
    $original=$log
    $tampered=$log | ConvertFrom-Json
    $tampered.FindingCode='CANARY_SECRET'
    [IO.File]::WriteAllText($script:ToolboxContext.JsonLogPath,($tampered | ConvertTo-Json -Compress))
    $rejected=$false
    try { [void]@(Get-ReportsSessionEntries) } catch { $rejected=$true }
    Assert-True $rejected 'motif JSONL non autorise refuse'
    [IO.File]::WriteAllText($script:ToolboxContext.JsonLogPath,$original)
    [IO.File]::AppendAllText($script:ToolboxContext.JsonLogPath,'INVALID')
    $badLine=$false
    try { [void]@(Get-ReportsSessionEntries) } catch { $badLine=$true }
    Assert-True $badLine 'JSONL corrompu refuse'
    # Pas de nettoyage recursif : objets crees par ce test uniquement.
} finally {
    if (Test-Path -LiteralPath $f) { [IO.File]::Delete($f) }
    foreach($name in @('Session.jsonl','Session.log')) {
        $fp=Join-Path $dir $name
        if ([IO.File]::Exists($fp)) { [IO.File]::Delete($fp) }
    }
    foreach($report in @($htmlReport,$mdReport,$techReport)) {
        if ($null -ne $report -and $report.ReportPath -and [IO.File]::Exists($report.ReportPath)) { [IO.File]::Delete($report.ReportPath) }
    }
    [IO.Directory]::Delete($src,$false);[IO.Directory]::Delete($dir,$false)
}
Write-Host "Resultats : $script:pass PASS / $script:fail FAIL"
if ($script:fail -gt 0) { exit 1 }
exit 0
