# Calora geliştirme ve test notları

## Günlük kayıtlar

- Yeni bir profil boş günlükle başlar. Önceki sürümün seed_ kimlikli örnek öğünleri hesaplara katılmaz. Diğer öğünlerin tarihleri korunur.
- Eski su ve yakım toplamlarının tarihi yoktu. İlk açılış gününe bir kez aktarılırlar. Bu değerler eski örnek miktarları içerebilir. Kullanıcının girdiği miktarları yanlışlıkla silmemek için otomatik çıkarma yapılmaz.
- Son yedi günün grafikleri yerel takvimi kullanır. Sıfır, uygulamaya miktar girilmediği anlamına da gelebilir. 14 günlük görünüm en az bir öğün kaydedilen günleri sayar.
- Oruç sayacı başlangıç zamanından hesaplanır. Duraklatıp devam etmek veya duraklatılmış sayacı sıfırlamak mümkündür.

## Test kapsamı

Flutter 3.50.3 ile `flutter analyze` ve `flutter test` çalıştırılır. Telefon düzeni testleri Flutter SDK içindeki Roboto yazı tipini kullanır.

| Alan | Kontrol |
| --- | --- |
| Günlük | Yıl değişimi, yeniden açma, eski kayıtları aktarma, silme ve geri alma |
| Oruç | Yeniden açma, duraklatma, sürdürme, sıfırlama |
| GPS | Sinyal yokluğu, örnek konum akışı, duraklatma, akış hatası, bitirme |
| Arayüz | Sekmeler, su ekleme, ayran arama, kahvaltıya ekleme, geri alma ve profil |

Görsel inceleme Flutter test ortamında 320×568 ve 390×800 Türkçe açık tema, 360×800 İngilizce koyu tema ile yapıldı. Kurulum, özet, koşu, fotoğraf, oruç, analiz, su, besin arama, profil, Pro ve koşu kilidi incelendi. Test ortamı bazı emojileri kare olarak gösteriyor.

## Sonraki sürüm için öncelikler

1. **Android cihaz testi.** Konum izni reddi, GPS kaybı, ekran kilidi, arka plana geçiş ve gerçek rota mesafesini sınayın. Kamerayı ve galeriyi hem izin vererek hem reddederek deneyin. Koşu ekranındaki zemin şematiktir. Harita sağlayıcısı bağlı değildir.
2. **Hedeflerin kişiselleştirilmesi.** Hesaplayıcı 29 yaş ve 1,45 aktivite katsayısı varsayıyor. Kullanıcıdan yaş ve hareket düzeyi alın. Egzersiz kalorilerinin iki kez hesaba katılmasını önlemek için günlük aktivite katsayısını ve kayıtlı egzersizleri birlikte değerlendirin.
3. **Günlük düzeltmeleri.** Su için geri alma ve geçmiş gün düzenleme ekleyin. Kayıtlar büyüdükçe tüm günlüğü tercihlere yazmak yerine tarih indeksli yerel veritabanına taşıyın.
4. **Entegrasyonlar.** Fotoğraf analizi, bildirimler, Health Connect ve ödeme henüz bağlı değil. Fotoğraf analizinde porsiyonu kullanıcı doğrulamadan öğün kaydetmeyin. Cihaz dışına görsel göndermeden önce açık izin alın.
