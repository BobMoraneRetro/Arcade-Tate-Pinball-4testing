# Script PowerShell pour régénérer la liste des jeux verticaux du thème
# Crée un fichier .txt vide par jeu vertical dans _gamemedia\_tatelist
# Le thème teste exists("${themePath}/_gamemedia/_tatelist/" + stem({game:rom}) + ".txt")
#
# Sources fusionnées :
#   1. resources\arcaderoms.xml de RetroBat (entrées vert="true")
#   2. jeux_verticaux_manuels.txt (un nom de rom par ligne, # = commentaire)
#   3. optionnel : un fichier mame -listxml (machines avec rotate="90" ou "270")
#   4. optionnel : une liste de noms déjà extraite de MAME (produite par l'interface)
# Les noms présents dans jeux_verticaux_exclus.txt ne sont jamais créés.
#
# Le script ne supprime rien : les .txt en trop sont seulement listés dans le rapport.
#
# Usage:
#   .\Generer-Tatelist.ps1                                  # Mode normal
#   .\Generer-Tatelist.ps1 -WhatIf                          # Mode test (aucun fichier créé)
#   .\Generer-Tatelist.ps1 -ArcadeRoms "a.xml","b.xml"      # Un ou plusieurs arcaderoms.xml
#   .\Generer-Tatelist.ps1 -MameListXml "...\mame.xml"      # Ajoute la source MAME
#   .\Generer-Tatelist.ps1 -MameListe "...\mame_verticaux.txt"
#
# Pour produire le fichier MAME : mame.exe -listxml > mame.xml

#Requires -Version 5.1

param(
    [string[]]$ArcadeRoms = @(),
    [string]$MameListXml = "",
    [string]$MameListe = "",
    [switch]$WhatIf = $false
)

# Répertoire du script, puis racine du thème (deux niveaux au-dessus)
$scriptPath = $PSScriptRoot
if ([string]::IsNullOrEmpty($scriptPath)) {
    $scriptPath = Split-Path -Parent $MyInvocation.MyCommand.Path
}
$themePath = (Resolve-Path (Join-Path $scriptPath "..\..")).Path
$tateDir = Join-Path $themePath "_gamemedia\_tatelist"
$manuelFile = Join-Path $scriptPath "jeux_verticaux_manuels.txt"
$exclusFile = Join-Path $scriptPath "jeux_verticaux_exclus.txt"
$rapportFile = Join-Path $scriptPath "rapport_tatelist.txt"

Write-Host "Theme : $themePath" -ForegroundColor Gray
if ($WhatIf) { Write-Host "MODE TEST : aucun fichier ne sera cree" -ForegroundColor Yellow }

