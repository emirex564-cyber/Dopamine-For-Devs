# Dopamine For Devs — bootstrap

Bu repo Procursus bootstrap arşivlerini hazırlayan kaynak kodunu, iPhone paket denetimini ve panic raporu toplayıcısını içerir. Arşiv açıcı doğrudan bu repodan derlenir. Eski bootstrap yaması Git geçmişinde bulunur.

## Bootstrap arşivleri

Mac’te C derleyicisi, `pkg-config`, `libzstd`, `curl` ve `tar` ile çalışır. İki resmi Procursus arşivi geçici dizine indirilir. Yerleşik C programı her ZSTD akışını doğrular ve tar denetimi dpkg ile paket veritabanının beklenen konumda bulunduğunu kontrol eder. İkisi de doğrulandıktan sonra arşivler çıktı dizinine alınır.

```sh
make test
make archives
```

## Sileo, SnowBoard ve uygulama paketleri

iPhone’da aşağıdaki denetim kurulu paket durumlarını, SnowBoard dosyalarını ve `/var/jb/Applications` altındaki bundle meta verilerini okur.

```sh
sh Bootstrap/audit.sh /var/jb
sh Bootstrap/snowboard.sh check
```

SnowBoard’un resmi rootless paketi `com.spark.snowboard` ve PreferenceLoader gerektirir. Eksik ayar dosyalarını geri getirmek için önce APT planını incele. Onarım iPhone’da root oturumu ve Sileo’da yapılandırılmış güvenilir paket kaynakları gerektirir. APT’ye paket kaldırma izni verilmez. [SparkDev paket bilgisi](https://sparkdev.me/package/com.spark.snowboard)

```sh
sh Bootstrap/snowboard.sh plan
sh Bootstrap/snowboard.sh repair
```

Onarım, paketler tekrar yüklendikten sonra plist ve tercih bundle’ını kontrol eder. Ayarlar’da panelin açıldığını doğrulamak için cihazda görmek gerekir. Installer 5.2 kapalı betadır. Installer veya TrollStore Lite açılmıyorsa `Diagnostics/collect.sh` ile uygulama çökme raporunu ve kurulu paket durumunu birlikte yakala. [AppTapp 5.2 durum sayfası](https://apptapp.me/)

## Otomatik panic raporu toplama

Mac’te Python 3.8+ ve `libimobiledevice` gerekir. iPhone 11 USB üzerinden güvenilir olarak eşleştirilince servis macOS kullanıcı oturumu sırasında 120 saniyede bir erişilebilen panic raporlarını kopyalar. Birden fazla iPhone 11 varsa `install --udid UDID` ile tek cihaz seç. Raporlar `~/Library/Application Support/DopamineForDevs/PanicReports` altında saklanır. Aynı dosya tekrar kaydedilmez ve cihazdaki raporlar silinmez. [libimobiledevice araç belgesi](https://github.com/libimobiledevice/libimobiledevice/blob/master/docs/idevicecrashreport.1)

```sh
python3 Diagnostics/panic_monitor.py install
python3 Diagnostics/panic_monitor.py status
```

Toplayıcıyı kaldırmak için `python3 Diagnostics/panic_monitor.py uninstall` kullan. Önceden kopyalanan raporlar saklanır.

iPhone’da ayrıca paket denetimi, erişilebilen uygulama çökme kayıtları ve sistem logunu tek yerel arşive alabilirsin. `Bootstrap` ve `Diagnostics` dizinlerini yan yana tut. Arşiv yolu komutun sonunda yazılır. Root ile toplarsan arşivi aynı kullanıcıyla dışarı al.

```sh
sh Diagnostics/collect.sh /var/mobile/Documents
```
