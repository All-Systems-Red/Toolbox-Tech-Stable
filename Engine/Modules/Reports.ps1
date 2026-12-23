#Requires -Version 5.1
# Rapports minimaux : aucun inventaire detaille ajoute automatiquement.
function Get-ReportsSessionEntries {
    [CmdletBinding()]
    param()
    $ctx=Get-ToolboxContext
    if ($ctx.LoggingFailed) { throw 'Journal incomplet : export refuse.' }
    if (-not (Test-Path -LiteralPath $ctx.JsonLogPath)) { return }
    Assert-ToolboxLocalPath -Path $ctx.JsonLogPath -File | Out-Null
    if ((Get-Item -LiteralPath $ctx.JsonLogPath).Length -gt 20MB) { throw 'Journal >20 Mo; export refuse.' }
    foreach($line in Get-Content -LiteralPath $ctx.JsonLogPath -Encoding UTF8 -ErrorAction Stop) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        $r=$line | ConvertFrom-Json -ErrorAction Stop
        if ($r.SessionId -ne $ctx.SessionId -or $r.Status -notin @('OK','WARNING','ERROR','SKIPPED','CANCELLED') -or $r.ToolName -notmatch '^[A-Za-z0-9.]+$' -or $r.Category -notmatch '^[A-Za-z0-9.]+$' -or $r.TargetAlias -notmatch '^Cible-[0-9]+$' -or ($r.DurationMs -isnot [int] -and $r.DurationMs -isnot [long]) -or $r.DurationMs -lt 0 -or $r.Timestamp -notmatch '^\d{4}-\d{2}-\d{2}T[0-9:.+-]+$' -or $r.Summary -notmatch '^Alertes : [0-9]+; erreurs : [0-9]+$') { throw 'Entree JSONL invalide.' }
        $finding=Resolve-ToolboxFindingCode $r.Status $r.FindingCode
        if ($finding -cne $r.FindingCode) { throw 'Code de motif JSONL invalide.' }
        $description=(Get-ToolboxFindingCatalog)[$finding]
        [pscustomobject]@{FindingCode=$finding;Motif=$description[1];Timestamp=$r.Timestamp;Status=$r.Status;Category=$r.Category;ToolName=$r.ToolName;TargetAlias=$r.TargetAlias;DurationMs=$r.DurationMs;Summary=$r.Summary}
    }
}
function ConvertTo-HtmlEncodedText {
    param([AllowNull()][string]$Text)
    return [Net.WebUtility]::HtmlEncode($Text)
}
function Export-ReportsSessionHtml {
    [CmdletBinding()]
    param([switch]$Technician)
    $ctx=Get-ToolboxContext
    $entries=@(Get-ReportsSessionEntries)
    $prefix=if ($Technician) { 'Technicien_' } else { 'Intervention_' }
    $path=Join-Path $ctx.ReportsPath ($prefix+[guid]::NewGuid().ToString('N')+'.html')
    $sb=New-Object Text.StringBuilder
    $title=if ($Technician) { 'Synthèse technicien locale' } else { 'Rapport minimal de session' }
    [void]$sb.AppendLine('<!doctype html><html lang="fr"><head><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src ''none''; style-src ''unsafe-inline''"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Rapport Toolbox Tech</title><style>body{font:15px Segoe UI,sans-serif;color:#142332;max-width:1250px;margin:2rem auto;padding:1rem}table{border-collapse:collapse;width:100%}td,th{border-bottom:1px solid #ccd4dc;padding:9px;text-align:left;vertical-align:top}th{background:#e8eef4}h1{color:#203f62}tr:nth-child(even){background:#f6f8fa}.ok{color:#166534}.warning{color:#92400e}.error{color:#991b1b}.skipped,.cancelled{color:#475569}.counts{padding:1rem;background:#eef3f6;line-height:1.9}</style></head><body>')
    [void]$sb.AppendLine('<h1>Toolbox Tech v2.2 Portable Stable — '+(ConvertTo-HtmlEncodedText $title)+'</h1><p>Rapport pseudonymisé (non anonymisé), limité à la session. Pas de diagnostic brut, de chemin, d''adresse réseau ou de secret. Vérifier avant partage.</p>')
    $counts=@(foreach($status in @('OK','WARNING','ERROR','SKIPPED','CANCELLED')) {
        $n=@($entries | Where-Object { $_.Status -eq $status }).Count
        "$status : $n"
    })
    [void]$sb.AppendLine('<p class="counts">'+(ConvertTo-HtmlEncodedText ($counts -join ' | '))+'</p>')
    if ($Technician) { [void]$sb.AppendLine('<p>Les conseils sont génériques et ne constituent pas une réparation automatique. Les détails d''inventaire ne sont pas inclus.</p>') }
    [void]$sb.AppendLine('<table><thead><tr><th>Date</th><th>Cible</th><th>Outil</th><th>Statut</th><th>Motif</th><th>Alertes</th><th>Durée (ms)</th>')
    if ($Technician) { [void]$sb.AppendLine('<th>Suite conseillée</th>') }
    [void]$sb.AppendLine('</tr></thead><tbody>')
    foreach($r in $entries) {
        $vals=@($r.Timestamp,$r.TargetAlias,$r.ToolName,$r.Status,$r.Motif,$r.Summary,$r.DurationMs)
        if ($Technician) { $vals+= (Get-ToolboxFindingCatalog)[$r.FindingCode][2] }
        $cells=@($vals | ForEach-Object {'<td>'+(ConvertTo-HtmlEncodedText ([string]$_))+'</td>'})
        $css=$r.Status.ToLowerInvariant()
        [void]$sb.AppendLine('<tr class="'+$css+'">'+($cells -join '')+'</tr>')
    }
    [void]$sb.AppendLine('</tbody></table></body></html>')
    Write-ToolboxUtf8File -Path $path -Content $sb.ToString()
    $tool=if ($Technician) { 'Reports.ExportTechnician' } else { 'Reports.ExportHtml' }
    return (New-ToolboxResult -ToolName $tool -Category 'Reports' -Status 'OK' -Summary "$($entries.Count) entree(s) de session exportees." -ReportPath $path)
}
function Export-ReportsSessionMarkdown {
    [CmdletBinding()]
    param()
    $ctx=Get-ToolboxContext
    $entries=@(Get-ReportsSessionEntries)
    $path=Join-Path $ctx.ReportsPath ('Intervention_'+[guid]::NewGuid().ToString('N')+'.md')
    $lines=@('# Rapport minimal Toolbox Tech v2.2 Portable Stable','','Rapport pseudonymisé, non anonymisé. Vérifier avant partage.','','| Date | Cible | Outil | Statut | Motif | Alertes | Durée (ms) |','|---|---|---|---|---|---|---|')
    foreach($r in $entries){$lines += "| $($r.Timestamp) | $($r.TargetAlias) | $($r.ToolName) | $($r.Status) | $($r.Motif) | $($r.Summary) | $($r.DurationMs) |"}
    Write-ToolboxUtf8File -Path $path -Content ($lines -join [Environment]::NewLine)
    return (New-ToolboxResult -ToolName 'Reports.ExportMarkdown' -Category 'Reports' -Status 'OK' -Summary "$($entries.Count) entree(s) exportees." -ReportPath $path)
}
function Export-ReportsDiagnosticBundleZip {
    [CmdletBinding()]
    param()
    $ctx=Get-ToolboxContext
    if (-not (Confirm-SensitiveAction -Title 'Creer ZIP minimal de session' -ScopeLabel $ctx.ReportsPath -Consequences @('ZIP non chiffre; verifier avant partage.','Aucun inventaire, log natif, autre session, pilote ou fichier utilisateur inclus.'))) { return (New-ToolboxResult -ToolName 'Reports.ExportBundleZip' -Category 'Reports' -Status 'CANCELLED' -Summary 'Annule.') }
    $entries=@(Get-ReportsSessionEntries)
    $html=Export-ReportsSessionHtml
    $md=Export-ReportsSessionMarkdown
    $json=Join-Path $ctx.ReportsPath ('Session_'+[guid]::NewGuid().ToString('N')+'.json')
    Write-ToolboxUtf8File -Path $json -Content (ConvertTo-Json -InputObject $entries -Depth 4)
    $paths=@($html.ReportPath,$md.ReportPath,$json)
    $zip=Join-Path $ctx.ReportsPath ('DiagnosticBundle_'+[guid]::NewGuid().ToString('N')+'.zip')
    if (Test-Path -LiteralPath $zip) { throw 'ZIP deja existant.' }
    Compress-Archive -LiteralPath $paths -DestinationPath $zip -CompressionLevel Optimal -ErrorAction Stop
    Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop
    $z=[IO.Compression.ZipFile]::OpenRead($zip)
    try {
        if ($z.Entries.Count -ne $paths.Count) { throw 'ZIP incomplet.' }
        foreach($p in $paths) {
            $entry=$z.GetEntry([IO.Path]::GetFileName($p))
            if ($null -eq $entry -or $entry.Length -ne (Get-Item -LiteralPath $p).Length) { throw 'Entree ZIP invalide.' }
            $stream=$entry.Open()
            $sha=[Security.Cryptography.SHA256]::Create()
            try { $hash=([BitConverter]::ToString($sha.ComputeHash($stream))).Replace('-','') } finally { $stream.Dispose();$sha.Dispose() }
            if ($hash -ne (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash) { throw 'Verification ZIP SHA256 echouee.' }
        }
    } finally { $z.Dispose() }
    return (New-ToolboxResult -ToolName 'Reports.ExportBundleZip' -Category 'Reports' -Status 'OK' -Summary 'ZIP minimal verifie (3 fichiers). Non chiffre.' -ReportPath $zip)
}
function Invoke-ReportsRetentionCleanup {
    [CmdletBinding()]
    param()
    return (New-ToolboxResult -ToolName 'Reports.CleanupOld' -Category 'Reports' -Status 'SKIPPED' -Summary 'Suppression automatique retiree. Consulter et supprimer manuellement les anciens dossiers Session_ dans le stockage reserve, selon la politique du SI.')
}

function Invoke-ReportsQuickGlobalAudit {
    [CmdletBinding()]
    param()

    $results = @()
    $results += Invoke-ToolboxAction -ToolName 'Hardware.SystemInventory' -Category 'Hardware' -ScriptBlock { Get-HardwareSystemInventory }
    $results += Invoke-ToolboxAction -ToolName 'Hardware.StorageHealth'    -Category 'Hardware' -ScriptBlock { Get-HardwareStorageHealth }
    $results += Invoke-ToolboxAction -ToolName 'Diagnostic.RecentErrors'   -Category 'Diagnostic' -ScriptBlock { Get-DiagnosticRecentErrors }
    $results += Invoke-ToolboxAction -ToolName 'Diagnostic.CoreServices'   -Category 'Diagnostic' -ScriptBlock { Get-DiagnosticCoreServices }
    $results += Invoke-ToolboxAction -ToolName 'Diagnostic.PendingReboot'  -Category 'Diagnostic' -ScriptBlock { Get-DiagnosticPendingReboot }
    $results += Invoke-ToolboxAction -ToolName 'Network.Adapters'          -Category 'Network' -ScriptBlock { Get-NetworkAdapterOverview }
    # Aucun test Internet automatique.
    $results += Invoke-ToolboxAction -ToolName 'Users.KnownFoldersOneDrive' -Category 'Users' -ScriptBlock { Get-UsersKnownFoldersAndOneDrive }
    $results += Invoke-ToolboxAction -ToolName 'M365.OfficeInstall'        -Category 'Microsoft365' -ScriptBlock { Get-M365OfficeInstallInfo }

    $htmlRes = Export-ReportsSessionHtml
    $worstStatus = 'SKIPPED'
    $worstRank = 0
    foreach ($r in $results) {
        $rk = Get-ToolboxStatusRank -Status $r.Status
        if ($rk -gt $worstRank) {
            $worstRank = $rk
            $worstStatus = $r.Status
        }
    }

    if ($htmlRes.Status -ne 'OK') { $worstStatus='ERROR' }
    return (New-ToolboxResult -ToolName 'Reports.QuickGlobalAudit' -Category 'Reports' -Status $worstStatus -Summary "Audit rapide termine ($($results.Count) controles) | Statut global : $worstStatus." -ReportPath $htmlRes.ReportPath)
}


function Show-ReportsMenu {
    [CmdletBinding()]
    param()

    while ($true) {
        Write-ToolboxHeader -SubTitle 'RAPPORTS D''INTERVENTION & AUDIT (Lot 5)'
        Write-Host '  1. Lancer un audit global rapide + rapport HTML'
        Write-Host '  2. Generer le rapport HTML de la session courante'
        Write-Host '  3. Generer le rapport Markdown de la session courante'
        Write-Host '  4. Exporter le ZIP minimal de la session (HTML/MD/JSON)'
        Write-Host '  5. Afficher le chemin du dossier des rapports'
        Write-Host '  6. Consulter les instructions de conservation'
        Write-Host '  7. Générer la synthèse technicien locale (HTML + conseils)'
        Write-Host '  0. Retour au menu principal'
        Write-Host ''

        $choice = Read-MenuChoice -ValidChoices @('0','1','2','3','4','5','6','7') -Prompt 'Votre choix'
        if ($choice -eq '0') { return }

        switch ($choice) {
            '1' { [void](Invoke-ToolboxAction -ToolName 'Reports.QuickGlobalAudit' -Category 'Reports' -ScriptBlock { Invoke-ReportsQuickGlobalAudit }) }
            '2' { [void](Invoke-ToolboxAction -ToolName 'Reports.ExportHtml'       -Category 'Reports' -ScriptBlock { Export-ReportsSessionHtml }) }
            '3' { [void](Invoke-ToolboxAction -ToolName 'Reports.ExportMarkdown'   -Category 'Reports' -ScriptBlock { Export-ReportsSessionMarkdown }) }
            '4' { [void](Invoke-ToolboxAction -ToolName 'Reports.ExportBundleZip'  -Category 'Reports' -ScriptBlock { Export-ReportsDiagnosticBundleZip }) }
            '5' {
                $ctx = Get-ToolboxContext
                Write-Host $ctx.ReportsPath
            }
            '6' { [void](Invoke-ToolboxAction -ToolName 'Reports.CleanupOld'       -Category 'Reports' -ScriptBlock { Invoke-ReportsRetentionCleanup }) }
            '7' { [void](Invoke-ToolboxAction -ToolName 'Reports.ExportTechnician' -Category 'Reports' -ScriptBlock { Export-ReportsSessionHtml -Technician }) }
        }

        Wait-ToolboxPause -Message 'Appuyez sur Entree pour revenir au menu Rapports...'
    }
}
