# Debarcode

![Flutter](https://img.shields.io/badge/Flutter-Android%20%7C%20Web%20%7C%20Windows-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-%5E3.12.2-0175C2?logo=dart&logoColor=white)
![Cloudflare Workers](https://img.shields.io/badge/Cloudflare%20Workers-KV%20Redirect-F38020?logo=cloudflare&logoColor=white)

Debarcode adalah aplikasi mobile berbasis Flutter untuk mengonversi berkas (PDF, foto, dokumen Word, dan presentasi PowerPoint) serta tautan panjang menjadi QR Code yang dapat dikustomisasi dan tautan ringkas. Aplikasi ini berjalan tanpa iklan, tanpa paywall saat menyimpan gambar QR, dan tanpa keharusan mendaftar akun.

---

## Fitur Utama

### Konversi Berkas ke QR Code
Mendukung pemilihan berkas tunggal untuk format PDF, gambar (`.jpg`, `.jpeg`, `.png`, `.webp`), dokumen teks/Word (`.doc`, `.docx`, `.txt`, `.rtf`), dan presentasi (`.ppt`, `.pptx`). Berkas diunggah ke layanan penyimpanan sementara tanpa registrasi, lalu tautan aksesnya langsung dirender menjadi QR Code.

### Unggah Kumpulan Foto (Batch)
Pengguna dapat memilih banyak foto sekaligus dalam satu sesi. Setiap foto diproses secara berurutan dengan indikator progres per berkas, menghasilkan QR Code tersendiri per foto pada layar hasil, disertai tombol untuk menyalin atau membagikan seluruh tautan sekaligus.

### Kompresi Foto Mode Cepat
Foto beresolusi tinggi dari kamera ponsel umumnya berukuran besar sehingga memperlambat proses unggah pada jaringan seluler. Mode Cepat mengoptimalkan gambar secara otomatis di background isolate agar ukurannya jauh lebih ringan tanpa mengurangi ketajaman saat dibuka di layar ponsel. Sakelar pengatur tersedia langsung pada kartu unggah apabila pengguna membutuhkan berkas asli tanpa kompresi.

### Pemendek Tautan dan Alias Kustom
Menyediakan pemendek URL yang terhubung ke backend Cloudflare Worker pribadi berbasis Cloudflare KV. Pengguna dapat mengisi alias kustom atau membiarkannya kosong agar sistem menghasilkan 5 karakter acak otomatis. Hasil tautan ringkas dapat langsung disalin, diuji buka, atau dilanjutkan menjadi QR Code.

### Kustomisasi dan Ekspor Matriks QR Murni
Pada layar hasil, pengguna dapat mengganti warna matriks QR (5 pilihan warna), mengubah bentuk sudut dan modul titik (kotak klasik atau bulat), serta menambahkan teks keterangan pratinjau di layar. Saat tombol simpan ditekan, sistem hanya mengekspor area matriks QR bersih beresolusi tinggi langsung ke galeri ponsel.

### Riwayat Offline dan Navigasi Aman
Seluruh tautan dan QR yang dibuat tersimpan di penyimpanan lokal perangkat (maksimal 100 entri terbaru) sehingga tetap dapat diakses kembali saat offline. Di perangkat Android, menekan tombol kembali dari tab Riwayat atau Panduan akan mengembalikan pengguna ke tab utama terlebih dahulu sebelum menutup aplikasi.

---

## Arsitektur dan Alur Data

```mermaid
flowchart LR
    User["Pengguna di Aplikasi"] --> Choice{"Pilih Jenis Input"}
    Choice -->|"Berkas (PDF, Foto, Doc, PPT)"| ImageCheck{"Foto dan Mode Cepat?"}
    ImageCheck -->|"Ya (> 800 KB)"| Isolate["Kompresi Isolate (Max 2048px, JPEG 85%)"]
    ImageCheck -->|"Tidak atau Non-Gambar"| Upload["Unggah Berkas"]
    Isolate --> Upload
    Upload -->|"Utama"| Litterbox["Litterbox (Aktif 72 Jam)"]
    Upload -->|"Cadangan"| Tmpfiles["tmpfiles.org"]
    Litterbox --> QrGen["Render QR Code (qr_flutter)"]
    Tmpfiles --> QrGen

    Choice -->|"Tautan Panjang"| WorkerCheck{"Worker Terkonfigurasi?"}
    WorkerCheck -->|"Ya"| CFWorker["Cloudflare Worker (/api/shorten)"]
    CFWorker --> KV[("Cloudflare KV (LINKS)")]
    WorkerCheck -->|"Tidak (Tanpa Alias)"| Ulvis["ulvis.net Fallback"]
    CFWorker --> QrGen
    Ulvis --> QrGen

    QrGen --> Export["Simpan QR Murni ke Galeri (gal) / Bagikan"]
    QrGen --> History["Riwayat Lokal (SharedPreferences, Maks 100)"]
```

---

## Keputusan Teknis

1. **Kompresi di Background Isolate (`ApiService.optimizeImageBytes`)**  
   Operasi decode, resize proporsional (batas sisi terpanjang 2048px dengan interpolasi linear), dan re-encode dijalankan melalui `compute()` agar thread utama UI tetap responsif selama memproses kumpulan foto. Gambar di bawah 800 KB dilewati agar tidak mengalami kompresi berulang, sementara berkas PNG dengan saluran transparansi (`hasAlpha`) dipertahankan dalam format PNG.

2. **Tangkapan Matriks QR Murni (`QrResultScreen._capturePureQrPng`)**  
   Widget `QrImageView` dibungkus dalam `RepaintBoundary` terpisah (`_pureQrKey`) di dalam kartu pratinjau. Ketika pengguna menyimpan gambar, rasterisasi dilakukan pada rasio `4.0` pixelRatio dan ditulis langsung ke galeri melalui `Gal.putImageBytes`, sehingga tombol aksi dan elemen antarmuka lain tidak ikut terekspor.

3. **Mekanisme Cadangan Berjenjang (*Fallback*)**  
   Proses unggah berkas mengutamakan Litterbox (`litterbox.catbox.moe`) dengan masa retensi 72 jam dan beralih ke `tmpfiles.org` apabila terjadi kegagalan jaringan. Untuk pemendekan tautan, aplikasi mengutamakan Cloudflare Worker pribadi dan beralih ke API publik `ulvis.net` apabila Worker belum dikonfigurasi dan pengguna tidak meminta alias kustom.

4. **Pemisahan Konfigurasi Privat**  
   Alamat endpoint backend tidak ditulis statis di dalam kode sumber. `ApiService.getCloudflareWorkerUrl` memprioritaskan parameter build `--dart-define=CLOUDFLARE_WORKER_URL`, kemudian membaca aset lokal `assets/config/local_config.json` yang dikecualikan dari Git.

---

## Teknologi yang Digunakan

| Komponen | Paket / Layanan | Versi | Peran |
| :--- | :--- | :--- | :--- |
| Framework | Flutter & Dart SDK | `^3.12.2` | Antarmuka mobile dan logika aplikasi lintas platform |
| Generator QR | `qr_flutter` | `^4.1.0` | Rendering matriks QR dengan kustomisasi bentuk dan warna |
| Pengolah Gambar | `image` | `^4.13.1` | Decode, resize, dan re-encode foto di background isolate |
| Pemilih Berkas | `file_picker` | `^13.4.1` | Memilih berkas tunggal atau banyak foto dari penyimpanan perangkat |
| Klien HTTP | `http` | `^1.6.0` | Komunikasi multipart upload dan REST API ke Worker |
| Penyimpanan Galeri | `gal` | `^3.0.1` | Menyimpan gambar PNG hasil render QR langsung ke Galeri ponsel |
| Berbagi Sistem | `share_plus` | `^13.3.1` | Mengirim gambar QR dan daftar tautan ke aplikasi lain |
| Penyimpanan Lokal | `shared_preferences` | `^2.5.6` | Persistensi riwayat QR dan tautan secara offline di perangkat |
| Utilitas Sistem | `path_provider`, `url_launcher` | `^2.1.6`, `^6.3.3` | Akses direktori sementara dan membuka tautan di browser eksternal |
| Backend Shortener | Cloudflare Workers + KV | ES Module | Pembuatan slug acak/kustom dan pengalihan HTTP 302 |

---

## Struktur Proyek

```text
debarcode/
├── assets/
│   ├── config/
│   │   └── local_config.example.json   # Template konfigurasi URL Worker
│   └── images/
│       └── app_logo.png                # Ikon aplikasi
├── cloudflare-worker/
│   └── worker.js                       # Endpoint pemendek tautan dan redirect HTTP 302
├── lib/
│   ├── main.dart                       # Entry point dan konfigurasi SystemChrome
│   ├── models/
│   │   └── history_item.dart           # Model serialisasi data riwayat
│   ├── screens/
│   │   ├── home_screen.dart            # Navigasi tab, unggah tunggal/batch, pemendek tautan, riwayat
│   │   ├── qr_result_screen.dart       # Pratinjau QR, kustomisasi warna/bentuk, ekspor ke galeri
│   │   └── batch_result_screen.dart    # Daftar hasil QR kumpulan foto dan salin massal
│   ├── services/
│   │   ├── api_service.dart            # Kompresi isolate, unggah cloud, pemendek tautan
│   │   └── storage_service.dart        # Operasi CRUD riwayat lokal
│   └── theme/
│       └── app_theme.dart              # Palet warna, tipografi, dan tema Material 3
├── test/
│   └── widget_test.dart                # Widget test navigasi dan unit test utilitas layanan
└── pubspec.yaml
```

---

## Spesifikasi API Cloudflare Worker

Berkas [`cloudflare-worker/worker.js`](cloudflare-worker/worker.js) menyediakan dua rute utama dengan dukungan header CORS:

### 1. Memendekkan Tautan
- **Endpoint:** `POST /api/shorten`
- **Body Request (JSON):**
  ```json
  {
    "url": "https://contoh-tautan-panjang.com/formulir",
    "slug": "opsional-alias"
  }
  ```
  Apabila `slug` dikosongkan, worker otomatis membuat 5 karakter acak alfanumerik. Jika diisi, karakter di luar `[a-z0-9_-]` dibersihkan dan panjang minimal adalah 2 karakter.
- **Respons Sukses (`200 OK`):**
  ```json
  {
    "success": true,
    "shortUrl": "https://worker-anda.workers.dev/opsional-alias",
    "slug": "opsional-alias",
    "originalUrl": "https://contoh-tautan-panjang.com/formulir"
  }
  ```
- **Respons Validasi Gagal (`400 Bad Request`):** Mengembalikan `{ "success": false, "message": "..." }` apabila format URL tidak diawali `http` atau panjang alias kurang dari 2 karakter.

### 2. Pengalihan Tautan
- **Endpoint:** `GET /:slug`
- **Perilaku:** Mencari kunci `slug` di Cloudflare KV (`env.LINKS`) lalu mengalihkan dengan status HTTP `302` ke URL asli, atau mengembalikan HTTP `404` apabila tautan tidak ditemukan.

---

## Instalasi dan Konfigurasi Lokal

### Prasyarat
- Flutter SDK dengan dukungan Dart `^3.12.2`
- Android SDK beserta perangkat fisik atau emulator untuk pengujian debug

### Langkah Menjalankan

1. **Clone repositori dan unduh dependensi:**
   ```bash
   git clone https://github.com/muhammadbusiri-021/debarcode.git
   cd debarcode
   flutter pub get
   ```

2. **Deploy Backend Pemendek Tautan (Opsional):**
   - Buat Worker baru di dasbor Cloudflare Workers dan tempel isi berkas [`cloudflare-worker/worker.js`](cloudflare-worker/worker.js).
   - Buat **KV Namespace**, lalu tautkan ke Worker melalui menu *Settings -> Variables -> KV Namespace Bindings* dengan nama variabel persis **`LINKS`**.

3. **Atur URL Worker di Lokal:**
   Salin file template konfigurasi menjadi `assets/config/local_config.json` (file ini diabaikan oleh `.gitignore` sehingga tidak ikut terunggah saat commit):
   ```bash
   cp assets/config/local_config.example.json assets/config/local_config.json
   ```
   Ubah isi `assets/config/local_config.json`:
   ```json
   {
     "cloudflareWorkerUrl": "https://nama-worker-anda.workers.dev"
   }
   ```
   Sebagai alternatif saat kompilasi atau CI, Anda juga dapat menyuntikkan URL langsung melalui flag `--dart-define`:
   ```bash
   flutter run --dart-define=CLOUDFLARE_WORKER_URL=https://nama-worker-anda.workers.dev
   ```
   Apabila langkah konfigurasi Worker dilewati, aplikasi tetap berjalan normal dengan layanan cadangan untuk pemendek tautan standar tanpa alias kustom.

4. **Jalankan aplikasi:**
   ```bash
   flutter run
   ```

---

## Pengujian dan Analisis Kode

Pastikan tidak ada peringatan analisis statis dan seluruh pengujian lolos sebelum melakukan commit:

```bash
flutter analyze
flutter test
```
