#Requires -Version 5.1
<#
.SYNOPSIS
    Toolbox Tech v2.1 - Diagnostic reseau avec consentement avant Internet; aucun secret Wi-Fi.
.DESCRIPTION
    Windows PowerShell 5.1. Candidat a recette. UTF-8 BOM / CRLF.
#>

function ConvertFrom-NetworkWlanOutput {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$RawText
    )

    $info = [ordered]@{
        InterfaceName  = ''
        State          = ''
        SSID           = ''
        BSSID          = ''
        RadioType      = ''
        Authentication = ''
        Cipher         = ''
        Channel        = ''
        SignalPercent  = ''
        RxMbps         = ''
        TxMbps         = ''
    }

    foreach ($line in ($RawText -split "`r?`n")) {
        if ($line -match '^\s*([^:]+?)\s*:\s*(.+)$') {
            $k = $Matches[1].Trim().ToLowerInvariant()
            $v = $Matches[2].Trim()
            if     ($k -in @('name', 'nom'))                                             { $info.InterfaceName  = $v }
            elseif ($k -in @('state', 'état', 'etat'))                                   { $info.State          = $v }
            elseif ($k -eq 'ssid')                                                       { $info.SSID           = $v }
            elseif ($k -eq 'bssid')                                                      { $info.BSSID          = $v }
            elseif ($k -in @('radio type', 'type de radio'))                             { $info.RadioType      = $v }
            elseif ($k -in @('authentication', 'authentification'))                      { $info.Authentication = $v }
            elseif ($k -in @('cipher', 'chiffrement'))                                   { $info.Cipher         = $v }
            elseif ($k -in @('channel', 'canal'))                                        { $info.Channel        = $v }
            elseif ($k -eq 'signal')                                                     { $info.SignalPercent  = $v }
            elseif ($k -match 'receive rate|taux de r.ception')                          { $info.RxMbps         = $v }
            elseif ($k -match 'transmit rate|taux de transmission')                      { $info.TxMbps         = $v }
        }
    }

    return [pscustomobject]$info
}

function ConvertFrom-NetworkDsregOutput {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$RawText
    )

    $out = [ordered]@{
        AzureAdJoined    = ''
        EnterpriseJoined = ''
        DomainJoined     = ''
        DomainName       = ''
        TenantName       = ''
        WorkplaceJoined  = ''
        AzureAdPrt       = ''
    }

    foreach ($line in ($RawText -split "`r?`n")) {
        if ($line -match '^\s*([A-Za-z0-9]+)\s*:\s*(.+)$') {
            $k = $Matches[1].Trim()
            $v = $Matches[2].Trim()
            if ($out.Contains($k)) {
                $out[$k] = $v
            }
        }
    }

    return [pscustomobject]$out
}

function Get-NetworkAdapterOverview {
    [CmdletBinding()]
    param()

    $commands = @('Get-NetAdapter', 'Get-NetIPConfiguration')
    $warnings = @()
    $errors = @()
    $adaptersOut = @()

    try {
        $adapters = @(Get-NetAdapter -ErrorAction Stop)
        $ipConfigs = @()
        try { $ipConfigs = @(Get-NetIPConfiguration -ErrorAction Stop) } catch { $warnings += "Get-NetIPConfiguration partiel : $($_.Exception.Message)" }

        foreach ($a in $adapters) {
            $cfg = @($ipConfigs | Where-Object { $_.InterfaceIndex -eq $a.ifIndex }) | Select-Object -First 1
            $ipv4 = if ($cfg -and $cfg.IPv4Address) { (@($cfg.IPv4Address.IPAddress) -join ', ') } else { '' }
            $gw = if ($cfg -and $cfg.IPv4DefaultGateway) { (@($cfg.IPv4DefaultGateway.NextHop) -join ', ') } else { '' }
            $dns = if ($cfg -and $cfg.DNSServer) { (@($cfg.DNSServer.ServerAddresses) -join ', ') } else { '' }

            $adaptersOut += [pscustomobject]@{
                Name       = $a.Name
                Desc       = $a.InterfaceDescription
                Status     = [string]$a.Status
                MacAddress = $a.MacAddress
                LinkSpeed  = $a.LinkSpeed
                IPv4       = $ipv4
                Gateway    = $gw
                DNS        = $dns
            }
        }
    }
    catch {
        $errors += "Get-NetAdapter inaccessible : $($_.Exception.Message)"
    }

    $upCount = @($adaptersOut | Where-Object { $_.Status -eq 'Up' }).Count
    $status = if ($errors.Count -gt 0 -and $adaptersOut.Count -eq 0) { 'ERROR' } elseif ($upCount -eq 0 -or $warnings.Count -gt 0) { 'WARNING' } else { 'OK' }
    $summary = "$($adaptersOut.Count) carte(s) reseau detectee(s) | $upCount active(s) (Up)."

    return (New-ToolboxResult -ToolName 'Network.Adapters' -Category 'Network' -Status $status -Summary $summary -Commands $commands -Details ([pscustomobject]@{ Adapters = $adaptersOut }) -Errors $errors -Warnings $warnings)
}

