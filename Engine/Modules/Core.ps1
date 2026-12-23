#Requires -Version 5.1
<#
.SYNOPSIS
    Toolbox Tech v2.1 - Configuration bornee, profils, garde-fous locaux, journal minimal et commande native.
.DESCRIPTION
    Windows PowerShell 5.1. Candidat a recette. UTF-8 BOM / CRLF.
#>

$script:ToolboxContext = $null

function Get-ToolboxDefaultSettings {
    [CmdletBinding()]
    param()

    return [pscustomobject]@{
        _schemaVersion = '2.1'
        Paths          = [pscustomobject]@{
            LogsDir    = 'Logs'
            ReportsDir = 'Reports'
        }
        Logging        = [pscustomobject]@{
            RetentionDays = 30
            MaxLogFiles   = 100
        }
        Security       = [pscustomobject]@{
            AllowWifiPasswordReveal         = $false
            RequireConfirmForSensitiveActions = $true
            RequireDoubleConfirmForDataLoss = $true
            AutoElevateAtStartup            = $false
            AllowSplitContextUserWrites     = $false
        }
        Network        = [pscustomobject]@{
            ConnectivityTargets   = @('1.1.1.1', '8.8.8.8')
            DnsTestDomains        = @('www.microsoft.com', 'www.google.com')
            HttpTestUrl           = 'http://www.msftconnecttest.com/connecttest.txt'
            PingCount             = 2
            CommandTimeoutSeconds = 30
        }
        Thresholds     = [pscustomobject]@{
            DiskFreeWarnPercent      = 15
            DiskFreeCritPercent      = 5
            BatteryHealthWarnPercent = 70
            TempMinAgeDays           = 2
            EventLogDays             = 7
            EventLogMaxItems         = 200
        }
        Backup         = [pscustomobject]@{
            IncludeUserFolders  = @('Desktop', 'Documents', 'Pictures', 'Downloads', 'Music', 'Videos')
            RobocopyRetries     = 2
            RobocopyWaitSeconds = 3
            RobocopyThreads     = 8
        }
    }
}

function Merge-ToolboxSettingsObject {
    param([Parameter(Mandatory=$true)][pscustomobject]$Defaults,[Parameter(Mandatory=$true)][pscustomobject]$Loaded)
    $merged = $Defaults | ConvertTo-Json -Depth 10 | ConvertFrom-Json
    $bounds = @{
        RetentionDays=@(1,365); MaxLogFiles=@(10,1000); PingCount=@(1,4)
        CommandTimeoutSeconds=@(5,120); DiskFreeWarnPercent=@(1,99)
        DiskFreeCritPercent=@(1,98); BatteryHealthWarnPercent=@(1,100)
        TempMinAgeDays=@(2,365); EventLogDays=@(1,30); EventLogMaxItems=@(10,500)
        RobocopyRetries=@(0,5); RobocopyWaitSeconds=@(0,10); RobocopyThreads=@(1,16)
    }
    foreach ($section in @('Logging','Network','Thresholds','Backup')) {
        $p = $Loaded.PSObject.Properties[$section]
        if ($null -eq $p -or $p.Value -isnot [pscustomobject]) { continue }
        foreach ($item in $p.Value.PSObject.Properties) {
            $name = $item.Name
            if ($bounds.ContainsKey($name) -and $null -ne $merged.$section.PSObject.Properties[$name]) {
                $v = $item.Value
                if (($v -is [int] -or $v -is [long]) -and $v -ge $bounds[$name][0] -and $v -le $bounds[$name][1]) {
                    $merged.$section.$name = [int]$v
                } else { Write-Warning "Parametre invalide ignore : $section.$name" }
            }
        }
    }
    if ($merged.Thresholds.DiskFreeCritPercent -ge $merged.Thresholds.DiskFreeWarnPercent) {
        $merged.Thresholds.DiskFreeCritPercent = $Defaults.Thresholds.DiskFreeCritPercent
        $merged.Thresholds.DiskFreeWarnPercent = $Defaults.Thresholds.DiskFreeWarnPercent
    }
    # Les destinations, cibles externes et options de securite sont fixes en v2.1.
    return $merged
}

function Write-ToolboxUtf8File {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][AllowEmptyString()][string]$Content,[switch]$IncludeBom,[switch]$Append)
    $parent = Split-Path -Path $Path -Parent
    Assert-ToolboxLocalPath -Path $parent -Directory | Out-Null
    Assert-ToolboxLocalPath -Path $Path -File -AllowMissing | Out-Null
    $encoding = [Text.UTF8Encoding]::new([bool]$IncludeBom)
    $mode = if ($Append) { [IO.FileMode]::Append } else { [IO.FileMode]::CreateNew }
    $fs = [IO.File]::Open($Path,$mode,[IO.FileAccess]::Write,[IO.FileShare]::Read)
    try {
        $writer = [IO.StreamWriter]::new($fs,$encoding)
        try { $writer.Write($Content); $writer.Flush() } finally { $writer.Dispose() }
    } finally { $fs.Dispose() }
}

function Import-ToolboxSettings {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$ConfigPath
    )

    $defaults = Get-ToolboxDefaultSettings
    if (-not (Test-Path -LiteralPath $ConfigPath)) {
        return $defaults
    }

    try {
        $raw = Get-Content -LiteralPath $ConfigPath -Raw -Encoding UTF8 -ErrorAction Stop
        if ([string]::IsNullOrWhiteSpace($raw)) {
            return $defaults
        }
        $parsed = $raw | ConvertFrom-Json -ErrorAction Stop
        return (Merge-ToolboxSettingsObject -Defaults $defaults -Loaded $parsed)
    }
    catch {
        Write-Warning "Lecture de Settings.json echouee ($($_.Exception.Message)). Valeurs par defaut appliquees."
        return $defaults
    }
}

function Save-ToolboxSettings {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][pscustomobject]$Settings,[Parameter(Mandatory=$true)][string]$ConfigPath)
    throw 'La configuration est en lecture seule depuis la Toolbox v2.1. Modifier le JSON hors session.'
}

