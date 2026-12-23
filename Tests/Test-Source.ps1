#Requires -Version 5.1
[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$issues=@()
$psFiles=@(foreach($dir in @('Bridge','Engine','Tests')){
    Get-ChildItem -LiteralPath (Join-Path $root $dir) -Filter '*.ps1' -File -Recurse
})
foreach($f in $psFiles){
    $bytes=[IO.File]::ReadAllBytes($f.FullName)
    if($bytes.Length -lt 3 -or $bytes[0] -ne 239 -or $bytes[1] -ne 187 -or $bytes[2] -ne 191){$issues+="BOM absent : $($f.Name)"}
    $tokens=$null;$parseErrors=$null
    [void][System.Management.Automation.Language.Parser]::ParseFile($f.FullName,[ref]$tokens,[ref]$parseErrors)
    foreach($e in @($parseErrors)){if($null -ne $e){$issues+="$($f.Name):$($e.Extent.StartLineNumber) : $($e.Message)"}}
}
$integrity=Get-Content -LiteralPath (Join-Path $root 'Source\ToolboxTech\Integrity.cs') -Raw -Encoding UTF8
$items=[regex]::Matches($integrity,'\["([^"]+)"\]\s*=\s*"([A-F0-9]{64})"')
if($items.Count -ne 15){$issues+='Nombre empreintes inattendu.'}
foreach($i in $items){
    $file=Join-Path $root $i.Groups[1].Value
    if(-not (Test-Path -LiteralPath $file -PathType Leaf)){ $issues+="Fichier manquant : $file";continue}
    if((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -cne $i.Groups[2].Value){$issues+="Empreinte invalide : $file"}
}
$null=Get-Content -LiteralPath (Join-Path $root 'Engine\Config\Settings.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if($issues.Count){$issues|ForEach-Object{Write-Host "[FAIL] $_" -ForegroundColor Red};throw 'Controle statique echoue.'}
Write-Host "[PASS] $($psFiles.Count) scripts AST/BOM, 15 empreintes, JSON valide." -ForegroundColor Green