function Get-NetworkConnectivityTest {
    [CmdletBinding()]
    param()

    $ctx = Get-ToolboxContext
    if (-not (Confirm-SensitiveAction -Title 'Tests reseau externes' -ScopeLabel 'ICMP Cloudflare/Google, DNS Microsoft/Google, HTTP Microsoft NCSI' -Consequences @('Genere des requetes vers Internet sans identifiants. Respecter les regles du SI.'))) { return (New-ToolboxResult -ToolName 'Network.ConnectivityTest' -Category 'Network' -Status 'CANCELLED' -Summary 'Tests externes non autorises.') }
    $targets = @($ctx.Settings.Network.ConnectivityTargets)
    $domains = @($ctx.Settings.Network.DnsTestDomains)
    $httpUrl = [string]$ctx.Settings.Network.HttpTestUrl
    $pingCount = [int]$ctx.Settings.Network.PingCount

    $commands = @('System.Net.NetworkInformation.Ping', 'Resolve-DnsName', "Invoke-WebRequest $httpUrl")
    $warnings = @()
    $pingResults = @()
    $dnsResults = @()
    $httpOk = $false
    $httpDetail = ''

    # Ping compatible Windows PowerShell 5.1 (sans -TimeoutSeconds de PS 7)
    $ping = New-Object -TypeName System.Net.NetworkInformation.Ping
    try {
        foreach ($t in $targets) {
            $okCount = 0
            $latencies = @()
            for ($i = 0; $i -lt $pingCount; $i++) {
                try {
                    $reply = $ping.Send($t, 2000)
                    if ($reply.Status -eq [System.Net.NetworkInformation.IPStatus]::Success) {
                        $okCount++
                        $latencies += [int]$reply.RoundtripTime
                    }
                }
                catch { }
            }
            $avgMs = if ($latencies.Count -gt 0) { [Math]::Round((($latencies | Measure-Object -Average).Average), 1) } else { $null }
            $pingResults += [pscustomobject]@{ Target = $t; Success = "$okCount/$pingCount"; AvgMs = $avgMs; Reachable = ($okCount -gt 0) }
            if ($okCount -eq 0) { $warnings += "Cible ICMP '$t' injoignable." }
        }
    }
    finally {
        $ping.Dispose()
    }

    foreach ($d in $domains) {
        try {
            $res = @(Resolve-DnsName -Name $d -Type A -QuickTimeout -ErrorAction Stop | Select-Object -ExpandProperty IPAddress -ErrorAction SilentlyContinue)
            $dnsResults += [pscustomobject]@{ Domain = $d; Resolved = ($res.Count -gt 0); Addresses = ($res -join ', ') }
            if ($res.Count -eq 0) { $warnings += "Resolution DNS vide pour '$d'." }
        }
        catch {
            $dnsResults += [pscustomobject]@{ Domain = $d; Resolved = $false; Addresses = $_.Exception.Message }
            $warnings += "Echec resolution DNS pour '$d'."
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($httpUrl)) {
        try {
            $resp = Invoke-WebRequest -Uri $httpUrl -UseBasicParsing -MaximumRedirection 0 -TimeoutSec 10 -ErrorAction Stop
            $httpOk = ($resp.StatusCode -eq 200 -and ([string]$resp.Content).Trim() -eq 'Microsoft Connect Test')
            if (-not $httpOk) { $warnings += 'Reponse HTTP inattendue (proxy ou portail captif possible).' }
            $httpDetail = "HTTP $($resp.StatusCode)"
        }
        catch {
            $httpDetail = $_.Exception.Message
            $warnings += "Test HTTP '$httpUrl' echoue ($httpDetail)."
        }
    }

    $anyPing = (@($pingResults | Where-Object { $_.Reachable }).Count -gt 0)
    $anyDns  = (@($dnsResults  | Where-Object { $_.Resolved  }).Count -gt 0)

    $status = if (-not $anyPing -and -not $anyDns -and -not $httpOk) {
        'ERROR'
    }
    elseif ($warnings.Count -gt 0) {
        'WARNING'
    }
    else {
        'OK'
    }

    $summary = "ICMP=$anyPing | DNS=$anyDns | HTTP=$httpOk ($httpDetail)"
    $details = [pscustomobject]@{
        Ping = $pingResults
        DNS  = $dnsResults
        HTTP = [pscustomobject]@{ Url = $httpUrl; Success = $httpOk; Detail = $httpDetail }
    }

    return (New-ToolboxResult -ToolName 'Network.ConnectivityTest' -Category 'Network' -Status $status -Summary $summary -Commands $commands -Details $details -Warnings $warnings)
}

function Get-NetworkTcpExceptionCode {
    param([AllowNull()][Exception]$Exception)
    $e=$Exception
    for ($i=0; $null -ne $e -and $i -lt 12; $i++) {
        if ($e -is [Net.Sockets.SocketException]) {
            switch ([string]$e.SocketErrorCode) {
                'ConnectionRefused' { return 'TCP_REFUSED' }
                'TimedOut'          { return 'TCP_TIMEOUT' }
                'HostNotFound'      { return 'TCP_DNS' }
                'NoData'            { return 'TCP_DNS' }
                'TryAgain'          { return 'TCP_DNS' }
                'NoRecovery'        { return 'TCP_DNS' }
                'NetworkDown'       { return 'TCP_UNREACHABLE' }
                'NetworkUnreachable'{ return 'TCP_UNREACHABLE' }
                'HostDown'          { return 'TCP_UNREACHABLE' }
                'HostUnreachable'   { return 'TCP_UNREACHABLE' }
                default            { return 'TCP_SOCKET_ERROR' }
            }
        }
        $e=$e.InnerException
    }
    return 'TCP_INTERNAL'
}
function Test-NetworkTcpPort {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][AllowNull()][AllowEmptyString()][string]$TargetHost,
        [Parameter(Mandatory=$true)][AllowNull()][AllowEmptyString()][string]$Port,
        [int]$TimeoutMs=3000
    )
    $name=([string]$TargetHost).Trim()
    $number=0
    $ip=$null
    $literal=[Net.IPAddress]::TryParse($name,[ref]$ip)
    if ([string]::IsNullOrWhiteSpace($name) -or $name.Length -gt 253 -or $name -match '[\s\p{Cc}\p{Cf}]' -or
        (-not $literal -and [Uri]::CheckHostName($name) -ne [UriHostNameType]::Dns) -or
        ([string]$Port).Trim() -notmatch '^[0-9]{1,5}$' -or -not [int]::TryParse($Port,[ref]$number) -or
        $number -lt 1 -or $number -gt 65535 -or $TimeoutMs -lt 100 -or $TimeoutMs -gt 30000) {
        return (New-ToolboxResult -ToolName 'Network.TestTcpPort' -Category 'Network' -Status 'ERROR' -FindingCode 'TCP_INPUT_INVALID' -Summary 'Hôte, port ou délai invalide.' -Errors @('Saisir une IP ou un nom DNS, puis un port de 1 à 65535.'))
    }
    $client=$null; $waitHandle=$null; $code='TCP_INTERNAL'
    try {
        $family=if ($literal) { $ip.AddressFamily } else { [Net.Sockets.AddressFamily]::InterNetwork }
        $client=[Net.Sockets.TcpClient]::new($family)
        if ($literal) { $async=$client.BeginConnect($ip,$number,$null,$null) }
        else { $async=$client.BeginConnect($name,$number,$null,$null) }
        $waitHandle=$async.AsyncWaitHandle
        if ($waitHandle.WaitOne($TimeoutMs,$false)) {
            $client.EndConnect($async)
            $code='TCP_OPEN'
        } else { $code='TCP_TIMEOUT' }
    } catch { $code=Get-NetworkTcpExceptionCode $_.Exception }
    finally {
        if ($null -ne $client) { try { $client.Close() } catch { } }
        if ($null -ne $waitHandle) { try { $waitHandle.Close() } catch { } }
    }
    $description=(Get-ToolboxFindingCatalog)[$code]
    $status=$description[0]
    $message=$description[1]
    $warnings=@(); $errors=@()
    if ($status -eq 'WARNING') { $warnings+= $message }
    if ($status -eq 'ERROR') { $errors+= $message }
    return (New-ToolboxResult -ToolName 'Network.TestTcpPort' -Category 'Network' -Status $status -FindingCode $code -Summary ("${name} : $number — $message") -Commands @('TcpClient (connexion TCP)') -Details ([pscustomobject]@{Host=$name;Port=$number;Open=($code -eq 'TCP_OPEN');Reason=$message;FindingCode=$code;WaitTimeoutMs=$TimeoutMs}) -Warnings $warnings -Errors $errors)
}

