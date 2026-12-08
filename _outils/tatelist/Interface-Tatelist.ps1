# Interface graphique pour la liste des jeux verticaux du thème
# Télécharge les dernières sources depuis GitHub puis lance Generer-Tatelist.ps1
#
# Sources en ligne :
#   - arcaderoms.xml de Batocera (dépôt batocera-linux/batocera-emulationstation)
#   - liste officielle MAME (fichier lx.zip de la dernière version mamedev/mame)
# Les fichiers téléchargés sont gardés dans le dossier sources à côté du script.
#
# Usage:
#   .\Interface-Tatelist.ps1                    # Ouvre la fenêtre
#   .\Interface-Tatelist.ps1 -Commande maj      # Met à jour les sources sans fenêtre
#   .\Interface-Tatelist.ps1 -Commande test     # Mise à jour + génération en mode test

#Requires -Version 5.1

param(
    [ValidateSet("", "maj", "test")]
    [string]$Commande = ""
)

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

# GitHub refuse les anciennes versions de TLS
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12

$scriptPath = $PSScriptRoot
if ([string]::IsNullOrEmpty($scriptPath)) {
    $scriptPath = Split-Path -Parent $MyInvocation.MyCommand.Path
}
$themePath = (Resolve-Path (Join-Path $scriptPath "..\..")).Path
$genScript = Join-Path $scriptPath "Generer-Tatelist.ps1"
$sourcesDir = Join-Path $scriptPath "sources"
$batoFile = Join-Path $sourcesDir "arcaderoms_batocera.xml"
$batoInfo = Join-Path $sourcesDir "arcaderoms_batocera_info.txt"
$mameFile = Join-Path $sourcesDir "mame_verticaux.txt"
$localFile = Join-Path $themePath "..\..\..\resources\arcaderoms.xml"
$tateDir = Join-Path $themePath "_gamemedia\_tatelist"

$batoUrl = "https://raw.githubusercontent.com/batocera-linux/batocera-emulationstation/master/resources/arcaderoms.xml"
$batoApi = "https://api.github.com/repos/batocera-linux/batocera-emulationstation/commits?path=resources/arcaderoms.xml&per_page=1"
$mameApi = "https://api.github.com/repos/mamedev/mame/releases/latest"

$script:logBox = $null
$script:statusLabel = $null

# ---------------------------------------------------------------- utilitaires

function Write-Log {
    param([string]$Message)
    if ($script:logBox) {
        $script:logBox.AppendText($Message + "`r`n")
        [System.Windows.Forms.Application]::DoEvents()
    } else {
        Write-Host $Message
    }
}

function Set-Status {
    param([string]$Message)
    if ($script:statusLabel) {
        $script:statusLabel.Text = $Message
        [System.Windows.Forms.Application]::DoEvents()
    }
}

function New-WebClient {
    $wc = New-Object System.Net.WebClient
    $wc.Headers.Add("User-Agent", "One4All4One-tatelist")
    $wc.Encoding = [System.Text.Encoding]::UTF8
    return $wc
}

function Get-Json {
    param([string]$Url)
    return ((New-WebClient).DownloadString($Url) | ConvertFrom-Json)
}

function Get-VertCount {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return -1 }
    try {
        [xml]$xml = [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $Path).Path)
        return $xml.SelectNodes("//rom[@vert='true']").Count
    } catch { return -1 }
}

# Première ligne de commentaire d'un fichier liste (version, date)
function Get-ListHeader {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return "" }
    $first = [System.IO.File]::ReadLines($Path) | Select-Object -First 1
    return ($first -replace '^#\s*', '')
}

function Get-ListCount {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return -1 }
    return @([System.IO.File]::ReadAllLines($Path) | Where-Object { $_ -ne "" -and -not $_.StartsWith("#") }).Count
}

# ---------------------------------------------------------------- mises à jour

function Update-Batocera {
    Write-Log "--- arcaderoms.xml Batocera ---"
    if (-not (Test-Path -LiteralPath $sourcesDir)) { New-Item -ItemType Directory -Path $sourcesDir | Out-Null }
    $dateCommit = ""
    try {
        $commit = @(Get-Json $batoApi)[0]
        $dateCommit = ([datetime]$commit.commit.committer.date).ToString("yyyy-MM-dd")
        Write-Log "Derniere modification sur GitHub : $dateCommit"
    } catch {
        Write-Log "Date de modification indisponible (limite GitHub ?), on continue."
    }
    $tmp = "$batoFile.tmp"
    try {
        (New-WebClient).DownloadFile($batoUrl, $tmp)
    } catch {
        Write-Log "ERREUR telechargement : $($_.Exception.Message)"
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp }
        return $false
    }
    # On ne remplace l'ancien fichier que si le nouveau est un XML valide
    $nb = Get-VertCount $tmp
    if ($nb -le 0) {
        Write-Log "ERREUR : fichier recu invalide, ancien fichier conserve."
        Remove-Item -LiteralPath $tmp
        return $false
    }
    Move-Item -LiteralPath $tmp -Destination $batoFile -Force
    [System.IO.File]::WriteAllText($batoInfo, "GitHub $dateCommit - telecharge le $(Get-Date -Format 'yyyy-MM-dd')")
    Write-Log "OK : $nb jeux verticaux"
    return $true
}

