# Laporan Praktikum Mobile Programming — Country Explorer (UAS)

Repositori ini berisi kumpulan materi, latihan, tugas praktikum (**Modul 1–13**), proyek **UTS**, dan aplikasi **UAS Country Explorer** bertema visual *Coastal Journey* untuk mata kuliah **Mobile Programming** menggunakan *framework* [Flutter](https://flutter.dev/).

- `lib/main.dart` menjalankan **Menu Modul** yang memuat seluruh **Modul 1–13**, **UTS**, dan **UAS Country Explorer**.
- Aplikasi **UAS Country Explorer** dapat dibuka dari Menu Modul (*UAS → Country Explorer*) atau dijalankan langsung lewat `flutter run -t lib/UAS/main.dart --dart-define-from-file=env.json`.
- Aplikasi **UTS** dapat dijalankan langsung lewat `flutter run -t lib/UTS/main.dart`.

---

## Unduh Aplikasi (APK Android Release)

APK release universal (Android) tersedia di halaman **GitHub Releases** agar repositori tetap ringan dan mudah diunduh langsung tanpa perlu melakukan build ulang:

- **Unduh APK Terbaru:** [GitHub Releases — Country Explorer (UAS)](https://github.com/SRzeyn22/Mobile-Programming-Proggress/releases/latest)
- **File:** `app-release.apk` (universal, minSdk 24 / Android 7.0+, versi `1.0.0+1`)

> **Catatan instalasi:** Karena APK didistribusikan langsung di luar Google Play Store untuk kebutuhan pengumpulan UAS, aktifkan izin *Install unknown apps / Sumber tidak dikenal* saat memasang di perangkat Android.

---

## Struktur Direktori

```text
Mobile-Programming-Proggress/
├── android/               # Konfigurasi proyek platform Android (manifest, notifikasi, desugaring)
├── ios/                   # Konfigurasi proyek platform iOS
├── lib/                   # Kode utama aplikasi (Dart)
│   ├── Modul-1 .. Modul-13/
│   ├── UTS/               # Aplikasi Country Explorer versi UTS
│   ├── UAS/               # Aplikasi Country Explorer versi UAS (Coastal Journey)
│   └── main.dart          # Entry point utama (Menu Modul 1–13, UTS, & UAS)
├── assets/                # Asset gambar dan ikon
│   ├── icon/
│   └── images/
├── test/                  # 173 unit test & widget test terotomatisasi
├── env.example.json       # Template konfigurasi Unsplash Access Key
├── pubspec.yaml           # Manajer dependensi & konfigurasi paket
└── README.md              # Dokumentasi proyek
```

---

## Fitur UAS (Country Explorer — "Coastal Journey")

- **Autentikasi & Profil Akun:** Registrasi, login, logout, pengelolaan sesi tersimpan, serta isolasi penuh data **Favorit**, **My Travel List**, dan **notifikasi pengingat** antar akun pengguna.
- **Home (Jelajahi Negara):** Kartu editorial dengan foto destinasi Unsplash, badge bendera bergaya *glassmorphism*, tombol favorit langsung pada kartu, pencarian negara/ibu kota, filter kawasan dengan jumlah dinamis, serta pengurutan daftar.
- **Detail Negara:** Informasi lengkap dari REST Countries API, foto destinasi beserta atribusi fotografer Unsplash, serta aksi favorit.
- **My Travel List:**
  - CRUD catatan perjalanan dengan penyimpanan lokal per akun (`shared_preferences`) dan sinkronisasi demo REST API (`JSONPlaceholder`).
  - Filter status (**Semua**, **Ingin Dikunjungi**, **Sudah Dikunjungi**) dengan jumlah dinamis dan kartu statistik (*progress ring*).
  - **Form Catatan (2 Tab):** *Detail Perjalanan* (judul, metode lokasi GPS dengan mini-map / manual, status, tanggal rencana & tanggal aktual kunjungan, panel **Tanggal & Waktu Pengingat** dua kolom) serta *Album Foto* (hingga 8 foto dari galeri/kamera dengan pratinjau penuh).
  - **Pengingat Multi-Tanggal & Waktu Custom (`HH:mm:ss`):** Kalender multi-tanggal (`table_calendar`), pemilih waktu bottom sheet dengan roda **Jam, Menit, dan Detik**, validasi otomatis tanggal/waktu lewat, serta notifikasi lokal Android (`flutter_local_notifications`, exact alarm dengan fallback inexact, timezone lokal, dan `BootReceiver`).
- **Favorit:** Daftar negara favorit terisolasi per akun dengan tampilan *empty state*.
- **World Map:** Peta interaktif berbasis `flutter_map` & OpenStreetMap dengan filter status perjalanan, penanda koordinat aktual/custom, dan kartu detail destinasi.
- **Lokasi Saya (Modul XII):** Deteksi GPS (`geolocator`) + *reverse geocoding* (`geocoding`), peta lokasi, salin alamat, serta penanganan izin & error GPS. *(Reverse geocoding berjalan di Android/iOS, bukan di browser.)*

---

## Cara Menjalankan Proyek

### 1. Prasyarat
- [Flutter SDK](https://docs.flutter.dev/get-started/install) terinstal.
- [Git](https://git-scm.com/) terinstal.
- Editor (VS Code / Android Studio) dan perangkat Android / emulator / Chrome.

### 2. Langkah-langkah
1. **Clone Repositori**
   ```bash
   git clone https://github.com/SRzeyn22/Mobile-Programming-Proggress.git
   cd Mobile-Programming-Proggress
   ```

2. **Unduh Dependensi**
   ```bash
   flutter pub get
   ```

3. **Konfigurasi Foto Unsplash (Opsional)**
   Access Key Unsplash **tidak** ditulis di source code. Tanpa Access Key, aplikasi tetap berjalan normal dengan fallback visual.
   - Salin `env.example.json` menjadi `env.json` (diabaikan oleh `.gitignore`), lalu isi **Access Key** Anda:
     ```json
     {
       "UNSPLASH_ACCESS_KEY": "ACCESS_KEY_ANDA"
     }
     ```
   - Jalankan Menu Modul atau langsung aplikasi UAS:
     ```bash
     # Menjalankan Menu Modul (Modul 1-13, UTS, UAS)
     flutter run --dart-define-from-file=env.json

     # Menjalankan langsung UAS Country Explorer
     flutter run -t lib/UAS/main.dart --dart-define-from-file=env.json
     ```
   - Build APK Release universal (langsung menjalankan UAS):
     ```bash
     flutter build apk --release -t lib/UAS/main.dart --dart-define-from-file=env.json
     ```
   *(Catatan keamanan: gunakan hanya **Access Key**, bukan Secret Key; jangan pernah melakukan commit file `env.json`.)*

4. **Jalankan Analisis & Pengujian**
   ```bash
   flutter analyze
   flutter test
   ```
   *(Status terverifikasi: `flutter analyze` bersih tanpa masalah dan `173/173` pengujian lulus.)*

---

- **Bahasa Pemrograman:** [Dart](https://dart.dev/)
- **Framework:** [Flutter](https://flutter.dev/)
- **GitHub:** [@SRzeyn22](https://github.com/SRzeyn22)
