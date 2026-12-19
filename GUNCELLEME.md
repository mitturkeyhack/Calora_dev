# Calora güncellemesi ve kurulum rehberi

Bu dal Flutter ile Android'i hedefler. Firebase olmadan misafir günlüğü, besin arama, oruç ve antrenman kullanılabilir. Hesap açmak için Firebase Authentication gerekir. Fotoğraf analizi ayrıca sunucunun dağıtılmasını gerektirir.

## Uygulamada neler değişti?

- **Oruç** ekranında çalışan veya duraklatılmış sayacın altındaki **Bitir ve sıfırla** seçeneğine dokunup onaylayın. Sayaç ve bekleyen oruç uyarıları temizlenir. Sadece ara vermek için **Duraklat** seçeneğini kullanın.
- **Özet** ekranında günlük hedef, alınan, yakılan ve kalan ya da aşılan kalori görünür. Profil değişince hedef yeniden hesaplanır. Günlük kalan miktar, hedefe kaydedilmiş aktif antrenman kalorileri eklenip öğün kalorileri çıkarılarak bulunur. Yeni yerel günde günlük sayaçlar yenilenir.
- **İlk giriş ve Profil** üzerinden Google ile devam edebilir veya e-postayla kayıt, giriş, doğrulama ve parola sıfırlama işlemlerini yapabilirsiniz. İlk Google girişinde Firebase hesabı oluşturulur. Antrenman sırasında hesap değiştirmeden önce antrenmanı bitirin.
- **AI Tara** ekranında eski tabak fotoğrafı örnek olarak görünür. Kameradan veya galeriden kendi fotoğrafınızı seçin. Analiz isteyince fotoğraf Gemini'ye gönderilir. Sonuçları inceleyip gramları düzeltin, yanlış besinleri silin, öğünü seçin ve onaylayın. Örnek tabak günlük kaloriye eklenmez.
- **Besin Ara** yazarken yerel kayıtları filtreler. Bulgur ve pirinç pilavı yemeklerde, şekersiz granola kahvaltılıklarda, tereyağı yağlarda bulunur. Çevrimiçi ürünler için **Tümü** seçiliyken ad veya barkod girip dünya simgesine dokunun. Sınıfı belirsiz ürünler yerel kategori filtrelerine girmez.

**Veri sınırı** Misafir ve her Firebase hesabı ayrı bir yerel günlük kullanır. Önceki kayıtlar misafir profilinde kalır. Çıkış yapmak günlüğü silmez. Başka telefonda oturum açmak, öğünleri veya sağlık bilgilerini diğer cihaza taşımaz. Uygulama verilerini silmeden önce bunu dikkate alın.

## 1. Google ve e-posta girişini açın

