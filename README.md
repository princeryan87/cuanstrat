# Cuanstrat — Panduan Lengkap (Versi Monetisasi)

Aplikasi Android tools bantu analisa teknikal saham (5 strategi:
BSJP, Bandarmology, Gorengan Hunter, Big Money Flow, Akumulasi Sesi 2).
**Tidak ada server developer, tidak ada Telegram bot developer** — semua
logic jalan lokal di HP, hasil ditampilkan via popup dengan tombol salin.
Analisa AI (Gemini) bersifat opsional dan memakai API Key milik
pengguna sendiri (BYOK - Bring Your Own Key).

---

## 0. Perubahan besar dari versi sebelumnya

| Versi lama | Versi baru |
|---|---|
| Hasil dikirim ke Telegram bot developer | Hasil disimpan ke file `.txt` di cache HP, ditampilkan via popup + tombol "Salin ke Clipboard" |
| Gemini API Key milik developer (hardcoded) | Gemini API Key milik PENGGUNA, diisi sendiri di halaman Settings |
| Tanpa QRIS/donasi | Popup QRIS donasi muncul saat user coba keluar app |
| Tanpa update checker | App cek `version.json` di GitHub publik saat start |
| Nama "IDX Screener" → "Saham Screener" | Nama final: **"Cuanstrat"**, dengan logo baru (chevron hijau + segitiga) |

---

## 1. Konfigurasi WAJIB sebelum build

Ada 2 file yang perlu Anda isi sebelum build, supaya fitur-fitur baru
berfungsi. App tetap BISA dibuild dan jalan walau dibiarkan default
(placeholder) — hanya fitur terkait yang otomatis nonaktif.

### A. lib/donation_config.dart — QRIS & email feedback

```dart
class DonationConfig {
  static const String qrisImageUrl = 'PASTE_RAW_GITHUB_QRIS_IMAGE_URL_HERE';
  static const String feedbackEmail = 'PASTE_YOUR_EMAIL_HERE';
}
```

- qrisImageUrl: URL raw gambar QRIS DANA Anda, yang sudah diupload ke
  repo PUBLIK (lihat bagian 2 di bawah). Format URL raw GitHub:
  https://raw.githubusercontent.com/USERNAME/NAMA_REPO_PUBLIK/main/qris_dana.png
- feedbackEmail: alamat email Anda untuk menerima kritik & saran.

### B. lib/update_checker.dart — pengecekan update

```dart
const String kAppVersion = '1.0.0';
const String kVersionCheckUrl = 'PASTE_RAW_GITHUB_VERSION_JSON_URL_HERE';
```

- kAppVersion: versi APK ini saat ini. Naikkan manual setiap kali Anda
  rilis versi baru (misal jadi 1.1.0).
- kVersionCheckUrl: URL raw version.json di repo publik, contoh:
  https://raw.githubusercontent.com/USERNAME/NAMA_REPO_PUBLIK/main/version.json

### C. Gemini API Key — TIDAK diisi developer

Anda TIDAK perlu isi API key Gemini di kode sama sekali. Setiap
pengguna app akan mengisi API key Gemini MEREKA SENDIRI lewat halaman
Settings di dalam app (ikon gear di pojok kanan atas). Kalau pengguna
tidak mengisi apapun, app tetap berjalan normal hanya dengan analisa
matematis (tanpa AI, tanpa biaya, tanpa panggilan ke Gemini sama
sekali).

---

## 2. Struktur 2 Repository GitHub

### Repo 1: PUBLIK — rilis APK + file konfigurasi
Isinya:
- File APK hasil build, diupload sebagai GitHub Release
- version.json
- qris_dana.png (gambar QRIS Anda)

Format version.json yang harus Anda buat & upload manual ke repo ini
setiap kali rilis versi baru:

```json
{
  "latest_version": "1.0.0",
  "release_url": "https://github.com/USERNAME/NAMA_REPO_PUBLIK/releases/latest"
}
```

Catatan: app membaca file ini dari URL raw (raw.githubusercontent.com),
bukan dari halaman GitHub biasa. Pastikan kVersionCheckUrl di kode
mengarah ke raw URL, bukan ke halaman GitHub biasa.

### Repo 2: PRIVATE — source code pengembangan
Isinya seluruh project ini (lib/, android/, .github/workflows/, dll).
Build APK tetap dilakukan dari repo ini (privat) via GitHub Actions,
lalu APK hasil build Anda download manual dari Artifacts dan upload
manual ke repo PUBLIK sebagai Release.