function Get-NetworkWifiStatus {
    [CmdletBinding()]
    param()

    $ctx = Get-ToolboxContext
    $timeoutSec = [int]$ctx.Settings.Network.CommandTimeoutSeconds
    $res = Invoke-NativeCommand -FilePath 'netsh.exe' -Arguments 'wlan show interfaces' -TimeoutSeconds $timeoutSec

    if ($res.TimedOut -or $res.ExitCode -ne 0) {
        return (New-ToolboxResult -ToolName 'Network.WifiStatus' -Category 'Network' -Status 'SKIPPED' -Summary 'Service WLAN absent ou aucune carte Wi-Fi disponible.' -Commands @('netsh wlan show interfaces') -Warnings @($res.StdOut.Trim(), $res.StdErr.Trim()))
    }

    $parsed = ConvertFrom-NetworkWlanOutput -RawText ([string]$res.StdOut)
    $interfaceCount = @($res.StdOut -split "`r?`n" | Where-Object { $_ -match '^\s*(Name|Nom)\s*:' }).Count
    if ($interfaceCount -gt 1) { return (New-ToolboxResult -ToolName 'Network.WifiStatus' -Category 'Network' -Status 'WARNING' -Summary 'Plusieurs interfaces Wi-Fi : parser mono-interface non applique. Consulter les parametres Windows.') }
    if ([string]::IsNullOrWhiteSpace($parsed.InterfaceName)) {
        return (New-ToolboxResult -ToolName 'Network.WifiStatus' -Category 'Network' -Status 'SKIPPED' -Summary 'Aucune interface Wi-Fi detectee sur ce poste.' -Commands @('netsh wlan show interfaces'))
    }

    $summary = "Wi-Fi '$($parsed.InterfaceName)' : $($parsed.State) | SSID='$($parsed.SSID)' | Signal=$($parsed.SignalPercent)"
    return (New-ToolboxResult -ToolName 'Network.WifiStatus' -Category 'Network' -Status 'OK' -Summary $summary -Commands @('netsh wlan show interfaces') -Details $parsed -ExitCode $res.ExitCode)
}

