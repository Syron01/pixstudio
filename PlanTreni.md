PlanTreni — Çizim sistemi tam denetimi (Faz H)

Değer: Kullanıcı, Play Store öncesi çizim deneyiminin her araçta hatasız ve akıcı olmasını istiyor.
Kapsam: fırça/kalem, dabs, dolgu, seçim, dönüştürme, şekiller, metin, filtreler, cetvel/simetri, katman/kare, undo, jestler, performans.

Akış:
app.dart → editor_screen.dart → canvas_view.dart → editor_controller.dart → engine/{brush,dabs,fill,filters,selection,transform,rulers,document} → core/{raster,stroke,blend,colorx}

Sahiplik: tek ajan (ben). Aynı dosyaya paralel yazım yok.
[x] Ortam: 1.3.0+4 AAB + Firebase bitti (önceki tur)
[x] Denetim: controller + canvas + engine + paneller okundu
[x] Hata listesi (aşağıda, kanıtlı)
[x] Düzeltmeler (B1-B11, B15/16, B33/34, B56/57, B58 — tümü kodda)
[x] Testler: test/drawing_bugs_test.dart — 6/6 geçti, süit 300/300
[x] analyze 0 (temiz)
[x] Emülatör duman testi: çizim + Parlaklık filtresi + geri al + galeri küçük resmi tazeleme (1.3.0+5 build)
[x] 1.3.0+5 AAB galeri düzeltmesiyle derlendi, jar verified (versionCode 5)

Faz I — ibisPaint eşitleme (1.3.0+6):
[x] Kement doldur + kement sil (özel araçlar)
[x] Kova: dışını doldur (surrounding) + doldurarak sil (bucket eraser)
[x] Sihirli değnek: tüm tuval (global) modu
[x] Seçim: genişlet / daralt (expand/contract)
[x] Şekiller: çokgen, yuvarlak dikdörtgen, ok, konuşma balonu (+kenar/köşe ayarı)
[x] Filtre: Ton eğrisi (gölge/orta ton/açık ton)
[x] Testler: ibis_parity_test.dart 9/9, süit 309/309, analyze 0
[x] Emülatör doğrulaması: Kementle doldur çalıştı (kapalı döngü doldu), araç menüsünde TR etiketler, Ton eğrisi filtrede, 8 şekil türü kaydırılabilir satırda
[x] 1.3.0+6 APK masaüstünde (PixStudio-1.3.0-build6.apk) + AAB jar verified

Faz J — Sıvılaştırma + katman yardımcıları (1.3.0+8):
[x] Sıvılaştırma kalemi: İt / Burgu / Sıkıştır / Şişir (engine/liquify.dart applyLiquifyDab)
[x] Liquify undo: tam katman yakalama, iptal orijinali geri yükler, 33ms dab kısıtı
[x] Tuvalden katman ekle (composite kopyası, yapı undo'su)
[x] Katmanı PNG kaydet (Menü → Katmanı PNG kaydet)
[x] Testler: liquify_test.dart 4/4 + liquify_ui_test.dart 1/1 (panel + düğmesi), süit 314/314, analyze 0
[x] Emülatör doğrulaması: Eylemler→Araçlar→Sıvılaştırma; Boyut 298 + Güç 1 ile X çizimi İt modunda görünür büküldü; undo orijinali birebir geri getirdi
[x] 1.3.0+8 APK masaüstünde (PixStudio-1.3.0-build8.apk, sha256 f5f0e725…9f1f) + AAB jar verified (versionCode 8)
[ ] Ertelenen büyük başlıklar: katman klasörleri, vektör katman, screentone/çerçeve bölücü, ayar katmanları, özel fırça oluşturma/dışa aktarma, video modu + ses

Kanıtlı hatalar:
B1 flow ayarı ölü (dabs _buildDab flow kullanmıyor)
B2 applyFilter çift çalışabilir, geri bildirim yok
B3 kırpma (clipping): tuval ve composite() taban katmanı iki kez çiziyor
B4 Çizgi + "Şekli doldur" hiçbir şey çizmiyor (fill style + drawLine)
B5 Fotoğraf içe alma UI iş parçacığında decode + piksel-piksel dönüşüm (donma)
B6 Uzun basma damlalığı iptalde rengi uyguluyor (parmak kaldırma vs cancel)
B7 Timelapse her 120ms görünür katmanları UI'da klonluyor (donma)
B8 Toast'lar çevrilmiyor (tr(context,_toast) yok; sözlükte eksikler)
B9 Damlalık sürüklemede her 50ms tam composite() (4K'da 33MB çöp)
B10 Seçim karıncaları tüm tuvali her karede yeniden boyatıyor
B11 QuickShape tutuşu başarısızsa zamanlayıcı yeniden kurulmuyor
B15/B16 Filtre/dolgu/sil/kes transform açıkken çalışıp dönüşümü bozuyor
B33/B34 Filtre/dolgu compute hataları yakalanmıyor
B56 Real-time stabilizer ucu kuyruğu flush edilmiyor (çizgi erken bitiyor)
B57 Boş katmana filtre sessizce hiçbir şey yapmıyor ('etkin katman boş' geri bildirimi yok)
B58 Galeri küçük resmi: düzenlemeden dönüşte eski görsel (yol anahtarlı FileImage önbelleği; Image.memory ile taze bayt)

Faz K — Derin çizim denetimi (2026-11-19):
[x] 15 ek bulgu tek geçişte düzeltildi: kırpma tek kural (tuval/composite/dışa aktarım), değnek/dolgu/proje decode/soğan zarı arka plan isolate, seçim maskesi GPU önbelleği, filtre/dolgu/şekil/yazı katman sürüm koruması, moveLayer aktif indeks, pano ayrımı, flatten/import hafif undo, fromImage RGBA sabitleme, filtre/dolgu sırasında çizim kilidi, canlı iz seçim+alfa kilidi maskesi, transform kırpma önizlemesi, QuickShape×damlalık çakışması, ölü kod temizliği
[x] l10n çift anahtar düzeltildi; süit 314/314, analyze 0
[x] JDK yeniden kuruldu (Temurin 17: C:\Users\theay\jdk\jdk-17.0.21+9, flutter config --jdk-dir)
[x] 1.3.0+10 APK masaüstünde (PixStudio-1.3.0-build10.apk, sha256 4db15abb…1012), apksigner doğrulandı (versionCode 10)
