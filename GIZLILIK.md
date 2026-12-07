# Gizlilik / Privacy

Bilgisayar Bakım Merkezi kişisel veri toplamaz. Bakım raporları, ayarlar ve kayıtlar yalnızca bilgisayarınızda
(`C:\ProgramData\BakimMerkezi`) tutulur ve hiçbir yere gönderilmez.

Programın kendisinin yaptığı ağ bağlantıları:

| Bağlantı | Ne zaman | Gönderilen |
|---|---|---|
| `api.github.com` (sürüm denetimi) | Günde en fazla bir kez, ve Yardım > Güncellemeleri denetle | Yalnızca standart HTTP isteği; kişisel veri yok |
| `github.com` (güncelleme indirme) | Yalnızca kullanıcı "Şimdi güncelle"ye bastığında | Yalnızca indirme isteği |
| `sentry.io` (hata raporu) | **Yalnızca kullanıcı Ayarlar'da izin verdiyse** (varsayılan: kapalı) | Hatanın oluştuğu bölüm, hata kodu, Windows ve program sürümü. Ad, dosya yolu veya bilgisayar adı gönderilmez; rapora IP adresi eklenmez |

Bakım sırasında Windows'un kendi bileşenleri (Windows Update, Microsoft Defender, `winget`) kendi hizmetlerine bağlanır;
bu bağlantılar ilgili Microsoft hizmetlerinin gizlilik koşullarına tabidir.

---

**English:** Bilgisayar Bakım Merkezi does not collect personal data. Reports and settings stay on the computer.
The program itself only contacts the GitHub API to check for new releases (at most once a day), downloads an update
from GitHub when the user clicks "Update now", and sends anonymous error reports to Sentry **only if the user opts in**
(off by default; contains the failing section, error code, Windows and program version — no names, paths or computer name, and no IP address in the report).
