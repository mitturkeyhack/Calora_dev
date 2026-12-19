# Calora — Kalori, Su, Aralıklı Oruç & Pro GPS Koşu (Android / Flutter)

**Calora** Türkiye, Avrupa ve ABD için besin günlüğü, hareket, su ve aralıklı oruç takibi sunar. Hedefler ve antrenman kalorileri tahminidir.

[Google ve e-posta girişi, Gemini kurulumu ve yayın öncesi kontroller](GUNCELLEME.md)

## Öne Çıkan Özellikler (11 Ekran)
1. **Kişisel Plan & Hedef Sihirbazı:** Yaş, mevcut kilo, hedef kilo ve boya göre Mifflin-St Jeor bazal metabolizma, makro dağılımı, su hedefi (`kg × 33ml`) ve tahmini hedef haftası.
2. **Ana Sayfa:** Günün saatine göre otomatik selamlama (*Günaydın / Tünaydın / İyi akşamlar / İyi geceler*), sağ üstte Profil avatarı, Kalori Halkası, Hızlı Koşu, Su & Oruç kartları, canlı Öğün Listesi (`Geri Al` destekli).
3. **Besin arama** 333 yerel kaydı yazarken otomatik filtreler. Open Food Facts için Tümü sekmesinde besin adını veya barkodunu yazıp dünya simgesine dokunun. Miktarı elle girmek için gram veya mililitre değerine dokunun.
4. **Akıllı GPS Koşu, Yürüyüş & Bisiklet (%100 Reklamsız):** Gerçek Android GPS (`geolocator`), Haversine mesafe, anlık hız + eğim bazlı 2024 MET/ACSM **Aktif (Net) ve Toplam Kalori**, taktik rota haritası, Tempo & Rakım grafiği.
5. **Koşu Kilit Ekranı (%100 Reklamsız):**
   - **Cep Kilidi (OLED `#060908`):** Dev canlı kronometre, yüksek kontrastlı telemetri, yoğunluk bölgesi ve kaydırarak kilit açma (*Slide-to-Unlock*).
   - **Canlı Kart** uygulama içinde süre, aktivite türü, mesafe, tempo ve tahmini aktif kaloriyi gösterir.
   - **Android kilit ekranı bildirimi** aktif antrenmanda süreyi, mesafeyi, tempoyu ve tahmini aktif kaloriyi gösterir.
6. **AI Tara** kamera veya galeriden seçilen fotoğrafı önizler. Firebase ve Gemini yapılandırıldığında doğrulanmış hesapla analiz isteyebilir, gramları düzeltebilir ve tahmini öğünü onaylayabilirsiniz. Elle besin eklemek için hesap gerekmez.
7. **Su & Hidrasyon Merkezi:** Animasyonlu su dalgası küresi, sessiz titreşimli (haptic) ekleme ve 7 günlük grafik.
8. **Aralıklı Oruç:** `14:10 / 16:8 / 18:6 / 20:4` protokol rehberi, canlı dairesel sayaç ve 4 tahmini faz. Çalışan veya duraklatılan sayaç için **Bitir ve sıfırla** seçeneği onay ister.
9. **Analiz & 2024 MET Rehberi:** Haftalık kalori grafiği, makro donut, kilo hedefi, son 14 günde öğün kaydedilen günler ve kullanıcının kendi kilosuna özel 30 dk yürüyüş/koşu yakım tablosu.
10. **Calora Pro Paywall:** Bölgesel PPP fiyatlandırma (`TR ₺`, `EU €`, `US $`).
11. **Profil ve ayarlar** dil, bölge, tema, ölçü birimleri, bildirimler ve kilit ekranı tercihlerini cihazda saklar. Health Connect bağlantısı bu sürümde yoktur.

## Hatırlatmalar

Profil → Bildirimler ve kilit ekranı bölümünde bildirim iznini verin. **Bildirim dene** antrenman kanalına bir deneme gönderir. Telefonu kilitleyip görünürlüğünü kontrol edebilirsiniz. Android ayarlarında uygulamanın ve ilgili kanalların açık olması gerekir.

- Su bildirimleri yerel saatle 09.00–21.00 arasında çalışır. Varsayılan aralık iki saattir. Bir ile dört saat arasında değiştirebilirsiniz. Günlük hedef dolduğunda bildirimler ertesi sabaha kadar durur.
- Oruç bildirimleri geçen süreye göre 4, 12 ve 16. saatlerde, yalnızca hedefe kadar planlanır. Hedef saati bir faz başlangıcıyla çakışırsa tek bildirim gönderilir. Duraklatma kalan uyarıları iptal eder. Devam edince süre yeniden hesaplanır. Orucu bitirmek sayacı sıfırlar.
- Android kesin zaman izni gerektirmeyen alarmlar kullanır. Pil tasarrufu bildirimleri geciktirebilir. Telefon yeniden başlatıldığında ve saat dilimi değiştiğinde kalan hatırlatmalar yeniden planlanır. Uygulama zorla durdurulursa tekrar açmanız gerekir.

## Besin verilerinin kaynağı

Yerel katalogdaki 128 ek meyve ve sebze kaydı [USDA FoodData Central](https://fdc.nal.usda.gov/) SR Legacy verilerini kullanır. Her kaydın kaynak kimliği `lib/data/regional_produce.dart` içindedir. Hazır yemeklerin değerleri tarife göre değişebilir.

Çevrimiçi aramada yazdığınız sorgu [Open Food Facts](https://world.openfoodfacts.org/) hizmetine gönderilir. Ürün verileri topluluk katkılıdır ve [ODbL](https://opendatacommons.org/licenses/odbl/1-0/) kapsamındadır. Değerleri ambalajla karşılaştırın. Kalori hesabında 100 g veya 100 ml başına kcal kullanılır. Yalnız kJ varsa değer 4,184’e bölünür. Eksik makro bilgisi ayrıca belirtilir.

Geçici hatada uygulama bir kez daha dener. Başarılı son 15 sorgunun sonuçları cihazda saklanabilir. Aynı sorgu ve bölgeye ait yedi günden yeni kayıtlar bağlantı sorunu sırasında tarihleriyle gösterilir.

## Android kilit ekranında antrenman

1. Konum hizmetlerini açın. Koşu sekmesinde koşu, yürüyüş veya bisiklet seçin ve Başlat düğmesine dokunun.
2. Hassas konum ve bildirim izinlerini verin. Android bildirim ayarlarında Calora için kilit ekranı bildirimlerine izin verin.
3. Telefonu kilitleyin. Bildirim içeriği, Android ayarları izin verdiğinde cihazın kilidini açmadan görülebilir. Koordinatlar bildirimde gösterilmez.
4. Uygulamaya dönmek için bildirime dokunun. Uygulamada duraklatma veya bitirme, GPS takibini ve bildirimi kapatır. Uygulamayı son uygulamalardan kaldırmak servisi sonlandırır. Açık antrenman işlem sonlandıktan sonra geri yüklenmez.

Antrenman ayrıntılarını gizlemek için profilde **Kilit ekranında koşu verileri** seçeneğini kapatın. Uygulama içindeki asma kilit simgesi cep kilidini açar. Bu görünümde Canlı Kart sekmesine geçebilirsiniz.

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
