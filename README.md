# Dopamine For Devs — bootstrap

Bu depo Procursus bootstrap arşivlerini doğrulayan, kurulu paketleri denetleyen ve iPhone tanı arşivi oluşturan betikleri içerir. Kaynak yama Dopamine-Terminus `3.x` dalındaki `93cf75d` commit’i temel alır. [Kaynak commit](https://github.com/chpeagle7/Dopamine-Terminus/commit/93cf75da3b25b46dad0a7cdd8fe84e83f05a2a58)

## Arşivleri hazırlama ve denetleme

Mac’te `curl`, `zstd` ve `tar` varsa iki Procursus arşivini indirip doğrula. Betik hem sıkıştırılmış veriyi hem de tar içindeki dpkg yollarını kontrol eder. Doğrulamalar bitene kadar çıktıdaki arşivlere dokunmaz.

```sh
sh Bootstrap/download.sh ./archives
```

Cihazda mevcut bootstrap’ı denetle. Yolu değiştirerek Mac’te bir bootstrap dosya ağacını da inceleyebilirsin. Betik verilen kökteki programları çalıştırmaz.

```sh
sh Bootstrap/audit.sh /var/jb
```

Çıktıda Sileo, SnowBoard, PreferenceLoader, ElleKit, TrollStore satırları ve Installer paketleri aranır. Yarım kalmış paket durumları, tweak dizinleri, ayar girdi dosyaları ve uygulama bundle’larının `Info.plist` ile çalıştırılabilir dosyaları gösterilir. `plutil` bulunmazsa uygulama denetimi dosya düzeyinde kalır. Bu çıktı tweak’in yüklendiğini veya uygulamanın çalıştığını doğrulamaz.

## Tanı arşivi

`Bootstrap` ve `Diagnostics` dizinlerini yan yana tut. iPhone’da şu komut, erişilebilen panic ve çökme raporlarını, son 20 dakikanın sistem logunu ve bootstrap denetimini yerel bir arşive toplar.

```sh
sh Diagnostics/collect.sh /var/mobile/Documents
```

Arşiv yolu komutun sonunda yazılır. Hangi komutların eksik olduğu ve hangi dosyaların alınamadığı `report/commands/status.txt` içinde yer alır. Arşiv yalnızca komutu çalıştıran kullanıcıya açık oluşturulur ve hiçbir yere yüklenmez. Root ile toplarsan arşivi aynı kullanıcıyla dışarı al. Sistem loglarını toplamadan çalıştırmak için `DOPAMINE_SKIP_UNIFIED_LOG=1` kullan.

## Kaynak yama

[Bootstrap yaması](patches/bootstrap-stability.patch) boş ve kesilmiş ZSTD verisini reddeder, her açma işlemi için ayrı bir geçici dizin kullanır ve çıkarılan düzeni kontrol ettikten sonra kurulum işaretini yazar. Tanınmayan eski bootstrap içeriğini koruyup hata döndürür. Paket kontrolü tam kimlik eşleşmesi ister ve `hold ok installed` durumunu kabul eder. Yama yalnızca iki bootstrap kaynak dosyasını değiştirir.

Mac’te iki gerçek Procursus arşivi açıldı ve bozuk girdi örnekleri reddedildi. iPhone 11 üzerinde IPA veya tweak çalışma testi yapılmadı. İki dakika sonraki kernel panic, SnowBoard’un Ayarlar’da görünmemesi ve TrollStore Lite / Installer 5.2 açılış sorunları için cihaz raporları gerekir.

```sh
sh Tests/smoke.sh
```
