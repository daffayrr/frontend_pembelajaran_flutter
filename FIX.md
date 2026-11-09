# MISSION
Kamu adalah Expert Flutter Developer. Tugasmu adalah memperbaiki dua *bug* krusial terkait UX pengunduhan materi dan sinkronisasi UI pada halaman Dashboard/Jelajah. 

Fokus 100% pada kode Flutter. Backend sudah berjalan sempurna.

# EXECUTION INSTRUCTIONS

## 1. REFACTOR: INTERNAL DOWNLOAD & IN-APP READER
Pengguna tidak boleh terlempar ke eksternal *browser* atau aplikasi pembaca PDF luar. Materi harus diunduh ke penyimpanan internal aplikasi secara *background*, lalu dibuka menggunakan *screen* pembaca bawaan aplikasi.

**A. Instalasi Dependency Wajib:**
Pastikan package berikut ada di `pubspec.yaml`:
- `dio` (untuk proses unduh)
- `path_provider` (untuk mendapatkan `getApplicationDocumentsDirectory()`)
- `flutter_pdfview` atau `syncfusion_flutter_pdfviewer` (pilih salah satu yang paling stabil untuk membuat In-App PDF Reader).

**B. Buat Screen Baru (`pdf_viewer_screen.dart` atau Sejenisnya):**
- Buat sebuah `StatefulWidget` baru yang menerima parameter `String filePath`.
- Tampilkan file PDF tersebut secara *fullscreen* di dalam aplikasi menggunakan package PDF *viewer* yang sudah diinstal. Tambahkan *AppBar* sederhana dengan tombol kembali (Back).
- Pdf tidak discroll dari atas ke bawah namun dari kiri ke kanan seperi ebook pada umumnya

**C. Modifikasi Logika Tombol "Unduh Materi" (`detail_materi_screen.dart`):**
Hapus alur `url_launcher` atau `open_filex`. Ganti dengan alur berikut:
1. Hit *endpoint* GET `/api/materi/download/{id}` untuk mendapatkan `download_url`.
2. Gunakan `Dio` untuk mengunduh file dari URL tersebut dan simpan ke `getApplicationDocumentsDirectory()` dengan nama unik (misal: `materi_{id}.pdf`).
3. Tampilkan *progress bar* atau *loading indicator* di UI selama `Dio` bekerja.
4. Saat unduhan selesai (status 200), gunakan `Navigator.push` untuk berpindah ke `InAppReaderScreen` dengan melempar parameter `filePath` dari lokasi penyimpanan internal tadi.

## 2. REFACTOR: UI RATING & WAKTU BACA (Dashboard & Jelajah)
UI *card* pada halaman Beranda (Dashboard) dan Jelajah belum sinkron dengan data asli, serta menampilkan komponen yang sudah tidak relevan.

**A. Sinkronisasi Data Rating:**
- Buka file model data untuk *list* materi. Pastikan variabel untuk rating (seperti `avg_rating` atau `rating`) terpetakan dengan benar dari JSON API.
- Buka UI file untuk Beranda dan Jelajah.
- Cari *widget* Card yang menampilkan ikon bintang. Ubah teks statis `0.0` agar membaca dari variabel model (misal: `materi.avgRating.toStringAsFixed(1)`).

**B. Hapus Indikator Waktu Membaca:**
- Pada *widget* Card yang sama di halaman Beranda dan Jelajah, cari komponen UI yang menampilkan ikon jam dan teks waktu (contoh: `⏱ 5 mnt`).
- Hapus total komponen *widget* tersebut dari kode, bersihkan *layout* (seperti `Row` atau `SizedBox`) agar tampilan tetap proporsional dan rapi setelah komponen tersebut dihilangkan.

Eksekusi kedua perbaikan ini sekarang. Berikan kode lengkap untuk `InAppReaderScreen` dan tunjukkan modifikasi pada tombol unduh serta UI *card*!