function Test-ValidSid {
    [CmdletBinding()]
    param(
        [AllowNull()][AllowEmptyString()][string]$Sid
    )

    if ([string]::IsNullOrWhiteSpace($Sid)) { return $false }
    if ($Sid -notmatch '^S-1-\d+(-\d+)+$') { return $false }
    try {
        [void](New-Object -TypeName System.Security.Principal.SecurityIdentifier -ArgumentList $Sid)
        return $true
    }
    catch {
        return $false
    }
}

function Test-IsAdministrator {
    [CmdletBinding()]
    param()

    try {
        $identity = [System.Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object -TypeName System.Security.Principal.WindowsPrincipal -ArgumentList $identity
        return $principal.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
    }
    catch {
        return $false
    }
}

function Get-WindowsVersionInfo {
    [CmdletBinding()]
    param()

    $errors = @()
    $caption = 'Windows'
    $displayVersion = ''
    $buildNumber = 0
    $ubr = 0

    try {
        $os = Get-CimInstance -ClassName 'Win32_OperatingSystem' -ErrorAction Stop
        if ($os.Caption) { $caption = $os.Caption.Trim() }
        if ($os.BuildNumber -match '^\d+$') { $buildNumber = [int]$os.BuildNumber }
    }
    catch {
        $errors += "Win32_OperatingSystem inaccessible : $($_.Exception.Message)"
    }

    try {
        $cv = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop
        if ($cv.DisplayVersion) {
            $displayVersion = [string]$cv.DisplayVersion
        }
        elseif ($cv.ReleaseId) {
            $displayVersion = [string]$cv.ReleaseId
        }
        if ($buildNumber -eq 0 -and $cv.CurrentBuildNumber -match '^\d+$') {
            $buildNumber = [int]$cv.CurrentBuildNumber
        }
        if ($null -ne $cv.UBR) {
            $ubr = [int]$cv.UBR
        }
    }
    catch {
        $errors += "Registre CurrentVersion inaccessible : $($_.Exception.Message)"
    }

    $majorLabel = if ($buildNumber -ge 22000) {
        'Windows 11'
    }
    elseif ($buildNumber -ge 10240) {
        'Windows 10'
    }
    else {
        $caption
    }

    $fullBuild = if ($buildNumber -gt 0) {
        if ($ubr -gt 0) { "$buildNumber.$ubr" } else { "$buildNumber" }
    }
    else {
        'Inconnu'
    }

    $shortParts = @($majorLabel)
    if (-not [string]::IsNullOrWhiteSpace($displayVersion)) { $shortParts += $displayVersion }
    $shortParts += "(Build $fullBuild)"
    $shortLabel = ($shortParts -join ' ')

    return [pscustomobject]@{
        Caption        = $caption
        MajorLabel     = $majorLabel
        DisplayVersion = $displayVersion
        BuildNumber    = $buildNumber
        UBR            = $ubr
        FullBuild      = $fullBuild
        ShortLabel     = $shortLabel
        Errors         = $errors
    }
}

function Convert-SidToAccountName {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Sid
    )

    if (-not (Test-ValidSid -Sid $Sid)) { return '' }
    try {
        $secId = New-Object -TypeName System.Security.Principal.SecurityIdentifier -ArgumentList $Sid
        return $secId.Translate([System.Security.Principal.NTAccount]).Value
    }
    catch {
        return ''
    }
}

function Get-InteractiveUserSids {
    [CmdletBinding()]
    param()

    $sids = @()
    try {
        $session = [System.Diagnostics.Process]::GetCurrentProcess().SessionId
        $explorers = @(Get-CimInstance -ClassName 'Win32_Process' -Filter "Name = 'explorer.exe' AND SessionId = $session" -ErrorAction Stop)
        foreach ($proc in $explorers) {
            try {
                $ownerSid = Invoke-CimMethod -InputObject $proc -MethodName 'GetOwnerSid' -ErrorAction Stop
                if ($ownerSid.ReturnValue -eq 0 -and (Test-ValidSid -Sid $ownerSid.Sid)) {
                    $sids += $ownerSid.Sid
                }
            }
            catch {
                # Processus protege ou droits insuffisants pour GetOwnerSid
            }
        }
    }
    catch {
        # Repli sur HKLM ProfileList uniquement si aucun explorer accessible
    }

    return @($sids | Select-Object -Unique)
}

function Get-ToolboxUserProfiles {
    [CmdletBinding()]
    param(
        [switch]$IncludeSystemProfiles
    )

    $interactiveSids = @(Get-InteractiveUserSids)
    $profiles = @()
    $regRoot = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList'

    try {
        $keys = @(Get-ChildItem -Path $regRoot -ErrorAction Stop)
    }
    catch {
        return @()
    }

    foreach ($k in $keys) {
        $sid = $k.PSChildName
        if (-not (Test-ValidSid -Sid $sid)) { continue }

        $isUserSid = ($sid -match '^S-1-5-21-' -or $sid -match '^S-1-12-1-')
        if (-not $IncludeSystemProfiles -and -not $isUserSid) { continue }

        try {
            $props = Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction Stop
            $profPath = [string]$props.ProfileImagePath
            if ([string]::IsNullOrWhiteSpace($profPath)) { continue }

            $account = Convert-SidToAccountName -Sid $sid
            $leaf = Split-Path -Path $profPath -Leaf
            $userName = if (-not [string]::IsNullOrWhiteSpace($account)) {
                ($account -split '\\')[-1]
            }
            else {
                $leaf
            }

            $hiveLoaded = (Test-Path -LiteralPath "Registry::HKEY_USERS\$sid")
            $isEntraSid = ($sid -match '^S-1-12-1-')

            $profiles += [pscustomobject]@{
                SID           = $sid
                AccountName   = if (-not [string]::IsNullOrWhiteSpace($account)) { $account } else { $userName }
                UserName      = $userName
                ProfilePath   = $profPath
                Exists        = (Test-Path -LiteralPath $profPath)
                IsLoaded      = $hiveLoaded
                IsInteractive = ($interactiveSids -contains $sid)
                AccountType   = if ($isEntraSid) { 'Microsoft Entra ID' } elseif ($sid -match '^S-1-5-21-') { 'Local / Active Directory' } else { 'Systeme' }
            }
        }
        catch {
            continue
        }
    }

    return @($profiles | Sort-Object -Property @{ Expression = 'IsInteractive'; Descending = $true }, @{ Expression = 'IsLoaded'; Descending = $true }, 'UserName')
}

