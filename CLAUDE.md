# The Bless: panduan untuk Claude

Aplikasi Android offline "Kalender 3 in 1": kalender ala Google Calendar, ekspor Excel, catatan teks polos.
Flutter 3.50, Drift (SQLite), tanpa server dan tanpa akun. Deskripsi lengkap ada di `README.md`.

## Cara kerja dengan pemilik proyek

- **Balas dalam bahasa Indonesia.** Seluruh antarmuka aplikasi juga Indonesia saja.
- **Kerjakan per tahap, hanya setelah ada aba-aba** ("Lanjut tahap N"). Jangan mulai membangun saat
  pemilik masih berdiskusi. Rencana tahap 1 sampai 7 sudah selesai (rilis 0.1.0).
- **Jangan push ke `main` atau membuat PR kecuali diminta secara eksplisit.** Pekerjaan harian ada di
  branch kerja (sekarang `claude/scaffold-flutter`). Izin sekali tidak berlaku untuk permintaan berikutnya.
- Jujur soal verifikasi: aplikasi belum pernah dijalankan di perangkat dari sesi cloud. Tes otomatis dan
  build tidak membuktikan alarm, pemilih berkas, atau widget bekerja di HP. Katakan itu, jangan mengklaim.
- Jangan masukkan nama atau email pemilik ke permintaan ke layanan luar.
- Berkas kunci (`android/app/*.jks`, `android/key.properties`) **tidak boleh** masuk git atau diunggah
  ke GitHub oleh Claude. Pemilik yang mengatur secret CI sendiri.

## Perintah

```
flutter pub get
flutter analyze                  # harus "No issues found"
flutter test                     # jalankan di tiga zona waktu (lihat bawah)
dart run build_runner build --delete-conflicting-outputs   # setelah ubah skema Drift; database.g.dart ikut di git
flutter build apk --release --target-platform android-arm64
```

Tes selalu dijalankan di tiga zona waktu, karena bug zona waktu pernah lolos di satu zona saja:

```
for tz in UTC Asia/Jakarta America/Los_Angeles; do TZ=$tz flutter test; done
```

Lingkungan sesi cloud: toolchain ada di `/tmp/tools` (hilang bila sesi di-reset). Ekspor sebelum build:
`ANDROID_SDK_ROOT=/tmp/tools/android-sdk ANDROID_HOME=/tmp/tools/android-sdk PATH=/tmp/tools/flutter/bin:$PATH`.
Proxy Maven kadang membalas 429; ulangi build dengan jeda ±75 detik (maks. beberapa kali).

## Konvensi kode

- **Impor `package:material_ui/material_ui.dart`**, bukan `flutter/material.dart` (usang di 3.50 dan membuat
  nama seperti `Icons` ambigu). Lokalisasi: `GlobalMaterialLocalizations.delegates` (jamak).
  `FontLoader` dan sejenisnya harus diimpor dari `flutter/services.dart`.
- Komentar dan teks UI berbahasa Indonesia.
- Perubahan skema Drift: naikkan `schemaVersion`, tulis migrasi, dan tulis tes migrasinya.
  Format cadangan (`kBackupFormat`) bernomor sendiri.

## Model data dan jebakan waktu

- Acara berjam: `startUtc`/`endUtc` instan UTC plus `tzid` (nama IANA). Acara seharian: tanggal murni
  tengah malam UTC, akhir **eksklusif**.
- **Drift mengembalikan `DateTime` lokal.** Selalu `.toUtc()` sebelum membaca y/m/d dari nilai naif atau tanggal
  seharian, kalau tidak, tanggal bergeser di zona barat (bug ini pernah terjadi).
- **`instantOf` harus mengembalikan `DateTime` biasa, bukan `TZDateTime`** (`toLocal()` pada `TZDateTime`
  memakai zona paket timezone, yaitu UTC, bukan zona perangkat).
- Kunci kemunculan seri = waktu dinding naif dalam detik epoch (`keyOf`). Perubahan satu kemunculan = baris
  `Events` terpisah dengan `masterId` + `recurrenceId` dan uid `'${uid induk}#${kunci}'`; saat ekspor `.ics`
  dipetakan kembali ke UID induk dan `RECURRENCE-ID`. Pengecualian disimpan di `exdates` induk.
- Mesin RRULE ditulis sendiri (`lib/core/recurrence.dart`); bagian yang tidak didukung (mis. `BYWEEKNO`)
  membuat `tryParse` mengembalikan null, dan impor melaporkannya sebagai peringatan.
- Pengingat acara seharian: `menit = hariSebelum * 1440 - 540` (hari-H pukul 09.00 bernilai -540).
- Pengingat: jendela bergulir (150 pengingat, 60 hari) disinkronkan idempoten terhadap notifikasi terjadwal;
  ID cadangan 1 dan 2 untuk tombol uji. Detail ada di `lib/reminders/`.

## Tes

- Gunakan `AppDatabase.forTesting(NativeDatabase.memory())` (menghindari timer tersisa).
- Tes widget yang menyentuh Drift butuh `tester.runAsync(...)` agar I/O sungguhan berjalan.
- **Resource Android yang dirujuk lewat nama teks dari Dart wajib dilindungi di `android/app/src/main/res/raw/keep.xml`.**
  Pemangkas resource build rilis membuangnya, dan plugin melempar galat sebelum `runApp()` (layar hitam; pernah terjadi
  pada ikon notifikasi). Tes Dart tidak menangkap ini: setelah membangun APK rilis, periksa `aapt2 dump resources`.
- Inisialisasi di `main()` yang bersifat tambahan (pengingat, dsb.) harus dibungkus try/catch; kegagalan tidak boleh
  menghalangi `runApp()`.
- Satu `FloatingActionButton` per tab perlu `heroTag` unik karena tab disusun dalam `IndexedStack`.

## Mockup UI

Untuk perubahan tampilan, **potret UI sungguhan** dengan `tools/mockup.sh`, bukan menggambar tiruan:

```
tools/mockup.sh init-flutter     # sekali; membuat test/prototype/proto_shots_test.dart (sudah ada)
tools/mockup.sh flutter [nama]   # potret semua atau satu prototipe -> build/mockup/*.png
```

Aturan:
- Lebar 360 dp, **minimal tiga keadaan**: biasa, ekstrem (mis. `textScale: 1.6` atau data terpanjang), dan gelap.
- Overflow atau galat render = **GAGAL**; perbaiki sebelum menyebut selesai.
- Layar yang butuh data memakai `AppDatabase.forTesting` dengan data contoh. Stream Drift tidak berjalan di jam
  palsu harness, jadi pakai widget statis atau data awal; layar yang bergantung pada stream perlu penyesuaian.
- Hasilnya gambar diam. Gerak, keyboard (IME), dan perilaku di perangkat dinilai di HP.
- Tes prototipe bertag `prototype` dan dikecualikan dari CI (`--exclude-tags prototype`).
- Mode `web` pada skrip tidak relevan untuk aplikasi ini.

## Rilis dan versi

- Semver pada nama versi, dan kode versi (angka setelah `+` di `pubspec.yaml`) wajib naik 1 di setiap APK
  yang dibagikan. Aturan lengkap dan riwayat: `docs/RILIS.md`. Versi sekarang 0.3.0+6.
- Tag git `vMAJOR.MINOR.PATCH` harus cocok dengan `version:` di `pubspec.yaml`.
- CI (`.github/workflows/ci.yaml`): branch kerja dan PR hanya analisis dan tes tiga zona; APK hanya dibangun
  setelah masuk ke `main`. Perubahan `*.md` dan `docs/` tidak memicu CI.
