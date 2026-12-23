#Requires -Version 5.1
# Lecture limitée au compte cible standard ; aucun appel dsregcmd ni lecture de contenu.
function Test-PreviewLocalTestAccount {
    $context=Get-ToolboxContext
    if ($context.IsAdmin -or $context.IsSplitAdminContext -or $context.ExecUserSid -ne $context.TargetProfile.SID) { return $false }
    $sid=[string]$context.ExecUserSid
    if (-not (Test-ValidSid $sid) -or $sid -notmatch '^S-1-5-21-') { return $false }
    try {
        $local=@(Get-CimInstance -ClassName Win32_UserAccount -Filter "LocalAccount = TRUE AND SID = '$sid'" -ErrorAction Stop)
        return ($local.Count -eq 1 -and $local[0].Domain -eq $env:COMPUTERNAME -and $local[0].LocalAccount)
    } catch { return $false }
}
function Assert-PreviewLocalRecipe {
    if (-not $script:PreviewBackupRecipeEnabled -or -not (Test-PreviewLocalTestAccount)) { throw 'Recette sauvegarde refusee : lancement explicite de recette et compte Windows local standard requis.' }
}
function Get-PreviewRecipeDestination {
    param([Parameter(Mandatory=$true)][string]$Path)
    $full=Assert-ToolboxLocalPath -Path $Path -Directory
    $check=Test-SafeTargetPath -RawPath $full -RejectSystemPaths
    if(-not $check.IsSafe){throw $check.Reason}
    return $check.NormalizedPath
}
function Get-PreviewRecipeSource {
    param([Parameter(Mandatory=$true)][string]$Path)
    $full=Assert-ToolboxLocalPath -Path $Path -Directory
    if((Split-Path -Leaf $full.TrimEnd('\')) -notmatch '^Backup_[a-f0-9]{32}$'){throw 'Choisir un dossier Backup_<GUID> issu de la recette.'}
    return $full
}
function Get-PreviewBackupPlan {
    Assert-PreviewLocalRecipe
    $plan=Get-BackupSourcePlan
    return (New-ToolboxResult -ToolName 'Backup.Plan' -Category 'Backup' -Status $(if($plan.Partial){'WARNING'}else{'OK'}) -FindingCode $(if($plan.Partial){'BACKUP_PARTIAL'}else{'OK'}) -Summary "$($plan.Sources.Count) dossier(s) eligible(s), $($plan.TotalSizeLabel), $($plan.TotalFiles) fichier(s)." -Details $plan -Warnings $plan.Warnings)
}
function Get-PreviewProxyVpn {
    $context=Get-ToolboxContext
    $warnings=@()
    $proxy=$null;$vpns=@()
    try {
        $key="Registry::HKEY_USERS\$($context.TargetProfile.SID)\Software\Microsoft\Windows\CurrentVersion\Internet Settings"
        $props=Get-ItemProperty -LiteralPath $key -ErrorAction Stop
        $proxy=[pscustomobject]@{Enabled=($props.ProxyEnable -eq 1);ServerConfigured=(-not [string]::IsNullOrWhiteSpace([string]$props.ProxyServer));PacConfigured=(-not [string]::IsNullOrWhiteSpace([string]$props.AutoConfigURL))}
    } catch { $warnings+='Proxy du compte cible non vérifié.' }
    try {
        $vpns=@(Get-VpnConnection -ErrorAction Stop | ForEach-Object {[pscustomobject]@{Name=$_.Name;Status=[string]$_.ConnectionStatus;Tunnel=[string]$_.TunnelType}})
    } catch { $warnings+='VPN Windows du compte cible non vérifié.' }
    $summary="Proxy utilisateur : $(if($proxy){$proxy.Enabled}else{'Indéterminé'}) | Profils VPN Windows : $($vpns.Count)"
    return (New-ToolboxResult -ToolName 'Network.ProxyVpn' -Category 'Network' -Status $(if($warnings.Count){'WARNING'}else{'OK'}) -Summary $summary -Details ([pscustomobject]@{UserProxy=$proxy;VpnProfiles=$vpns;Scope='Compte cible, sans interrogation annuaire ni test réseau actif'}) -Warnings $warnings)
}
function Get-PreviewOutlook {
    $context=Get-ToolboxContext
    $profile=$context.TargetProfile.ProfilePath
    $warnings=@();$rows=@();$profiles=$null
    try {
        $key="Registry::HKEY_USERS\$($context.TargetProfile.SID)\Software\Microsoft\Office\16.0\Outlook\Profiles"
        $profiles=if(Test-Path -LiteralPath $key){@(Get-ChildItem -LiteralPath $key -ErrorAction Stop).Count}else{0}
    } catch { $warnings+='Profils Outlook non vérifiés.' }
    foreach($relative in @('AppData\Local\Microsoft\Outlook','Documents\Fichiers Outlook','Documents\Outlook Files')) {
        try {
            $candidate=Join-Path $profile $relative
            if(-not (Test-Path -LiteralPath $candidate)){continue}
            $local=Assert-ToolboxLocalPath -Path $candidate -Directory
            $sample=@(Get-ChildItem -LiteralPath $local -File -Force -ErrorAction Stop | Where-Object {$_.Extension -in @('.ost','.pst')} | Select-Object -First 201)
            if($sample.Count -gt 200){$warnings+='Inventaire limité à 200 fichiers directs par dossier.'}
            foreach($f in @($sample | Select-Object -First 200)){
                if(([int]$f.Attributes -band 0x445400) -ne 0){$warnings+='Fichier redirigé ou à rappeler ignoré.';continue}
                $null=Assert-ToolboxLocalPath -Path $f.FullName -File
                $rows += [pscustomobject]@{Name=$f.Name;Type=$f.Extension;Bytes=[long]$f.Length;Path=$f.FullName}
            }
        } catch { $warnings+='Dossier Outlook inaccessible ou redirigé : ignoré.' }
    }
    $ownSession=[Diagnostics.Process]::GetCurrentProcess().SessionId
    $running=@(Get-Process -Name 'OUTLOOK','olk' -ErrorAction SilentlyContinue | Where-Object {$_.SessionId -eq $ownSession}).Count -gt 0
    return (New-ToolboxResult -ToolName 'M365.OutlookDiag' -Category 'Microsoft365' -Status $(if($warnings.Count){'WARNING'}else{'OK'}) -Summary "Profils classiques : $profiles | OST/PST directs : $($rows.Count) | Processus Outlook : $running" -Details ([pscustomobject]@{ProfileCount=$profiles;DataFiles=$rows;Running=$running;Scope='Dossiers standards directs, métadonnées seulement ; pas de recherche exhaustive ni accès au contenu.'}) -Warnings $warnings)
}
