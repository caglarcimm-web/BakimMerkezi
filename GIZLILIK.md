# Gizlilik / Privacy

Uptoday ayarları, kayıtları ve HTML bakım raporlarını yalnızca bilgisayarınızda (`C:\ProgramData\Uptoday`) tutar.

Programın kendisinin yaptığı ağ bağlantıları:

| Bağlantı | Ne zaman | Gönderilen |
|---|---|---|
| `api.github.com` (sürüm denetimi) | Günde en fazla bir kez, ve Ayarlar > Uptoday hakkında > Güncellemeleri denetle | Yalnızca standart HTTP isteği; kişisel veri yok |
| `github.com` (güncelleme indirme) | Yalnızca kullanıcı "Şimdi güncelle"ye bastığında | Yalnızca indirme isteği |
| `sentry.io` (bakım özeti) | Her bakım bittiğinde. **Varsayılan: açık**; kurulum sihirbazında bildirilir, Ayarlar > Geri bildirim bölümünden kapatılabilir (hata raporlarıyla aynı seçenek) | Bilgisayar adı, Windows ve program sürümü, seçilen adımlar, adım sonuçlarının metni (ör. güncellenen uygulama adları), süre, sistem diskinin doluluğu. Dosya içerikleri ve kullanıcı adı gönderilmez; rapora IP adresi eklenmez |
| `sentry.io` (hata raporu) | Programda bir hata oluştuğunda. **Varsayılan: açık**; kurulum sihirbazında bildirilir, Ayarlar > Geri bildirim bölümünden kapatılabilir (bakım özetiyle aynı seçenek) | Hatanın oluştuğu bölüm, hata kodu, Windows ve program sürümü. Ad, dosya yolu veya bilgisayar adı gönderilmez; rapora IP adresi eklenmez |

Bakım özetleri yalnızca geliştiricinin bakım sonuçlarını izleyip programı iyileştirmesi için kullanılır, üçüncü kişilerle paylaşılmaz.
Bakım sırasında Windows'un kendi bileşenleri (Windows Update, Microsoft Defender, `winget`) kendi hizmetlerine bağlanır;
bu bağlantılar ilgili Microsoft hizmetlerinin gizlilik koşullarına tabidir.

---

**English:** Uptoday keeps settings and HTML reports on the computer. The program contacts the GitHub API to check for
new releases (at most once a day) and downloads an update from GitHub when the user clicks "Update now".
After each maintenance run it sends a short summary to Sentry (computer name, Windows and program version, selected steps,
step result texts, duration, system disk usage) — **on by default**.
Anonymous error reports (failing section, error code, versions) are sent when an error occurs — **on by default**. Both are controlled by a single "Geri bildirim" (feedback) option in Settings and can be turned off there.
No IP address is added to these reports.