# arcaderoms.xml : themes\<theme> -> ..\..\resources (dossier emulationstation)
if ($ArcadeRoms.Count -eq 0) {
    $ArcadeRoms = @(Join-Path $themePath "..\..\..\resources\arcaderoms.xml")
}
$resolus = @()
foreach ($chemin in $ArcadeRoms) {
    if (-not (Test-Path -LiteralPath $chemin)) {
        Write-Host "ERREUR: arcaderoms.xml introuvable : $chemin" -ForegroundColor Red
        Write-Host "Indiquez-le avec -ArcadeRoms `"chemin\arcaderoms.xml`"" -ForegroundColor Red
        exit 1
    }
    $resolus += (Resolve-Path -LiteralPath $chemin).Path
}
$ArcadeRoms = $resolus

# Lit un fichier liste (un nom par ligne, lignes vides et # ignorées)
function Read-NameList {
    param([string]$Path)
    $names = @()
    if (Test-Path -LiteralPath $Path) {
        foreach ($line in [System.IO.File]::ReadAllLines($Path)) {
            $name = ($line -replace '#.*$', '').Trim()
            if ($name -ne "") { $names += $name }
        }
    }
    return $names
}

# Ensemble insensible à la casse : nom de rom -> source
$verticaux = New-Object 'System.Collections.Generic.Dictionary[string,string]' ([System.StringComparer]::OrdinalIgnoreCase)

# Source 1 : arcaderoms.xml
$nbArcade = 0
foreach ($chemin in $ArcadeRoms) {
    [xml]$xml = [System.IO.File]::ReadAllText($chemin)
    foreach ($rom in $xml.SelectNodes("//rom[@vert='true']")) {
        $id = $rom.GetAttribute("id").Trim()
        if ($id -ne "" -and -not $verticaux.ContainsKey($id)) {
            $verticaux[$id] = "arcaderoms"
            $nbArcade++
        }
    }
}
Write-Host "arcaderoms.xml : $nbArcade jeux verticaux" -ForegroundColor Cyan

# Source 2 (optionnelle) : mame -listxml, lu en flux car le fichier est très gros
$nbMame = 0
if (-not [string]::IsNullOrEmpty($MameListXml)) {
    if (-not (Test-Path -LiteralPath $MameListXml)) {
        Write-Host "ERREUR: fichier MAME introuvable : $MameListXml" -ForegroundColor Red
        exit 1
    }
    $settings = New-Object System.Xml.XmlReaderSettings
    $settings.DtdProcessing = [System.Xml.DtdProcessing]::Ignore
    $reader = [System.Xml.XmlReader]::Create((Resolve-Path -LiteralPath $MameListXml).Path, $settings)
    while ($reader.ReadToFollowing("machine")) {
        $machine = $reader.GetAttribute("name")
        # Ignore les machines mécaniques, les BIOS, les périphériques et les non jouables
        if ($reader.GetAttribute("ismechanical") -eq "yes" -or $reader.GetAttribute("isdevice") -eq "yes" -or
            $reader.GetAttribute("isbios") -eq "yes" -or $reader.GetAttribute("runnable") -eq "no") { continue }
        # Seul le premier écran de la machine compte
        $sub = $reader.ReadSubtree()
        if ($sub.ReadToFollowing("display")) {
            $rotate = $sub.GetAttribute("rotate")
            if (($rotate -eq "90" -or $rotate -eq "270") -and -not $verticaux.ContainsKey($machine)) {
                $verticaux[$machine] = "mame"
                $nbMame++
            }
        }
        $sub.Close()
    }
    $reader.Close()
    Write-Host "MAME listxml : $nbMame jeux verticaux en plus" -ForegroundColor Cyan
}
if (-not [string]::IsNullOrEmpty($MameListe)) {
    if (-not (Test-Path -LiteralPath $MameListe)) {
        Write-Host "ERREUR: liste MAME introuvable : $MameListe" -ForegroundColor Red
        exit 1
    }
    $avant = $nbMame
    foreach ($name in (Read-NameList $MameListe)) {
        if (-not $verticaux.ContainsKey($name)) {
            $verticaux[$name] = "mame"
            $nbMame++
        }
    }
    Write-Host "Liste MAME : $($nbMame - $avant) jeux verticaux en plus" -ForegroundColor Cyan
}

# Source 3 : liste manuelle
$nbManuel = 0
foreach ($name in (Read-NameList $manuelFile)) {
    if (-not $verticaux.ContainsKey($name)) {
        $verticaux[$name] = "manuel"
        $nbManuel++
    }
}
Write-Host "Liste manuelle : $nbManuel jeux en plus" -ForegroundColor Cyan

# Exclusions
$exclus = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
foreach ($name in (Read-NameList $exclusFile)) { [void]$exclus.Add($name) }

# Fichiers déjà présents
if (-not (Test-Path -LiteralPath $tateDir)) {
    if (-not $WhatIf) { New-Item -ItemType Directory -Path $tateDir | Out-Null }
}
$existants = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
if (Test-Path -LiteralPath $tateDir) {
    foreach ($f in Get-ChildItem -LiteralPath $tateDir -Filter "*.txt" -File) {
        [void]$existants.Add([System.IO.Path]::GetFileNameWithoutExtension($f.Name))
    }
}

# Création des fichiers manquants
$crees = @()
foreach ($name in ($verticaux.Keys | Sort-Object)) {
    if ($exclus.Contains($name) -or $existants.Contains($name)) { continue }
    if ($name.IndexOfAny([System.IO.Path]::GetInvalidFileNameChars()) -ge 0) { continue }
    if (-not $WhatIf) {
        [System.IO.File]::WriteAllText((Join-Path $tateDir "$name.txt"), "")
    }
    $crees += "$name ($($verticaux[$name]))"
}

# Fichiers en trop : présents mais absents des sources, ou exclus (jamais supprimés)
$enTrop = @()
$exclusPresents = @()
foreach ($name in ($existants | Sort-Object)) {
    if ($exclus.Contains($name)) { $exclusPresents += $name }
    elseif (-not $verticaux.ContainsKey($name)) { $enTrop += $name }
}

# Rapport
$lignes = @()
$lignes += "Rapport tatelist - $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
if ($WhatIf) { $lignes += "MODE TEST : aucun fichier cree" }
foreach ($chemin in $ArcadeRoms) { $lignes += "arcaderoms.xml : $chemin" }
if ($MameListXml) { $lignes += "MAME listxml : $MameListXml" }
if ($MameListe) { $lignes += "Liste MAME : $MameListe" }
$lignes += ""
$lignes += "Jeux verticaux connus : $($verticaux.Count) (arcaderoms $nbArcade, mame $nbMame, manuel $nbManuel)"
$lignes += "Fichiers deja presents : $($existants.Count)"
$lignes += "Fichiers crees : $($crees.Count)"
$lignes += "Fichiers en trop (a verifier, non supprimes) : $($enTrop.Count)"
$lignes += "Fichiers exclus encore presents (a supprimer a la main) : $($exclusPresents.Count)"
$lignes += ""
$lignes += "=== Crees ==="
$lignes += $crees
$lignes += ""
$lignes += "=== En trop ==="
$lignes += $enTrop
$lignes += ""
$lignes += "=== Exclus encore presents ==="
$lignes += $exclusPresents
[System.IO.File]::WriteAllLines($rapportFile, $lignes)

Write-Host ""
Write-Host "Fichiers crees : $($crees.Count)" -ForegroundColor Green
Write-Host "Fichiers en trop (non supprimes) : $($enTrop.Count)" -ForegroundColor Yellow
Write-Host "Exclus encore presents : $($exclusPresents.Count)" -ForegroundColor Yellow
Write-Host "Rapport : $rapportFile" -ForegroundColor Gray
exit 0
