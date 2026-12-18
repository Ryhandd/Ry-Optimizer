<div align="center">

# Ry Optimizer

**Kernel-level background freezer, game booster & deep cleaner untuk Android root**

Hanya aplikasi yang sedang kamu pakai yang boleh bekerja. Sisanya dibekukan.

[![Release](https://img.shields.io/github/v/release/Ryhandd/Ry-Optimizer?style=for-the-badge&color=67e8f9&labelColor=0b0f14)](https://github.com/Ryhandd/Ry-Optimizer/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/Ryhandd/Ry-Optimizer/total?style=for-the-badge&color=c6ff4a&labelColor=0b0f14)](https://github.com/Ryhandd/Ry-Optimizer/releases)
![Android](https://img.shields.io/badge/Android-10%2B-3ddc84?style=for-the-badge&logo=android&logoColor=white&labelColor=0b0f14)
![Root](https://img.shields.io/badge/Magisk%20%C2%B7%20KernelSU%20%C2%B7%20APatch-supported-a9b5c1?style=for-the-badge&labelColor=0b0f14)

[**Download versi terbaru**](https://github.com/Ryhandd/Ry-Optimizer/releases/latest) · [Changelog](CHANGELOG.md) · [Laporkan masalah](https://github.com/Ryhandd/Ry-Optimizer/issues)

<br>

<img src="docs/screenshots/home.png" width="23%" alt="Beranda">&nbsp;
<img src="docs/screenshots/apps.png" width="23%" alt="Aplikasi">&nbsp;
<img src="docs/screenshots/mon.png" width="23%" alt="Monitor">&nbsp;
<img src="docs/screenshots/set.png" width="23%" alt="Setelan">

</div>

---

## Daftar isi

- [Fitur](#fitur)
- [Kompatibilitas](#kompatibilitas)
- [Instalasi](#instalasi)
- [Cara kerja](#cara-kerja)
- [Penggunaan](#penggunaan)
- [Konfigurasi](#konfigurasi)
- [Hal yang perlu diketahui](#hal-yang-perlu-diketahui)
- [FAQ](#faq)
- [Struktur proyek](#struktur-proyek)
- [Membuat rilis](#membuat-rilis)

## Fitur

| | Fitur | Keterangan |
|---|---|---|
| ❄️ | **Freezer proses latar** | Aplikasi yang tidak tampil di layar dibekukan di level kernel. Split screen, jendela mengambang, PiP, dan layar lipat ikut terdeteksi. |
| 🛡️ | **Pengecualian aplikasi** | Pilih aplikasi yang tetap jalan di latar (WhatsApp, Discord, musik, dan lainnya) langsung dari WebUI. |
| 🎮 | **Profil game** | Scheduler memprioritaskan game, proses latar dibekukan seketika, mode performa Android dinyalakan. Semua dikembalikan saat keluar game. |
| ⚡ | **Boost RAM** | Hentikan proses latar, `drop_caches`, dan `compact_memory`. |
| ✨ | **Clear cache dalam** | Cache semua aplikasi di semua user, cache WebView, `Android/data/*/cache`, thumbnail, log, tombstone, ANR, dan sisa dexopt. dalvik-cache tidak disentuh. |
| ⏱️ | **Otomatis** | Clear RAM saat RAM menipis, clear cache berkala saat layar mati. |
| 🧩 | **Tweak kernel ringan** | Batasi CPU proses latar, matikan log dan statistik kernel yang tidak perlu. Semua nilai asli dicadangkan dan dikembalikan. |
| 📊 | **Monitor real-time** | Grafik CPU, suhu, RAM, frekuensi per inti, GPU, baterai, dan daftar aplikasi yang sedang dibekukan. |
| 🔄 | **Update dari manager** | Mendukung `updateJson`, jadi update muncul langsung di Magisk / KernelSU. |

Tidak ada perubahan pada tampilan sistem, overlay, atau partisi `/system`.

## Kompatibilitas

| Root | Instalasi | WebUI | Tombol Action |
|---|:---:|:---:|:---:|
| KernelSU | ✅ | ✅ bawaan | ✅ |
| KernelSU Next | ✅ | ✅ bawaan | ✅ |
| SukiSU Ultra | ✅ | ✅ bawaan | ✅ |
| APatch | ✅ | ✅ bawaan | ✅ |
| Magisk 20.4+ | ✅ | via [WebUI X](https://github.com/MMRLApp/WebUI-X-Portable) / MMRL / KsuWebUI | ✅ (Magisk 28+) |

- **Android:** 10 (API 29) ke atas. Metode freeze terbaik ada di Android 14+.
- **Kernel:** apa saja. Fitur yang tidak didukung kernel otomatis dilewati.

## Instalasi

1. Download `Ry-Optimizer-vX.Y.Z.zip` dari [Releases](https://github.com/Ryhandd/Ry-Optimizer/releases/latest).
2. Buka root manager → **Modul** → **Install dari penyimpanan** → pilih ZIP.
3. Reboot.
4. Buka WebUI modul, lalu kecualikan aplikasi yang notifikasinya penting.

## Cara kerja

```mermaid
flowchart LR
    A[Event ganti aplikasi<br/>wm_set_resumed_activity] --> C{Daemon}
    B[Tick berkala] --> C
    C --> D[Baca aplikasi<br/>yang tampil di layar]
    D --> E{Terlihat / dikecualikan /<br/>dilindungi?}
    E -- ya --> F[Cairkan]
    E -- tidak, lewat jeda --> G[Bekukan]
    D --> H{Game terbuka?}
    H -- ya --> I[Profil game ON]
    H -- tidak --> J[Profil dikembalikan]
```

Daemon memilih metode freeze paling aman yang tersedia:

| Metode | Kapan dipakai | Keterangan |
|---|---|---|
| **ActivityManager** | Android 14+ | Freezer bawaan Android (`cmd activity freeze --sticky`): cgroup + binder freeze. Paling aman. |
| **cgroup v2** | Kernel dengan `cgroup.freeze` | Membekukan cgroup `uid_X` milik aplikasi. |
| **SIGSTOP** | Cadangan | `SIGSTOP` / `SIGCONT` per proses. |

**Selalu dilindungi otomatis:** root manager & host WebUI, keyboard aktif, launcher, layanan aksesibilitas, autofill, aplikasi telepon dan SMS default, live wallpaper, VPN aktif, dan pemutar media yang sedang memutar.

## Penggunaan

### WebUI

| Halaman | Isi |
|---|---|
| **Beranda** | Saklar Mode Fokus, jumlah aplikasi beku, aplikasi aktif, CPU/RAM/suhu, baterai, aksi cepat |
| **Aplikasi** | Cari aplikasi, filter (berjalan, beku, dikecualikan, game), tandai pengecualian 🛡️ atau game 🎮 |
| **Monitor** | Grafik real-time, frekuensi per inti, memori, daftar proses beku, info perangkat |
| **Setelan** | Semua opsi di bawah, restart daemon, lihat log |

### Terminal

```sh
su -c sh /data/adb/modules/ry_optimizer/scripts/ctl.sh <perintah>
```

| Perintah | Fungsi |
|---|---|
| `start` / `stop` / `restart` | Kontrol daemon (`stop` mencairkan semua aplikasi) |
| `ram` / `cache` / `all` | Boost RAM, clear cache, atau keduanya |
| `freeze-now` / `thaw-now` | Bekukan sekarang / cairkan sementara |
| `wl-add <pkg>` / `wl-del <pkg>` | Tambah / hapus pengecualian |
| `game-add <pkg>` / `game-del <pkg>` | Tambah / hapus daftar game |
| `set <KUNCI> <nilai>` | Ubah setelan |
| `live` / `info` / `apps` / `conf` | Data status dalam JSON |
| `log` | Lihat log daemon |

## Konfigurasi

Disimpan di `/data/adb/ry_optimizer/config.conf` dan tetap ada saat modul di-update.

| Kunci | Default | Keterangan |
|---|---|---|
| `ENABLED` | `1` | Saklar utama Mode Fokus |
| `FREEZE_MODE` | `always` | `always`, `game` (hanya saat main game), `off` |
| `FREEZE_METHOD` | `auto` | `auto`, `am`, `cgroup`, `signal` |
| `GRACE` | `8` | Detik sebelum aplikasi yang ditinggalkan dibekukan (0 saat game) |
| `TICK` | `4` | Interval pengecekan cadangan, detik |
| `PROTECT_MEDIA` | `1` | Jangan bekukan pemutar media yang sedang memutar |
| `PROTECT_FGS` | `0` | Jangan bekukan aplikasi dengan foreground service aktif |
| `THAW_INTERVAL` | `0` | Cairkan semua tiap N menit agar notifikasi masuk (0 = mati) |
| `GAME_PROFILE` | `balanced` | `off`, `balanced`, `max` |
| `GAME_BOOST_RAM` | `1` | Boost RAM otomatis saat game dibuka |
| `KERNEL_TWEAK` | `1` | Tweak kernel ringan |
| `AUTO_RAM` | `1` | Auto clear RAM |
| `RAM_THRESHOLD` | `15` | Ambang RAM tersedia (%) untuk auto clear |
| `AUTO_CACHE_HOURS` | `12` | Auto clear cache tiap N jam saat layar mati (0 = mati) |

File lain: `whitelist.txt` (pengecualian), `games.txt` (daftar game), `ryopt.log` (log).

## Hal yang perlu diketahui

> [!IMPORTANT]
> Aplikasi yang dibekukan **tidak menerima notifikasi** sampai dibuka lagi. Kecualikan aplikasi chat, atau nyalakan **Pencairan berkala**.

> [!WARNING]
> **Alarm dari aplikasi pihak ketiga** tidak berbunyi jika aplikasinya beku. Kecualikan aplikasi alarm tersebut. Jam bawaan sistem tetap aman.

- Membekukan menghemat **CPU dan baterai**, bukan RAM. Untuk RAM, pakai **Boost RAM**.
- Profil **Maksimal** memakai governor `performance`, jadi HP lebih panas dan bisa throttle lebih cepat. **Seimbang** lebih cocok untuk sesi panjang.
- Metode `cgroup`/`SIGSTOP` (Android 13 ke bawah) tidak membekukan binder. Jika ada aplikasi yang macet saat berinteraksi dengan aplikasi beku, kecualikan aplikasi itu.

## FAQ

<details>
<summary><b>Apakah modul ini mengubah UI atau file sistem?</b></summary>

Tidak. Modul tidak memasang overlay dan tidak menyentuh `/system`. Semua kerja dilakukan oleh daemon lewat cgroup, ActivityManager, dan nilai kernel yang bisa dikembalikan.
</details>

<details>
<summary><b>Bagaimana cara mengembalikan semuanya?</b></summary>

Tekan **Stop & cairkan semua** di Setelan, atau nonaktifkan/hapus modul. Saat modul dihapus, semua aplikasi dicairkan, nilai kernel dikembalikan, dan folder data dihapus.
</details>

<details>
<summary><b>Kenapa aplikasi butuh sepersekian detik saat dibuka lagi?</b></summary>

Daemon mencairkan aplikasi begitu sistem melaporkan aplikasi itu dibuka. Biasanya tidak terasa; kalau terasa, kecualikan aplikasi itu.
</details>

<details>
<summary><b>Game saya tidak terdeteksi.</b></summary>

Buka halaman **Aplikasi** dan tekan ikon 🎮 pada game tersebut.
</details>

<details>
<summary><b>Ada masalah, apa yang harus dikirim?</b></summary>

Buka **Setelan → Lihat log**, lalu lampirkan isinya beserta model HP, versi Android, dan root manager di [Issues](https://github.com/Ryhandd/Ry-Optimizer/issues).
</details>

## Struktur proyek

```
Ry-Optimizer/
├── META-INF/               # installer Magisk
├── customize.sh            # skrip instalasi
├── service.sh              # menyalakan daemon setelah boot
├── action.sh               # tombol Action: Boost RAM
├── uninstall.sh            # cairkan semua & bersihkan data
├── module.prop
├── update.json             # info update untuk root manager
├── defaults/               # config, daftar game & pengecualian awal
├── scripts/
│   ├── daemon.sh           # daemon utama (event + tick)
│   ├── watchdog.sh         # menyalakan ulang daemon bila mati
│   ├── tick.awk            # mesin keputusan freeze/thaw
│   ├── common.sh           # deteksi layar, freeze, thaw
│   ├── perf.sh             # profil game & tweak kernel
│   ├── clean.sh            # Boost RAM & clear cache
│   ├── status.sh           # data JSON untuk WebUI
│   └── ctl.sh              # antarmuka perintah
└── webroot/                # WebUI (HTML, CSS, JS tanpa dependensi)
```

## Membuat rilis

1. Naikkan `version` dan `versionCode` di `module.prop` dan `update.json`, lalu tambahkan catatan di `CHANGELOG.md` dengan judul `## vX.Y.Z`.
2. Commit, lalu buat dan push tag yang sama dengan versi:
   ```sh
   git tag v1.0.1
   git push origin main --tags
   ```
3. GitHub Actions membangun ZIP dan menerbitkannya di Releases secara otomatis, lengkap dengan catatan dari changelog.

Build lokal di Windows: `powershell -ExecutionPolicy Bypass -File build.ps1` → `dist/`.

---

<div align="center">

Dibuat oleh **[Ryhandd](https://github.com/Ryhandd)** · Kalau modul ini membantu, beri ⭐ di repo ini.

</div>