function Expand-TargetUserPath {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][AllowEmptyString()][string]$RawPath,[Parameter(Mandatory=$true)][string]$ProfilePath)
    if ([string]::IsNullOrWhiteSpace($RawPath)) { return '' }
    $expanded = [regex]::Replace($RawPath,'(?i)%USERPROFILE%',[System.Text.RegularExpressions.MatchEvaluator]{param($m) $ProfilePath})
    # Ne jamais substituer les variables propres au compte administrateur.
    if ($expanded -match '%[^%]+%') { return '' }
    return $expanded
}

function Resolve-UserKnownFolders {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][pscustomobject]$TargetProfile
    )

    $profPath = [string]$TargetProfile.ProfilePath
    if ([string]::IsNullOrWhiteSpace($profPath)) { throw 'Chemin profil manquant.' }
    $sid = [string]$TargetProfile.SID

    $confirmedFolders = @{}
    $folderMap = [ordered]@{
        Desktop   = Join-Path -Path $profPath -ChildPath 'Desktop'
        Documents = Join-Path -Path $profPath -ChildPath 'Documents'
        Pictures  = Join-Path -Path $profPath -ChildPath 'Pictures'
        Downloads = Join-Path -Path $profPath -ChildPath 'Downloads'
        Music     = Join-Path -Path $profPath -ChildPath 'Music'
        Videos    = Join-Path -Path $profPath -ChildPath 'Videos'
        Favorites = Join-Path -Path $profPath -ChildPath 'Favorites'
        OneDrive  = ''
    }

    $sourceNote = 'FallbackNotLoaded : chemins par defaut non verifies'
    $shellKey = "Registry::HKEY_USERS\$sid\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders"

    if (Test-Path -LiteralPath $shellKey) {
        $sourceNote = "HKU\$sid User Shell Folders"
        try {
            $regVals = Get-ItemProperty -LiteralPath $shellKey -ErrorAction Stop
            $guidMap = @{
                Desktop   = @('Desktop')
                Documents = @('Personal')
                Pictures  = @('My Pictures')
                Music     = @('My Music')
                Videos    = @('My Video')
                Favorites = @('Favorites')
                Downloads = @('{374DE290-123F-4565-9164-39C4925E467B}', '{7D83EE9B-2244-4E70-B1F5-5393042AF1E4}')
            }
            foreach ($name in $guidMap.Keys) {
                foreach ($regName in $guidMap[$name]) {
                    $prop = $regVals.PSObject.Properties[$regName]
                    if ($null -ne $prop -and -not [string]::IsNullOrWhiteSpace([string]$prop.Value)) {
                        $regHandle = Get-Item -LiteralPath $shellKey -ErrorAction Stop
                        try { $rawValue = $regHandle.GetValue($regName, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames) } finally { $regHandle.Close() }
                        $candidate = Expand-TargetUserPath -RawPath ([string]$rawValue) -ProfilePath $profPath
                        if ([string]::IsNullOrWhiteSpace($candidate)) {
                            $folderMap[$name] = ''
                            $sourceNote = 'Resolution partielle : variable utilisateur non resolue'
                        } else { $folderMap[$name] = $candidate; $confirmedFolders[$name]=$true }
                        break
                    }
                }
            }
        }
        catch {
            $sourceNote = "Erreur lecture HKU\$sid User Shell Folders ($($_.Exception.Message))"
        }
    }

    # Detection OneDrive (registre HKU ou sous-dossiers du profil)
    $odEnvKey = "Registry::HKEY_USERS\$sid\Environment"
    if (Test-Path -LiteralPath $odEnvKey) {
        try {
            $envVals = Get-ItemProperty -LiteralPath $odEnvKey -ErrorAction SilentlyContinue
            if ($null -ne $envVals -and $envVals.OneDrive) {
                $folderMap['OneDrive'] = [string]$envVals.OneDrive
            }
        }
        catch { }
    }
    if ([string]::IsNullOrWhiteSpace($folderMap['OneDrive']) -and (Test-Path -LiteralPath $profPath)) {
        $odCandidates = @(Get-ChildItem -LiteralPath $profPath -Directory -Filter 'OneDrive*' -ErrorAction SilentlyContinue)
        if ($odCandidates.Count -gt 0) {
            $folderMap['OneDrive'] = $odCandidates[0].FullName
        }
    }

    $odRoots=@()
    if ($folderMap['OneDrive']) { $odRoots += [string]$folderMap['OneDrive'] }
    $accountsKey = "Registry::HKEY_USERS\$sid\Software\Microsoft\OneDrive\Accounts"
    try {
        if (Test-Path -LiteralPath $accountsKey -ErrorAction Stop) {
            foreach($accountKey in @(Get-ChildItem -LiteralPath $accountsKey -ErrorAction Stop)) {
                $p = Get-ItemProperty -LiteralPath $accountKey.PSPath -ErrorAction Stop
                if ($p.UserFolder) { $odRoots += [string]$p.UserFolder }
            }
        }
    } catch { $sourceNote='Resolution partielle : comptes OneDrive non accessibles.' }
    $entries = [ordered]@{}
    foreach ($k in $folderMap.Keys) {
        $p = [string]$folderMap[$k]
        $isOd = ($k -ne 'OneDrive' -and -not [string]::IsNullOrWhiteSpace($p) -and $p -match '(?i)\\OneDrive(\s-\s[^\\]+)?(\\|$)')
        foreach($odRoot in $odRoots) {
            $odBase=$odRoot.TrimEnd('\')
            if ($p -and $odBase -and ($p.Equals($odBase,[StringComparison]::OrdinalIgnoreCase) -or $p.StartsWith($odBase+'\',[StringComparison]::OrdinalIgnoreCase))) { $isOd=$true }
        }
        $entries[$k] = [pscustomobject]@{
            Name                 = $k
            Path                 = $p
            Exists               = if (-not [string]::IsNullOrWhiteSpace($p)) { (Test-Path -LiteralPath $p) } else { $false }
            IsOneDriveRedirected = $isOd
            RegistryConfirmed    = ($confirmedFolders.ContainsKey($k))
        }
    }

    return [pscustomobject]@{
        SourceNote = $sourceNote
        Folders    = [pscustomobject]$entries
    }
}

function Assert-ToolboxLocalPath {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$Path,[switch]$Directory,[switch]$File,[switch]$AllowMissing)
    if ($Path -notmatch '^[A-Za-z]:\\' -or $Path.IndexOfAny([char[]]'"<>|?*/') -ge 0 -or $Path.Substring(2).Contains(':') -or $Path -match '[\x00-\x1f]') { throw 'Chemin local absolu requis (UNC, ADS et peripheriques refuses).' }
    $segments = @($Path.Substring(3).Split('\') | Where-Object { $_ -ne '' })
    foreach ($segment in $segments) {
        if ($segment -in @('.','..') -or $segment -match '[. ]$' -or $segment -match '^(?i:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(?:\.|$)' -or $segment -match '~[0-9]') { throw 'Segment de chemin ambigu ou reserve.' }
    }
    $full = [IO.Path]::GetFullPath($Path)
    $rootPath = [IO.Path]::GetPathRoot($full)
    $drive = [IO.DriveInfo]::new($rootPath)
    if (-not $drive.IsReady -or $drive.DriveType -notin @([IO.DriveType]::Fixed,[IO.DriveType]::Removable)) { throw 'Lecteur local accessible requis.' }
    $cur = $full
    while ($cur) {
        if (Test-Path -LiteralPath $cur -ErrorAction Stop) {
            $item = Get-Item -LiteralPath $cur -Force -ErrorAction Stop
            if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw "Point de reanalyse refuse : $cur" }
            if ($cur -ne $full -and -not $item.PSIsContainer) { throw "Parent non dossier : $cur" }
            if ($cur -eq $full) {
                if ($Directory -and -not $item.PSIsContainer) { throw 'Dossier attendu.' }
                if ($File -and $item.PSIsContainer) { throw 'Fichier attendu.' }
            }
        } elseif ($cur -eq $full -and -not $AllowMissing) { throw "Chemin introuvable : $cur" }
        $next = Split-Path -Path $cur -Parent
        if (-not $next -or $next -eq $cur) { break }
        $cur = $next
    }
    return $full
}

function ConvertTo-ToolboxNativeArgument {
    param([AllowEmptyString()][string]$Value)
    if ($Value -match '[\x00-\x1f]') { throw 'Argument de commande invalide.' }
    # Convention de lecture argv Windows : doubler les antislashs avant les guillemets.
    $v = [regex]::Replace($Value, '(\\*)"', '$1$1\"')
    $v = [regex]::Replace($v, '(\\+)$', '$1$1')
    return '"' + $v + '"'
}

function Test-DirectoryWritable {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$Path)
    try {
        $full = Assert-ToolboxLocalPath -Path $Path -Directory -AllowMissing
        [void][IO.Directory]::CreateDirectory($full)
        Assert-ToolboxLocalPath -Path $full -Directory | Out-Null
        $probe = Join-Path $full ('.tb_write_' + [guid]::NewGuid().ToString('N'))
        $fs = [IO.File]::Open($probe,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        $fs.Dispose()
        [IO.File]::Delete($probe)
        return $true
    } catch { return $false }
}

function Initialize-WritableDirectory {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$PreferredPath,[Parameter(Mandatory=$true)][string]$FallbackSubFolder)
    if (Test-DirectoryWritable -Path $PreferredPath) { return $PreferredPath }
    throw "Dossier de travail prive inaccessible : $PreferredPath"
}

function Protect-LogText {
    [CmdletBinding()]
    param([AllowNull()][AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return '' }
    $s = [regex]::Replace($Text,'(?is)<(?:[\w.-]+:)?keyMaterial\b[^>]*>.*?</(?:[\w.-]+:)?keyMaterial\s*>','[REDACTED]')
    $s = [regex]::Replace($s,'(?im)^.*(?:Key Content|Contenu de la cl[eé]|Authorization|Bearer|password|passwd|passphrase|mot de passe|client[_-]?secret|api[_-]?key|access[_-]?token|refresh[_-]?token|key=clear).*$','[REDACTED]')
    $s = [regex]::Replace($s,'(?i)\b[A-Z0-9]{5}(?:-[A-Z0-9]{5}){4}\b','[REDACTED]')
    $s = [regex]::Replace($s,'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]','')
    return $s
}

function Protect-ToolboxObjectForLog {
    param([AllowNull()]$Value,[int]$Depth=0)
    if ($null -eq $Value) { return $null }
    if ($Depth -ge 8) { return '[TRUNCATED]' }
    if ($Value -is [string]) { return (Protect-LogText $Value) }
    if ($Value -is [ValueType]) { return $Value }
    if ($Value -is [System.Collections.IDictionary] -or $Value -is [pscustomobject]) {
        $out = [ordered]@{}
        $keys = if ($Value -is [System.Collections.IDictionary]) { @($Value.Keys) } else { @($Value.PSObject.Properties.Name) }
        foreach ($k in $keys) {
            if ([string]$k -match '(?i)secret|password|passwd|passphrase|token|keymaterial|wifikey|apikey|authorization|credential|recoverykey|raw|stdout|stderr|output') { $out[$k] = '[REDACTED]' }
            else {
                $v = if ($Value -is [System.Collections.IDictionary]) { $Value[$k] } else { $Value.PSObject.Properties[$k].Value }
                $out[$k] = Protect-ToolboxObjectForLog $v ($Depth+1)
            }
        }
        return [pscustomobject]$out
    }
    if ($Value -is [System.Collections.IEnumerable]) {
        $arr = @($Value | ForEach-Object { Protect-ToolboxObjectForLog $_ ($Depth+1) })
        return ,$arr
    }
    return '[OMITTED]'
}

function Get-ToolboxFindingCatalog {
    # Liste fermée : aucune donnée de poste ni texte libre dans les exports.
    return @{
        OK                 = @('OK', 'Contrôle réussi', 'Aucune action déduite de ce contrôle.')
        WARNING_REVIEW     = @('WARNING', 'Contrôle à examiner', 'Consulter le détail local et confirmer le diagnostic.')
        ERROR_REVIEW       = @('ERROR', 'Contrôle en erreur', 'Consulter le détail local avant de relancer.')
        SKIPPED            = @('SKIPPED', 'Contrôle non exécuté', 'Vérifier le périmètre, les droits ou les restrictions.')
        CANCELLED          = @('CANCELLED', 'Contrôle annulé', 'Relancer uniquement si nécessaire.')
        TCP_OPEN           = @('OK', 'Port TCP accessible', 'Cela confirme seulement la connexion TCP, pas le service applicatif.')
        TCP_REFUSED        = @('WARNING', 'Connexion TCP refusée', 'Vérifier le service attendu et le filtrage réseau autorisé.')
        TCP_TIMEOUT        = @('WARNING', 'Délai TCP dépassé', 'Vérifier le routage, la disponibilité et le filtrage.')
        TCP_DNS            = @('WARNING', 'Résolution du nom en échec', 'Vérifier le nom cible et le DNS configuré.')
        TCP_UNREACHABLE    = @('WARNING', 'Hôte ou réseau inaccessible', 'Contrôler la connectivité et le routage.')
        TCP_SOCKET_ERROR   = @('WARNING', 'Autre erreur socket', 'Vérifier la cible et la connectivité; reproduire uniquement dans le périmètre autorisé.')
        TCP_INTERNAL       = @('ERROR', 'Erreur interne du test TCP', 'Vérifier les paramètres et le contexte d''exécution.')
        TCP_INPUT_INVALID  = @('ERROR', 'Paramètre TCP invalide', 'Saisir une IP ou un nom d''hôte et un port de 1 à 65535.')
        EVENTS_FOUND       = @('WARNING', 'Événements critiques ou erreurs recensés', 'Examiner les ID et les sources dans l''Observateur d''événements.')
        EVENTS_PARTIAL     = @('WARNING', 'Lecture des événements partielle', 'Vérifier les droits et la disponibilité des journaux.')
        REBOOT_PENDING     = @('WARNING', 'Indicateur de redémarrage en attente', 'Planifier un redémarrage autorisé après sauvegarde du travail.')
        REBOOT_UNVERIFIED  = @('WARNING', 'Indicateurs de redémarrage partiellement lus', 'Vérifier les droits et les indicateurs manquants.')
        CLOUD_NOT_CHECKED  = @('WARNING', 'Disponibilité hors ligne OneDrive non vérifiée', 'Vérifier la disponibilité locale avant toute sauvegarde.')
        ONEDRIVE_PARTIAL   = @('WARNING', 'Diagnostic du profil ou de OneDrive partiel', 'Vérifier le compte cible, les dossiers et la session utilisateur.')
        BACKUP_PARTIAL     = @('WARNING', 'Sauvegarde ou plan partiel', 'Consulter les exclusions locales; les éléments exclus ne sont pas sauvegardés ni restaurés.')
        ADMIN_REQUIRED     = @('SKIPPED', 'Élévation automatique désactivée', 'Suivre la procédure d''installation autorisée par le SI.')
    }
}
function Resolve-ToolboxFindingCode {
    param([string]$Status,[AllowNull()][AllowEmptyString()][string]$Code='')
    $catalog = Get-ToolboxFindingCatalog
    if ($Code -cmatch '^[A-Z_]+$' -and $catalog.ContainsKey($Code) -and $catalog[$Code][0] -ceq $Status) { return $Code }
    switch ($Status) {
        'OK'        { return 'OK' }
        'WARNING'   { return 'WARNING_REVIEW' }
        'ERROR'     { return 'ERROR_REVIEW' }
        'SKIPPED'   { return 'SKIPPED' }
        'CANCELLED' { return 'CANCELLED' }
        default     { throw 'Statut de résultat invalide.' }
    }
}

function New-ToolboxResult {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$ToolName,
        [Parameter(Mandatory = $true)][string]$Category,
        [Parameter(Mandatory = $true)][ValidateSet('OK','WARNING','ERROR','SKIPPED','CANCELLED')][string]$Status,
        [Parameter(Mandatory = $true)][string]$Summary,
        [string[]]$Commands = @(),
        [AllowNull()]$Details = $null,
        [string[]]$Errors = @(),
        [string[]]$Warnings = @(),
        [AllowNull()][Nullable[int]]$ExitCode = $null,
        [int]$DurationMs = 0,
        [AllowNull()][AllowEmptyString()][string]$ReportPath = $null,
        [AllowEmptyString()][string]$FindingCode = ''
    )

    $execUser = "$env:USERDOMAIN\$env:USERNAME"
    $targetUser = $execUser
    if ($null -ne $script:ToolboxContext -and $null -ne $script:ToolboxContext.TargetProfile) {
        $targetUser = [string]$script:ToolboxContext.TargetProfile.AccountName
    }

    return [pscustomobject]@{
        Timestamp    = (Get-Date).ToString('o')
        ComputerName = $env:COMPUTERNAME
        ExecUser     = $execUser
        TargetUser   = $targetUser
        Category     = $Category
        ToolName     = $ToolName
        Status       = $Status
        FindingCode  = (Resolve-ToolboxFindingCode $Status $FindingCode)
        Summary      = $Summary
        Commands     = @($Commands | Where-Object { $null -ne $_ })
        Details      = $Details
        Errors       = @($Errors | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        Warnings     = @($Warnings | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        ExitCode     = $ExitCode
        DurationMs   = $DurationMs
        ReportPath   = if ([string]::IsNullOrWhiteSpace($ReportPath)) { $null } else { $ReportPath }
    }
}

function Write-ToolboxLog {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][pscustomobject]$Result)
    if ($null -eq $script:ToolboxContext) { return }
    # Journal minimal : aucune sortie native, donnee utilisateur, chemin ni message libre.
    $safeResult = [pscustomobject]@{
        Timestamp = (Get-Date).ToString('o')
        SessionId = $script:ToolboxContext.SessionId
        Category = [string]$Result.Category
        ToolName = [string]$Result.ToolName
        Status = [string]$Result.Status
        FindingCode = (Resolve-ToolboxFindingCode $Result.Status $Result.FindingCode)
        Summary = "Alertes : $(@($Result.Warnings).Count); erreurs : $(@($Result.Errors).Count)"
        TargetAlias = $script:ToolboxContext.TargetAlias
        ExitCode = $Result.ExitCode
        DurationMs = [int]$Result.DurationMs
    }
    if ($safeResult.ToolName -notmatch '^[A-Za-z0-9.]+$' -or $safeResult.Category -notmatch '^[A-Za-z0-9.]+$' -or $safeResult.Status -notin @('OK','WARNING','ERROR','SKIPPED','CANCELLED')) { throw 'Identifiant journal invalide.' }
    try {
        Write-ToolboxUtf8File -Path $script:ToolboxContext.JsonLogPath -Content (($safeResult | ConvertTo-Json -Compress) + [Environment]::NewLine) -Append
        $line=("{0} [{1}] {2} {3} ({4} ms) {5}" -f $safeResult.Timestamp,$safeResult.Status,$safeResult.ToolName,$safeResult.TargetAlias,$safeResult.DurationMs,($safeResult.Summary + ' | ' + $safeResult.FindingCode))
        Write-ToolboxUtf8File -Path $script:ToolboxContext.LogFilePath -Content ($line+[Environment]::NewLine) -Append
    } catch {
        $script:ToolboxContext.LoggingFailed = $true
        Write-Warning 'Journalisation incomplete. Consulter le dossier de session et ne pas diffuser un rapport incomplet.'
    }
}

function Invoke-ToolboxOldLogCleanup {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$LogsDir,[int]$RetentionDays=30)
    # Aucune suppression automatique en v2.1 : sessions conservees, purge manuelle controlee.
    return 0
}

function Initialize-ToolboxContext {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$BaseDir,[string]$ConfigPath='', [string]$TargetUserSid='')
    $expectedConfig = Join-Path $BaseDir 'Config\Settings.json'
    if ($ConfigPath -and -not [IO.Path]::GetFullPath($ConfigPath).Equals([IO.Path]::GetFullPath($expectedConfig),[StringComparison]::OrdinalIgnoreCase)) { throw 'ConfigPath externe non autorise.' }
    $settings = Import-ToolboxSettings -ConfigPath $expectedConfig
    $isAdmin = Test-IsAdministrator
    $currentSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $profiles = @(Get-ToolboxUserProfiles)
    if ($TargetUserSid) {
        if (-not (Test-ValidSid $TargetUserSid)) { throw 'SID cible invalide.' }
        if (-not (Test-ToolboxTargetSelection -IsAdmin $isAdmin -ExecSid $currentSid -TargetSid $TargetUserSid)) { throw 'Session standard : seul le profil du compte executant peut etre choisi.' }
        $targetProfile = $profiles | Where-Object { $_.SID -eq $TargetUserSid } | Select-Object -First 1
        if ($null -eq $targetProfile -or -not $targetProfile.Exists) { throw 'Profil cible demande introuvable.' }
    } else {
        $interactive = @($profiles | Where-Object {$_.IsInteractive -and $_.Exists})
        $targetProfile = $profiles | Where-Object {$_.SID -eq $currentSid} | Select-Object -First 1
        if ($isAdmin -and $interactive.Count -eq 1) { $targetProfile = $interactive[0] }
        if ($isAdmin -and $interactive.Count -gt 1) { throw 'Plusieurs profils interactifs : relancer avec -TargetUserSid explicite.' }
        if ($null -eq $targetProfile) { throw 'Profil executant introuvable : aucun repli implicite.' }
    }
    $sessionId = [guid]::NewGuid().ToString('N')
    $baseData = if ($isAdmin) { $BaseDir } else { Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'ToolboxTech' }
    if (-not (Test-Path -LiteralPath $baseData)) {
        Assert-ToolboxLocalPath -Path $baseData -Directory -AllowMissing | Out-Null
        [void][IO.Directory]::CreateDirectory($baseData)
    }
    Assert-ToolboxLocalPath -Path $baseData -Directory | Out-Null
    $sessionDir = Join-Path $baseData ("Session_" + $sessionId)
    if (Test-Path -LiteralPath $sessionDir) { throw 'Collision de session.' }
    $security=[Security.AccessControl.DirectorySecurity]::new()
    $security.SetAccessRuleProtection($true,$false)
    $adminSid=[Security.Principal.SecurityIdentifier]::new('S-1-5-32-544')
    $sysSid=[Security.Principal.SecurityIdentifier]::new('S-1-5-18')
    $userSid=[Security.Principal.SecurityIdentifier]::new($currentSid)
    $owner=if($isAdmin){$adminSid}else{$userSid}
    $security.SetOwner($owner)
    $allowedSids=@($adminSid,$sysSid)
    if (-not $isAdmin) { $allowedSids += $userSid }
    foreach($sid in $allowedSids) {
        $rule=[Security.AccessControl.FileSystemAccessRule]::new($sid,[Security.AccessControl.FileSystemRights]::FullControl,([Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [Security.AccessControl.InheritanceFlags]::ObjectInherit),[Security.AccessControl.PropagationFlags]::None,[Security.AccessControl.AccessControlType]::Allow)
        $security.AddAccessRule($rule)
    }
    [void][IO.Directory]::CreateDirectory($sessionDir,$security)
    Assert-ToolboxLocalPath -Path $sessionDir -Directory | Out-Null
    $acl=Get-Acl -LiteralPath $sessionDir -ErrorAction Stop
    if (-not $acl.AreAccessRulesProtected) { throw 'ACL privee de session non appliquee.' }
    $logsPath = Initialize-WritableDirectory (Join-Path $sessionDir 'Logs') 'Logs'
    $reportsPath = Initialize-WritableDirectory (Join-Path $sessionDir 'Reports') 'Reports'
    $aliases = @{}
    $aliases[[string]$targetProfile.SID] = 'Cible-1'
    $script:ToolboxContext = [pscustomobject]@{
        Version='2.1 RC4a'; ScriptRoot=$BaseDir; BaseDir=$BaseDir; ConfigPath=$expectedConfig; Settings=$settings
        SessionId=$sessionId; SessionPath=$sessionDir; LogsPath=$logsPath; ReportsPath=$reportsPath
        LogFilePath=(Join-Path $logsPath 'Session.log'); JsonLogPath=(Join-Path $logsPath 'Session.jsonl')
        IsAdmin=$isAdmin; ExecUser=[Security.Principal.WindowsIdentity]::GetCurrent().Name; ExecUserSid=$currentSid
        TargetProfile=$targetProfile; TargetFolders=(Resolve-UserKnownFolders $targetProfile)
        IsSplitAdminContext=($currentSid -ne $targetProfile.SID)
        TargetAlias='Cible-1'; TargetRevision=1; TargetAliases=$aliases; LoggingFailed=$false; SessionStartedAt=(Get-Date).ToString('o')
    }
    return $script:ToolboxContext
}

function Get-ToolboxContext {
    [CmdletBinding()]
    param()

    if ($null -eq $script:ToolboxContext) {
        throw "Le contexte Toolbox Tech n'est pas initialise. Appelez Initialize-ToolboxContext d'abord."
    }
    return $script:ToolboxContext
}

function Test-ToolboxTargetSelection {
    param([bool]$IsAdmin,[string]$ExecSid,[string]$TargetSid)
    return ((Test-ValidSid $ExecSid) -and (Test-ValidSid $TargetSid) -and ($IsAdmin -or $ExecSid -eq $TargetSid))
}
function Get-ToolboxSessionTargetAlias {
    param([Parameter(Mandatory=$true)][hashtable]$Aliases,[Parameter(Mandatory=$true)][string]$Sid)
    if (-not (Test-ValidSid $Sid)) { throw 'SID cible invalide.' }
    if (-not $Aliases.ContainsKey($Sid)) { $Aliases[$Sid] = "Cible-$($Aliases.Count+1)" }
    return [string]$Aliases[$Sid]
}

function Set-ToolboxTargetProfile {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][pscustomobject]$Profile)
    $ctx = Get-ToolboxContext
    if (-not (Test-ToolboxTargetSelection -IsAdmin $ctx.IsAdmin -ExecSid $ctx.ExecUserSid -TargetSid $Profile.SID)) { throw 'Session standard : seul le profil du compte executant peut etre choisi.' }
    $verified = @(Get-ToolboxUserProfiles | Where-Object { $_.SID -eq $Profile.SID -and $_.Exists })
    if ($verified.Count -ne 1) { throw 'Profil non valide.' }
    $resolved = Resolve-UserKnownFolders $verified[0]
    $alias = Get-ToolboxSessionTargetAlias -Aliases $ctx.TargetAliases -Sid $verified[0].SID
    $ctx.TargetProfile = $verified[0]
    $ctx.TargetFolders = $resolved
    $ctx.IsSplitAdminContext = ($ctx.ExecUserSid -ne $verified[0].SID)
    $ctx.TargetAlias = $alias
    $ctx.TargetRevision = $ctx.TargetAliases.Count
    return $ctx
}

