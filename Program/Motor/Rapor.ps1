# =====================================================================================
#  HTML rapor
# =====================================================================================
function ConvertTo-Html2([string]$Metin) { [System.Net.WebUtility]::HtmlEncode($Metin) }

function Write-BakimRaporu {
    param($Sonuc)
    $ad = "Rapor_$(Get-Date -Format 'yyyy-MM-dd_HH-mm-ss')"
    $yol = Join-Path (Get-RaporKlasoru) "$ad.html"
    # Aynı saniyede ikinci rapor öncekinin üzerine yazmasın
    for ($n = 2; [IO.File]::Exists($yol); $n++) { $yol = Join-Path (Get-RaporKlasoru) "$ad-$n.html" }
    $renk   = @{ OK = '#16a34a'; UYARI = '#d97706'; HATA = '#dc2626'; NOT = '#7c3aed' }
    $etiket = @{ OK = 'Tamam'; UYARI = 'Uyarı'; HATA = 'Hata'; NOT = 'Bilgi' }

    if ($Sonuc.Hata)      { $genel = "<span style='color:#dc2626'>Dikkat gerektiren $($Sonuc.Hata) sorun var</span>" }
    elseif ($Sonuc.Uyari) { $genel = "<span style='color:#d97706'>Bakım sırasında $($Sonuc.Uyari) uyarı var</span>" }
    else                  { $genel = "<span style='color:#16a34a'>Seçilen bakım adımlarında sorun bildirilmedi</span>" }

    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append(@"
<!DOCTYPE html><html lang="tr"><head><meta charset="utf-8"><meta http-equiv="X-UA-Compatible" content="IE=edge"><title>Bakım Raporu - $(ConvertTo-Html2 $env:COMPUTERNAME)</title>
<style>
body{font-family:'Segoe UI',sans-serif;background:#f3f4f6;color:#111827;margin:0;padding:32px}
.kutu{max-width:980px;margin:0 auto 18px;background:#fff;border-radius:12px;padding:22px 28px;border:1px solid #e5e7eb}
h1{margin:0 0 4px;font-size:24px}h2{font-size:17px;margin:0 0 12px}.alt{color:#6b7280}
table{border-collapse:collapse;width:100%}td,th{text-align:left;padding:8px 10px;border-bottom:1px solid #f1f5f9;font-size:14px;vertical-align:top}
th{color:#6b7280;font-weight:600}.rozet{display:inline-block;min-width:54px;text-align:center;color:#fff;border-radius:6px;padding:2px 6px;font-size:12px}
code{background:#f1f5f9;padding:2px 6px;border-radius:4px;font-size:13px}
</style></head><body>
<div class="kutu"><h1>Uptoday Bakım Raporu</h1>
<div class="alt">$(ConvertTo-Html2 $env:COMPUTERNAME) &middot; $(Get-Date -Format 'dd.MM.yyyy HH:mm') &middot; süre: $($Sonuc.Sure)</div>
<h2 style="margin-top:14px">$genel</h2></div>
"@)
    $oneriler = @(
        if ($Sonuc.YenidenBaslat) { 'Çalışmanızı kaydedip bilgisayarı yeniden başlatın.' }
        foreach ($adim in $Sonuc.AdimSonuclari) {
            switch ($adim.Durum) {
                'Hata bildirildi' { "$($adim.Ad) adımındaki hatayı inceleyin. Nedeni giderdikten sonra bu adımı yeniden çalıştırın." }
                'Ertelendi' { "$($adim.Ad) — $($adim.Neden)" }
                'Uyarıyla tamamlandı' { "$($adim.Ad) için aşağıdaki uyarıları inceleyin." }
                'Tarama tamamlanamadı' { "$($adim.Ad) taraması tamamlanamadı; güncellemeler kontrol edilmedi. Bakımı daha sonra yeniden çalıştırın veya Ayarlar > Windows Update'ten denetleyin." }
            }
        }
        if ($Sonuc.IstegeBagliSurucu) { "İsteğe bağlı $($Sonuc.IstegeBagliSurucu) sürücü güncellemesini Uygulamalar > Sürücüler sekmesinden inceleyebilirsiniz." }
        if ($Sonuc.Bekleyen.Count) { 'Uygulamalar ekranında bekleyen güncellemeleri inceleyip kurmak istediklerinizi seçin.' }
        if ($Sonuc.Atlananlar.Count) { 'Atlananlar listesinde her öğenin nedenini kontrol edin.' }
    )
    [void]$sb.Append("<div class='kutu'><h2>Sırada ne var?</h2>")
    if ($oneriler.Count) {
        [void]$sb.Append('<ol>')
        foreach ($oneri in $oneriler) { [void]$sb.Append("<li>$(ConvertTo-Html2 $oneri)</li>") }
        [void]$sb.Append('</ol>')
    } else { [void]$sb.Append('<p>Seçilen adımlar için ek işlem gerekmiyor.</p>') }
    [void]$sb.Append('</div>')
    if ($Sonuc.AdimSonuclari) {
        [void]$sb.Append("<div class='kutu'><h2>Bakım adımları</h2><table><tr><th>Adım</th><th>Durum</th><th>Açıklama</th></tr>")
        foreach ($adim in $Sonuc.AdimSonuclari) {
            [void]$sb.Append("<tr><td>$(ConvertTo-Html2 $adim.Ad)</td><td>$(ConvertTo-Html2 $adim.Durum)</td><td>$(ConvertTo-Html2 $adim.Neden)</td></tr>")
        }
        [void]$sb.Append('</table></div>')
    }
    [void]$sb.Append("<div class='kutu'><h2>İşlem ayrıntıları</h2><table>")
    foreach ($s in $Sonuc.Ozet) {
        [void]$sb.Append("<tr><td style='width:72px'><span class='rozet' style='background:$($renk[$s.Tur])'>$($etiket[$s.Tur])</span></td><td>$(ConvertTo-Html2 $s.Metin)</td></tr>")
    }
    [void]$sb.Append('</table></div>')

    if ($Sonuc.Atlananlar.Count) {
        [void]$sb.Append("<div class='kutu'><h2>Atlananlar</h2><table><tr><th>Öğe</th><th>Neden</th></tr>")
        foreach ($oge in $Sonuc.Atlananlar) {
            [void]$sb.Append("<tr><td>$(ConvertTo-Html2 $oge.Oge)</td><td>$(ConvertTo-Html2 $oge.Neden)</td></tr>")
        }
        [void]$sb.Append('</table></div>')
    }

    if ($Sonuc.Bekleyen.Count) {
        [void]$sb.Append("<div class='kutu'><h2>Güncellemesi olan uygulamalar (otomatik güncellenmedi)</h2><p class='alt'>Uptoday &gt; Uygulamalar sayfasından seçip güncelleyebilirsiniz.</p>")
        [void]$sb.Append('<table><tr><th>Uygulama</th><th>Kurulu</th><th>Yeni</th><th>Id</th></tr>')
        foreach ($p in ($Sonuc.Bekleyen | Sort-Object Ad)) {
            [void]$sb.Append("<tr><td>$(ConvertTo-Html2 $p.Ad)</td><td>$(ConvertTo-Html2 $p.Kurulu)</td><td><b>$(ConvertTo-Html2 $p.Yeni)</b></td><td><code>$(ConvertTo-Html2 $p.Id)</code></td></tr>")
        }
        [void]$sb.Append('</table></div>')
    }
    if ($script:BaslangicProgramlari.Count) {
        [void]$sb.Append("<div class='kutu'><h2>Açılışta çalışan programlar ($($script:BaslangicProgramlari.Count))</h2><table>")
        foreach ($p in $script:BaslangicProgramlari) {
            [void]$sb.Append("<tr><td>$(ConvertTo-Html2 $p.Ad)</td><td class='alt' style='font-size:12px'>$(ConvertTo-Html2 $p.Komut)</td></tr>")
        }
        [void]$sb.Append('</table></div>')
    }
    [void]$sb.Append("<div class='kutu alt' style='font-size:12px'>Uptoday $script:Surum</div></body></html>")
    [System.IO.File]::WriteAllText($yol, $sb.ToString(), (New-Object System.Text.UTF8Encoding $true))
    return $yol
}

# Durum kaydı ve arayüz yalnızca Raporlar klasörünün doğrudan içindeki HTML raporlarını açabilir.
function Resolve-RaporYolu([string]$Yol) {
    if (-not $script:Veri -or $Yol -notmatch '^[A-Za-z]:[\\/]') { return }
    try {
        $raporKoku = [IO.Path]::GetFullPath((Get-RaporKlasoru))
        $tamYol = [IO.Path]::GetFullPath($Yol)
        if ([IO.Path]::GetDirectoryName($tamYol) -ine $raporKoku -or
            [IO.Path]::GetFileName($tamYol) -notmatch '^(Rapor|Pil)_.*[.]html$') { return }   # Pil_: sağlık denetiminin pil raporu

        $veri = Get-Item -LiteralPath $script:Veri -Force -ErrorAction Stop
        $raporlar = Get-Item -LiteralPath $raporKoku -Force -ErrorAction Stop
        $dosya = Get-Item -LiteralPath $tamYol -Force -ErrorAction Stop
        if ($veri.PSIsContainer -and $raporlar.PSIsContainer -and -not $dosya.PSIsContainer -and
            $dosya.FullName -ieq $tamYol -and
            -not (($veri.Attributes -bor $raporlar.Attributes -bor $dosya.Attributes) -band [IO.FileAttributes]::ReparsePoint)) {
            return $dosya.FullName
        }
    } catch { return }
}

function Get-RaporListesi {
    @(Get-ChildItem -LiteralPath (Get-RaporKlasoru) -Filter '*.html' -File -ErrorAction SilentlyContinue |
      Where-Object { $_.Name -match '^(Rapor|Pil)_.*[.]html$' } |
      Where-Object { -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) } |
      Sort-Object LastWriteTime -Descending | ForEach-Object {
        [pscustomobject]@{ Tarih = $_.LastWriteTime.ToString('dd.MM.yyyy HH:mm'); Zaman = $_.LastWriteTime; Dosya = $_.Name; Yol = $_.FullName; BoyutKB = [math]::Round($_.Length / 1KB) }
    })
}
