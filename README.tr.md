# TP-Link Archer TX10UB Nano: macOS 26 (Hackintosh) için Wi-Fi 6 + Bluetooth

TP-Link yalnızca Windows sürücüsü sunuyor. Bu repo, bu dongle'ı (Realtek **RTL8851BU**, USB `3625:010b`) macOS 26 "Tahoe"
Hackintosh'ta çalıştırmak için gerekenleri içerir: **sistem Wi-Fi menüsünden Wi-Fi** ve **Bluetooth** (klavye, fare, telefon, dosya aktarımı).

> **Deneysel.** Çekirdek eklentisi yükler, `bluetoothd`'yi bellekte yamalar ve sistem birimini değiştirir (OpenCore Legacy Patcher ile).
> Tek makinede ve yalnızca **macOS 26.7.3 (25G342)** üzerinde denendi. Kurmadan önce İngilizce README'deki "Safety" bölümünü okuyun.

* **Çalışanlar:** Wi-Fi (WPA2, menüden bağlanma; 5 GHz'de 93 Mbit/s indirme), Bluetooth klasik ve LE (klavye, fare, telefon), Bluetooth dosya aktarımı (~80 KB/s).
* **Çalışmayanlar:** AirDrop/Handoff. **Denenmeyenler:** uyku/uyanma, Bluetooth ses, başka macOS sürümleri.
* **Başlangıç:** `scripts/fetch-sources.sh`, `scripts/build-wifi.sh`, `scripts/build-bluetooth.sh`, sonra [docs/INSTALL.md](docs/INSTALL.md) (İngilizce, adım adım, her adım geri alınabilir).
* **Format attıktan sonra hızlı dönüş:** [docs/RESTORE.md](docs/RESTORE.md). **Geri dönüş:** [docs/ROLLBACK.md](docs/ROLLBACK.md).
* **Önemli:** macOS'u güncellemeyin. Güncelleme kök yamayı siler ve Bluetooth yamasını bozabilir. Yedek EFI ve kurtarma USB'si hazır bulundurun.