Kenapa manual, bukan otomatis? GitHub Actions di repo privat tidak
otomatis punya izin menulis ke repo publik yang berbeda tanpa setup
token tambahan (Personal Access Token dengan scope khusus). Untuk rilis
yang tidak terlalu sering, cara manual ini lebih aman dan sederhana —
tidak ada token sensitif yang perlu dikelola.

---

## 3. Bot Token & Chat ID — TIDAK ADA LAGI

Karena Telegram sudah dihapus total dari app ini, tidak ada lagi
langkah isi Bot Token/Chat ID. File telegram.dart sudah dihapus dari
project.

---

## 4. Cara build APK via GitHub Actions

(Langkah ini dilakukan di repo PRIVATE/pengembangan Anda, sama seperti
sebelumnya.)

1. Pastikan 2 file di bagian 1.A dan 1.B di atas sudah diisi
2. Upload/commit semua file project ke repo private Anda
3. Tab Actions -> workflow "Build APK" otomatis berjalan
4. Tunggu sampai centang hijau (5-10 menit)
5. Download artifact **cuanstrat-release**
6. Extract `.zip` — di dalamnya sudah ada **3 file sekaligus**:
   - `Cuanstrat.apk` — file APK untuk diinstall
   - `README.md` — panduan pengguna (cara install, cara pakai, dst),
     diambil dari `USER_README.md` di project ini
   - `VERSION.txt` — info versi & tanggal build, diambil otomatis dari
     `kAppVersion` di `lib/update_checker.dart`

Lalu, secara manual:

7. Upload `Cuanstrat.apk` itu sebagai GitHub Release baru di repo
   PUBLIK Anda (Anda bisa juga sertakan README.md dan VERSION.txt di
   release yang sama kalau mau, atau cukup APK-nya saja)
8. Update version.json di repo PUBLIK dengan versi terbaru
9. Upload/update qris_dana.png di repo PUBLIK kalau berubah

### Catatan soal USER_README.md

File `USER_README.md` di root project ini adalah **panduan untuk
pengguna akhir** (beda dengan `README.md` ini yang isinya panduan
development untuk Anda). Kalau Anda mau ubah isi panduan yang dilihat
pengguna (misal update cara pakai karena ada fitur baru), edit file
`USER_README.md`, bukan `README.md` ini.

---

## 5. Cara pakai aplikasinya

- 5 tombol strategi: tekan salah satu, app proses seluruh saham di
  CSV, hasil ditampilkan dalam popup (tidak lagi ke Telegram), dengan
  tombol "Salin ke Clipboard". Hasil juga otomatis tersimpan sebagai
  file .txt di cache HP (sementara, bisa terhapus otomatis oleh
  Android saat butuh ruang).
- Ikon gear di samping tiap tombol strategi: dialog tuning parameter
  strategi (tidak berubah dari sebelumnya).
- Ikon gear di pojok kanan atas header: membuka halaman Settings
  terpisah, tempat pengguna mengisi API Key Gemini milik mereka
  sendiri (BYOK). Kalau diisi, search box otomatis menyertakan
  analisa AI di laporan. Kalau dikosongkan, search box tetap
  berfungsi normal hanya dengan analisa matematis.
- Search box: cek 1 saham dengan 5 strategi + (opsional) analisa AI,
  hasil juga via popup + salin clipboard.
- Saat tombol back ditekan di halaman utama: muncul popup donasi
  QRIS DANA (di-load dari URL remote) + tombol "Kritik & Saran"
  (membuka aplikasi Email lewat mailto:). Tombol "Tutup App" untuk
  benar-benar keluar, atau "Batal" untuk tetap di app.
- Saat app dibuka: otomatis cek version.json di background. Kalau ada
  versi lebih baru, muncul dialog notifikasi dengan link ke GitHub
  Releases.

---

## 6. Yang penting diketahui (batasan & risiko)

- Tidak ada backend/server developer — semua logic jalan di HP. Hasil
  screening TIDAK dikirim ke mana pun, sepenuhnya lokal di HP
  pengguna. Developer tidak bisa melihat data/hasil screening
  pengguna lain.
- File .txt di cache bersifat sementara — Android bisa menghapusnya
  otomatis saat perangkat butuh ruang simpan. Popup + clipboard adalah
  cara utama pengguna "menyimpan" hasil.
