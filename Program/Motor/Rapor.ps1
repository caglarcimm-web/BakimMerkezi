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
    $etiket = @{
        OK = Get-UptodayText 'Tamam' 'OK'
        UYARI = Get-UptodayText 'Uyarı' 'Warning'
        HATA = Get-UptodayText 'Hata' 'Error'
        NOT = Get-UptodayText 'Bilgi' 'Info'
    }
    $dil = Get-UptodayLanguage
    $ingilizceAdlar = @{
        'Geri yükleme noktası' = 'Restore point'
        'Sürücüler' = 'Drivers'
        'Uygulamalar' = 'Apps'
        'Sağlık kontrolü' = 'Health check'
        'Temizlik' = 'Cleanup'
    }
    $ingilizceDurumlar = @{
        'Hata bildirildi' = 'Error reported'
        'Ertelendi' = 'Deferred'
        'Uyarıyla tamamlandı' = 'Completed with warnings'
        'Tarama tamamlanamadı' = 'Scan incomplete'
        'Tamamlandı' = 'Completed'
        'Atlandı' = 'Skipped'
    }
    $sure = $Sonuc.Sure
    if ($dil -eq 'en' -and $sure -match '^(\d+) dk (\d+) sn$') { $sure = '{0}m {1}s' -f $Matches[1], $Matches[2] }
    $tarih = Get-Date -Format (Get-UptodayText 'dd.MM.yyyy HH:mm' 'yyyy-MM-dd HH:mm')

    if ($Sonuc.Hata) {
        $genelMetin = Get-UptodayText "Dikkat gerektiren $($Sonuc.Hata) sorun var" "Issues that need attention: $($Sonuc.Hata)"
        $genelRenk = '#dc2626'
    } elseif ($Sonuc.Uyari) {
        $genelMetin = Get-UptodayText "Bakım sırasında $($Sonuc.Uyari) uyarı var" "Maintenance warnings: $($Sonuc.Uyari)"
        $genelRenk = '#d97706'
    } else {
        $genelMetin = Get-UptodayText 'Seçilen bakım adımlarında sorun bildirilmedi' 'The selected maintenance steps reported no issues'
        $genelRenk = '#16a34a'
    }

    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append(@"
<!DOCTYPE html><html lang="$dil"><head><meta charset="utf-8"><meta http-equiv="X-UA-Compatible" content="IE=edge"><title>$(Get-UptodayText 'Bakım Raporu' 'Maintenance Report') - $(ConvertTo-Html2 $env:COMPUTERNAME)</title>
<style>
body{font-family:'Segoe UI',sans-serif;background:#f3f4f6;color:#111827;margin:0;padding:32px}
.kutu{max-width:980px;margin:0 auto 18px;background:#fff;border-radius:12px;padding:22px 28px;border:1px solid #e5e7eb}
h1{margin:0 0 4px;font-size:24px}h2{font-size:17px;margin:0 0 12px}.alt{color:#6b7280}
table{border-collapse:collapse;width:100%}td,th{text-align:left;padding:8px 10px;border-bottom:1px solid #f1f5f9;font-size:14px;vertical-align:top}
th{color:#6b7280;font-weight:600}.rozet{display:inline-block;min-width:54px;text-align:center;color:#fff;border-radius:6px;padding:2px 6px;font-size:12px}
code{background:#f1f5f9;padding:2px 6px;border-radius:4px;font-size:13px}
</style></head><body>
<div class="kutu"><h1>$(Get-UptodayText 'Uptoday Bakım Raporu' 'Uptoday Maintenance Report')</h1>
<div class="alt">$(ConvertTo-Html2 $env:COMPUTERNAME) &middot; $tarih &middot; $(Get-UptodayText 'süre' 'duration'): $(ConvertTo-Html2 $sure)</div>
<h2 style="margin-top:14px;color:$genelRenk">$(ConvertTo-Html2 $genelMetin)</h2></div>
"@)
    $oneriler = @(
        if ($Sonuc.YenidenBaslat) { Get-UptodayText 'Çalışmanızı kaydedip bilgisayarı yeniden başlatın.' 'Save your work and restart the PC.' }
        foreach ($adim in $Sonuc.AdimSonuclari) {
            $adimAdi = $adim.Ad
            if ($dil -eq 'en' -and $adimAdi -and $ingilizceAdlar.ContainsKey($adimAdi)) { $adimAdi = $ingilizceAdlar[$adimAdi] }
            switch ($adim.Durum) {
                'Hata bildirildi' { Get-UptodayText "$adimAdi adımındaki hatayı inceleyin. Nedeni giderdikten sonra bu adımı yeniden çalıştırın." "Review the error for $adimAdi and run the step again after fixing the cause." }
                'Ertelendi' { "$adimAdi — $($adim.Neden)" }
                'Uyarıyla tamamlandı' { Get-UptodayText "$adimAdi için aşağıdaki uyarıları inceleyin." "Review the warnings for $adimAdi below." }
                'Tarama tamamlanamadı' {
                    Get-UptodayText "$adimAdi taraması tamamlanamadı; güncellemeler kontrol edilmedi. Bakımı daha sonra yeniden çalıştırın veya Ayarlar > Windows Update'ten denetleyin." `
                        "The $adimAdi scan could not finish. Run maintenance again later or check for updates in Settings > Windows Update."
                }
            }
        }
        if ($Sonuc.IstegeBagliSurucu) {
            Get-UptodayText "İsteğe bağlı $($Sonuc.IstegeBagliSurucu) sürücü güncellemesini Uygulamalar > Sürücüler sekmesinden inceleyebilirsiniz." `
                "Optional driver updates: $($Sonuc.IstegeBagliSurucu). Review them in Apps > Drivers."
        }
        if ($Sonuc.Bekleyen.Count) {
            Get-UptodayText 'Uygulamalar ekranında bekleyen güncellemeleri inceleyip kurmak istediklerinizi seçin.' 'Review pending updates in Apps and select the ones to install.'
        }
        if ($Sonuc.Atlananlar.Count) { Get-UptodayText 'Atlananlar listesinde her öğenin nedenini kontrol edin.' 'Review the reason for each skipped item below.' }
    )
    [void]$sb.Append("<div class='kutu'><h2>$(Get-UptodayText 'Sırada ne var?' 'What to do next')</h2>")
    if ($oneriler.Count) {
        [void]$sb.Append('<ol>')
        foreach ($oneri in $oneriler) { [void]$sb.Append("<li>$(ConvertTo-Html2 $oneri)</li>") }
        [void]$sb.Append('</ol>')
    } else { [void]$sb.Append("<p>$(Get-UptodayText 'Seçilen adımlar için ek işlem gerekmiyor.' 'The selected steps require no further action.')</p>") }
    [void]$sb.Append('</div>')
    if ($Sonuc.AdimSonuclari) {
        [void]$sb.Append("<div class='kutu'><h2>$(Get-UptodayText 'Bakım adımları' 'Maintenance steps')</h2><table><tr><th>$(Get-UptodayText 'Adım' 'Step')</th><th>$(Get-UptodayText 'Durum' 'Status')</th><th>$(Get-UptodayText 'Açıklama' 'Details')</th></tr>")
        foreach ($adim in $Sonuc.AdimSonuclari) {
            $adimAdi = $adim.Ad
            $durum = $adim.Durum
            $neden = $adim.Neden
            if ($dil -eq 'en') {
                if ($adimAdi -and $ingilizceAdlar.ContainsKey($adimAdi)) { $adimAdi = $ingilizceAdlar[$adimAdi] }
                if ($durum -and $ingilizceDurumlar.ContainsKey($durum)) { $durum = $ingilizceDurumlar[$durum] }
                if ($neden -eq 'Bu bakım için seçilmedi.') { $neden = 'This step was not selected for maintenance.' }
            }
            [void]$sb.Append("<tr><td>$(ConvertTo-Html2 $adimAdi)</td><td>$(ConvertTo-Html2 $durum)</td><td>$(ConvertTo-Html2 $neden)</td></tr>")
        }
        [void]$sb.Append('</table></div>')
    }
    [void]$sb.Append("<div class='kutu'><h2>$(Get-UptodayText 'İşlem ayrıntıları' 'Operation details')</h2><table>")
    foreach ($s in $Sonuc.Ozet) {
        [void]$sb.Append("<tr><td style='width:72px'><span class='rozet' style='background:$($renk[$s.Tur])'>$($etiket[$s.Tur])</span></td><td>$(ConvertTo-Html2 $s.Metin)</td></tr>")
    }
    [void]$sb.Append('</table></div>')

    if ($Sonuc.Atlananlar.Count) {
        [void]$sb.Append("<div class='kutu'><h2>$(Get-UptodayText 'Atlananlar' 'Skipped items')</h2><table><tr><th>$(Get-UptodayText 'Öğe' 'Item')</th><th>$(Get-UptodayText 'Neden' 'Reason')</th></tr>")
        foreach ($oge in $Sonuc.Atlananlar) {
            [void]$sb.Append("<tr><td>$(ConvertTo-Html2 $oge.Oge)</td><td>$(ConvertTo-Html2 $oge.Neden)</td></tr>")
        }
        [void]$sb.Append('</table></div>')
    }

    if ($Sonuc.Bekleyen.Count) {
        [void]$sb.Append("<div class='kutu'><h2>$(Get-UptodayText 'Güncellemesi olan uygulamalar (otomatik güncellenmedi)' 'Apps with pending updates')</h2><p class='alt'>$(Get-UptodayText 'Uptoday &gt; Uygulamalar sayfasından seçip güncelleyebilirsiniz.' 'Select and update these apps in Uptoday &gt; Apps.')</p>")
        [void]$sb.Append("<table><tr><th>$(Get-UptodayText 'Uygulama' 'App')</th><th>$(Get-UptodayText 'Kurulu' 'Installed')</th><th>$(Get-UptodayText 'Yeni' 'New')</th><th>ID</th></tr>")
        foreach ($p in ($Sonuc.Bekleyen | Sort-Object Ad)) {
            [void]$sb.Append("<tr><td>$(ConvertTo-Html2 $p.Ad)</td><td>$(ConvertTo-Html2 $p.Kurulu)</td><td><b>$(ConvertTo-Html2 $p.Yeni)</b></td><td><code>$(ConvertTo-Html2 $p.Id)</code></td></tr>")
        }
        [void]$sb.Append('</table></div>')
    }
    if ($script:BaslangicProgramlari.Count) {
        [void]$sb.Append("<div class='kutu'><h2>$(Get-UptodayText 'Açılışta çalışan programlar' 'Startup apps') ($($script:BaslangicProgramlari.Count))</h2><table>")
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