function ConvertTo-NetworkWifiSecurityDisplay {
    param([AllowEmptyString()][string]$Line)
    # Correction ciblee du separateur U+00A0 UTF-8 lu en OEM (incident FR RC3).
    # Ne jamais transformer les noms de profils ou SSID, ni deviner un encodage global.
    return $Line.Replace("┬á",' ').Replace("Â$([char]0x00A0)",' ').Replace([char]0x00A0,[char]32)
}

function Get-NetworkWifiProfileSecurity {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ProfileName)
    if ($ProfileName.Length -gt 128 -or $ProfileName -notmatch '^[\p{L}\p{N} _.-]+$') {
        return (New-ToolboxResult -ToolName 'Network.WifiProfileSecurity' -Category 'Network' -Status 'ERROR' -Summary 'Nom de profil hors format accepte. Utiliser les parametres Wi-Fi Windows.')
    }
    $ctx=Get-ToolboxContext
    $res=Invoke-NativeCommand -FilePath 'netsh.exe' -ArgumentVector @('wlan','show','profile',('name='+$ProfileName)) -TimeoutSeconds $ctx.Settings.Network.CommandTimeoutSeconds
    if ($res.TimedOut -or $res.ExitCode -ne 0) { return (New-ToolboxResult -ToolName 'Network.WifiProfileSecurity' -Category 'Network' -Status 'WARNING' -Summary 'Profil non accessible.' -ExitCode $res.ExitCode) }
    $lines=@($res.StdOut -split "`r?`n" | ForEach-Object { ConvertTo-NetworkWifiSecurityDisplay $_ } | Where-Object { $_ -match '^\s*(Authentication|Authentification|Cipher|Chiffrement|Security key|Cl[eé] de s[eé]curit[eé])\s*:' })
    return (New-ToolboxResult -ToolName 'Network.WifiProfileSecurity' -Category 'Network' -Status $(if($lines.Count){'OK'}else{'WARNING'}) -Summary 'Informations de securite interpretees sans lecture de cle.' -Details ([pscustomobject]@{Profile=$ProfileName;Security=$lines}))
}