function Update-Mame {
    Write-Log "--- Liste officielle MAME ---"
    if (-not (Test-Path -LiteralPath $sourcesDir)) { New-Item -ItemType Directory -Path $sourcesDir | Out-Null }
    try {
        $release = Get-Json $mameApi
    } catch {
        Write-Log "ERREUR : impossible de lire la derniere version MAME : $($_.Exception.Message)"
        return $false
    }
    $tag = $release.tag_name
    $asset = $release.assets | Where-Object { $_.name -like "*lx.zip" } | Select-Object -First 1
    if (-not $asset) {
        Write-Log "ERREUR : pas de fichier lx.zip dans la version $tag"
        return $false
    }
    Write-Log "Derniere version : $($release.name)"
    if ((Get-ListHeader $mameFile) -like "$tag *") {
        Write-Log "Deja a jour ($(Get-ListCount $mameFile) jeux verticaux)."
        return $true
    }
    $zip = Join-Path $sourcesDir "telechargement_mame_lx.zip"
    Write-Log "Telechargement de $($asset.name) ($([math]::Round($asset.size / 1MB)) Mo)..."
    Set-Status "Telechargement MAME en cours..."
    try {
        (New-WebClient).DownloadFile($asset.browser_download_url, $zip)
    } catch {
        Write-Log "ERREUR telechargement : $($_.Exception.Message)"
        if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip }
        return $false
    }

    # Lecture en flux du XML dans le zip : il fait plusieurs centaines de Mo une fois décompressé
    Write-Log "Analyse de la liste MAME..."
    Set-Status "Analyse de la liste MAME..."
    $noms = New-Object System.Collections.Generic.List[string]
    $archive = [System.IO.Compression.ZipFile]::OpenRead($zip)
    try {
        $entry = $archive.Entries | Where-Object { $_.Name -like "*.xml" } | Select-Object -First 1
        $settings = New-Object System.Xml.XmlReaderSettings
        $settings.DtdProcessing = [System.Xml.DtdProcessing]::Ignore
        $reader = [System.Xml.XmlReader]::Create($entry.Open(), $settings)
        $n = 0
        while ($reader.ReadToFollowing("machine")) {
            $n++
            if ($n % 2000 -eq 0) { Set-Status "Analyse de la liste MAME... $n machines" }
            $machine = $reader.GetAttribute("name")
            # Ignore les machines mécaniques, les BIOS, les périphériques et les non jouables
            if ($reader.GetAttribute("ismechanical") -eq "yes" -or $reader.GetAttribute("isdevice") -eq "yes" -or
                $reader.GetAttribute("isbios") -eq "yes" -or $reader.GetAttribute("runnable") -eq "no") { continue }
            # Seul le premier écran de la machine compte
            $sub = $reader.ReadSubtree()
            if ($sub.ReadToFollowing("display")) {
                $rotate = $sub.GetAttribute("rotate")
                if ($rotate -eq "90" -or $rotate -eq "270") { $noms.Add($machine) }
            }
            $sub.Close()
        }
        $reader.Close()
    } finally {
        $archive.Dispose()
    }
    # Le zip est un fichier temporaire de l'outil, il n'est plus utile
    Remove-Item -LiteralPath $zip

    if ($noms.Count -eq 0) {
        Write-Log "ERREUR : aucun jeu vertical trouve, ancienne liste conservee."
        return $false
    }
    $lignes = @("# $tag - $($release.name) - telecharge le $(Get-Date -Format 'yyyy-MM-dd')")
    $lignes += "# Machines MAME dont le premier ecran est tourne a 90 ou 270 degres"
    $lignes += ($noms | Sort-Object)
    [System.IO.File]::WriteAllLines($mameFile, $lignes)
    Write-Log "OK : $($noms.Count) jeux verticaux (sur $n machines)"
    return $true
}

# ---------------------------------------------------------------- génération

