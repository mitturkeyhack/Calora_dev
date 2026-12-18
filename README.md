# Calora — Kalori, Su, Aralıklı Oruç & Pro GPS Koşu (Android / Flutter)

**Calora**, Türkiye, Avrupa ve ABD/Global kullanıcılar için geliştirilmiş, bilimsel enerji harcaması (**2024 Adult Compendium of Physical Activities** + **ACSM Eğim/Koşu Denklemleri**) ve kültürlerarası besin veritabanı (**TürKomp + USDA + EFSA + OpenFoodFacts**) üzerine kurulu modern bir mobil sağlık & koşu uygulamasıdır.

## Öne Çıkan Özellikler (11 Ekran)
1. **Kişisel Plan & Hedef Sihirbazı:** Yaş, mevcut kilo, hedef kilo ve boya göre Mifflin-St Jeor bazal metabolizma, makro dağılımı, su hedefi (`kg × 33ml`) ve tahmini hedef haftası.
2. **Ana Sayfa:** Günün saatine göre otomatik selamlama (*Günaydın / Tünaydın / İyi akşamlar / İyi geceler*), sağ üstte Profil avatarı, Kalori Halkası, Hızlı Koşu, Su & Oruç kartları, canlı Öğün Listesi (`Geri Al` destekli).
3. **Kültürlerarası Besin & Öğün Arama:** 185+ çevrimdışı TR/EU/US besin (tüm meyveler, sebzeler, çay/kahve/içecekler, ekmekler, Türk & Avrupa ev yemekleri, kahvaltılıklar, et/balık, kuruyemiş & tatlılar) + Porsiyon/Gram seçici + canlı **OpenFoodFacts (3M+ ürün)** çevrimiçi arama.
4. **Akıllı GPS Koşu, Yürüyüş & Bisiklet (%100 Reklamsız):** Gerçek Android GPS (`geolocator`), Haversine mesafe, anlık hız + eğim bazlı 2024 MET/ACSM **Aktif (Net) ve Toplam Kalori**, taktik rota haritası, Tempo & Rakım grafiği.
5. **Koşu Kilit Ekranı (%100 Reklamsız):**
   - **Cep Kilidi (OLED `#060908`):** Dev canlı kronometre, yüksek kontrastlı telemetri, yoğunluk bölgesi ve kaydırarak kilit açma (*Slide-to-Unlock*).
   - **Canlı Kart** uygulama içinde süre, aktivite türü, mesafe, tempo ve tahmini aktif kaloriyi gösterir.
   - **Android kilit ekranı bildirimi** aktif antrenmanda süreyi, mesafeyi, tempoyu ve tahmini aktif kaloriyi gösterir.
6. **Öğün ekleme** kamera veya galeriden seçilen fotoğrafı önizler. Besin ve porsiyon elle seçilir. Görüntüden otomatik besin analizi yapılmaz.
7. **Su & Hidrasyon Merkezi:** Animasyonlu su dalgası küresi, sessiz titreşimli (haptic) ekleme ve 7 günlük grafik.
8. **Aralıklı Oruç:** `14:10 / 16:8 / 18:6 / 20:4` protokol rehberi, canlı dairesel sayaç ve 4 metabolik faz.
9. **Analiz & 2024 MET Rehberi:** Haftalık kalori grafiği, makro donut, kilo hedefi, son 14 günde öğün kaydedilen günler ve kullanıcının kendi kilosuna özel 30 dk yürüyüş/koşu yakım tablosu.
10. **Calora Pro Paywall:** Bölgesel PPP fiyatlandırma (`TR ₺`, `EU €`, `US $`).
11. **Profil & Ayarlar:** Otomatik cihaz dili algılama + TR/EU/US değiştirme, Koyu/Açık tema, Metrik/Imperial birimler, bildirim ve sağlık eşitleme tercihleri. Tercihler cihazda saklanır. Bildirim gönderimi ve sağlık hizmetlerine veri aktarımı henüz uygulanmadı.

## Android kilit ekranında antrenman

1. Konum hizmetlerini açın. Koşu sekmesinde koşu, yürüyüş veya bisiklet seçin ve Başlat düğmesine dokunun.
2. Hassas konum ve bildirim izinlerini verin. Android bildirim ayarlarında Calora için kilit ekranı bildirimlerine izin verin.
3. Telefonu kilitleyin. Bildirim içeriği, Android ayarları izin verdiğinde cihazın kilidini açmadan görülebilir. Koordinatlar bildirimde gösterilmez.
4. Uygulamaya dönmek için bildirime dokunun. Uygulamada duraklatma veya bitirme, GPS takibini ve bildirimi kapatır. Uygulamayı son uygulamalardan kaldırmak servisi sonlandırır. Açık antrenman işlem sonlandıktan sonra geri yüklenmez.

Telefonun kilidini açmadan önce görünmesini istemediğiniz bilgiler için Android kilit ekranı bildirimlerini kapatabilirsiniz. Uygulama içindeki asma kilit simgesi cep kilidini açar. Bu görünümde Canlı Kart sekmesine geçebilirsiniz.

## Takip ve veri geçişi

Yaş boş bırakıldığında günlük plan hesabında 29 yaş varsayılır. Kalori ve adım değerleri tahminidir. Adım tahmini mesafeye ve boya dayanır.

GPS takibi sırasında ölçüm alınamazsa süre ilerler. Mesafe ve enerji tahmini için geçerli konum örnekleri gerekir. Günlük öğünler cihazın yerel tarihine göre gruplanır. Önceki sürümden gelen tarihsiz su ve yakılan kalori değerleri ilk açılış gününe atanır.

## Android APK Derleme

Mevcut Android yapılandırması release APK dosyasını debug anahtarıyla imzalar. Mağaza dağıtımı için ayrı bir imzalama anahtarı yapılandırın.

### Yerel Derleme
```bash
flutter pub get
flutter test
flutter build apk --release
# Çıktı: build/app/outputs/flutter-apk/app-release.apk
```

### GitHub Actions Otomatik APK Derleme
`.github/workflows/android-apk.yml` `main` ve `master` dallarına yapılan gönderimlerde otomatik olarak testleri çalıştırır ve **Actions → Artifacts → `Calora-Android-Release-APK`** altında doğrudan telefona kurulabilir APK dosyasını üretir.
