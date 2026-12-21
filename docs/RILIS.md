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

Naikkan `version:` di `pubspec.yaml` (angka setelah `+` adalah versionCode) pada setiap rilis baru.

## Widget layar utama

Widget "Agenda The Bless" membaca agenda terdekat yang ditulis aplikasi setiap selesai sinkronisasi
pengingat (juga oleh pengisian ulang latar belakang tiap 12 jam). Pasang lewat menu widget di layar utama.