function Invoke-Generation {
    param([bool]$UseBato, [bool]$UseLocal, [bool]$UseMame, [bool]$Test)
    $arcade = @()
    if ($UseBato) {
        if (Test-Path -LiteralPath $batoFile) { $arcade += $batoFile }
        else { Write-Log "arcaderoms.xml Batocera absent : cliquez d'abord sur Mettre a jour les sources." }
    }
    if ($UseLocal) {
        if (Test-Path -LiteralPath $localFile) { $arcade += (Resolve-Path -LiteralPath $localFile).Path }
        else { Write-Log "arcaderoms.xml RetroBat introuvable : $localFile" }
    }
    if ($arcade.Count -eq 0) {
        Write-Log "ERREUR : aucune source arcaderoms.xml disponible."
        return
    }
    $params = @{ ArcadeRoms = $arcade }
    if ($UseMame) {
        if (Test-Path -LiteralPath $mameFile) { $params.MameListe = $mameFile }
        else { Write-Log "Liste MAME absente : cliquez d'abord sur Mettre a jour les sources." }
    }
    if ($Test) { $params.WhatIf = $true }
    Write-Log ""
    Write-Log "=== Generation $(if ($Test) { '(TEST)' } else { '(CREATION)' }) ==="
    & $genScript @params 6>&1 | ForEach-Object { Write-Log $_.ToString() }
}

# ---------------------------------------------------------------- ligne de commande

if ($Commande -ne "") {
    [void](Update-Batocera)
    [void](Update-Mame)
    if ($Commande -eq "test") { Invoke-Generation $true $false $true $true }
    exit 0
}

# ---------------------------------------------------------------- fenêtre

$form = New-Object System.Windows.Forms.Form
$form.Text = "Jeux verticaux - tatelist"
$form.Size = New-Object System.Drawing.Size(780, 680)
$form.MinimumSize = New-Object System.Drawing.Size(780, 520)
$form.StartPosition = "CenterScreen"
$form.Font = New-Object System.Drawing.Font("Segoe UI", 9)

$grp = New-Object System.Windows.Forms.GroupBox
$grp.Text = "Sources a utiliser"
$grp.Location = New-Object System.Drawing.Point(12, 10)
$grp.Size = New-Object System.Drawing.Size(740, 150)
$grp.Anchor = "Top,Left,Right"
$form.Controls.Add($grp)

function New-SourceLine {
    param([int]$Y, [string]$Texte, [bool]$Coche)
    $chk = New-Object System.Windows.Forms.CheckBox
    $chk.Text = $Texte
    $chk.Checked = $Coche
    $chk.Location = New-Object System.Drawing.Point(12, $Y)
    $chk.Size = New-Object System.Drawing.Size(330, 22)
    $grp.Controls.Add($chk)
    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Location = New-Object System.Drawing.Point(345, ($Y + 3))
    $lbl.Size = New-Object System.Drawing.Size(385, 20)
    $lbl.Anchor = "Top,Left,Right"
    $lbl.ForeColor = [System.Drawing.Color]::DimGray
    $grp.Controls.Add($lbl)
    return @($chk, $lbl)
}

$chkBato, $lblBato = New-SourceLine 24 "arcaderoms.xml de Batocera (GitHub)" $true
$chkMame, $lblMame = New-SourceLine 52 "Liste officielle MAME (GitHub, ~20 Mo)" $false
$chkLocal, $lblLocal = New-SourceLine 80 "arcaderoms.xml de ce RetroBat (hors ligne)" $false

$lblManuel = New-Object System.Windows.Forms.Label
$lblManuel.Location = New-Object System.Drawing.Point(12, 112)
$lblManuel.Size = New-Object System.Drawing.Size(715, 30)
$lblManuel.Anchor = "Top,Left,Right"
$lblManuel.ForeColor = [System.Drawing.Color]::DimGray
$grp.Controls.Add($lblManuel)

function Update-SourceLabels {
    if (Test-Path -LiteralPath $batoFile) {
        $info = if (Test-Path -LiteralPath $batoInfo) { [System.IO.File]::ReadAllText($batoInfo) } else { "" }
        $lblBato.Text = "$(Get-VertCount $batoFile) jeux - $info"
    } else { $lblBato.Text = "pas encore telecharge" }
    if (Test-Path -LiteralPath $mameFile) {
        $lblMame.Text = "$(Get-ListCount $mameFile) jeux - $(Get-ListHeader $mameFile)"
    } else { $lblMame.Text = "pas encore telecharge" }
    $nbLocal = Get-VertCount $localFile
    $lblLocal.Text = if ($nbLocal -ge 0) { "$nbLocal jeux" } else { "introuvable" }
    $nbTate = if (Test-Path -LiteralPath $tateDir) { @(Get-ChildItem -LiteralPath $tateDir -Filter "*.txt" -File).Count } else { 0 }
    $lblManuel.Text = "Toujours utilises : jeux_verticaux_manuels.txt et jeux_verticaux_exclus.txt.   Fichiers actuels dans _tatelist : $nbTate"
}

