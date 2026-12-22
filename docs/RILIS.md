# Membuat APK rilis The Bless

## Kunci penandatanganan

APK rilis ditandatangani dengan kunci yang **tidak ada di repositori** (sengaja diabaikan git):

- `android/app/the-bless-release.jks`: berkas keystore
- `android/key.properties`: kata sandi dan nama alias

**Simpan keduanya di tempat aman (di luar repositori, mis. pengelola kata sandi atau penyimpanan pribadi).**
Kunci yang sama wajib dipakai di setiap rilis; bila hilang, versi baru tidak bisa dipasang menimpa versi
yang sudah terpasang (harus uninstall dulu, dan data lokal hilang kecuali sudah dicadangkan).

Tanpa `key.properties`, Gradle otomatis memakai kunci debug: build tetap jalan, tetapi APK-nya hanya
untuk uji dan tidak bisa menimpa APK bertanda tangan rilis.

## Membangun

```
flutter build apk --release --target-platform android-arm64
```

Hasil: `build/app/outputs/flutter-apk/app-release.apk`. Untuk HP lama 32-bit tambahkan
`android-arm`; untuk semua ABI sekaligus gunakan `--split-per-abi`.

## Versi

Format di `pubspec.yaml`: `version: MAJOR.MINOR.PATCH+KODE` (contoh `0.1.0+2`).

- **Nama versi mengikuti [semver](https://semver.org/lang/id/)**, yang dilihat pengguna.
  - MAJOR: perubahan yang merusak data atau butuh tindakan pengguna (mis. format cadangan tidak lagi kompatibel).
  - MINOR: fitur baru.
  - PATCH: perbaikan bug.
  - Selama masih `0.x`, aplikasi dianggap belum stabil: MINOR boleh memuat perubahan besar. `1.0.0` dirilis
    setelah dipakai nyata dan alarm, impor, dan cadangan terbukti andal di perangkat.
- **Kode (angka setelah `+`) wajib naik 1 di setiap APK yang dibagikan.** Android menolak memasang
  APK berkode sama atau lebih kecil menimpa yang terpasang. Kode tidak pernah diturunkan walau nama versi berubah.
- Skema database (`schemaVersion`) dan format cadangan (`kBackupFormat`) bernomor sendiri dan tidak harus
  sama dengan versi aplikasi. Ubah skema selalu disertai migrasi dan tes migrasi.
- Tag git untuk rilis berbentuk `vMAJOR.MINOR.PATCH` dan harus cocok dengan `version:` di `pubspec.yaml`.

### Riwayat

| Versi | Kode | Catatan |
|-------|------|---------|
| 0.1.0 | 2    | Rilis pertama: kalender, acara berulang, pengingat, catatan, ekspor Excel, impor/ekspor `.ics`, cadangan, widget. (Kode 1 dipakai APK uji berlabel 1.0.0 sebelum penomoran ini; kode 2 agar bisa menimpanya.) |

## Widget layar utama

Widget "Agenda The Bless" membaca agenda terdekat yang ditulis aplikasi setiap selesai sinkronisasi
pengingat (juga oleh pengisian ulang latar belakang tiap 12 jam). Pasang lewat menu widget di layar utama.
| 0.1.1 | 3    | Perbaikan: aplikasi menampilkan layar hitam saat dibuka (ikon notifikasi dibuang pemangkas resource di build rilis). Kegagalan pengingat saat startup kini tidak lagi menghalangi aplikasi terbuka. |
| 0.2.0 | 4    | Fitur: tampilan "3 hari" dan "Kustom" (2 sampai 7 hari), lencana nomor minggu, petak jam membulat. Dua pilihan baru di Setelan (nomor minggu, petak membulat). |
| 0.2.1 | 5    | Catatan: tanggal dan hari wajib dan tampil di daftar (catatan lama diisi tanggal pembuatannya, skema v4); menu urutkan (terakhir diubah, tanggal terbaru/terlama, judul A–Z). |
| 0.3.0 | 6    | Fitur: Tugas (tab baru; centang, tenggat tanggal dan jam opsional; tampil di kalender berjam sebagai blok merah muda, tugas selesai memudar dan dicoret; chip "N tugas"). Skema database v5, cadangan format 2, lembar "Tugas" di Excel. Pengingat tugas belum ada. |
| 0.3.1 | 7    | Tugas berjam dan acara pada jam sama kini berdampingan (tidak saling menutup); ketuk petak kosong di kalender menawarkan Acara atau Tugas. |
