# Changelog

## v1.0.1

Perbaikan daemon dan WebUI.

- Daemon tidak lagi mati diam-diam. Penyebabnya: daemon yang dijalankan dari WebUI ikut grup proses aplikasi root manager, jadi ikut dibunuh atau dibekukan Android saat aplikasi itu ditutup. Sekarang daemon pindah ke cgroup root.
- Watchdog baru: daemon otomatis dinyalakan ulang kalau mati, kecuali kamu sengaja menekan Stop.
- File pid dan kunci dari boot sebelumnya dibersihkan saat boot, dan setiap pid dicek benar-benar milik Ry Optimizer. Sebelumnya nomor pid lama bisa dipakai proses lain sehingga daemon mengira dirinya sudah berjalan, dan Clear RAM/cache terkunci "pembersihan lain sedang berjalan".
- Kalau FIFO atau logcat bermasalah, daemon pindah ke mode polling dan menghidupkan ulang pemantau event, bukan berhenti.
- Deteksi aplikasi yang sedang dipakai memakai dua sumber, jadi aplikasi yang terbuka tidak ikut dibekukan di ROM dengan format dumpsys berbeda (Android 16/17, ColorOS/OxygenOS).
- WebUI: tombol "Jalankan daemon" saat daemon mati, daemon dinyalakan otomatis saat WebUI dibuka, Bekukan/Cairkan sekarang ikut menyalakan daemon, Restart/Stop menunggu hasil asli dan menampilkan error-nya.
- WebUI tidak bisa macet lagi kalau root manager tidak membalas perintah (ada batas waktu).
- Clear cache lebih cepat dan tidak menghapus code_cache aplikasi yang sedang berjalan (mencegah crash).
- Hasil Clear RAM/cache dan data monitor selalu JSON yang valid.
- "Lihat log" juga menampilkan error shell daemon untuk diagnosa.

## v1.0.0

Rilis pertama.

- Freezer proses latar: hanya aplikasi yang tampil di layar yang berjalan (mendukung split screen, jendela mengambang, PiP, layar lipat).
- Tiga metode freeze otomatis: ActivityManager (Android 14+), cgroup v2, SIGSTOP.
- Deteksi perpindahan aplikasi instan lewat event sistem.
- Pengecualian aplikasi dari WebUI, plus perlindungan otomatis untuk keyboard, launcher, aksesibilitas, autofill, telepon/SMS default, VPN, dan pemutar media.
- Profil game Seimbang dan Maksimal (uclamp/schedtune, governor CPU/GPU, mode performa Android 12+, game mode panel sentuh).
- Clear RAM dan clear cache dalam (tanpa dalvik-cache).
- Auto clear RAM saat RAM menipis dan auto clear cache saat layar mati.
- Tweak kernel ringan yang bisa dikembalikan.
- Pencairan berkala agar notifikasi aplikasi beku tetap masuk.
- WebUI: Beranda, Aplikasi, Monitor real-time, Setelan.
- Tombol Action (Magisk 28+, KernelSU, APatch) untuk Boost RAM cepat.
- Update dari root manager lewat `updateJson`.