function Invoke-ToolboxAction {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ToolName,[Parameter(Mandatory=$true)][string]$Category,[Parameter(Mandatory=$true)][scriptblock]$ScriptBlock)
    Write-Host "  Contrôle en cours : $ToolName..." -ForegroundColor DarkCyan
    $sw = [Diagnostics.Stopwatch]::StartNew()
    try {
        $ErrorActionPreference = 'Stop'
        $out = @(& $ScriptBlock)
        if ($out.Count -ne 1 -or $null -eq $out[0] -or $out[0].Status -notin @('OK','WARNING','ERROR','SKIPPED','CANCELLED') -or -not $out[0].ToolName) {
            throw 'Contrat de resultat invalide (un resultat unique attendu).'
        }
        $r = $out[0]
        if ($r.Status -eq 'OK' -and $r.Errors) { $r.Status='ERROR' }
        elseif ($r.Status -eq 'OK' -and $r.Warnings) { $r.Status='WARNING' }
    } catch {
        $r = New-ToolboxResult -ToolName $ToolName -Category $Category -Status 'ERROR' -Summary 'Action interrompue.' -Errors @((Protect-LogText $_.Exception.Message))
    }
    $sw.Stop()
    $r.DurationMs = [int]$sw.ElapsedMilliseconds
    Write-ToolboxLog $r
    if ((Get-ToolboxContext).LoggingFailed -and $r.Status -eq 'OK') { $r.Status='WARNING'; $r.Warnings=@($r.Warnings)+@('Journalisation incomplete.') }
    $r.FindingCode = Resolve-ToolboxFindingCode $r.Status $r.FindingCode
    if (Get-Command Show-ToolboxResult -ErrorAction SilentlyContinue) { Show-ToolboxResult $r }
    return $r
}