function Get-NetworkProxyVpnAndJoinStatus {
    [CmdletBinding()]
    param()

    $ctx = Get-ToolboxContext
    $timeoutSec = [int]$ctx.Settings.Network.CommandTimeoutSeconds
    $commands = @('netsh winhttp show proxy', 'Get-VpnConnection', 'dsregcmd /status')
    $warnings = @()

    $winHttpRes = Invoke-NativeCommand -FilePath 'netsh.exe' -Arguments 'winhttp show proxy' -TimeoutSeconds $timeoutSec
    $winHttpProxy = if (-not $winHttpRes.TimedOut -and $winHttpRes.ExitCode -eq 0) { ([string]$winHttpRes.StdOut).Trim() } else { 'Timeout' }

    $userProxy = [pscustomobject]@{ Enabled = $false; Server = ''; AutoConfigURL = '' }
    $ieKey = "Registry::HKEY_USERS\$($ctx.TargetProfile.SID)\Software\Microsoft\Windows\CurrentVersion\Internet Settings"
    if (Test-Path -LiteralPath $ieKey) {
        try {
            $ip = Get-ItemProperty -LiteralPath $ieKey -ErrorAction Stop
            $userProxy = [pscustomobject]@{
                Enabled       = ($ip.ProxyEnable -eq 1)
                Server        = [string]$ip.ProxyServer
                AutoConfigURL = [string]$ip.AutoConfigURL
            }
        }
        catch {
            $warnings += 'Lecture proxy utilisateur cible impossible.'
        }
    }

    $vpns = @()
    try {
        if (-not (Assert-SplitContextAllowed -ActionLabel 'VPN').Allowed) { throw 'Contexte VPN utilisateur non valide.' }
        $vpns = @(Get-VpnConnection -ErrorAction Stop | ForEach-Object {
            [pscustomobject]@{ Name = $_.Name; Server = $_.ServerAddress; Status = [string]$_.ConnectionStatus; Tunnel = [string]$_.TunnelType }
        })
    }
    catch {
        $warnings += 'VPN utilisateur non verifie ou inaccessible.'
    }

    $dsregParsed = $null
    $dsRes = Invoke-NativeCommand -FilePath 'dsregcmd.exe' -Arguments '/status' -TimeoutSeconds $timeoutSec
    if (-not $dsRes.TimedOut -and $dsRes.ExitCode -eq 0) {
        $dsregParsed = ConvertFrom-NetworkDsregOutput -RawText ([string]$dsRes.StdOut)
        if (-not (Assert-SplitContextAllowed -ActionLabel 'Entra utilisateur').Allowed) { $dsregParsed.WorkplaceJoined='NON VERIFIE'; $dsregParsed.AzureAdPrt='NON VERIFIE'; $warnings += 'Etat Entra utilisateur non verifie hors session standard.' }
    }
    else {
        $warnings += 'dsregcmd /status indisponible ou timeout.'
    }

    $summary = "Proxy cible actif=$($userProxy.Enabled) | VPN Windows=$($vpns.Count) | AzureAdJoined=$(if ($dsregParsed) { $dsregParsed.AzureAdJoined } else { 'N/A' }) | DomainJoined=$(if ($dsregParsed) { $dsregParsed.DomainJoined } else { 'N/A' })"
    $details = [pscustomobject]@{
        WinHttpProxy = $winHttpProxy
        UserProxy    = $userProxy
        Vpns         = $vpns
        JoinStatus   = $dsregParsed
    }

    return (New-ToolboxResult -ToolName 'Network.ProxyVpnJoin' -Category 'Network' -Status $(if ($warnings.Count -gt 0) { 'WARNING' } else { 'OK' }) -Summary $summary -Commands $commands -Details $details -Warnings $warnings)
}

