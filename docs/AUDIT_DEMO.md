# Audit MotoCare ? 15 Desember 2026

Baseline Git `9aded0e`. Evaluasi heuristik pengembang, bukan hasil survei atau uji pengguna. Skor awal 5/10 dari tiga temuan UX utama di bawah. Nilai ini hanya menggambarkan alur demo yang diaudit.

| Alur | Temuan dan dampak | Penanganan |
| --- | --- | --- |
| Masuk | Mayor (?2). Tombol yang dijanjikan satu ketukan hanya mengisi formulir. | Peran demo langsung membuka akun. Akun email tetap tersedia. |
| Garasi | Mayor (?2). ID pemilik berbeda dari ID akun, sehingga pelanggan baru melihat garasi kosong. | Samakan ID contoh, batasi pemilihan motor aktif per pemilik dan uji isolasinya. |
| Beranda | Minor (?1). Warna pintasan saling bersaing, area layanan terpotong, dan ilustrasi membatasi ruang tombol. | Satu tombol utama, label yang bisa membungkus, pintasan konsisten, dan motor aktif dengan kontras tinggi. |
| Bantuan | Mayor. Status simulasi bisa mengganggu pencarian pesanan aktif. Kegagalan baca dianggap kosong. | Filter data aktif, bedakan kegagalan dari hasil kosong, batasi kontak contoh. |
| Riwayat servis | Mayor. Mengedit catatan mereset harga suku cadang. | Pertahankan biaya komponen dan validasi total sebelum perubahan. |
| Mekanik | Mayor. Antrean tetap muncul saat istirahat. | Sembunyikan tawaran baru saat istirahat, validasi biaya dan perbarui riwayat simulasi. |
| Admin | Mayor. Data contoh tidak jelas dan penolakan terlalu mudah dilakukan. | Tandai simulasi dan minta konfirmasi penolakan. |
| Supabase | Mayor. Jalur kompatibilitas dapat mengulangi penulisan setelah kegagalan yang tidak terkait skema. | Batasi percobaan ulang dan uji respons HTTP tiruan untuk kendaraan. |

## Cakupan verifikasi

- Jalankan `flutter analyze` dan `flutter test`. Suite meliputi autentikasi, motor, permintaan, servis, pengingat, notifikasi, bengkel, tutorial, komponen dan overflow. Tes HTTP memakai respons simulasi.
- Tampilan perangkat di web hanya menyimulasikan ukuran layar. Uji juga keyboard, izin GPS, navigasi kembali dan pembaca layar di Android fisik.
- Sebelum memakai data nyata, uji dengan akun terpisah di Supabase staging. Verifikasi RLS, konflik dua mekanik yang menerima order sama, kegagalan jaringan saat simpan, sinkronisasi kilometer dan histori, serta pembatasan akses lokasi. Tidak ada migrasi yang diterapkan selama audit.
- Belum ada pengukuran waktu penyelesaian oleh pengguna. Uji dari awal sampai selesai untuk pemilik motor, mekanik dan admin, termasuk pembatalan, kegagalan koneksi dan pemulihan sesi. Targetnya semua tugas dapat diselesaikan tanpa bantuan, tanpa kehilangan data dan tanpa aksi nyata dalam demo.
