// Uptoday başlatıcısı: Program\Uptoday.ps1'i konsol penceresi göstermeden çalıştırır.
// 1) Program zaten açıksa yeni kopya açmaz, açık pencereyi öne getirir (yönetici izni sormadan).
// 2) Değilse kendini yönetici olarak yeniden başlatır (UAC penceresinde programın adı ve simgesi görünür)
//    ve yönetici kopyası betiği çalıştırır.
// Derlemek için: Kaynak\Derle.ps1
using System;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security.Principal;
using System.Windows.Forms;

[assembly: AssemblyTitle("Uptoday")]
[assembly: AssemblyProduct("Uptoday")]
[assembly: AssemblyDescription("Uptoday")]
[assembly: AssemblyCompany("Uptoday")]
[assembly: AssemblyVersion("5.7.15.0")]
[assembly: AssemblyFileVersion("5.7.15.0")]

static class Baslatici
{
    const string PencereBasligi = "Uptoday";   // AnaPencere.xaml'daki Title ile aynı olmalı
    const string YoneticiIsareti = "--yonetici";

    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string sinif, string baslik);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr pencere, out uint pid);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr pencere);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr pencere, int komut);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr pencere);
    [DllImport("user32.dll")] static extern bool AllowSetForegroundWindow(int pid);

    [STAThread]
    static int Main(string[] args)
    {
        if (args.Length == 1 && args[0] == "-SessizGuncelleme") return SessizGuncelleme("");
        if (args.Length == 1 && args[0] == "-SessizStore") return SessizGuncelleme(" -StoreGuncelle");
        if (args.Length == 1 && args[0] == "-SessizProgramlar") return SessizGuncelleme(" -ProgramlariGuncelle");
        bool otomatik = Array.Exists(args, a => string.Equals(a, "-Otomatik", StringComparison.OrdinalIgnoreCase));
        bool yonetici = Array.Exists(args, a => a == YoneticiIsareti);

        // Açık pencere varsa yalnızca onu öne getir
        if (!otomatik && AcikPencereyiGoster()) return 0;

        string kok = AppDomain.CurrentDomain.BaseDirectory;
        string betik = Path.Combine(kok, @"Program\Uptoday.ps1");
        if (!File.Exists(betik))
        {
            MessageBox.Show("Program dosyaları bulunamadı:\n" + betik +
                "\n\nZip içindeki tüm dosya ve klasörleri birlikte kopyaladığınızdan emin olun." +
                "\nDosyalar oradaysa antivirüs programınız onları karantinaya almış olabilir.",
                "Uptoday", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }

        // Grup ilkesiyle zorlanan PowerShell ilkesi -ExecutionPolicy Bypass'ı geçersiz kılar
        string ilke = GrupIlkesi();
        if (ilke == "AllSigned" || ilke == "Restricted")
        {
            MessageBox.Show("Bu bilgisayarda PowerShell betiklerinin çalışması grup ilkesiyle engellenmiş (" + ilke + ").\n" +
                "Uptoday bu ilke varken çalışamaz. Bilgisayarı yöneten kişiye başvurun.",
                "Uptoday", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            return 1;
        }

        if (!YoneticiMi())
        {
            if (yonetici) { Hata("Uptoday yönetici hesabıyla çalışmalıdır."); return 1; }   // döngüye girme
            var yukselt = new ProcessStartInfo(Application.ExecutablePath, YoneticiIsareti + (otomatik ? " -Otomatik" : ""));
            yukselt.UseShellExecute = true;
            yukselt.Verb = "runas";
            yukselt.WorkingDirectory = kok;
            try { Process.Start(yukselt); return 0; }
            catch (Exception h)
            {
                var w = h as Win32Exception;
                if (w != null && w.NativeErrorCode == 1223)   // kullanıcı UAC'de "Hayır" dedi
                    Hata("Uptoday yönetici izni olmadan çalışamaz. Lütfen izin isteğine \"Evet\" deyin.");
                else
                    Hata("Uptoday başlatılamadı:\n" + h.Message);
                return 1;
            }
        }

        string powershell = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
        string arguman = "-NoProfile -ExecutionPolicy Bypass " +
                         "-File \"" + betik + "\"" + (otomatik ? " -Otomatik" : "");

        var bilgi = new ProcessStartInfo(powershell, arguman);
        bilgi.UseShellExecute = false;
        bilgi.CreateNoWindow = !otomatik;   // otomatik bakımda ilerleme konsolda görünür
        bilgi.WorkingDirectory = kok;
        try
        {
            var islem = Process.Start(bilgi);
            AllowSetForegroundWindow(islem.Id);   // yeni pencere arka planda açılmasın
            return 0;
        }
        catch (Exception hata) { Hata("Uptoday başlatılamadı:\n" + hata.Message); return 1; }
    }

    static int SessizGuncelleme(string mod)
    {
        string kok = AppDomain.CurrentDomain.BaseDirectory;
        string betik = Path.Combine(kok, @"Program\SessizGuncelleme.ps1");
        string powershell = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
        string arguman = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File \"" + betik + "\"" +
                         mod;
        var bilgi = new ProcessStartInfo(powershell, arguman);
        bilgi.UseShellExecute = false;
        bilgi.CreateNoWindow = true;
        bilgi.WorkingDirectory = kok;
        try
        {
            // Görev Zamanlayıcı işlem bitene kadar bu örneği çalışıyor sayar.
            using (var islem = Process.Start(bilgi))
            {
                islem.WaitForExit();
                return islem.ExitCode;
            }
        }
        catch { return 1; }
    }

    static bool AcikPencereyiGoster()
    {
        IntPtr pencere = FindWindow(null, PencereBasligi);
        if (pencere == IntPtr.Zero) return false;
        uint pid;
        GetWindowThreadProcessId(pencere, out pid);
        try
        {
            // Aynı başlıklı başka bir pencere (ör. bir klasör) olmadığından emin ol
            if (!string.Equals(Process.GetProcessById((int)pid).ProcessName, "powershell", StringComparison.OrdinalIgnoreCase)) return false;
        }
        catch { return false; }
        ShowWindow(pencere, IsIconic(pencere) ? 9 /*SW_RESTORE*/ : 5 /*SW_SHOW*/);
        SetForegroundWindow(pencere);
        return true;
    }

    static bool YoneticiMi()
    {
        using (var kimlik = WindowsIdentity.GetCurrent())
            return new WindowsPrincipal(kimlik).IsInRole(WindowsBuiltInRole.Administrator);
    }

    static void Hata(string metin)
    {
        MessageBox.Show(metin, "Uptoday", MessageBoxButtons.OK, MessageBoxIcon.Error);
    }

    static string GrupIlkesi()
    {
        const string yol = @"SOFTWARE\Policies\Microsoft\Windows\PowerShell";
        foreach (var kok in new[] { Microsoft.Win32.Registry.LocalMachine, Microsoft.Win32.Registry.CurrentUser })
        {
            try
            {
                using (var anahtar = kok.OpenSubKey(yol))
                {
                    if (anahtar == null) continue;
                    object etkin = anahtar.GetValue("EnableScripts");
                    if (etkin is int && (int)etkin == 0) return "Restricted";
                    var deger = anahtar.GetValue("ExecutionPolicy") as string;
                    if (!string.IsNullOrEmpty(deger)) return deger;
                }
            }
            catch { }
        }
        return null;
    }
}