function Invoke-NetworkDnsFlush {
    [CmdletBinding()]
    param()

    $ok = Confirm-SensitiveAction -Title 'Vider le cache de resolution DNS' -ScopeLabel 'Poste local' -Consequences @('Execute Clear-DnsClientCache / ipconfig /flushdns.', 'Peut interrompre brievement une resolution DNS obsolete.')
    if (-not $ok) {
        return (New-ToolboxResult -ToolName 'Network.FlushDns' -Category 'Network' -Status 'CANCELLED' -Summary 'Vidage du cache DNS annule par l''utilisateur.')
    }

    $res = Invoke-NativeCommand -FilePath 'ipconfig.exe' -Arguments '/flushdns' -TimeoutSeconds 15
    if ($res.TimedOut -or $res.ExitCode -ne 0) {
        return (New-ToolboxResult -ToolName 'Network.FlushDns' -Category 'Network' -Status 'ERROR' -Summary "Echec ipconfig /flushdns (code=$($res.ExitCode))." -Commands @('ipconfig.exe /flushdns') -Errors @($res.StdErr, $res.ErrorMessage) -ExitCode $res.ExitCode)
    }

    return (New-ToolboxResult -ToolName 'Network.FlushDns' -Category 'Network' -Status 'OK' -Summary 'Cache de resolution DNS vide avec succes.' -Commands @('ipconfig.exe /flushdns') -ExitCode 0)
}

function Show-NetworkMenu {
    [CmdletBinding()]
    param()

    while ($true) {
        Write-ToolboxHeader -SubTitle 'RESEAU & CONNECTIVITE (Lot 2)'
        Write-Host '  1. Apercu cartes reseau, IP, passerelle et DNS'
        Write-Host '  2. Test de connectivite (ICMP, DNS, HTTP)'
        Write-Host '  3. Test de port TCP cible'
        Write-Host '  4. Statut Wi-Fi actif'
        Write-Host '  5. Analyser un profil Wi-Fi (cle protegee par defaut)'
        Write-Host '  6. Proxy, connexions VPN Windows & jonction AD / Entra ID'
        Write-Host '  7. Vider le cache DNS (avec confirmation)'
        Write-Host '  0. Retour au menu principal'
        Write-Host ''

        $choice = Read-MenuChoice -ValidChoices @('0','1','2','3','4','5','6','7') -Prompt 'Votre choix'
        if ($choice -eq '0') { return }

        $result = $null
        switch ($choice) {
            '1' { $result = Invoke-ToolboxAction -ToolName 'Network.Adapters'         -Category 'Network' -ScriptBlock { Get-NetworkAdapterOverview } }
            '2' { $result = Invoke-ToolboxAction -ToolName 'Network.ConnectivityTest' -Category 'Network' -ScriptBlock { Get-NetworkConnectivityTest } }
            '3' {
                $hostInput = Read-Host 'Hote ou IP cible'
                $portInput = Read-Host 'Port TCP (1-65535)'
                $result = Invoke-ToolboxAction -ToolName 'Network.TestTcpPort' -Category 'Network' -ScriptBlock { Test-NetworkTcpPort -TargetHost $hostInput -Port $portInput }
            }
            '4' { $result = Invoke-ToolboxAction -ToolName 'Network.WifiStatus' -Category 'Network' -ScriptBlock { Get-NetworkWifiStatus } }
            '5' {
                $profInput = Read-Host 'Nom exact du profil Wi-Fi'
                $result = Invoke-ToolboxAction -ToolName 'Network.WifiProfileSecurity' -Category 'Network' -ScriptBlock { Get-NetworkWifiProfileSecurity -ProfileName $profInput }
            }
            '6' { $result = Invoke-ToolboxAction -ToolName 'Network.ProxyVpnJoin' -Category 'Network' -ScriptBlock { Get-NetworkProxyVpnAndJoinStatus } }
            '7' { $result = Invoke-ToolboxAction -ToolName 'Network.FlushDns'     -Category 'Network' -ScriptBlock { Invoke-NetworkDnsFlush } }
        }

        if ($null -ne $result -and $null -ne $result.Details) {
            Write-Host ''
            Show-ToolboxDetails -Details $result.Details
        }
        Wait-ToolboxPause -Message 'Appuyez sur Entree pour revenir au menu Reseau...'
    }
}
