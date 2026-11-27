# Buduje OTCv8Launcher.exe kompilatorem csc.exe z .NET Framework 4.x
# (jest w kazdym Windows - nic nie trzeba instalowac).
#
#   .\build-launcher.ps1              # buduje do launcher\bin\
#   .\build-launcher.ps1 -Deploy      # dodatkowo kopiuje exe + ini do katalogu klienta

param(
    [switch]$Deploy,
    [string]$Icon = ""
)

$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$clientRoot = Split-Path -Parent $here
$bin = Join-Path $here 'bin'
$themeDir = Join-Path $here 'Theme'

# Samodzielna paczka zrodlowa zawiera oba pliki C# i wszystkie grafiki Flash.
$sources = @((Join-Path $here 'Launcher.cs'), (Join-Path $here 'FlashTheme.cs'))
foreach ($source in $sources) {
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { throw "Brak zrodla: $source" }
}
foreach ($name in @('background', 'panel', 'header', 'button', 'arrow', 'frame', 'title', 'launcher-icon')) {
    $asset = Join-Path $themeDir ($name + '.png')
    if (-not (Test-Path -LiteralPath $asset -PathType Leaf)) { throw "Brak grafiki Flash: $asset" }
}

# --- kompilator ---
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) {
    $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe'
}
if (-not (Test-Path $csc)) {
    throw "Nie znaleziono csc.exe (.NET Framework 4.x). Zainstaluj .NET Framework 4.8."
}

if (-not (Test-Path $bin)) { New-Item -ItemType Directory -Path $bin | Out-Null }

# --- ikona: PNG -> ICO (ICO z osadzonym PNG, dziala od Visty) ---
function New-IcoFromPng {
    param([string]$PngPath, [string]$IcoPath)

    $png = [System.IO.File]::ReadAllBytes($PngPath)
    if ($png.Length -lt 24 -or $png[1] -ne 0x50 -or $png[2] -ne 0x4E -or $png[3] -ne 0x47) {
        throw "To nie jest plik PNG: $PngPath"
    }
    # IHDR: szerokosc na offsecie 16, wysokosc na 20 (big endian)
    $w = ($png[16] -shl 24) -bor ($png[17] -shl 16) -bor ($png[18] -shl 8) -bor $png[19]
    $h = ($png[20] -shl 24) -bor ($png[21] -shl 16) -bor ($png[22] -shl 8) -bor $png[23]

    $fs = [System.IO.File]::Create($IcoPath)
    $bw = New-Object System.IO.BinaryWriter($fs)
    try {
        $bw.Write([UInt16]0)      # reserved
        $bw.Write([UInt16]1)      # typ: ikona
        $bw.Write([UInt16]1)      # liczba obrazkow
        $bw.Write([byte]$(if ($w -ge 256) { 0 } else { $w }))
        $bw.Write([byte]$(if ($h -ge 256) { 0 } else { $h }))
        $bw.Write([byte]0)        # paleta
        $bw.Write([byte]0)        # reserved
        $bw.Write([UInt16]1)      # plaszczyzny
        $bw.Write([UInt16]32)     # bity/piksel
        $bw.Write([UInt32]$png.Length)
        $bw.Write([UInt32]22)     # offset danych
        $bw.Write($png)
    } finally {
        $bw.Dispose()
        $fs.Dispose()
    }
}

$icoPath = Join-Path $bin 'launcher.ico'
if ($Icon -ne '') {
    if (-not (Test-Path -LiteralPath $Icon -PathType Leaf)) { throw "Brak pliku ikony: $Icon" }
    if ([IO.Path]::GetExtension($Icon).ToLower() -eq '.ico') {
        Copy-Item $Icon $icoPath -Force
    } else {
        New-IcoFromPng -PngPath $Icon -IcoPath $icoPath
    }
} else {
    $srcPng = Join-Path $clientRoot 'data\images\clienticon.png'
    if (-not (Test-Path -LiteralPath $srcPng -PathType Leaf)) {
        $srcPng = Join-Path $themeDir 'launcher-icon.png'
    }
    New-IcoFromPng -PngPath $srcPng -IcoPath $icoPath
}

# --- manifest aplikacji (DPI + brak proszenia o admina) ---
$manifestPath = Join-Path $here 'app.manifest'
if (-not (Test-Path $manifestPath)) { throw "Brak pliku app.manifest w $here" }

# --- kompilacja ---
$out = Join-Path $bin 'OTCv8Launcher.exe'

$cscArgs = @(
    '/nologo'
    '/target:winexe'
    '/platform:anycpu'
    '/optimize+'
    '/langversion:5'
    "/out:$out"
    "/win32manifest:$manifestPath"
    '/reference:System.dll'
    '/reference:System.Core.dll'
    '/reference:System.Drawing.dll'
    '/reference:System.Windows.Forms.dll'
)
$cscArgs += "/win32icon:$icoPath"
# Zasoby sa wewnatrz exe: skorka dziala przed pobraniem plikow gry.
foreach ($asset in (Get-ChildItem -LiteralPath $themeDir -Filter '*.png' | Sort-Object Name)) {
    $cscArgs += ('/resource:{0},OtcLauncher.Flash.{1}' -f $asset.FullName, $asset.Name)
}
$cscArgs += $sources

Write-Host "Kompilacja: $out" -ForegroundColor Cyan
& $csc @cscArgs
if ($LASTEXITCODE -ne 0) { throw "Kompilacja nie powiodla sie (kod $LASTEXITCODE)." }

# ini obok exe (jesli nie ma)
$iniSrc = Join-Path $here 'launcher.ini'
$iniDst = Join-Path $bin 'launcher.ini'
if ((Test-Path $iniSrc) -and -not (Test-Path $iniDst)) { Copy-Item $iniSrc $iniDst }

$size = [math]::Round((Get-Item $out).Length / 1KB, 1)
Write-Host "Gotowe: $out ($size KB)" -ForegroundColor Green

if ($Deploy) {
    Copy-Item $out (Join-Path $clientRoot 'OTCv8Launcher.exe') -Force
    if (-not (Test-Path (Join-Path $clientRoot 'launcher.ini'))) {
        Copy-Item $iniSrc (Join-Path $clientRoot 'launcher.ini') -Force
    }
    Write-Host "Skopiowano do katalogu klienta: $clientRoot" -ForegroundColor Green
}