function Request-ToolboxElevation {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$EntryScriptPath,[string]$ConfigPath='', [string]$TargetUserSid='')
    if (Test-IsAdministrator) { return (New-ToolboxResult -ToolName 'Core.Elevation' -Category 'Core' -Status 'OK' -Summary 'Deja eleve.') }
    # Ne pas eléver un script provenant d'un support modifiable par un utilisateur.
    return (New-ToolboxResult -ToolName 'Core.Elevation' -Category 'Core' -Status 'SKIPPED' -FindingCode 'ADMIN_REQUIRED' -Summary 'Elevation automatique retiree. Installer dans Program Files\ToolboxTech (ACL administrateur), puis ouvrir le lanceur en administrateur apres verification. Voir la documentation.')
}

function Get-NativeExitCodeInterpretation {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Tool,
        [Parameter(Mandatory = $true)][int]$ExitCode
    )

    $t = $Tool.ToLowerInvariant()
    if ($t -like '*robocopy*') {
        switch ($ExitCode) {
            0 { return [pscustomobject]@{ Status = 'OK';      Meaning = 'Aucun fichier copie (source et destination deja synchronisees).' } }
            1 { return [pscustomobject]@{ Status = 'OK';      Meaning = 'Fichiers copies avec succes.' } }
            2 { return [pscustomobject]@{ Status = 'OK';      Meaning = 'Fichiers supplementaires presents dans la destination.' } }
            3 { return [pscustomobject]@{ Status = 'OK';      Meaning = 'Fichiers copies et fichiers supplementaires detectes.' } }
            4 { return [pscustomobject]@{ Status = 'WARNING'; Meaning = 'Certaines correspondances de fichiers sont differentes.' } }
            5 { return [pscustomobject]@{ Status = 'WARNING'; Meaning = 'Fichiers copies avec quelques differences detectees.' } }
            6 { return [pscustomobject]@{ Status = 'WARNING'; Meaning = 'Fichiers supplementaires et differences detectees.' } }
            7 { return [pscustomobject]@{ Status = 'WARNING'; Meaning = 'Fichiers copies, supplementaires et differences detectees.' } }
            default {
                if ($ExitCode -ge 8 -and $ExitCode -lt 16) {
                    return [pscustomobject]@{ Status = 'ERROR'; Meaning = "Echec de copie sur au moins un fichier ou dossier (code Robocopy $ExitCode)." }
                }
                return [pscustomobject]@{ Status = 'ERROR'; Meaning = "Erreur grave Robocopy (code $ExitCode)." }
            }
        }
    }

    if ($ExitCode -eq 0) {
        return [pscustomobject]@{ Status = 'OK'; Meaning = 'Execution reussie (code 0).' }
    }
    if ($t -like '*chkdsk*' -and $ExitCode -in @(1,2)) { return [pscustomobject]@{Status='WARNING';Meaning='Erreurs detectees ou verification incomplete; examiner la sortie CHKDSK.'} }
    if (($t -like '*pnputil*' -or $t -like '*dism*') -and $ExitCode -eq 3010) {
        return [pscustomobject]@{ Status = 'WARNING'; Meaning = 'Operation reussie mais un redemarrage est requis (code 3010).' }
    }
    return [pscustomobject]@{ Status = 'ERROR'; Meaning = "La commande a retourne le code d'erreur $ExitCode." }
}