- Gemini API Key BYOK — sepenuhnya tanggung jawab & biaya pengguna
  masing-masing. Developer tidak menanggung biaya API apapun dari
  pengguna app ini.
- QRIS & version.json dari repo PUBLIK — siapapun bisa melihat isi
  file-file ini, tapi hanya Anda (pemilik akun GitHub) yang bisa
  mengubahnya. Jaga keamanan akun GitHub Anda (aktifkan 2FA).
- Gambar QRIS di-cache otomatis di HP (lewat package
  cached_network_image) supaya popup donasi tidak perlu download ulang
  setiap kali dibuka — hanya fetch sekali, lalu dipakai dari cache
  selama beberapa hari. Konsekuensinya: kalau Anda mengganti gambar
  QRIS di GitHub, pengguna yang sudah pernah lihat popup itu mungkin
  masih melihat versi lama selama beberapa hari sampai cache-nya
  kadaluarsa — ini trade-off wajar demi kecepatan loading.
- exit(0) saat "Tutup App" — cara langsung menghentikan proses
  aplikasi Android. Umum dipakai, aman untuk app sederhana ini.
- Signing pakai debug key — APK bisa langsung dibuild tanpa keystore
  sendiri. Aman untuk distribusi langsung (sideload), tapi tidak
  untuk upload ke Play Store.
- Disclaimer hukum — app menampilkan disclaimer "bukan ajakan jual
  beli saham" di halaman utama. Ini membantu memperjelas posisi app
  sebagai tools, bukan penasihat investasi, tapi disclaimer di dalam
  app bukan jaminan hukum mutlak — tetap berhati-hati dalam cara
  memasarkan/menjual app ini.

---

## 7. Struktur file project ini

```
idx_screener/
  .github/workflows/build_apk.yml   - konfigurasi build otomatis cloud
  android/                          - struktur project Android
  assets/idx_stocks.csv             - daftar kode saham IDX
  USER_README.md                    - panduan PENGGUNA (ikut dibundel ke artifact APK)
  VERSION_TEMPLATE.txt              - template VERSION.txt (diisi otomatis oleh workflow)
  lib/
    main.dart            - UI utama (rebrand, popup donasi, update checker)
    screener.dart        - orchestrator: baca CSV, fetch, jalankan strategi, tulis local report
    strategies.dart      - 5 fungsi strategi (parameter bisa di-tuning)
    strategy_params.dart - model parameter strategi + simpan/baca permanen di HP
    settings_dialog.dart - dialog popup tuning parameter per strategi
    app_settings.dart    - model setting umum app (Gemini API Key BYOK) + persistence
    settings_page.dart   - halaman Settings terpisah (isi API Key Gemini)
    gemini_analyst.dart  - panggilan Gemini API (BYOK, bukan key developer)
    local_report.dart    - tulis hasil ke file .txt di cache HP
    report_dialog.dart   - popup hasil + tombol Salin ke Clipboard
    donation_config.dart - URL QRIS remote + email feedback
    donation_dialog.dart - popup QRIS donasi saat keluar app
    update_checker.dart  - cek version.json dari GitHub publik
    indicators.dart      - kalkulasi indikator teknikal (pure Dart)
    yahoo_finance.dart   - ambil data harga dari Yahoo Finance
  pubspec.yaml           - dependency: http, shared_preferences, path_provider, url_launcher
```

---

## 8. Troubleshooting umum saat build

| Masalah | Kemungkinan sebab & solusi |
|---|---|
| Build gagal di step Build APK | Klik run yang gagal di tab Actions, scroll ke step merah, baca pesan error, kirim ke saya |
| QRIS tidak muncul di popup donasi | Cek qrisImageUrl di donation_config.dart sudah URL raw GitHub yang benar dan repo publik |
| Dialog update tidak pernah muncul | Pastikan kVersionCheckUrl mengarah ke raw URL, dan latest_version di JSON lebih besar dari kAppVersion (format x.y.z) |
| Tombol Kritik & Saran tidak membuka apa-apa | Pastikan ada aplikasi Email terpasang di HP, dan feedbackEmail sudah diisi |
| Search box tidak menampilkan analisa AI | Cek API Key Gemini sudah diisi di halaman Settings, dan key tersebut valid/aktif |

Kalau ada error spesifik saat build atau pakai, kirim screenshot/teks
errornya — kita debug bersama seperti sebelumnya.
