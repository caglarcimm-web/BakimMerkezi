#Requires -Version 5.1
# BakimMerkezi.exe ve simgesini üretir. Windows'ta hazır gelen .NET Framework derleyicisini kullanır; indirme gerekmez.
#   powershell -ExecutionPolicy Bypass -File Kaynak\Derle.ps1
$ErrorActionPreference = 'Stop'
$kaynak = $PSScriptRoot
$kok    = Split-Path $kaynak
$simge  = Join-Path $kok 'Program\BakimMerkezi.ico'

# --- Simge: mavi kare üzerinde beyaz anahtar (Segoe MDL2 "Repair" glifi), PNG içeren çok boyutlu ICO
Add-Type -AssemblyName System.Drawing
$boyutlar = 16, 24, 32, 48, 64, 256
$pngler = foreach ($b in $boyutlar) {
    $bmp = New-Object System.Drawing.Bitmap $b, $b
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAliasGridFit'
    $r = [math]::Max(2, [int]($b * 0.18)); $d = 2 * $r; $s = $b - 1
    $yol = New-Object System.Drawing.Drawing2D.GraphicsPath
    $yol.AddArc(0, 0, $d, $d, 180, 90); $yol.AddArc($s - $d, 0, $d, $d, 270, 90)
    $yol.AddArc($s - $d, $s - $d, $d, $d, 0, 90); $yol.AddArc(0, $s - $d, $d, $d, 90, 90); $yol.CloseFigure()
    $g.FillPath((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(0, 103, 192))), $yol)
    $yazi = New-Object System.Drawing.Font 'Segoe MDL2 Assets', ([float]($b * 0.56)), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
    $bicim = New-Object System.Drawing.StringFormat; $bicim.Alignment = 'Center'; $bicim.LineAlignment = 'Center'
    $g.DrawString([string][char]0xE90F, $yazi, [System.Drawing.Brushes]::White, (New-Object System.Drawing.RectangleF 0, ([float]($b * 0.04)), $b, $b), $bicim)
    $g.Dispose()
    $ms = New-Object System.IO.MemoryStream
    $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    , $ms.ToArray()
}
$cikis = New-Object System.IO.MemoryStream
$w = New-Object System.IO.BinaryWriter $cikis
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$boyutlar.Count)
$konum = 6 + 16 * $boyutlar.Count
for ($i = 0; $i -lt $boyutlar.Count; $i++) {
    $b = $boyutlar[$i]; $kenar = if ($b -ge 256) { 0 } else { $b }
    $w.Write([byte]$kenar); $w.Write([byte]$kenar); $w.Write([byte]0); $w.Write([byte]0)
    $w.Write([uint16]1); $w.Write([uint16]32); $w.Write([uint32]$pngler[$i].Length); $w.Write([uint32]$konum)
    $konum += $pngler[$i].Length
}
foreach ($p in $pngler) { $w.Write($p) }
[System.IO.File]::WriteAllBytes($simge, $cikis.ToArray())
Write-Host "Simge: $simge"

# --- Başlatıcı exe
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
$exe = Join-Path $kok 'BakimMerkezi.exe'
& $csc /nologo /target:winexe /optimize+ /codepage:65001 "/out:$exe" "/win32icon:$simge" `
    "/win32manifest:$(Join-Path $kaynak 'BakimMerkezi.manifest')" /reference:System.Windows.Forms.dll (Join-Path $kaynak 'Baslatici.cs')
if ($LASTEXITCODE -ne 0) { throw "Derleme başarısız (kod $LASTEXITCODE)" }
Write-Host "Başlatıcı: $exe"
