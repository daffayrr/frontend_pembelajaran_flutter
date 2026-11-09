# PROMPT UNTUK AGEN FLUTTER

```markdown
Halo Agen Flutter, 

Kita telah sepenuhnya berpindah ke arsitektur **Direct-to-S3 Upload**. Hal ini memunculkan dua tugas krusial di sisi *Frontend* (Flutter) yang harus segera kamu selesaikan:

## Tugas 1: Implementasi Kompresi Gambar Lokal
Karena Backend tidak lagi memproses/mengompres gambar, file mentah (*raw*) akan sangat membebani *bandwidth* jika langsung diunggah ke S3. 

1. **Wajib instal package:** Tambahkan `flutter_image_compress` di `pubspec.yaml` (atau cukup gunakan pengaturan di `image_picker` jika memadai).
2. **Modifikasi _pickAndUploadImage:** Cari fungsi *upload* foto profil atau sampul materi (misal: `_pickAndUploadImage`). Sebelum mengeksekusi `http.put()` ke S3 (dengan *Pre-signed URL*), kamu **WAJIB** mengompres `File` gambar tersebut.
3. **Ketentuan Kompresi:** Resolusi maksimal lebar/tinggi 800px, dan kualitas (`quality`) 75%. Simpan hasilnya ke *temporary file* lalu unggah *temporary file* tersebut ke S3.

## Tugas 2: Memperbaiki Fungsi Download Materi
File materi (PDF/Video) di S3 sekarang bersifat *private*. Kamu tidak bisa langsung menembak `file_key`. 

1. **Modifikasi Tombol Download:** Pada halaman *Detail Materi*, saat user menekan tombol "Download", buat HTTP `GET` request ke endpoint baru: 
   `GET /api/materi/download/{materi_id}`
   *(Jangan lupa sertakan header Authorization Bearer Token)*.
2. **Ekstrak URL:** Response JSON akan memberikan field `download_url` di dalam objek `data`.
3. **Eksekusi Unduhan:** Gunakan URL `download_url` tersebut dengan package `url_launcher` (untuk dilempar ke browser OS) atau `flutter_downloader` (untuk unduhan *background*) agar pengguna bisa mendapatkan file materinya. URL ini berumur 60 menit dan otomatis memaksa *attachment download*.

Mohon segera buat dan berikan kode Flutter yang sudah diperbarui berdasarkan spesifikasi di atas!

Alamat root endpoint : api-service.toscaflow.id
```
