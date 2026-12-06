# Changelog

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
