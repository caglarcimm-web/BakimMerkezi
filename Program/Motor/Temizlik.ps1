# --- Temizlik ----------------------------------------------------------------------------
function Add-AtlananKayit($Liste, [string]$Oge, [string]$Neden) {
    if ($Liste.Count -lt 50) { $Liste.Add([pscustomobject]@{ Oge=$Oge; Neden=$Neden }) }
    elseif ($Liste.Count -eq 50) { $Liste.Add([pscustomobject]@{ Oge='Diğer öğeler'; Neden='Listede ilk 50 ayrıntı gösteriliyor.' }) }
}

function Get-AtlamaNedeni([System.Management.Automation.ErrorRecord]$Hata, [string]$Varsayilan) {
    $kod = $Hata.Exception.HResult -band 0xFFFF
    if ($kod -in 32,33) { return 'Dosya başka bir işlem tarafından kullanılıyor.' }
    switch ($Hata.CategoryInfo.Category) {
        'PermissionDenied' { return 'Erişim izni yok.' }
        'ObjectNotFound' { return 'Öğe artık bulunamıyor.' }
        'ResourceBusy' { return 'Öğe kullanımda.' }
    }
    return $Varsayilan
}

function Invoke-Temizlik {
    param([int]$RaporSaklamaGun = 60, [switch]$GeriDonusumBosalt)
    Yaz 'ADIM' 'Geçici dosya temizliği'
    $surucu = $env:SystemDrive.TrimEnd(':')
    $once = (Get-PSDrive $surucu).Free

    $klasorler = @((Join-Path $env:LOCALAPPDATA 'Temp'), "$env:SystemRoot\Temp")
    # Kurulum yarıdayken indirilen güncelleme dosyalarına dokunma
    if (Test-YenidenBaslatmaBekliyor) { Bilgi 'Windows güncellemesi yeniden başlatma beklediği için güncelleme indirmeleri temizlenmedi.' }
    else { Bilgi 'Windows Update indirme önbelleği Windows tarafından yönetilir; elle silinmedi.' }
    $atlanan = 0
    $atlananlar = New-Object 'System.Collections.Generic.List[object]'
    Initialize-GuvenliSilme
    foreach ($k in $klasorler) {
        if (-not $k) { continue }
        try {
            $kok = Get-Item -LiteralPath $k -Force -ErrorAction Stop
            if (-not $kok.PSIsContainer -or ($kok.Attributes -band [IO.FileAttributes]::ReparsePoint)) { continue }
            foreach ($dosya in @(Get-ChildItem -LiteralPath $kok.FullName -File -Force -ErrorAction Stop)) {
                if ($dosya.LastWriteTime -ge (Get-Date).AddDays(-2) -or ($dosya.Attributes -band [IO.FileAttributes]::ReparsePoint)) { continue }
                # Tarama ile silme arasında dosya bağlantıya çevrilirse veya değişirse silinmez
                try {
                    if (-not [Uptoday.SafeTempFile]::Remove($dosya.FullName, $dosya.Length, $dosya.LastWriteTimeUtc.Ticks, $dosya.CreationTimeUtc.Ticks)) {
                        $atlanan++; Add-AtlananKayit $atlananlar $dosya.FullName 'Dosya kullanımda, korumalı veya incelemeden sonra değişti.'
                    }
                } catch { $atlanan++; Add-AtlananKayit $atlananlar $dosya.FullName (Get-AtlamaNedeni $_ 'Dosya silinemedi.') }
            }
        } catch { $atlanan++; Add-AtlananKayit $atlananlar $k (Get-AtlamaNedeni $_ 'Klasör okunamadı.') }
    }
    if ($GeriDonusumBosalt) {
        try { Clear-RecycleBin -Force -ErrorAction Stop; Bilgi 'Geri dönüşüm kutusu boşaltıldı.' } catch { Uyari "Geri dönüşüm kutusu boşaltılamadı: $($_.Exception.Message)" }
    }

    $engel = Get-BakimAdimiEngeli 'BilesenTemizligi' (Get-BakimDurumu)
    if ($engel) { Uyari "Bileşen deposu temizliği ertelendi: $engel" } else {
    Bilgi 'Windows bileşen deposu temizleniyor (eski güncelleme kalıntıları)...'
    Bilgi 'Bileşen deposu temizlik öncesi analiz ediliyor...'
    $analiz = Invoke-Harici "$env:SystemRoot\System32\dism.exe" @('/Online', '/Cleanup-Image', '/AnalyzeComponentStore')
    if ($analiz -ne 0) { Uyari "Bileşen deposu analizi tamamlanamadı (kod $analiz)." }
    $kod = Invoke-Harici "$env:SystemRoot\System32\dism.exe" @('/Online', '/Cleanup-Image', '/StartComponentCleanup') -Sessiz
    if ($kod -eq 3010) { $script:YenidenBaslatGerekli = $true }
    elseif ($kod -ne 0) { Uyari "Bileşen deposu temizliği tamamlanamadı (kod $kod)." }
    if ($kod -eq 0) {
        Bilgi 'Bileşen deposu temizlik sonrası analiz ediliyor...'
        $analiz = Invoke-Harici "$env:SystemRoot\System32\dism.exe" @('/Online', '/Cleanup-Image', '/AnalyzeComponentStore')
        if ($analiz -ne 0) { Uyari "Temizlik sonrası analiz tamamlanamadı (kod $analiz)." }
    }
    }
    if ($atlanan -gt 0) { Uyari "$atlanan geçici dosya veya klasör atlandı." }

    $raporKlasoru = Get-Item -LiteralPath (Get-RaporKlasoru) -Force -ErrorAction SilentlyContinue
    # Rapor klasörü bir bağlantıya (junction) çevrilmişse başka bir yerdeki dosyaları silmeyelim
    if ($RaporSaklamaGun -gt 0 -and $raporKlasoru -and -not ($raporKlasoru.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        Get-ChildItem -LiteralPath $raporKlasoru.FullName -File -ErrorAction SilentlyContinue |
            Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-$RaporSaklamaGun) } |
            Remove-Item -Force -ErrorAction SilentlyContinue
    }

    $kazanc = [math]::Max(0, [math]::Round(((Get-PSDrive $surucu).Free - $once) / 1MB))
    $script:BakimAcilanMB = $kazanc
    $script:BakimAtlananlar = $atlananlar.ToArray()
    Tamam "Temizlik tamamlandı, yaklaşık $kazanc MB yer açıldı."
}