function Invoke-NativeCommand {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$FilePath,[AllowEmptyString()][string]$Arguments='', [string[]]$ArgumentVector,
          [ValidateRange(1,7200)][int]$TimeoutSeconds=30,[System.Text.Encoding]$OutputEncoding=$null)
    $proc = $null
    $sw = [Diagnostics.Stopwatch]::StartNew()
    try {
        $allowed = @('powercfg.exe','netsh.exe','dsregcmd.exe','ipconfig.exe','cmdkey.exe','pnputil.exe','sfc.exe','dism.exe','chkdsk.exe','robocopy.exe')
        if ($FilePath -notin $allowed) { throw 'Executable hors liste autorisee.' }
        if ($PSBoundParameters.ContainsKey('ArgumentVector')) {
            if ($Arguments) { throw 'Arguments et ArgumentVector sont exclusifs.' }
            $Arguments = (@($ArgumentVector | ForEach-Object { ConvertTo-ToolboxNativeArgument $_ }) -join ' ')
        }
        $system = [Environment]::SystemDirectory
        $exe = Join-Path $system $FilePath
        if (-not [IO.File]::Exists($exe)) { throw 'Executable systeme indisponible.' }
        $psi = New-Object Diagnostics.ProcessStartInfo
        $psi.FileName=$exe; $psi.Arguments=$Arguments; $psi.WorkingDirectory=$system
        $psi.UseShellExecute=$false; $psi.CreateNoWindow=$true
        $psi.RedirectStandardOutput=$true; $psi.RedirectStandardError=$true; $psi.RedirectStandardInput=$true
        if ($null -eq $OutputEncoding) { $OutputEncoding=[Text.Encoding]::GetEncoding([Globalization.CultureInfo]::CurrentCulture.TextInfo.OEMCodePage) }
        $psi.StandardOutputEncoding=$OutputEncoding; $psi.StandardErrorEncoding=$OutputEncoding
        $proc=New-Object Diagnostics.Process
        $proc.StartInfo=$psi
        [void]$proc.Start()
        $proc.StandardInput.Close()
        $out=$proc.StandardOutput.ReadToEndAsync()
        $err=$proc.StandardError.ReadToEndAsync()
        $finished=$proc.WaitForExit($TimeoutSeconds*1000)
        if ($finished) {
            $remaining=[int][Math]::Max(0,($TimeoutSeconds*1000)-$sw.ElapsedMilliseconds)
            $finished=[Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]@($out,$err),$remaining)
        }
        if (-not $finished) {
            # Ne jamais tuer brutalement un moteur de maintenance Windows.
            $maint = $FilePath -in @('sfc.exe','dism.exe','chkdsk.exe','pnputil.exe')
            if (-not $maint -and -not $proc.HasExited) { try { $proc.Kill(); [void]$proc.WaitForExit(2000) } catch { } }
            return [pscustomobject]@{ExitCode=-1;StdOut='';StdErr='';TimedOut=$true;ErrorMessage='Delai depasse; operation ou processus enfant potentiellement encore actif. Verifier avant nouvelle action.'}
        }
        return [pscustomobject]@{ExitCode=[int]$proc.ExitCode;StdOut=$out.Result;StdErr=$err.Result;TimedOut=$false;ErrorMessage=''}
    } catch {
        return [pscustomobject]@{ExitCode=-1;StdOut='';StdErr='';TimedOut=$false;ErrorMessage=$_.Exception.Message}
    } finally { if ($proc) { $proc.Dispose() } }
}

function Assert-SplitContextAllowed {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ActionLabel,[switch]$IsUserScopeWrite)
    $ctx = Get-ToolboxContext
    $allow = (-not $ctx.IsSplitAdminContext -and -not $ctx.IsAdmin -and $ctx.ExecUserSid -eq $ctx.TargetProfile.SID)
    return [pscustomobject]@{Allowed=$allow;Reason=$(if($allow){'Session utilisateur standard cible.'}else{'Action de session utilisateur bloquee : utiliser la session standard du compte cible.'})}
}

