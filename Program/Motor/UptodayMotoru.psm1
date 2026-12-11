#Requires -Version 5.1
<#
    Uptoday - Bakım Motoru
    ---------------------------------------
    Tüm bakım işlemleri burada. Arayüz (Arayuz.ps1) ve otomatik/konsol modu (Uptoday.ps1)
    bu modülü kullanır. Modül ekrana doğrudan yazmaz; her mesajı Initialize-Bakim ile verilen
    "Cikis" fonksiyonuna gönderir. Mesaj türleri:
        ADIM      yeni bir bakım adımı başladı
        ILERLEME  genel ilerleme yüzdesi (Yuzde alanında)
        BILGI     bilgi satırı (özete girmez)
        HAM       harici programın (DISM, SFC, winget) çıktısı (özete girmez)
        OK / UYARI / HATA / NOT   sonuç satırları (özete ve rapora girer)
#>

$script:Surum   = '6.0.1'
$script:Kok     = $null   # program dosyaları (Program\)
$script:Veri    = $null   # ayarlar, listeler, raporlar (varsayılan: %ProgramData%\Uptoday)
$script:Cikis   = $null
$script:Ozet    = New-Object System.Collections.Generic.List[object]
$script:BekleyenUygulamalar  = New-Object System.Collections.Generic.List[object]
$script:BaslangicProgramlari = New-Object System.Collections.Generic.List[object]
$script:YenidenBaslatGerekli = $false
$script:GorevAdi = 'Uptoday'
$script:WingetGuncelYok = -1978335189   # 0x8A15002B: uygulanabilir güncelleme yok

# Bölümler ayrı dosyalarda; sıra korunmalı. Yeni dosya eklerken yalnızca buraya ekleyin,
# kurulum gerekli dosyaları bu satırlardan bulur. Sürüm satırı ($script:Surum) bu dosyada kalmalı:
# kurulum ve güncelleme denetimi sürümü buradan okur.
. (Join-Path $PSScriptRoot 'Dil.ps1')
. (Join-Path $PSScriptRoot 'Temel.ps1')
. (Join-Path $PSScriptRoot 'Ayarlar.ps1')
. (Join-Path $PSScriptRoot 'SistemOzeti.ps1')
. (Join-Path $PSScriptRoot 'BakimAdimlari.ps1')
. (Join-Path $PSScriptRoot 'Suruculer.ps1')
. (Join-Path $PSScriptRoot 'UygulamaGuncellemeleri.ps1')
. (Join-Path $PSScriptRoot 'Saglik.ps1')
. (Join-Path $PSScriptRoot 'Temizlik.ps1')
. (Join-Path $PSScriptRoot 'TamBakim.ps1')
. (Join-Path $PSScriptRoot 'Rapor.ps1')
. (Join-Path $PSScriptRoot 'Araclar.ps1')
. (Join-Path $PSScriptRoot 'DiskAlani.ps1')
. (Join-Path $PSScriptRoot 'GereksizUygulamalar.ps1')
. (Join-Path $PSScriptRoot 'Zamanlama.ps1')
. (Join-Path $PSScriptRoot 'SessizGuncelleme.ps1')
. (Join-Path $PSScriptRoot 'WindowsYamalari.ps1')
. (Join-Path $PSScriptRoot 'SessizWinGet.ps1')
. (Join-Path $PSScriptRoot 'GuncellemeGecmisi.ps1')
. (Join-Path $PSScriptRoot 'ArkaPlanGuncelleme.ps1')
. (Join-Path $PSScriptRoot 'SessizSuruculer.ps1')
. (Join-Path $PSScriptRoot 'Baslangic.ps1')
. (Join-Path $PSScriptRoot 'ProgramGuncelleme.ps1')

. (Join-Path $PSScriptRoot 'YoneticiIslemleri.ps1')

. (Join-Path $PSScriptRoot 'TopluGuncelleme.ps1')

Export-ModuleMember -Function * -Variable @()