1. [Firebase Console](https://console.firebase.google.com/) içinde bir proje oluşturun veya mevcut projeye girin. Android uygulamasını `com.calora.calora` paket adıyla kaydedin.
2. Firebase proje ayarlarında kullanılacak imza sertifikalarının SHA-1 ve SHA-256 parmak izlerini ekleyin. Yerel test için `cd android && ./gradlew signingReport` kullanabilirsiniz. Google Play'de uygulama imzalama sertifikasını da ekleyin.
3. **Authentication → Sign-in method** altında **Email/Password** ve **Google** sağlayıcılarını etkinleştirin. Destek e-postasını, doğrulama ve parola sıfırlama şablonlarını kontrol edin.
4. Güncel `google-services.json` dosyasını indirin. Depo kökünde `cp config/firebase.example.json config/local.android.json` komutunu çalıştırın. İlgili Android istemcisinin değerlerini yerel kopyaya metin olarak girin. Uygulama Firebase'i bu değerlerle başlatır.

| Yerel alan | Kaynak |
| --- | --- |
| `FIREBASE_PROJECT_ID` | `project_info.project_id` |
| `FIREBASE_API_KEY` | `client[].api_key[].current_key` içinde Firebase istemci anahtarı |
| `FIREBASE_APP_ID` | `client[].client_info.mobilesdk_app_id` |
| `FIREBASE_SENDER_ID` | `project_info.project_number` |
| `GOOGLE_WEB_CLIENT_ID` | `oauth_client` içinde `client_type = 3` olan Web OAuth istemcisinin `client_id` değeri |

Web istemci kimliği görünmüyorsa aynı projenin Google Cloud → APIs & Services → Credentials ekranındaki Web application kimliğini kullanın. İstemci sırrını eklemeyin. Firebase istemci ayarları derlemede okunabilir. Gemini anahtarı bu dosyaya girilmez.

```sh
flutter pub get
flutter run --dart-define-from-file=config/local.android.json
```

E-postayla kayıt olduysanız gelen bağlantıdan adresinizi doğrulayın ve Profil'den kontrol edin. Giriş çalışıp Google hesap seçimi başarısız olursa ilk olarak APK imzasını, paket adını ve Web istemci kimliğini karşılaştırın.

## 2. Gemini fotoğraf analizini etkinleştirin

Sunucu Firebase ID belirtecini ve doğrulanmış e-postayı kontrol eder. Fotoğraf istek başına en fazla 3 MiB olabilir. Uygulama seçilen görüntüyü yeniden kodlar. Sunucu görüntüyü Gemini'ye iletir ve veritabanına yazmaz. Sağlayıcının veri işleme şartlarını yayın öncesinde inceleyin. Tek fotoğraftan porsiyon, yağ veya sos miktarı kesin belirlenemez.

1. [Google AI Studio](https://aistudio.google.com/apikey) üzerinden bir Gemini API anahtarı oluşturun. Mümkünse anahtarı yalnızca ilgili API ile sınırlandırın. Anahtarı sohbete, GitHub'a, APK'ya veya Flutter kaynaklarına eklemeyin.
2. Aynı Firebase projesinde Functions için Blaze faturalandırmasını ve bütçe uyarılarını ayarlayın. Cloud Firestore'da **(default)** veritabanını üretim modunda oluşturun. `caloraAnalysisQuota` koleksiyonuna mobil istemcilerin doğrudan okuma ve yazmasını kapalı tutun. Kuralların başka bir genel izinle bu yolu açmadığını doğrulayın. Functions çalışma hesabına gerekli Firestore işlem yetkisini verin.
3. Node.js 22 ile Firebase CLI kurun. Proje kimliğini değiştirin. Gizli anahtarı yalnızca `functions:secrets:set` komutunun açtığı isteme yapıştırın.

```sh
npm install -g firebase-tools
firebase login
PROJECT_ID="kendi-firebase-proje-kimliginiz"
npm --prefix functions ci
npm --prefix functions test
firebase functions:secrets:set GEMINI_API_KEY --project "$PROJECT_ID"
firebase deploy --only functions:analyzeMeal --project "$PROJECT_ID"
```

İşlev `europe-west1` bölgesinde çalışır. Uygulama adresi otomatik oluşturur. Varsayılan model `gemini-3.1-flash-lite` ve hesap başına günlük sınır 10 denemedir. Projenizde modele erişimi teyit edin. Gerekirse `functions/.env.PROJE_KIMLIGI` dosyasında `GEMINI_MODEL` ve `DAILY_ANALYSES` değerlerini ayarlayıp tekrar dağıtın. Anahtar yenilenince de yeniden dağıtım gerekir.

Kota UTC gece yarısında yenilenir. Modele gönderilen başarısız denemeler de sayılır. Firestore yalnızca hesap kimliğine bağlı gün ve sayacı tutar. 401 veya 403 için oturumu ve doğrulamayı, 429 için kotayı, 502 veya 503 için model erişimini, gizli anahtarı ve sunucu izinlerini kontrol edin.

## 3. Doğrulama ve APK

```sh
flutter analyze
flutter test
# İnternet gerektiren isteğe bağlı canlı ürün kontrolü
flutter test test/live_off_check.dart
npm --prefix functions test
npm --prefix functions audit --omit=dev
flutter build apk --release --dart-define-from-file=config/local.android.json
```

Canlı test Ülker aramasıyla 8690504142959 barkodunu karşılaştırır. Topluluk verisi ve arama sıralaması zaman içinde değişebilir. Sunucu birim testleri örnek model yanıtları kullanır.

**İmzalama** Android derlemesi `android/key.properties` varsa bu dosyadaki `storeFile` (mutlak veya android dizinine göre yol), `storePassword`, `keyAlias` ve `keyPassword` değerlerini kullanır. Dosya yoksa mevcut test imzası kullanılır. Üretim için sabit bir imza oluşturun ve güvenli yedekleyin. [Flutter imzalama rehberi](https://docs.flutter.dev/deployment/android#sign-the-app) adımlarını izleyin. Önceki APK farklı bir imzaya sahipse güncelleme kurulamayabilir. Uygulamayı kaldırmak yerel kayıt kaybına yol açabilir.

**GitHub Actions** Ana dallara gönderim mevcut iş akışında otomatik yayın yapar. Yerel yapılandırma dosyaları GitHub'a gitmez. İmzalı üretim derlemesi için CI ortamında imza dosyalarını güvenli biçimde oluşturun ve yukarıdaki APK komutuna Firebase istemci ayarlarını sağlayın. Dağıtılan APK'nın parmak izini doğrulayın.

## 4. Veri kalitesi ve kalan işler

Günlük hedef yetişkinler için Mifflin–St Jeor tahminine dayanır. Yaş boşsa 29, cinsiyet belirtilmezse iki formülün ortalaması kullanılır. Günlük hareket katsayıları 1,2 / 1,375 / 1,55 olup ayrıca kaydedilen antrenmanları hariç tutar. Kilo değiştirme hedefi için yetişkinlerde günlük tahmini harcamaya göre en fazla 450 kcal açık veya 300 kcal fazlalık uygulanır. 18 yaş altında otomatik açık veya fazlalık uygulanmaz. Bu tahminler kişisel tıbbi değerlendirme yerine geçmez.

Yerel katalog 333 kayıt içerir. Yeni 128 meyve ve sebze kaydının 100 g yenebilir bölüm değerleri [USDA SR Legacy](https://fdc.nal.usda.gov/fdc-datasets/FoodData_Central_sr_legacy_food_csv_2018-04.zip) kaynağından alınmıştır. `lib/data/regional_produce.dart` içindeki `fdc_` kimlikleri kaynağa karşılık gelir. Cihaz dili ve ülkesi öncelik sırasını belirler. Profil'den elle değiştirilebilir. Türkiye arayüzü Türkçe, Avrupa ve ABD İngilizcedir. Her çeşit ve her bölgesel tarif kapsanmıyor.

- [ ] Gerçek Android telefonda Google ve e-posta girişlerini, doğrulama e-postasını, parola sıfırlamayı ve hesap geçişini sınayın.
- [ ] Dağıtılmış Gemini işlevini bilinen gramajlı bir tabak ve boş bir görüntüyle deneyin. Gram düzeltmesini, kaydetmeyi, geri almayı ve kota uyarısını doğrulayın.
- [ ] Bildirim izni açık ve kapalıyken antrenman, ekran kilidi, GPS, pil tasarrufu, orucu duraklatma ve sıfırlama davranışlarını kontrol edin.
- [ ] Yayından önce gizlilik açıklamalarını, hesap ve veri silme akışını, güvenli yerel depolamayı, sunucu maliyet sınırlarını ve App Check korumasını tamamlayın.
- [ ] Eksik Türkiye ve Avrupa ürünlerini kaynak kimliği, çiğ veya pişmiş bilgisi, porsiyon, Türkçe ve İngilizce ad, takma adlar ve doğru kategoriyle ekleyin. `test/product_test.dart` içindeki kapsam ve filtre kontrollerini güncelleyin. Hazır tarifleri gramajlı reçeteyle, ambalajlı gıdaları ürün etiketiyle doğrulayın.
