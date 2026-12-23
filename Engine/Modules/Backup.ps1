#Requires -Version 5.1
# Sauvegarde de fichiers locaux uniquement; pas de VSS, ACL non preservees, verification du flux principal uniquement.
function Get-BackupInventory {
    param([Parameter(Mandatory=$true)][string]$Path,[switch]$Hash,[switch]$ExcludeReparsePoints)
    $base=(Assert-ToolboxLocalPath -Path $Path -Directory).TrimEnd('\')
    $queue=New-Object 'System.Collections.Generic.Queue[string]'
    $files=New-Object 'System.Collections.Generic.List[object]'
    $exclusions=New-Object 'System.Collections.Generic.List[object]'
    $queue.Enqueue($base)
    while ($queue.Count -gt 0) {
        $dir=$queue.Dequeue()
        Assert-ToolboxLocalPath -Path $dir -Directory | Out-Null
        foreach ($i in Get-ChildItem -LiteralPath $dir -Force -ErrorAction Stop) {
            $attr=[int]$i.Attributes
            # Ne jamais ouvrir/hacher les fichiers hors ligne, a rappeler ou chiffres.
            if (($attr -band 0x1000) -or ($attr -band 0x400000) -or ($attr -band 0x40000) -or ($attr -band 0x4000)) { throw "Fichier ou dossier hors ligne, a rappeler ou chiffre refuse : $($i.FullName)" }
            if ($attr -band 0x400) {
                if (-not $ExcludeReparsePoints) { throw "Point de reanalyse refuse : $($i.FullName)" }
                # Aucun acces au lien ni resolution de sa cible. Ne pas se fier a LinkType.
                $exclusions.Add([pscustomobject]@{RelativePath=$i.FullName.Substring($base.Length+1);Reason='REPARSE_POINT';Attributes=$attr})
                continue
            }
            if ($i.PSIsContainer) { $queue.Enqueue($i.FullName); continue }
            Assert-ToolboxLocalPath -Path $i.FullName -File | Out-Null
            $h = if ($Hash) { (Get-FileHash -LiteralPath $i.FullName -Algorithm SHA256 -ErrorAction Stop).Hash } else { '' }
            $files.Add([pscustomobject]@{RelativePath=$i.FullName.Substring($base.Length+1);Length=[long]$i.Length;SHA256=$h})
        }
    }
    return [pscustomobject]@{Files=$files.ToArray();Exclusions=$exclusions.ToArray()}
}
function Get-BackupManifestFiles {
    param([Parameter(Mandatory=$true)][string]$Path,[switch]$Hash)
    # Mode strict conserve pour les destinations et les restaurations.
    return (Get-BackupInventory -Path $Path -Hash:$Hash).Files
}
function Compare-BackupExclusions {
    param([AllowEmptyCollection()][object[]]$Expected,[AllowEmptyCollection()][object[]]$Actual)
    if ($Expected.Count -ne $Actual.Count) { return $false }
    $map=@{}
    foreach ($x in $Expected) {
        if (-not $x.RelativePath -or $map.ContainsKey($x.RelativePath)) { return $false }
        $map[$x.RelativePath]=$x
    }
    foreach ($x in $Actual) {
        if (-not $map.ContainsKey($x.RelativePath)) { return $false }
        $old=$map[$x.RelativePath]
        if ($old.Reason -ne $x.Reason -or $old.Attributes -ne $x.Attributes) { return $false }
        [void]$map.Remove($x.RelativePath)
    }
    return ($map.Count -eq 0)
}
function New-BackupCopyArguments {
    param([string]$Source,[string]$Destination,[AllowEmptyCollection()][object[]]$Exclusions,[int]$Retries=2,[int]$WaitSeconds=3)
    $argsList=@($Source,$Destination,'/E','/COPY:DAT','/DCOPY:DAT','/XJ','/SL','/XA:OE',('/R:'+ [string]$Retries),('/W:'+ [string]$WaitSeconds),'/NP','/NFL','/NDL')
    if ($Exclusions.Count -gt 0) {
        $paths=@(foreach($x in $Exclusions) {
            # Chemins issus de l'inventaire local, jamais d'un manifeste importe.
            $relative=[string]$x.RelativePath
            if ([string]::IsNullOrWhiteSpace($relative) -or [IO.Path]::IsPathRooted($relative) -or $relative -match '[:"<>|?*/\x00-\x1f]' -or @($relative.Split('\') | Where-Object { $_ -in @('','.','..') }).Count -gt 0) { throw 'Exclusion Robocopy invalide.' }
            Join-Path -Path $Source -ChildPath $relative
        })
        # Un lien peut etre vu comme fichier ou dossier par un fournisseur : exclure les deux.
        $argsList+=@('/XD')+$paths+@('/XF')+$paths
    }
    $encoded=(@($argsList | ForEach-Object { ConvertTo-ToolboxNativeArgument $_ }) -join ' ')
    if ($encoded.Length -gt 28000) { throw 'Liste des exclusions trop longue pour une copie sure; aucune copie lancee pour ce dossier.' }
    return $argsList
}
function Get-BackupSourcePlan {
    [CmdletBinding()]
    param([switch]$IncludeOneDriveRedirected)
    $ctx=Get-ToolboxContext
    $resolved=Resolve-UserKnownFolders $ctx.TargetProfile
    $sources=@(); $warnings=@(); $excludedFolders=@(); $bytes=0L; $count=0
    if (-not (Assert-SplitContextAllowed -ActionLabel 'Sauvegarde').Allowed) { throw 'Sauvegarde permise uniquement depuis le compte cible standard.' }
    if (-not $ctx.TargetProfile.IsLoaded -or $resolved.SourceNote -notmatch '^HKU' -or $resolved.SourceNote -match 'partielle') { throw 'Resolution des dossiers cible non certaine.' }
    foreach ($name in $ctx.Settings.Backup.IncludeUserFolders) {
        $f=$resolved.Folders.PSObject.Properties[$name].Value
        if (-not $f.Exists -or $f.IsOneDriveRedirected -or -not $f.RegistryConfirmed) { $reason="$name absent, non confirme ou redirige OneDrive : exclu."; $warnings += $reason; $excludedFolders += [pscustomobject]@{Name=$name;Reason=$reason}; continue }
        try {
            $path=Assert-ToolboxLocalPath -Path $f.Path -Directory
            $profile=(Assert-ToolboxLocalPath -Path $ctx.TargetProfile.ProfilePath -Directory).TrimEnd('\')
            if (-not $path.StartsWith($profile+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'Dossier hors profil local.' }
            foreach($old in $sources) {
                if ($path.TrimEnd('\').Equals($old.SourcePath.TrimEnd('\'),[StringComparison]::OrdinalIgnoreCase) -or $path.StartsWith($old.SourcePath.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase) -or $old.SourcePath.StartsWith($path.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'Chevauchement des dossiers sources.' }
            }
            $inventory=Get-BackupInventory -Path $path -ExcludeReparsePoints
            $files=@($inventory.Files)
            $size=0L; foreach($file in $files){$size += $file.Length}
            $sources += [pscustomobject]@{Name=$name;SourcePath=$path;LocalBytes=$size;FileCount=$files.Count;Exclusions=@($inventory.Exclusions)}
            $bytes += $size; $count += $files.Count
            foreach($x in $inventory.Exclusions) { $warnings += "${name} : point de reanalyse exclu individuellement : $($x.RelativePath)" }
        } catch { $reason="$name exclu : $($_.Exception.Message)"; $warnings += $reason; $excludedFolders += [pscustomobject]@{Name=$name;Reason=$reason} }
    }
    return [pscustomobject]@{Sources=$sources;TotalBytes=$bytes;TotalSizeLabel=(Format-ByteSize $bytes);TotalFiles=$count;Warnings=$warnings;ExcludedFolders=$excludedFolders;Partial=([bool]$warnings.Count)}
}
function Compare-BackupFileSets {
    param([AllowEmptyCollection()][object[]]$Expected,[AllowEmptyCollection()][object[]]$Actual)
    $map=@{}
    foreach ($f in $Expected) {
        if (-not $f.RelativePath -or $map.ContainsKey($f.RelativePath) -or $f.SHA256 -notmatch '^[A-Fa-f0-9]{64}$') { return $false }
        $map[$f.RelativePath]=$f
    }
    if ($map.Count -ne $Actual.Count) { return $false }
    foreach ($f in $Actual) {
        if (-not $map.ContainsKey($f.RelativePath)) { return $false }
        $old=$map[$f.RelativePath]
        if ($old.Length -ne $f.Length -or $old.SHA256 -ne $f.SHA256) { return $false }
        [void]$map.Remove($f.RelativePath)
    }
    return ($map.Count -eq 0)
}
function Invoke-BackupRobocopy {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$DestinationRoot,[switch]$DryRun,[switch]$IncludeOneDriveRedirected,[long]$RecipeMaxBytes=0,[int]$RecipeMaxFiles=0,[int]$RecipeTimeoutSeconds=7200)
    $plan=Get-BackupSourcePlan
    if (($RecipeMaxBytes -gt 0 -and $plan.TotalBytes -gt $RecipeMaxBytes) -or ($RecipeMaxFiles -gt 0 -and $plan.TotalFiles -gt $RecipeMaxFiles)) { throw "Limite du lot de recette depassee : $($plan.TotalFiles) fichiers, $($plan.TotalBytes) octets. Utiliser uniquement des donnees factices." }
    if ($DestinationRoot -match '^[A-Za-z]:\\$') { $DestinationRoot=Join-Path $DestinationRoot 'Toolbox_Backups' }
    if ($plan.Sources.Count -eq 0) { return (New-ToolboxResult -ToolName 'Backup.Robocopy' -Category 'Backup' -Status 'SKIPPED' -Summary 'Aucune source eligible.' -Warnings $plan.Warnings) }
    $check=Test-SafeTargetPath -RawPath $DestinationRoot -SourcePaths @($plan.Sources.SourcePath) -RejectSystemPaths -RequiredFreeBytes $plan.TotalBytes
    if (-not $check.IsSafe) { throw $check.Reason }
    $dest=Join-Path $check.NormalizedPath ('Backup_'+[guid]::NewGuid().ToString('N'))
    if ($DryRun) {
        foreach ($src in $plan.Sources) { [void]@(New-BackupCopyArguments -Source $src.SourcePath -Destination (Join-Path $dest $src.Name) -Exclusions @($src.Exclusions)) }
        return (New-ToolboxResult -ToolName 'Backup.Robocopy.DryRun' -Category 'Backup' -Status $(if($plan.Warnings.Count){'WARNING'}else{'OK'}) -FindingCode $(if($plan.Partial){'BACKUP_PARTIAL'}else{'OK'}) -Summary $(if($plan.Partial){'Plan partiel; aucun fichier cree.'}else{'Plan uniquement; aucun fichier cree.'}) -Details ([pscustomobject]@{Plan=$plan;Destination=$dest}) -Warnings $plan.Warnings)
    }
    $recipeSources=if($RecipeMaxBytes -gt 0){ @("Sources : "+($plan.Sources.Name -join ", ")+" | $($plan.TotalFiles) fichier(s) | $($plan.TotalSizeLabel).") }else{@()}
    if (-not (Confirm-SensitiveAction -Title 'Copier les fichiers locaux' -ScopeLabel $dest -Consequences (@('Fermer les applications; pas de snapshot ni de sauvegarde OneDrive/ACL/ADS.','Les exclusions du plan rendent la sauvegarde partielle.','Utiliser uniquement une destination de test privee et autorisee.')+@($recipeSources)) -RequireDoubleConfirm -ConfirmPhrase 'SAUVEGARDER')) {
        return (New-ToolboxResult -ToolName 'Backup.Robocopy' -Category 'Backup' -Status 'CANCELLED' -Summary 'Annule.')
    }
    $again=Test-SafeTargetPath -RawPath $dest -SourcePaths @($plan.Sources.SourcePath) -RejectSystemPaths -RequiredFreeBytes $plan.TotalBytes
    if (-not $again.IsSafe -or (Test-Path -LiteralPath $dest)) { throw 'Destination non sure ou deja presente.' }
    [void][IO.Directory]::CreateDirectory($dest)
    Assert-ToolboxLocalPath -Path $dest -Directory | Out-Null
    $ctx=Get-ToolboxContext; $folders=@(); $errors=@(); $actualBytes=0L; $actualCount=0
    foreach ($src in $plan.Sources) {
        try {
            $before=Get-BackupInventory -Path $src.SourcePath -Hash -ExcludeReparsePoints
            foreach($f in $before.Files){$actualBytes+=$f.Length;$actualCount++}
            if (($RecipeMaxBytes -gt 0 -and $actualBytes -gt $RecipeMaxBytes) -or ($RecipeMaxFiles -gt 0 -and $actualCount -gt $RecipeMaxFiles)) { throw 'Donnees sources modifiees : limites recette depassees.' }
            if (-not (Compare-BackupExclusions @($src.Exclusions) @($before.Exclusions))) { throw 'Exclusions modifiees depuis le plan; relancer la simulation.' }
            $sub=Join-Path $dest $src.Name
            Assert-ToolboxLocalPath -Path $sub -Directory -AllowMissing | Out-Null
            if (Test-Path -LiteralPath $sub) { throw 'Sous-dossier de copie deja present.' }
            $roboArgs=@(New-BackupCopyArguments -Source $src.SourcePath -Destination $sub -Exclusions @($before.Exclusions) -Retries $ctx.Settings.Backup.RobocopyRetries -WaitSeconds $ctx.Settings.Backup.RobocopyWaitSeconds)
            $res=Invoke-NativeCommand -FilePath 'robocopy.exe' -ArgumentVector $roboArgs -TimeoutSeconds $RecipeTimeoutSeconds
            if ($res.TimedOut -or $res.ExitCode -notin @(0,1)) { throw "Copie non validee : code $($res.ExitCode)." }
            $after=@(Get-BackupManifestFiles $sub -Hash)
            $current=Get-BackupInventory -Path $src.SourcePath -Hash -ExcludeReparsePoints
            if (-not (Compare-BackupFileSets @($before.Files) $after) -or -not (Compare-BackupFileSets @($before.Files) @($current.Files)) -or -not (Compare-BackupExclusions @($before.Exclusions) @($current.Exclusions))) { throw 'Verification SHA256 ou stabilite source en echec.' }
            $folders += [pscustomobject]@{Name=$src.Name;Files=$after;Exclusions=@($before.Exclusions)}
        } catch { $errors += "$($src.Name) : $($_.Exception.Message)"; break }
    }
    if ($errors.Count -gt 0) { return (New-ToolboxResult -ToolName 'Backup.Robocopy' -Category 'Backup' -Status 'ERROR' -Summary "Copie partielle non restaurable. Dossier conserve : $dest" -Errors $errors) }
    $manifest=[pscustomobject]@{Schema='2.1';Verified=$true;Partial=$plan.Partial;Folders=$folders;ExcludedFolders=@($plan.ExcludedFolders);Warnings=@($plan.Warnings)}
    $mp=Join-Path $dest 'backup_manifest.json'
    Write-ToolboxUtf8File -Path $mp -Content ($manifest | ConvertTo-Json -Depth 8)
    return (New-ToolboxResult -ToolName 'Backup.Robocopy' -Category 'Backup' -Status $(if($plan.Warnings.Count){'WARNING'}else{'OK'}) -FindingCode $(if($plan.Partial){'BACKUP_PARTIAL'}else{'OK'}) -Summary $(if($plan.Partial){'Sauvegarde PARTIELLE : fichiers copies et hashes verifies; exclusions dans le manifeste.'}else{'Fichiers copies et hashes verifies. Sauvegarde de fichiers, pas une image systeme.'}) -ReportPath $mp -Warnings $plan.Warnings)
}
function Invoke-BackupRestore {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$BackupFolder,[Parameter(Mandatory=$true)][string]$DestinationRoot,[switch]$DryRun,[long]$RecipeMaxBytes=0,[int]$RecipeMaxFiles=0,[int]$RecipeTimeoutSeconds=7200)
    if (-not (Assert-SplitContextAllowed -ActionLabel 'Restauration' -IsUserScopeWrite).Allowed) { throw 'Session standard du compte cible requise.' }
    if ($DestinationRoot -match '^[A-Za-z]:\\$') { $DestinationRoot=Join-Path $DestinationRoot 'Toolbox_Restores' }
    $src=Assert-ToolboxLocalPath -Path $BackupFolder -Directory
    $manifestPath = Join-Path $src 'backup_manifest.json'
    if (-not (Test-Path -LiteralPath $manifestPath -ErrorAction Stop)) { throw 'Manifeste absent. Choisir le dossier Backup_<GUID> contenant directement backup_manifest.json, et non le dossier parent Sauvegardes.' }
    $mp=Assert-ToolboxLocalPath -Path $manifestPath -File
    if ((Get-Item -LiteralPath $mp).Length -gt 100MB) { throw 'Manifeste trop volumineux.' }
    $m=Get-Content -LiteralPath $mp -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
    if ($m.Schema -ne '2.1' -or $m.Verified -isnot [bool] -or -not $m.Verified -or $m.Partial -isnot [bool] -or -not $m.Folders) { throw 'Manifeste v2.1 verifie requis.' }
    $restoreWarnings=@()
    if ($m.Partial) { $restoreWarnings+= 'Le manifeste decrit une sauvegarde partielle; les exclusions ne seront pas restaurees.' }
    $seen=@{}; $size=0L; $fileCount=0
    foreach ($folder in @($m.Folders)) {
        if ($folder.Name -notin @('Desktop','Documents','Pictures','Downloads','Music','Videos') -or $seen.ContainsKey($folder.Name)) { throw 'Nom de dossier manifeste invalide.' }
        $seen[$folder.Name]=$true
        $actual=@(Get-BackupManifestFiles (Join-Path $src $folder.Name) -Hash)
        if (-not (Compare-BackupFileSets @($folder.Files) $actual)) { throw 'Integrite de sauvegarde invalide.' }
        foreach($f in $actual){$size += $f.Length;$fileCount++}
        if (($RecipeMaxBytes -gt 0 -and $size -gt $RecipeMaxBytes) -or ($RecipeMaxFiles -gt 0 -and $fileCount -gt $RecipeMaxFiles)) { throw "Limite restauration recette depassee." }
    }
    $check=Test-SafeTargetPath -RawPath $DestinationRoot -SourcePaths @($src) -RejectSystemPaths -RequiredFreeBytes $size
    if (-not $check.IsSafe) { throw $check.Reason }
    $dest=Join-Path $check.NormalizedPath ('Restore_'+[guid]::NewGuid().ToString('N'))
    if ($DryRun) { return (New-ToolboxResult -ToolName 'Backup.Restore.DryRun' -Category 'Backup' -Status $(if($m.Partial){'WARNING'}else{'OK'}) -FindingCode $(if($m.Partial){'BACKUP_PARTIAL'}else{'OK'}) -Summary 'Integrite des fichiers du manifeste validee; aucune ecriture.' -Warnings $restoreWarnings -Details ([pscustomobject]@{Destination=$dest;Partial=$m.Partial})) }
    $recipeInfo=if($RecipeMaxBytes -gt 0){@("Source : $src | $fileCount fichier(s) | $(Format-ByteSize $size).")}else{@()}
    if (-not (Confirm-SensitiveAction -Title 'Restaurer dans un nouveau dossier' -ScopeLabel $dest -Consequences (@('Aucun ecrasement de fichiers existants.','Le manifeste n authentifie pas la provenance; utilisez uniquement vos sauvegardes.')+@($recipeInfo)) -RequireDoubleConfirm -ConfirmPhrase 'RESTAURER')) { return (New-ToolboxResult -ToolName 'Backup.Restore' -Category 'Backup' -Status 'CANCELLED' -Summary 'Annule.') }
    $again=Test-SafeTargetPath -RawPath $dest -SourcePaths @($src) -RejectSystemPaths -RequiredFreeBytes $size
    if (-not $again.IsSafe -or (Test-Path -LiteralPath $dest)) { throw 'Destination non sure.' }
    [void][IO.Directory]::CreateDirectory($dest)
    Assert-ToolboxLocalPath -Path $dest -Directory | Out-Null
    foreach($folder in @($m.Folders)) {
        $sub=Join-Path $dest $folder.Name
        $from=Join-Path $src $folder.Name
        Assert-ToolboxLocalPath -Path $sub -Directory -AllowMissing | Out-Null
        if(Test-Path -LiteralPath $sub){throw 'Sous-dossier de restauration deja present.'}
        $current=@(Get-BackupManifestFiles $from -Hash)
        if (-not (Compare-BackupFileSets @($folder.Files) $current)) { throw 'Sauvegarde modifiee.' }
        $res=Invoke-NativeCommand -FilePath 'robocopy.exe' -ArgumentVector @($from,$sub,'/E','/COPY:DAT','/XJ','/SL','/XA:OE','/XC','/XN','/XO','/R:1','/W:1','/NP','/NFL','/NDL') -TimeoutSeconds $RecipeTimeoutSeconds
        if ($res.TimedOut -or $res.ExitCode -notin @(0,1) -or -not (Compare-BackupFileSets @($folder.Files) @(Get-BackupManifestFiles $sub -Hash))) { throw "Restauration partielle conservee dans $dest." }
    }
    return (New-ToolboxResult -ToolName 'Backup.Restore' -Category 'Backup' -Status $(if($m.Partial){'WARNING'}else{'OK'}) -FindingCode $(if($m.Partial){'BACKUP_PARTIAL'}else{'OK'}) -Summary 'Restauration verifiee dans dossier distinct.' -Warnings $restoreWarnings -ReportPath $dest)
}

function Show-BackupMenu {
    [CmdletBinding()]
    param()

    while ($true) {
        Write-ToolboxHeader -SubTitle 'SAUVEGARDE & MIGRATION ROBOCOPY (Lot 4)'
        Write-Host '  1. Analyser le plan de sauvegarde du profil cible (taille & OneDrive)'
        Write-Host '  2. Simuler le plan (aucune ecriture)'
        Write-Host '  3. Executer la sauvegarde Robocopy (sans /MIR destructif)'
        Write-Host '  4. Verifier le manifeste et simuler une restauration'
        Write-Host '  5. Restaurer dans un dossier neuf (double confirm.)'
        Write-Host '  0. Retour au menu principal'
        Write-Host ''

        $choice = Read-MenuChoice -ValidChoices @('0','1','2','3','4','5') -Prompt 'Votre choix'
        if ($choice -eq '0') { return }

        $result = $null
        switch ($choice) {
            '1' { $result = Invoke-ToolboxAction -ToolName 'Backup.Plan' -Category 'Backup' -ScriptBlock {
                $plan = Get-BackupSourcePlan
                return (New-ToolboxResult -ToolName 'Backup.Plan' -Category 'Backup' -Status $(if ($plan.Warnings.Count -gt 0) { 'WARNING' } else { 'OK' }) -FindingCode $(if($plan.Partial){'BACKUP_PARTIAL'}else{'OK'}) -Summary "$($plan.Sources.Count) dossier(s) eligible(s) | Taille locale estimee : $($plan.TotalSizeLabel) | Partiel : $($plan.Partial)" -Details $plan -Warnings $plan.Warnings)
            } }
            '2' {
                $dest = Read-Host 'Dossier racine de destination (ex. D:\Sauvegardes)'
                $result = Invoke-ToolboxAction -ToolName 'Backup.Robocopy.DryRun' -Category 'Backup' -ScriptBlock { Invoke-BackupRobocopy -DestinationRoot $dest -DryRun }
            }
            '3' {
                $dest = Read-Host 'Dossier racine de destination (ex. D:\Sauvegardes)'
                $result = Invoke-ToolboxAction -ToolName 'Backup.Robocopy' -Category 'Backup' -ScriptBlock { Invoke-BackupRobocopy -DestinationRoot $dest }
            }
            '4' {
                $src = Read-Host 'Dossier Backup_<GUID> contenant directement backup_manifest.json (pas le dossier parent)'
                $dest = Read-Host 'Dossier de destination de restauration'
                $result = Invoke-ToolboxAction -ToolName 'Backup.Restore.DryRun' -Category 'Backup' -ScriptBlock { Invoke-BackupRestore -BackupFolder $src -DestinationRoot $dest -DryRun }
            }
            '5' {
                $src = Read-Host 'Dossier Backup_<GUID> contenant directement backup_manifest.json (pas le dossier parent)'
                $dest = Read-Host 'Dossier de destination de restauration'
                $result = Invoke-ToolboxAction -ToolName 'Backup.Restore' -Category 'Backup' -ScriptBlock { Invoke-BackupRestore -BackupFolder $src -DestinationRoot $dest }
            }
        }

        if ($null -ne $result -and $null -ne $result.Details) {
            Write-Host ''
            Show-ToolboxDetails -Details $result.Details
        }
        Wait-ToolboxPause -Message 'Appuyez sur Entree pour revenir au menu Sauvegarde...'
    }
}