function New-Button {
    param([string]$Texte, [int]$X, [int]$Y, [int]$W)
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $Texte
    $b.Location = New-Object System.Drawing.Point($X, $Y)
    $b.Size = New-Object System.Drawing.Size($W, 30)
    $form.Controls.Add($b)
    return $b
}

$btnMaj = New-Button "1. Mettre a jour les sources" 12 170 240
$btnTest = New-Button "2. Tester (rien n'est cree)" 262 170 240
$btnCreer = New-Button "3. Creer les fichiers manquants" 512 170 240

$btnManuel = New-Button "Liste manuelle" 12 208 140
$btnExclus = New-Button "Exclusions" 158 208 140
$btnRapport = New-Button "Rapport" 304 208 140
$btnDossier = New-Button "Ouvrir _tatelist" 450 208 140

$script:logBox = New-Object System.Windows.Forms.TextBox
$script:logBox.Multiline = $true
$script:logBox.ReadOnly = $true
$script:logBox.ScrollBars = "Vertical"
$script:logBox.Font = New-Object System.Drawing.Font("Consolas", 9)
$script:logBox.BackColor = [System.Drawing.Color]::White
$script:logBox.Location = New-Object System.Drawing.Point(12, 248)
$script:logBox.Size = New-Object System.Drawing.Size(740, 360)
$script:logBox.Anchor = "Top,Bottom,Left,Right"
$form.Controls.Add($script:logBox)

$script:statusLabel = New-Object System.Windows.Forms.Label
$script:statusLabel.Location = New-Object System.Drawing.Point(12, 614)
$script:statusLabel.Size = New-Object System.Drawing.Size(740, 20)
$script:statusLabel.Anchor = "Bottom,Left,Right"
$script:statusLabel.Text = "Pret"
$form.Controls.Add($script:statusLabel)

$actionButtons = @($btnMaj, $btnTest, $btnCreer)
function Invoke-Busy {
    param([scriptblock]$Action)
    foreach ($b in $actionButtons) { $b.Enabled = $false }
    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    try { & $Action }
    catch { Write-Log "ERREUR : $($_.Exception.Message)" }
    finally {
        foreach ($b in $actionButtons) { $b.Enabled = $true }
        $form.Cursor = [System.Windows.Forms.Cursors]::Default
        Update-SourceLabels
        Set-Status "Pret"
    }
}

$btnMaj.Add_Click({
    Invoke-Busy {
        Set-Status "Mise a jour des sources..."
        if ($chkBato.Checked) { [void](Update-Batocera) }
        if ($chkMame.Checked) { [void](Update-Mame) }
        if (-not $chkBato.Checked -and -not $chkMame.Checked) { Write-Log "Cochez une source GitHub a mettre a jour." }
    }
})

$btnTest.Add_Click({
    Invoke-Busy {
        Set-Status "Generation (test)..."
        Invoke-Generation $chkBato.Checked $chkLocal.Checked $chkMame.Checked $true
    }
})

$btnCreer.Add_Click({
    $rep = [System.Windows.Forms.MessageBox]::Show(
        "Creer les fichiers manquants dans _tatelist ?`r`nAucun fichier ne sera supprime.",
        "Confirmation", "YesNo", "Question")
    if ($rep -ne "Yes") { return }
    Invoke-Busy {
        Set-Status "Generation..."
        Invoke-Generation $chkBato.Checked $chkLocal.Checked $chkMame.Checked $false
    }
})

function Open-Path {
    param([string]$Path)
    if (Test-Path -LiteralPath $Path) { Start-Process -FilePath $Path }
    else { Write-Log "Introuvable : $Path" }
}
$btnManuel.Add_Click({ Open-Path (Join-Path $scriptPath "jeux_verticaux_manuels.txt") })
$btnExclus.Add_Click({ Open-Path (Join-Path $scriptPath "jeux_verticaux_exclus.txt") })
$btnRapport.Add_Click({ Open-Path (Join-Path $scriptPath "rapport_tatelist.txt") })
$btnDossier.Add_Click({ Open-Path $tateDir })

Update-SourceLabels
Write-Log "Theme : $themePath"
Write-Log "1. Mettre a jour les sources  ->  2. Tester  ->  lire le resultat  ->  3. Creer"
[void]$form.ShowDialog()
