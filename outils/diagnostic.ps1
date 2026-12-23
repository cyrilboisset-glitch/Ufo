# Télécharge Godot si besoin, puis mesure les quatre niveaux de qualité.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$racine = Split-Path -Parent $PSScriptRoot
$dossier = Join-Path $racine 'godot'
$exe = Join-Path $dossier 'Godot_v4.8-stable_win64_console.exe'
$somme = '77434f7784af1cdec189904028a8ba1fe491c101d95eed480f9fe09d960eb33c06bd1115b03f5ad70a644315973b869296eb1cc9b8be45940b0acce4a0dd9b7a'

if (-not (Test-Path $exe)) {
    Write-Host 'Téléchargement de Godot 4.8 (environ 70 Mo)...'
    New-Item -ItemType Directory -Force $dossier | Out-Null
    $zip = Join-Path $dossier 'godot.zip'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest 'https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_win64.exe.zip' -OutFile $zip
    if ((Get-FileHash $zip -Algorithm SHA512).Hash -ne $somme) {
        Remove-Item $zip
        throw 'Le fichier téléchargé ne correspond pas à la version officielle.'
    }
    Expand-Archive $zip $dossier -Force
    Remove-Item $zip
}

$disque = 'inconnu'
try {
    $lettre = (Get-Item $racine).PSDrive.Name
    $numero = (Get-Partition -DriveLetter $lettre).DiskNumber
    $type = (Get-PhysicalDisk | Where-Object DeviceId -eq $numero).MediaType
    if ($type) { $disque = "$type" }
} catch { }

$sortie = Join-Path $racine 'resultats'
if (Test-Path $sortie) { Remove-Item (Join-Path $sortie '*') -Force }
$options = @('++', '--diagnostic', "--disque=$disque")

Write-Host 'Mesure Ultra, Élevé, Moyen (ne touche à rien)...'
& $exe --path $racine --resolution 1920x1080 --fullscreen @options
Write-Host 'Mesure Bas (mode Compatibilité)...'
& $exe --path $racine --rendering-method gl_compatibility --resolution 1920x1080 --fullscreen @options

$rapport = Join-Path $sortie 'diagnostic.md'
if (Test-Path $rapport) {
    Write-Host ''
    Get-Content $rapport -Encoding UTF8
    Invoke-Item $sortie
} else {
    Write-Host 'Aucun rapport produit : copie le texte de cette fenêtre et envoie-le-moi.'
}
