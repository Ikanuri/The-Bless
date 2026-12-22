# The Bless

**Kalender 3 in 1** untuk Android, sepenuhnya offline: kalender ala Google Calendar, ekspor ke Excel,
dan catatan teks polos. Tanpa server, tanpa akun, tanpa iklan. Semua data tersimpan di HP Anda.

Seluruh antarmuka berbahasa Indonesia.

## Fitur

### Kalender
- Tampilan **Jadwal, Hari, Minggu, dan Bulan**, dengan logika yang mengikuti Google Calendar.
- Acara berjam dan **acara seharian**, termasuk acara lintas hari.
- **Acara berulang** (harian, mingguan, bulanan, tahunan, dan aturan kustom seperti "Jumat kedua tiap bulan"),
  dengan pilihan ubah atau hapus *hanya ini*, *ini dan seterusnya*, atau *semua*.
- Warna per acara, lokasi, dan deskripsi.
- Tema terang, gelap, atau mengikuti sistem; minggu bisa dimulai Senin, Minggu, atau Sabtu.

### Pengingat
- Notifikasi dengan **alarm tepat waktu**, tetap berbunyi setelah HP di-restart.
- Layar **Cek Keandalan Pengingat**: memeriksa izin, alarm, saluran notifikasi, dan penghemat baterai,
  lengkap dengan panduan per merek HP dan tombol uji notifikasi.

### Tugas
- Daftar tugas yang bisa dicentang, dengan tenggat tanggal dan jam opsional. Tampil di tampilan berjam sebagai blok merah muda (selesai: memudar dan dicoret) dan chip "N tugas" untuk yang tanpa jam. Belum ada pengingat tugas.

### Catatan
- Catatan teks polos dengan pencarian, sematan, dan keterkaitan opsional ke sebuah tanggal.

### Ekspor, impor, dan cadangan
- **Excel (`.xlsx`)** dengan lembar "Event", "Catatan", dan "Tugas".
- **Impor dan ekspor `.ics`**, kompatibel dengan Google Calendar: untuk memindahkan acara lama tanpa
  sinkronisasi akun. Impor ulang tidak menggandakan acara.
- **Cadangan dan pulihkan** seluruh data (acara, pengingat, catatan) dalam satu berkas.

### Widget
- Widget layar utama **Agenda** yang menampilkan acara terdekat.

## Pasang

Unduh APK dari halaman **Actions** di GitHub (artifact pada run terbaru di `main`) atau dari rilis, lalu
pasang di HP. Perlu Android 8.0 (API 26) atau lebih baru.

Catatan: APK dari CI hanya ditandatangani kunci rilis bila secret penandatanganan sudah diatur di
repositori; bila belum, APK memakai kunci debug dan tidak bisa menimpa APK bertanda tangan rilis.

## Pengembangan

Dibangun dengan [Flutter](https://flutter.dev) 3.50 dan [Drift](https://drift.simonbinder.eu) (SQLite).

```
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64
```

Cara membuat APK rilis, penandatanganan, dan aturan versi ada di [`docs/RILIS.md`](docs/RILIS.md).

### Struktur singkat

| Folder | Isi |
|--------|-----|
| `lib/core/` | Zona waktu, mesin aturan ulang (RRULE), format, tema, pengaturan |
| `lib/data/` | Database, repositori acara dan catatan, penjabaran seri berulang |
| `lib/features/` | Layar: kalender, catatan, setelan |
| `lib/reminders/` | Perencana dan penjadwal pengingat, platform Android, pengisian ulang latar belakang |
| `lib/io/` | Codec `.ics`, ekspor Excel, cadangan |
| `lib/widget/` | Data untuk widget layar utama |
| `test/` | Tes unit dan widget; dijalankan di tiga zona waktu pada CI |

### Alur kerja

- Branch kerja dan pull request menjalankan analisis kode dan tes saja.
- Setelah perubahan masuk ke `main`, CI juga membangun APK dan mengunggahnya sebagai artifact.

## Status

Versi **0.1.0**, rilis pertama. Ketepatan alarm di berbagai merek HP, impor dari berkas Google Calendar
sungguhan, dan widget masih perlu diuji di perangkat nyata sebelum 1.0.0.

## Batasan yang diketahui

- Tampilan Jadwal belum bisa digulir ke sebelum awal bulan yang sedang dilihat.
- Aturan ulang yang belum didukung (mis. `BYWEEKNO`) diimpor sebagai acara tunggal dan dilaporkan.
- Catatan dan tugas hanya masuk ke Excel dan cadangan, bukan `.ics`.
- Hanya Android.
