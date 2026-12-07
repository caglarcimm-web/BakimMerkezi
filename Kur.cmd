@echo off
rem Bilgisayar Bakim Merkezi - Kurulum
rem Programi "C:\Program Files\Bakim Merkezi" klasorune kurar, Baslat menusune ve masaustune kisayol ekler.
rem Kurmadan kullanmak isterseniz dogrudan BakimMerkezi.exe'ye cift tiklayin.
if not exist "%~dp0Program\Kurulum.ps1" (
    echo Kurulum dosyalari bulunamadi.
    echo Zip dosyasinin icindekileri once bir klasore cikarin, sonra oradaki Kur.cmd'yi calistirin.
    pause
    exit /b 1
)
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0Program\Kurulum.ps1"
if errorlevel 1 pause