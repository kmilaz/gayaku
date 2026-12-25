# Laporan Proyek GAYAKU: Aplikasi Mobile dan Machine Learning

Dokumen ini menjelaskan apa yang sudah dikerjakan pada proyek GAYAKU, baik bagian aplikasi mobile maupun bagian Machine Learning (ML) dan Computer Vision. Bahasa yang dipakai dibuat sederhana supaya mudah dipahami dan mudah dipresentasikan.

Dokumen ini disusun dari kode yang ada di branch `develop` pada Desember 2026, setelah penggantian classifier ke model 17 kelas (commit `3307b26`). Jika kode berubah setelah tanggal itu, angka di dokumen ini perlu dicek ulang.

Ada dua cara memakai dokumen ini:

1. Bagian 1 sampai 6 untuk memahami proyek dari awal sampai akhir.
2. Bagian 7 dan 8 untuk latihan sebelum presentasi atau menjawab pertanyaan dosen.

Beberapa dokumen lama di repository masih memakai angka dari generasi model sebelumnya. Lihat bagian 9 untuk daftar dokumen yang perlu diperbarui.

---

## 1. Ringkasan proyek

GAYAKU adalah aplikasi mobile yang membantu pengguna mengelola pakaian yang dimiliki dan menyusun kombinasi outfit. Aplikasi ini dibuat untuk semua gender dan mengenal empat jenis acara: `Formal`, `Smart-Casual`, `Kasual`, dan `Sport`.

Proyek ini adalah tugas Project Based Learning (PBL) Semester 5 mata kuliah Pemrograman Mobile, Program Studi D4 Teknik Informatika, Politeknik Negeri Malang, Kelas TI-3E, Kelompok 3.

### Masalah yang ingin diselesaikan

Pengguna sering tidak tahu pakaian apa yang sudah dimiliki, bingung memilih kombinasi warna, dan tidak punya rencana outfit untuk acara atau hari tertentu. GAYAKU mencoba menyelesaikan tiga hal itu:

1. Mengubah foto pakaian menjadi data digital yang rapi.
2. Menyimpan data pakaian di lemari digital atau Digital Wardrobe.
3. Membantu memilih kombinasi berdasarkan acara, warna, dan tingkat formalitas.

### Alur utama aplikasi

```text
Onboarding dan intro
        |
        v
Login atau daftar akun
        |
        v
Beranda (Home)
        |
        +--> Scan pakaian --> Review hasil --> Simpan ke Wardrobe
        |
        +--> Wardrobe --> Detail item --> Buat kombinasi --> Favorit
        |
        +--> Planner mingguan --> Today's Look di Beranda
        |
        +--> AI Stylist (chat) --> Simpan rekomendasi ke Favorit
```

### Yang sudah berjalan saat ini

- Aplikasi Flutter dengan tema terang dan tema gelap, bahasa Indonesia dan Inggris.
- Onboarding, animasi pembuka, login, daftar akun, lupa kata sandi, ganti kata sandi, dan profil pengguna.
- Smart Scanner yang berjalan di perangkat: deteksi pakaian, pemisahan latar, klasifikasi 17 kelas (15 jenis pakaian dan 2 kelas penolakan), dan pembacaan warna dominan. Model 17 kelas mencapai top-1 89,84% dan top-5 99,48% pada 1.526 foto uji.
- Digital Wardrobe dengan pencarian, filter, detail item, edit, hapus, pilih banyak item, dan penyimpanan item.
- Pembuat kombinasi dengan skor kecocokan dan batas minimum, favorit, serta jadwal outfit mingguan.
- AI Stylist berupa chat. Fitur ini memakai Gemini jika kunci API tersedia, dan memakai aturan lokal jika tidak tersedia.
- Sinkronisasi data lewat Supabase dan cache lokal SQLite.
- 186 test otomatis lulus, `flutter analyze` tanpa masalah, dan `dart format` bersih.

### Status fitur terhadap proposal

Proposal awal menyebut beberapa fitur yang belum semuanya masuk ke kode. Status yang jujur seperti ini lebih aman disampaikan saat presentasi.

| Fitur di proposal | Status di kode sekarang | Bukti atau catatan |
| --- | --- | --- |
| Account & Profile | Sudah berjalan | `lib/screens/login_screen.dart`, `register_screen.dart`, `profile_screen.dart`, `update_password_screen.dart` |
| Smart Scanner | Sudah berjalan di perangkat dengan classifier 17 kelas (15 jenis pakaian + 2 kelas penolak) | `lib/logic/scan_pipeline.dart`, `lib/screens/scan_screen.dart`, tiga model `.tflite` di `flutter_app/assets/models/` |
| Digital Wardrobe | Sudah berjalan | `lib/screens/wardrobe_screen.dart`, `wardrobe_item_detail_screen.dart`, `lib/state/wardrobe_store.dart` |
| OOTD Recommendation / Mix & Match | Sudah berjalan sebagai aturan dan pembuat kombinasi | `lib/logic/outfit_matcher.dart`, `rule_based_recommender.dart`, `lib/screens/outfit_builder_screen.dart` |
| Collection & Planner | Sudah berjalan untuk favorit dan planner mingguan | `lib/screens/favorites_screen.dart`, `weekly_planner.dart` |
| AI Stylist | Sudah berjalan sebagai chat hybrid | `lib/screens/ai_stylist_chat_screen.dart`, `lib/services/ai_stylist_service.dart` |
| Smart Affiliate / Missing Piece Detector | Belum ada di kode | Tidak ada layar atau alur rekomendasi produk partner |
| Outfit Checker | Belum ada di kode | Tidak ada layar pengecekan outfit terpisah |
| Admin Partner Catalog | Belum ada di kode | Tidak ada layar admin atau tabel katalog partner |
| Prediksi cuaca | Belum ada di kode | Kata "cuaca" hanya muncul di dokumen proposal, bukan di kode aplikasi |
| Notifikasi terjadwal | Belum ada layar atau penjadwal notifikasi | Profil baru punya sakelar preferensi; belum ada pengiriman notifikasi |

---

## 2. Cara kerja aplikasi dari sisi pengguna

Bagian ini menjelaskan pengalaman pengguna dari membuka aplikasi sampai menyimpan outfit. Istilah teknis dijelaskan di tempat pertama kali muncul.

### 2.1 Membuka aplikasi

Saat aplikasi dibuka, Flutter menyiapkan beberapa hal sebelum layar pertama tampil:

1. Memuat pengaturan tema dan bahasa dari penyimpanan lokal.
2. Memuat sesi Supabase jika tersedia.
3. Membuka cache lemari milik akun yang sedang masuk.
4. Memutuskan apakah perlu menampilkan onboarding, animasi intro, layar login, atau langsung masuk ke beranda.

Splash native memakai warna biru gelap yang sama dengan frame pertama animasi intro supaya tidak ada layar putih yang berkedip. Animasi intro memutar video `assets/closet.mp4` satu kali. Pengguna bisa melewatinya. Animasi juga dilewati jika perangkat meminta pengurangan animasi.

Onboarding memiliki empat halaman yang menjelaskan alur aplikasi: memasukkan pakaian, memilih rekomendasi, menyimpan kombinasi, dan merencanakan jadwal. Di halaman onboarding ada pilihan bahasa `ID` dan `EN`. Status "sudah melihat onboarding" disimpan di `SharedPreferences`.

### 2.2 Login dan daftar akun

Aplikasi memakai Supabase Auth untuk email dan kata sandi.

- **Daftar.** Pengguna mengisi nama, email, dan kata sandi. Aturannya: minimal 8 karakter, ada huruf besar, huruf kecil, dan angka. Setelah daftar berhasil, Supabase membuat baris profil di tabel `profiles` lewat trigger database.
- **Masuk.** Pengguna mengisi email dan kata sandi. Jika sesi masih tersimpan, aplikasi langsung membuka beranda tanpa meminta login ulang.
- **Lupa kata sandi.** Aplikasi mengirim tautan reset ke email. Saat tautan dibuka, aplikasi menangkap event pemulihan kata sandi dan membuka layar `UpdatePasswordScreen`.
- **Ganti kata sandi.** Bisa dilakukan dari layar profil setelah pengguna masuk.
- **Tombol Google.** Tombol tersedia dan memanggil Supabase OAuth, tetapi konfigurasi OAuth di dashboard Supabase tetap diperlukan agar benar-benar berfungsi di perangkat.

Jika aplikasi dijalankan tanpa `--dart-define` untuk Supabase, aplikasi memakai `DemoAuthService`. Layanan demo ini menerima email dan kata sandi apa saja. Ini berguna untuk mencoba tampilan, tetapi bukan autentikasi sungguhan.

### 2.3 Beranda

Beranda adalah halaman pertama setelah login. Isinya:

- Tanggal hari ini dan sapaan sesuai waktu, misalnya "Selamat Pagi", lalu nama pengguna.
- Bagian `Today's Look`, yaitu kombinasi yang dijadwalkan untuk hari ini. Jika belum ada rencana, kartu menampilkan keadaan kosong yang jujur, bukan foto contoh palsu.
- Dua statistik nyata: jumlah item di lemari dan jumlah kombinasi yang tersimpan.
- Empat aksi cepat: `Tambah Item`, `Favoritmu`, `Tanya Gaya` (AI Stylist), dan `Atur Jadwal`.
- Bagian `Recently Added` yang menampilkan pakaian terbaru.
- Navigasi bawah dengan lima tujuan: Beranda, Lemari, Pindai (tombol tengah), Jadwal, dan Profil.

Navigasi bawah dibungkus satu `NavShell`. Semua tab adalah halaman di dalam satu route, sehingga bilah navigasi tidak ikut bergeser saat halaman berganti. Tombol Pindai berada di tengah dan sedikit menonjol di atas bilah. Ikon Lemari bisa ditekan lama untuk membuka pilihan `Kombinasi` atau `Favorit`.

### 2.4 Smart Scanner

Smart Scanner adalah fitur inti Computer Vision. Tujuannya mengubah satu foto pakaian menjadi item lemari digital.

Alur di layar:

1. Pengguna membuka tab Pindai. Saat pertama kali, muncul panduan foto: posisi HP tegak, pencahayaan jelas, dan jarak ideal.
2. Pengguna memilih foto dari galeri atau mengambil foto dengan kamera.
3. Aplikasi menjalankan model di perangkat, tanpa mengirim foto mentah ke server.
4. Setelah selesai, aplikasi menampilkan hasil:
   - foto dengan kotak deteksi,
   - gambar potongan pakaian dengan latar transparan (Cutout),
   - kategori, warna, nama, tingkat keyakinan model,
   - slider formalitas 1 sampai 5,
   - pilihan acara,
   - tombol Edit untuk kategori, warna, dan nama.
5. Jika satu foto berisi beberapa pakaian, aplikasi menampilkan penanda `n dari m` dengan tombol sebelumnya dan berikutnya. Pengguna bisa menghapus item yang tidak diinginkan sebelum menyimpan.
6. Pengguna menekan Simpan. Aplikasi menulis file Cutout, menyimpan baris ke Supabase, lalu memperbarui cache SQLite.

Aturan penting pada layar review:

- Jika keyakinan model di bawah 60%, item diberi tanda peringatan.
- Item yang berkategori `Accessories` selalu diberi tanda, walaupun keyakinannya tinggi, karena aksesori kecil mudah tertukar dan pengguna perlu mengonfirmasi namanya.
- Jika classifier memilih kelas penolak `Bukan_Pakaian`, crop dibuang dan pesan "Ini sepertinya bukan pakaian." ditampilkan. Jika classifier memilih `Belum_Didukung`, crop dibuang dan pesan "Jenis pakaian ini belum didukung." ditampilkan. Item lain pada foto yang sama tetap diproses.
- Pengguna tetap boleh menyimpan item yang diberi tanda. Nama dan kategori masih bisa diubah nanti di Wardrobe.
- Pengguna bisa mengubah kategori, warna, nama, formalitas, dan acara sebelum menyimpan.

### 2.5 Digital Wardrobe

Wardrobe punya dua tab: `Katalog` dan `Kombinasi`.

Di tab Katalog, pengguna bisa:

- Mencari item berdasarkan nama, merek, kategori, atau warna. Pencarian ditunda 200 ms supaya filter tidak dijalankan di setiap ketikan.
- Memfilter berdasarkan kategori: Tops, Bottoms, Outerwear, Shoes, Accessories.
- Memfilter berdasarkan acara dan formalitas minimum.
- Membuka detail item. Di detail, aplikasi menampilkan informasi item dan daftar `Cocok Dipadukan Dengan` yang diurutkan memakai skor harmoni warna, formalitas, dan acara.
- Mengedit item atau menghapus item.
- Menekan lama satu item untuk memilih beberapa item sekaligus, lalu menghapus banyak item.
- Menarik layar ke bawah untuk memuat ulang data dari Supabase.

Ada aturan pengaman: item yang masih dipakai oleh kombinasi tidak bisa dihapus. Pengguna harus menghapus kombinasinya terlebih dahulu. Aturan ini mencegah kombinasi menjadi rusak.

### 2.6 Pembuat kombinasi dan rekomendasi

Pengguna bisa membuat kombinasi baru dari tab Kombinasi. Layar `OutfitBuilderScreen` bekerja seperti ini:

1. Pengguna bisa memilih satu item Tops dan satu item Bottoms sebagai jangkar, atau memilih salah satunya saja.
2. Pengguna memilih acara: Formal, Smart-Casual, Kasual, atau Sport.
3. Pengguna memilih batas minimum skor: 60%, 70%, atau 85%.
4. Aplikasi menyusun kandidat kombinasi dari item yang tersedia, lalu menilai setiap pasangan.
5. Pengguna melihat skor langsung di layar, lengkap dengan tiga komponen: warna, formalitas, dan acara.
6. Pengguna bisa mengunci item tertentu, mengganti satu slot, atau mengacak ulang item yang tidak dikunci.
7. Tombol Simpan hanya aktif jika slot wajib terisi dan skor memenuhi batas minimum.

Cara penilaiannya dijelaskan di bagian 5.1. Yang penting: skor ini adalah aturan yang ditulis programmer, bukan model Machine Learning yang dilatih.

### 2.7 Planner mingguan

Planner menampilkan satu minggu. Pengguna memilih hari, lalu memilih kombinasi yang sudah disimpan, menulis nama acara, dan menandai apakah outfit sudah selesai dipakai.

Setiap hari hanya punya satu entri. Database memakai kunci unik `(owner_id, day)`, jadi menyimpan hari yang sama dua kali akan memperbarui baris yang ada, bukan membuat duplikat. Entri planner mengacu pada `outfit_looks.id`, bukan pada nama outfit. Dengan begitu, mengganti nama kombinasi tidak merusak jadwal.

Beranda membaca entri hari ini dari planner. Jika hari ini belum direncanakan, kartu Today's Look menampilkan pesan "Belum ada rencana untuk hari ini".

### 2.8 Favorit

Kombinasi punya tanda favorit. Tab Kombinasi bisa difilter untuk hanya menampilkan favorit. Layar Favorit menampilkan kombinasi favorit sebagai kartu Look, dengan filter `All`, `Casual`, `Office` dan opsi urutan. Rekomendasi dari AI Stylist juga bisa disimpan ke favorit.

### 2.9 AI Stylist

AI Stylist adalah layar chat untuk bertanya dalam bahasa sehari-hari, misalnya "outfit ngampus santai" atau "kondangan formal". Fitur ini menggabungkan dua jalur:

1. **Jalur Gemini.** Jika aplikasi dibangun dengan `--dart-define=GEMINI_API_KEY=...`, aplikasi mengirim prompt ke Gemini API. Prompt berisi permintaan pengguna, riwayat chat terakhir, daftar pakaian pengguna, dan katalog jika ada. Gemini diminta mengembalikan JSON terstruktur.
2. **Jalur aturan lokal.** Jika kunci Gemini tidak ada, jaringan gagal, atau jawaban Gemini tidak bisa dibaca, aplikasi memakai aturan lokal untuk menyusun kombinasi dari lemari pengguna. Jika lemari belum punya pasangan lengkap, aplikasi menampilkan inspirasi gaya terstruktur.

Hasil rekomendasi diberi label sumber: `Dari Lemarimu`, `Rekomendasi Katalog GAYAKU`, atau `Inspirasi Gaya GAYAKU`. Pengguna bisa menyimpan kartu rekomendasi ke favorit. Untuk item nyata dari lemari, ID item disimpan. Item inspirasi yang bukan item nyata tidak disimpan sebagai referensi lemari.

Riwayat chat disimpan di `SharedPreferences` per pengguna, maksimal 15 sesi dan 20 pesan per sesi. Pengguna bisa membuka riwayat, membuat obrolan baru, dan menghapus sesi.

### 2.10 Profil dan pengaturan

Layar profil menampilkan:

- Nama dan email pengguna.
- Foto profil. Pengguna bisa memilih foto dari galeri dan mengunggahnya ke bucket `avatars` di Supabase.
- Statistik nyata: jumlah item, jumlah kombinasi, dan jumlah hari yang sudah direncanakan.
- Menu Preferensi: mode gelap, bahasa Indonesia atau Inggris.
- Menu Akun: ubah nama, ubah kata sandi, dan keluar.
- Menu Notifikasi: sakelar preferensi pengingat harian. Saat ini belum ada pengiriman notifikasi terjadwal di kode.
- Menu Data & Privasi dan Panduan Penggunaan.

Tema terang adalah bawaan. Tema gelap memakai warna navy. Warna dan ukuran diambil dari token di `lib/theme/app_theme.dart`, bukan ditulis langsung di setiap layar. Font Bricolage Grotesque dan Inter dibundel di aplikasi, sehingga tidak perlu diunduh saat aplikasi berjalan.

---

## 3. Arsitektur aplikasi mobile

### 3.1 Teknologi yang dipakai

| Teknologi | Kegunaan |
| --- | --- |
| Flutter dan Dart | Membangun aplikasi mobile Android dan iOS dari satu kode |
| `supabase_flutter` | Login, database Postgres, dan penyimpanan file |
| SQLite (`sqflite`) | Cache lemari di perangkat supaya aplikasi cepat dibuka dan bisa dibaca saat offline |
| `shared_preferences` | Menyimpan pengaturan tema, bahasa, status onboarding, panduan scan, dan riwayat chat |
| `tflite_flutter` | Menjalankan model `.tflite` di perangkat |
| `image_picker` | Memilih foto dari galeri atau mengambil foto dengan kamera |
| `video_player` | Memutar animasi intro pembuka |
| `google_fonts` dengan font bundled | Memakai Bricolage Grotesque dan Inter tanpa mengambil font dari internet |
| GitHub Actions | Menjalankan format, analyze, dan test otomatis |

Proyek ini sengaja tidak memakai paket routing atau paket state management tambahan. Navigasi memakai `Navigator` biasa, dan state dibagi memakai `ValueNotifier`. Aturan ini tercatat di `AGENTS.md`.

### 3.2 Struktur folder

| Folder | Isi |
| --- | --- |
| `lib/screens/` | Layar aplikasi: onboarding, login, home, scan, wardrobe, builder, planner, AI Stylist, profil |
| `lib/widgets/` | Komponen bersama: navigasi bawah, kartu item, kartu Today's Look, quick actions, placeholder gambar |
| `lib/models/` | Model domain: `WardrobeItem`, `Look`, `SavedOutfit`, `PlannerEntry` |
| `lib/logic/` | Logika murni: pipeline scan, ekstraksi warna, skor outfit, aturan rekomendasi, label pakaian |
| `lib/state/` | State yang bisa didengarkan: `wardrobeItems`, `savedOutfits`, `plannerEntries`, sinkronisasi |
| `lib/services/` | Batas antara layar dan backend: auth, wardrobe, outfit, planner, AI Stylist |
| `lib/theme/` | Token warna, radius, durasi animasi, tema, dan pengaturan bahasa |
| `test/` | Unit test dan widget test |
| `assets/models/` | Model `.tflite` dan catatan lisensi |
| `assets/google_fonts/` | Font yang dibundel ke aplikasi |
| `assets/closet.mp4` | Video animasi intro |

Pada Desember 2026, folder `lib/` berisi 48 file Dart dengan sekitar 19.900 baris. Folder `test/` berisi 27 file dengan 186 test.

### 3.3 Pola data dan backend

Aplikasi memakai dua lapis penyimpanan:

1. **Supabase** adalah sumber data bersama. Data mengikuti akun dan bisa dipakai di perangkat lain.
2. **SQLite di perangkat** adalah salinan lokal untuk membaca cepat dan keadaan offline.

Tabel utama di Supabase:

| Tabel | Isi | Aturan penting |
| --- | --- | --- |
| `profiles` | Satu baris per pengguna: email, nama, foto | Baris dibuat otomatis oleh trigger dari `auth.users`; pengguna hanya bisa membaca dan mengubah barisnya sendiri |
| `wardrobe_items` | Satu baris per pakaian | `owner_id`, `category` salah satu dari lima kategori, `formality` 1 sampai 5, `dominant_color` berformat `#RRGGBB`, `occasions` harus bagian dari empat acara |
| `outfit_looks` | Kombinasi yang disimpan | `item_ids` berisi UUID item, bukan nama; `threshold` 0 sampai 1; ada `favorite` |
| `planner_entries` | Jadwal outfit per hari | Satu baris per `(owner_id, day)`; `outfit_id` mengacu ke `outfit_looks.id` |

Bucket penyimpanan:

- `avatars` bersifat privat dan per pengguna.
- `cutouts` bersifat privat. Gambar Cutout diunggah ke folder `<uid>/...` dan dibaca dengan signed URL yang berlaku sementara.

Setiap tabel dan bucket memakai Row Level Security (RLS), yaitu aturan di database yang memastikan pengguna hanya bisa membaca dan menulis datanya sendiri. Kunci yang dipakai di aplikasi adalah kunci publik (`publishable` atau `anon`), bukan `service_role`. Dengan RLS, kunci publik tidak membuka data pengguna lain.

Data pakaian disimpan dengan aturan IDs:

- Setiap item punya UUID yang dibuat di perangkat.
- Kombinasi menyimpan `item_ids`, bukan nama item.
- Mengganti nama item tidak merusak kombinasi.

Cache SQLite dibuat per akun dengan nama `wardrobe-<userId>.db`. Tujuannya mencegah data akun sebelumnya masih tampil setelah pengguna keluar dan akun lain masuk.

Saat aplikasi dibuka, aplikasi membaca cache lebih dulu, lalu mengambil data dari Supabase setelah frame pertama. Jika jaringan putus, layar tetap menampilkan cache dan menampilkan pemberitahuan bahwa data mungkin belum terbaru. Saat menyimpan perubahan, aplikasi menulis ke backend lebih dulu baru ke cache. Jika backend menolak, aplikasi tidak berpura-pura bahwa data sudah tersimpan.

### 3.4 Batas layanan (service seam)

Supabase tidak dipanggil langsung dari semua layar. Logika utama dibungkus layanan:

- `AuthService` punya dua versi: `DemoAuthService` dan `SupabaseAuthService`.
- `WardrobeService` punya dua versi: `DemoWardrobeService` dan `SupabaseWardrobeService`.
- `OutfitService` dan `PlannerService` punya versi demo dan Supabase.
- `AiStylistService` menerima penyedia jawaban Gemini atau fetcher katalog, sehingga bisa diuji tanpa jaringan.

Beberapa layar masih membaca Supabase langsung untuk data pelengkap, misalnya nama profil di Home dan unggah foto di Profil. Ini perlu diketahui supaya tidak menjawab "semua layar tidak pernah menyentuh Supabase".

Layanan demo dipakai saat kredensial Supabase tidak diberikan. Ini membuat aplikasi tetap bisa dijalankan untuk mencoba UI dan test. Untuk demo dengan data sungguhan, aplikasi harus dijalankan dengan `--dart-define=SUPABASE_URL=...` dan `--dart-define=SUPABASE_PUBLISHABLE_KEY=...`.

### 3.5 Penanganan kesalahan dan kejujuran data

Beberapa aturan penting di kode:

- Pesan kesalahan Supabase yang berbahasa Inggris dipetakan ke pesan yang bisa dibaca pengguna, misalnya "Email atau password salah."
- Jika penyimpanan ke Supabase gagal, item tidak dianggap tersimpan.
- Jika foto tidak berhasil diproses, layar menampilkan pesan dan tidak menawarkan tombol simpan.
- Jika model mengembalikan jumlah kelas atau bentuk tensor yang tidak cocok, aplikasi gagal dengan pesan yang jelas, bukan menebak label.
- Daftar label pakaian di Dart dibuat otomatis dari daftar kelas model. Generator menolak membuat file jika jumlah kelas model dan daftar label tidak sama.

### 3.6 Pengujian dan CI

Aplikasi diuji dengan dua jenis test:

- **Unit test:** menguji fungsi murni seperti perhitungan warna, crop gambar, pembacaan output detektor, skor kecocokan outfit, dan aturan rekomendasi.
- **Widget test:** merender layar dengan data palsu atau layanan palsu, lalu memeriksa apa yang dilihat pengguna. Contohnya alur login, scan dua pakaian, kode penghapusan item, planner, dan penyimpanan cache.

GitHub Actions menjalankan tiga pemeriksaan pada setiap push dan pull request:

```bash
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze lib test
flutter test
```

Versi Flutter di CI dikunci ke `3.47.2` supaya hasil test tidak berubah tiba-tiba saat versi stabil baru dirilis.

Hasil yang diukur saat dokumen ini ditulis:

| Pemeriksaan | Hasil |
| --- | --- |
| `flutter test` | Lulus, 186 test |
| `flutter analyze lib test` | Tidak ada masalah |
| `dart format --output=none --set-exit-if-changed lib test` | Bersih, 0 file berubah |
| `flutter --version` | Flutter 3.47.2, Dart 3.13.2 |

Widget test memakai font pengujian dengan lebar tetap. Karena itu, kadang teks terlihat lebih lebar di test daripada di perangkat. Kesalahan overflow di widget test tidak otomatis berarti layout rusak di HP. Pemeriksaan visual di perangkat atau emulator tetap diperlukan.

---

## 4. Bagian Machine Learning dan Computer Vision

### 4.1 Masalah yang diselesaikan ML

Satu foto pakaian harus diubah menjadi data yang bisa dipakai aplikasi. Ada empat pertanyaan yang harus dijawab:

1. **Di mana pakaiannya?** Ada kotak pembatas (bounding box) di foto.
2. **Apa bentuk pakaiannya tanpa latar?** Potongan pakaian dengan latar transparan, disebut Cutout.
3. **Jenis pakaiannya apa?** Misalnya `Kemeja`, `Celana_Panjang`, atau `Sepatu`.
4. **Apa warna dominannya?** Misalnya `Putih` atau `Navy`.

Semua langkah berjalan di perangkat (on-device) memakai TensorFlow Lite (sekarang juga disebut LiteRT) lewat paket `tflite_flutter`. Foto mentah tidak dikirim ke server untuk inferensi. Model disimpan di dalam APK.

Satu catatan penting: saat pengguna menekan Simpan, gambar Cutout yang sudah transparan diunggah ke Supabase Storage. Foto mentah tidak diunggah. Cutout perlu ikut akun supaya lemari bisa dibuka di perangkat lain.

### 4.2 Tiga model yang dikirim di aplikasi

Saat ini ada tiga file model di `flutter_app/assets/models/`. Total ukurannya sekitar 23,20 MB.

| Model | Fungsi | Arsitektur dan input | Ukuran | Lisensi |
| --- | --- | --- | --- | --- |
| `garment_detector.tflite` | Menemukan kotak pakaian dan memberi kategori kasar | YOLOv8n detection, input `[1, 3, 640, 640]` float32 NCHW, output `[1, 9, 8400]` | 12.767.821 byte (12,8 MB) | AGPL-3.0, hasil latihan sendiri |
| `u2netp_320.tflite` | Memisahkan pakaian dari latar | U²-Net small, input `[1, 320, 320, 3]` NHWC, 7 output mask; output ke-0 dipakai | 4.575.464 byte (4,6 MB) | Apache-2.0, model pra-latih |
| `garment_classifier.tflite` | Memberi nama jenis pakaian atau menolak crop | YOLOv8n-cls, 17 kelas (15 jenis pakaian + 2 kelas penolak), input `[1, 224, 224, 3]` float32 NHWC, output `[1, 17]` softmax | 5.857.852 byte (5,9 MB) | AGPL-3.0, hasil latihan sendiri |

Catatan tensor:

- Normalisasi ImageNet sudah ditanam di dalam grafik model klasifikasi. Aplikasi cukup mengirim piksel mentah `[0, 1]`.
- Aplikasi membaca susunan tensor (NHWC atau NCHW) dari file model, jadi ekspor dari alat yang berbeda tetap bisa dipakai.
- Model matting `u2netp_320` lebih kecil daripada U²-Net penuh yang berukuran puluhan MB. Versi kecil dipilih supaya ukuran APK tetap wajar.
- Hash SHA-256 dan asal setiap model tercatat di `flutter_app/assets/models/LICENSES.md`.

### 4.3 Alur satu foto di Smart Scanner

```text
Foto (galeri atau kamera)
        |
        v
Detektor YOLOv8n (640 x 640, letterbox)
  -> kotak pakaian + kategori kasar + skor
        |
        v
Urutkan dari kotak terbesar, ambil maksimal 6
        |
        v
Untuk setiap kotak:
  crop -> hapus latar dengan U-2-Net -> Cutout
       -> baca warna dominan dengan K-Means
       -> klasifikasi Cutout dengan classifier 17 kelas
       -> jika label penolak: crop dibuang dan pesannya ditampilkan
        |
        v
Layar review: pengguna mengoreksi nama, kategori, warna, formalitas, acara
        |
        v
Simpan ke Wardrobe
```

Detail perilaku pipeline di `lib/logic/scan_pipeline.dart`:

- Foto diperkecil dulu. Sisi terpanjang maksimal 1600 piksel supaya memori tidak boros.
- Detektor menerima gambar yang diberi padding abu-abu 114 (letterbox), sama seperti cara Ultralytics melatih model.
- Kotak dengan skor di bawah 0,25 dibuang.
- Dua kotak dengan kategori yang sama dan tumpang tindih lebih dari IoU 0,70 dianggap satu pakaian. IoU adalah ukuran seberapa besar dua kotak bertumpuk.
- Maksimal 6 pakaian ditampilkan per scan. Kotak terbesar ditampilkan lebih dulu.
- Jika satu kotak gagal diproses, hanya item itu yang dibuang. Item lain tetap diproses.
- Jika matte hampir kosong (kurang dari 1% area terdeteksi), seluruh crop dipakai sebagai Cutout. Ini menghindari membuang pakaian yang sebenarnya terdeteksi.
- Kategori dan nama item diambil dari classifier, karena classifier adalah model yang lebih rinci. Detektor tetap menyediakan kotak dan kategori kasarnya untuk audit. Jika classifier dan detektor berbeda pendapat, kategori classifier yang dipakai.
- Jika classifier memilih `Bukan_Pakaian` atau `Belum_Didukung`, crop dibuang dan pesannya ditampilkan. Ini disebut kelas penolak. Jika semua crop ditolak atau tidak ada pakaian, layar menampilkan pesan penolakan atau pesan "Pakaian tidak terdeteksi".
- Jika aset detektor tidak ada di build, pipeline memakai jalur lama: hapus latar seluruh foto, cari kotak dari mask, lalu klasifikasi satu pakaian. Jalur ini menjaga aplikasi tetap bisa dipakai.

Beberapa istilah di pipeline:

- **Matting** berarti memisahkan objek utama dari latar belakang. Hasilnya berupa mask dan Cutout.
- **Klasifikasi** berarti memilih satu label dari daftar label yang sudah ditentukan.
- **Softmax** adalah fungsi yang mengubah skor mentah menjadi probabilitas yang jumlahnya 1. Aplikasi menampilkan probabilitas kelas pemenang sebagai "keyakinan".
- **K-Means** adalah algoritma pengelompokan klasik. Di sini K-Means dipakai untuk mencari warna dominan dari piksel Cutout yang tidak transparan.

Pembacaan warna:

- K-Means berjalan pada piksel Cutout yang opaque.
- Jumlah klaster 5, sampel maksimal 6000 piksel, dan pemilihan awal centroid memakai langkah tetap supaya hasilnya deterministik. Foto yang sama menghasilkan warna yang sama.
- Warna centroid dicocokkan ke salah satu dari 18 nama warna Indonesia, misalnya `Hitam`, `Putih`, `Krem`, `Beige`, `Navy`, `Marun`, dan `Hijau`.
- Pencocokan nama memakai HSV. Hue lebih penting untuk warna yang berwarna, sedangkan terang-gelap lebih penting untuk warna abu-abu.

### 4.4 Riwayat data dan model

Proyek ini melewati beberapa generasi model. Perbedaan ini penting supaya angka tidak dibandingkan secara salah.

| Generasi | Data latih | Kelas | Model | Hasil terukur | Status di aplikasi |
| --- | --- | --- | --- | --- | --- |
| Bootstrap 10 kelas | `alexeygrigorev/clothing-dataset-small` (CC0), 3.068 train / 341 val / 372 test | 10 | MobileNetV3-small, transfer learning, 8 epoch, CPU | Validasi 90,91%, test 91,94% | Sudah diganti |
| Gabungan 18 kelas | CC0 + `Clothes_Dataset` setelah deduplikasi: 9.728 foto unik, split 7.779 / 957 / 992 | 18 | YOLOv8n-cls, maksimal 30 epoch (berhenti di epoch 27), CPU, 2,3 jam | Test top-1 81,55%, top-5 98,08%, macro-F1 0,7968 | Sudah dilatih, tidak dikirim |
| Detektor 5 kategori | Fashionpedia, 4.030 train / 1.158 val / 2.000 test foto | 5 kategori | YOLOv8n detection, 40 epoch, GPU T4 | mAP50 0,7081, mAP50-95 0,5417 | Dikirim |
| Classifier 12 kelas | Crop kotak Fashionpedia, 22.719 crop, split 18.157 / 2.286 / 2.276 | 12 | YOLOv8n-cls, 30 epoch | Test top-1 67,84%, top-5 96,31%, macro-F1 0,6675 | Generasi sebelumnya, sudah diganti |
| **Classifier 17 kelas (sekarang)** | Dataset flat-lay `ml_workspace/scanner_v2/`: 15 jenis pakaian + 2 kelas penolak, split uji 1.526 foto | 17 | YOLOv8n-cls, 12 epoch, fine-tune dari checkpoint 15 kelas | Test top-1 **89,84%**, top-5 **99,48%**, macro-F1 **0,8879** | **Dikirim** |

Ada juga rencana memakai katalog Kaggle `Fashion Product Images` dengan 80 kelas. Rencana ini tidak pernah menjadi model final. Keputusan model final ada di `docs/adr/0011-ship-the-merged-classifier-behind-a-detector.md`, diperbarui oleh `docs/adr/0012-photograph-garments-on-a-person.md`, lalu diganti oleh `docs/adr/0013-ship-17-class-flat-lay-classifier.md` untuk model 17 kelas.

**Mengapa angka akurasi berubah-ubah?**

Angka 91,94%, 81,55%, 67,84%, dan 89,84% tidak bisa dibandingkan langsung karena data, jumlah kelas, dan tugasnya berbeda:

1. Model 10 kelas diuji pada foto produk berlatar putih dengan 10 kelas.
2. Model 18 kelas diuji pada foto gabungan dua sumber dengan 18 kelas.
3. Model 12 kelas diuji pada crop Fashionpedia pakaian yang dipakai orang dengan 12 kelas.
4. Model 17 kelas diuji pada 1.526 foto flat-lay dengan 17 kelas, termasuk 251 foto negatif (`Bukan_Pakaian` 138 dan `Belum_Didukung` 113).

Top-5 99,48% pada model 17 kelas berarti label yang benar hampir selalu ada di lima kandidat teratas. Top-1 89,84% berarti tebakan pertama benar pada sekitar sembilan dari sepuluh foto uji. Model ini lebih cocok dengan data flat-lay, tetapi tetap perlu koreksi pengguna dan belum boleh disebut akurasi 100%.

### 4.5 Cara evaluasi dan arti metrik

Evaluasi memakai data yang tidak dipakai saat latihan (held-out test).

- **Top-1 accuracy:** persentase jawaban pertama yang benar.
- **Top-5 accuracy:** persentase gambar yang label benarnya ada di lima jawaban teratas.
- **Precision:** dari semua yang diprediksi sebagai kelas X, berapa yang benar kelas X.
- **Recall:** dari semua gambar yang benar-benar kelas X, berapa yang berhasil ditemukan.
- **F1-score:** gabungan precision dan recall. Macro-F1 adalah rata-rata F1 semua kelas dengan bobot yang sama.
- **mAP50:** rata-rata precision deteksi pada ambang IoU 0,50.
- **mAP50-95:** rata-rata mAP pada beberapa ambang IoU dari 0,50 sampai 0,95. Angka ini lebih ketat daripada mAP50.

Hasil detektor pada test Fashionpedia:

| Kategori | AP50 |
| --- | --- |
| Tops | 0,7922 |
| Bottoms | 0,7856 |
| Outerwear | 0,7809 |
| Shoes | 0,7998 |
| Accessories | 0,3821 |
| **mAP50 keseluruhan** | **0,7081** |
| **mAP50-95 keseluruhan** | **0,5417** |

Kategori `Accessories` jauh lebih lemah karena satu kategori itu menggabungkan banyak jenis benda, seperti tas, ikat pinggang, dasi, kacamata, jam, dan syal. Detektor harus memilih satu label yang sama untuk benda-benda yang bentuknya sangat berbeda.

Hasil classifier 17 kelas pada test (1.526 foto, sumber: `ml_workspace/scanner_v2/classifier17_report.md`):

| Kelas | Precision | Recall | F1 |
| --- | --- | --- | --- |
| Alas_Kaki | 0,9924 | 0,9776 | 0,9850 |
| Belum_Didukung | 0,9730 | 0,9558 | 0,9643 |
| Bukan_Pakaian | 0,9638 | 0,9638 | 0,9638 |
| Celana_Panjang | 0,9565 | 0,9706 | 0,9635 |
| Celana_Pendek | 0,9167 | 0,9016 | 0,9091 |
| Gaun | 0,7778 | 0,8305 | 0,8033 |
| Hoodie | 0,8367 | 0,8200 | 0,8283 |
| Jaket | 0,8528 | 0,8419 | 0,8473 |
| Jam_Tangan | 0,9419 | 1,0000 | 0,9701 |
| Kacamata | 1,0000 | 1,0000 | 1,0000 |
| Kaos | 0,8955 | 0,8333 | 0,8633 |
| Kemeja | 0,7606 | 0,8308 | 0,7941 |
| Mantel | 0,6481 | 0,7143 | 0,6796 |
| Rok | 0,8824 | 0,7627 | 0,8182 |
| Sweter | 0,7414 | 0,8600 | 0,7963 |
| Tas | 0,9667 | 0,9508 | 0,9587 |
| Topi | 0,9744 | 0,9268 | 0,9500 |

Kelas yang paling kuat adalah `Kacamata` (F1 1,00), `Alas_Kaki` (F1 0,985), `Jam_Tangan` (F1 0,970), dan `Tas` (F1 0,959). Kedua kelas penolak juga kuat: `Bukan_Pakaian` dan `Belum_Didukung` masing-masing F1 0,964. Kelas yang paling sulit adalah `Mantel` (F1 0,680), `Kemeja` (0,794), `Sweter` (0,796), dan `Gaun` (0,803).

### 4.6 Cara data disiapkan

Data tidak langsung dilatih. Ada beberapa langkah supaya hasil evaluasi tidak menipu diri sendiri.

**1. Label mapping.** File `ml_workspace/scanner_v2/labels.json` menjadi sumber istilah untuk model 17 kelas. Setiap kelas pakaian dipetakan ke satu dari lima kategori:

- `Tops`: atasan seperti Kaos, Kemeja, Gaun.
- `Bottoms`: bawahan seperti Celana_Panjang, Celana_Pendek, Rok.
- `Outerwear`: luaran seperti Jaket, Hoodie, Mantel, Sweter.
- `Shoes`: alas kaki, kelasnya `Alas_Kaki`.
- `Accessories`: aksesori seperti Tas, Jam_Tangan, Kacamata, Topi.

Dua kelas penolak, `Bukan_Pakaian` dan `Belum_Didukung`, tidak punya kategori. Pesannya disimpan di `garmentRejectMessages`.

`ml_workspace/scripts/gen_dart_labels.py` membuat file `flutter_app/lib/logic/garment_labels.dart` dari daftar kelas model. Generator membaca dua bentuk berkas label, yaitu bentuk katalog dan bentuk scanner_v2 dengan `classes`/`rejects`. Generator akan gagal jika ada kelas tanpa pemetaan, jika kelas pakaian tidak punya kategori, atau jika jumlah kelas model tidak sama dengan daftar label.

**2. Deduplikasi data gabungan 18 kelas.** Dua sumber data ternyata menyimpan foto yang sama dengan ukuran berbeda. Dari 11.281 file yang dipindai:

- 1.401 foto adalah foto yang sama setelah diperkecil atau diperbesar.
- Setelah deduplikasi, tersisa 9.728 foto unik.
- Duplikat dengan label sama disisakan satu.
- Duplikat dengan label berbeda dari sumber berbeda mengikuti aturan sumber yang dipilih, dan keputusan itu dicatat.
- Konflik label di dalam satu sumber dibuang supaya tidak mengarang label.

Script juga memastikan satu foto tidak masuk ke dua split berbeda. Kebocoran data seperti itu bisa membuat akurasi test terlihat lebih tinggi daripada kenyataan.

**3. Fashionpedia untuk detektor dan classifier 12 kelas generasi sebelumnya.**

- Fashionpedia punya anotasi kotak pakaian pada 46.781 foto.
- Anotasi bagian pakaian seperti lengan, kerah, atau saku dibuang karena bukan pakaian utuh.
- Untuk detektor, data dibagi menjadi 4.030 foto train, 1.158 val, dan 2.000 test. Dari data train diambil 10.000 kotak item; 163.007 kotak bagian pakaian dibuang.
- Untuk classifier 12 kelas sebelumnya, setiap kotak item dipotong menjadi crop dengan margin 5%. Setiap kelas dibatasi maksimal 2.000 crop (1.600 train / 200 val / 200 test) supaya kelas tidak terlalu berat sebelah.
- Total crop classifier 12 kelas: 18.157 train, 2.286 val, 2.276 test. `Rompi` hanya mencapai 719 crop karena hanya itu yang tersedia.
- Split dilakukan per foto, jadi orang atau foto yang sama tidak muncul di train dan test sekaligus.

**4. Dataset flat-lay scanner_v2 untuk classifier 17 kelas.** Model yang dikirim dilatih pada data flat-lay nyata. Kontrak label dan pemetaan sumbernya ada di `ml_workspace/scanner_v2/labels.json`.

- Kelas pakaian berjumlah 15: Alas_Kaki, Celana_Panjang, Celana_Pendek, Gaun, Hoodie, Jaket, Jam_Tangan, Kacamata, Kaos, Kemeja, Mantel, Rok, Sweter, Tas, Topi.
- Ada dua kelas penolak untuk foto negatif: `Bukan_Pakaian` (misalnya kosmetik, perhiasan, perlengkapan olahraga, botol) dan `Belum_Didukung` (misalnya ikat pinggang, kaus kaki, dasi, syal, pakaian adat).
- Tabel `Photographs per class in the tree` di laporan 17 kelas mencatat total 1.526 foto uji, termasuk 138 `Bukan_Pakaian` dan 113 `Belum_Didukung`.
- Sumber data dan pemetaan labelnya dicatat di `labels.json`; data Flat-lay menggabungkan beberapa sumber, dengan Fashionpedia dipakai sebagai pelengkap training saja.
- Data latih dibuat dan diukur di branch `feat/flatlay-pipeline`; laporan lengkapnya ada di `ml_workspace/scanner_v2/classifier17_report.md`.

**5. Penggabungan label di classifier 12 kelas generasi sebelumnya.** Karena hanya kategori Fashionpedia yang bisa diajarkan, beberapa label digabung:

- `Gaun` menggabungkan `dress` dan `jumpsuit`.
- `Sweter` menggabungkan `sweater` dan `cardigan`.
- `Mantel` menggabungkan `coat` dan `cape`.
- `Kaos` mengambil kategori `top, t-shirt, sweatshirt`, jadi hoodie ikut masuk ke `Kaos`.
- `Kemeja` menggabungkan `shirt` dan `blouse`.

### 4.7 Pelatihan, ekspor, dan pemeriksaan

Pelatihan dilakukan offline di `ml_workspace/`. Aplikasi hanya memakai hasil akhir `.tflite`.

Alur umum:

1. Siapkan data dengan script Python atau notebook.
2. Latih model dengan PyTorch atau Ultralytics YOLOv8. Untuk detektor, pelatihan dilakukan di GPU Kaggle atau disiapkan lewat notebook di `ml_workspace/yolo/`. Classifier 17 kelas adalah `yolov8n-cls` yang di-fine-tune selama 12 epoch dari checkpoint 15 kelas pada CPU; laporannya ada di `ml_workspace/scanner_v2/classifier17_report.md`.
3. Ekspor model ke ONNX lalu ke TensorFlow Lite, atau langsung lewat ekspor LiteRT Ultralytics. Model 17 kelas diekspor melalui ONNX dan `onnx2tf`.
4. Periksa bentuk input, bentuk output, dtype, dan jumlah kelas dengan `ml_workspace/scripts/tflite_io.py`.
5. Salin model ke `flutter_app/assets/models/`, perbarui `LICENSES.md`, lalu buat ulang `garment_labels.dart` dengan generator.
6. Jalankan aplikasi. Saat model dimuat, `ScanPipeline.checkContracts()` memeriksa kontrak tensor. Jika tidak cocok, aplikasi menampilkan kesalahan.

Beberapa pemeriksaan yang pernah dilakukan:

- Model bootstrap 10 kelas: akurasi `.tflite` dan PyTorch sama pada 179 gambar yang sama (179/179 argmax sama). Ini membuktikan konversi tidak merusak model.
- Selisih output ONNX dan PyTorch maksimal 2,68e-7.
- Model 17 kelas: hasil `tflite_io` menunjukkan input `[1, 224, 224, 3]` NHWC, output `[1, 17]`, sha256 `e978258897fe67fe54715c9fb5156ab07dd5603fe6e3d84af3922975f6cfb8fe`, dan probe export melihat `Alas_Kaki` dengan skor 0,9998. Generator juga memastikan jumlah kelas model sama dengan daftar 17 label.
- Sapuan 16 foto aset aplikasi dengan model lama dan model 18 kelas dicatat di `ml_workspace/artifacts/asset_sweep.md`. Sapuan ini adalah bukti lama; model 17 kelas diukur pada test set scanner_v2 dan belum diulang pada 16 foto aset yang sama.

### 4.8 Keputusan desain yang tercatat

Keputusan penting disimpan sebagai Architecture Decision Record (ADR) di `docs/adr/`. Tujuannya menjelaskan alasan dan alternatif yang ditolak.

| ADR | Keputusan singkat |
| --- | --- |
| 0001 | Inferensi Scanner berjalan di perangkat; `ml_workspace/` hanya untuk pekerjaan offline |
| 0002 | Model yang dibundel harus berlisensi permisif; aturan ini masih berlaku untuk model matting |
| 0003 | Katalog Kaggle direncanakan sebagai data latih classifier; statusnya sudah digantikan oleh ADR lain |
| 0004 | Item lemari disimpan di SQLite dengan ID, bukan nama |
| 0005 | Satu pakaian per foto: hapus latar, lalu klasifikasi Cutout; sudah digantikan ADR-0009 |
| 0006 | Classifier memakai YOLOv8 dan menerima konsekuensi lisensi AGPL-3.0 |
| 0007 | Dataset `Clothes_Dataset` dari Carousell ikut dipakai sebagai sumber data |
| 0008 | Data CC0 dan Carousell digabung menjadi data 18 kelas dengan deduplikasi |
| 0009 | Detektor mencari kotak dan kategori; classifier memberi nama setiap crop |
| 0010 | Izin `INTERNET` diperlukan untuk Supabase, bukan untuk inferensi Scanner |
| 0011 | Classifier dikirim bersama detektor; model final bukan model katalog 80 kelas |
| 0012 | Kontrak foto Scanner sempat berubah menjadi foto orang yang memakai pakaian; classifier dilatih ulang pada crop Fashionpedia menjadi 12 kelas. Kontrak input dan daftar kelasnya digantikan oleh ADR-0013 |
| 0013 | Model yang dikirim adalah classifier flat-lay 17 kelas (15 jenis pakaian + 2 kelas penolak); kategori classifier menang; crop yang ditolak dibuang dan pesannya ditampilkan |

Ada dua hal yang berubah dari proposal awal:

1. **MediaPipe tidak dipakai.** MediaPipe ImageSegmenter belum punya integrasi Flutter yang siap. Pemisahan latar memakai U²-Net small yang berlisensi Apache-2.0.
2. **Model detektor memakai Fashionpedia, sedangkan classifier yang dikirim memakai dataset flat-lay scanner_v2.** Detektor membutuhkan anotasi kotak dan Fashionpedia menyediakannya. Classifier 12 kelas sebelumnya juga memakai crop Fashionpedia. Setelah model 17 kelas dipilih, classifier memakai data flat-lay scanner_v2 dan kontrak foto kembali ke foto flat-lay sesuai ADR-0013.

### 4.9 Lisensi dan etika

Hal ini sering ditanyakan dosen, jadi harus dijawab dengan jelas:

- Model matting U²-Net memakai lisensi Apache-2.0. Asal dan hash tercatat.
- Bobot YOLOv8 hasil latihan sendiri memakai AGPL-3.0 karena Ultralytics menetapkan begitu. Ini diterima sebagai artefak perkuliahan yang tidak dijual dan tidak disebarluaskan. Repository belum memiliki file `LICENSE`; itu syarat sebelum distribusi.
- Dataset CC0 tidak membutuhkan atribusi. Dataset Kaggle dengan tag MIT hanya klaim pengunggah atas label, belum tentu atas foto. Anotasi Fashionpedia berlisensi CC BY 4.0, sedangkan fotonya tetap mengikuti ketentuan situs sumbernya.
- Model 17 kelas dilatih pada dataset flat-lay scanner_v2. Pemetaan sumber, label, dan alasan penolakannya tercatat di `ml_workspace/scanner_v2/labels.json`; foto latih tetap milik sumbernya dan tidak ikut dibagikan.
- Karena itu, bobot model dan APK dianggap artefak tugas, bukan produk komersial.
- Data pribadi pengguna dilindungi RLS. Foto mentah tidak dikirim ke model server. Cutout disimpan di bucket privat dengan signed URL.

### 4.10 Keterbatasan yang harus diakui

Batasan berikut sebaiknya disampaikan lebih dulu sebelum ditanya:

1. **Top-1 classifier 17 kelas adalah 89,84% pada 1.526 foto uji.** Angka itu termasuk 251 foto negatif yang memang seharusnya ditolak. Pada 992 foto flat-lay berisi pakaian asli, laporan branch mencatat top-1 85,69% dengan 3 penolakan salah (0,30%). Ini belum angka untuk produksi; koreksi pengguna tetap penting.
2. **Aksesori sekarang punya kelas sendiri, tetapi tetap ditandai.** Model 17 kelas mengenal `Tas`, `Jam_Tangan`, `Kacamata`, dan `Topi`. Walaupun recall-nya tinggi, aksesori kecil mudah tertukar sehingga layar review tetap menandai kategori `Accessories`. Detektor kategori `Accessories` juga masih lemah dengan AP50 0,3821.
3. **Kelas penolak belum sempurna.** Model bisa menolak `Bukan_Pakaian` dan `Belum_Didukung`, tetapi masih ada kesalahan. Laporan branch mencatat 5 botol parfum yang masih dibaca `Jam_Tangan` dan 2 item `Belum_Didukung` yang masuk `Bukan_Pakaian`. Sebaliknya, 3 dari 992 pakaian asli ikut ditolak.
4. **Model 17 kelas dilatih dan diukur pada foto flat-lay.** Akurasi pada foto pakaian yang dipakai orang belum diukur untuk model ini. Detektor yang masih dipakai dilatih pada foto Fashionpedia yang menampilkan orang memakai pakaian, jadi domain detektor dan classifier berbeda. ADR-0013 menetapkan kontrak input kembali ke flat-lay.
5. **Matting bisa ikut mengambil latar.** Warna dominan menjadi kurang akurat. Karena itu warna di layar review diperlakukan sebagai saran yang bisa diubah.
6. **Pakaian satu potong dipetakan ke Tops.** Gaun masuk ke kategori Tops karena kategori produk hanya lima. Ini keputusan produk yang belum diubah.
7. **Ambang keyakinan 60% masih sementara.** Ambang ini belum diukur per kelas di perangkat.
8. **Latensi belum diukur secara resmi.** Waktu proses per scan di HP belum dicatat sebagai angka. Pengukuran bisa ditambahkan dengan stopwatch di pipeline lalu diuji di perangkat.
9. **Tidak ada evaluasi pengguna nyata.** Yang sudah ada adalah test otomatis, laporan evaluasi test set, dan uji di emulator.

---

## 5. Rekomendasi outfit dan AI Stylist

### 5.1 Skor kecocokan outfit berbasis aturan

Skor kombinasi dihitung oleh `lib/logic/outfit_matcher.dart`. Ada tiga komponen:

1. **Warna.** Warna dua item dibandingkan di roda warna HSV.
   - Jika salah satu netral (abu-abu, hitam, putih), skornya 0,90.
   - Jarak hue 0 sampai 30 derajat: analog, skor 1,00.
   - Jarak 150 sampai 210 derajat: komplementer, skor 1,00.
   - Jarak 105 sampai 150 atau 210 sampai 255 derajat: triadik, skor 0,85.
   - Selain itu: kontras, skor 0,30.
2. **Formalitas.** Selisih formalitas dua item diberi hukuman. Rata-rata formalitas juga dibandingkan dengan target acara: Formal 4,5; Smart-Casual 3,5; Kasual 2,0; Sport 1,5.
3. **Acara.** Jika kedua item cocok untuk acara, skor 1,0. Jika hanya satu, 0,5. Jika tidak ada, 0.

Bobot ketiganya berubah menurut acara:

| Acara | Warna | Formalitas | Acara |
| --- | --- | --- | --- |
| Formal | 0,30 | 0,50 | 0,20 |
| Smart-Casual | 0,45 | 0,35 | 0,20 |
| Kasual | 0,55 | 0,20 | 0,25 |
| Sport | 0,55 | 0,20 | 0,25 |

Skor sebuah kombinasi adalah rata-rata skor semua pasangan item di dalamnya. Pasangan yang tidak boleh dipakai bersama, misalnya dua atasan, diberi skor 0. Pengecualian: Outerwear dan Accessories boleh ditumpuk di atas item lain.

Skor ini bukan Machine Learning. Ini sistem aturan yang dibuat programmer. Kelebihannya: hasilnya bisa dijelaskan, misalnya "warna komplementer, formalitas seimbang, cocok Formal". Kekurangannya: bobotnya belum dipelajari dari data preferensi pengguna.

### 5.2 AI Stylist

AI Stylist adalah lapisan percakapan di atas lemari pengguna. Cara kerjanya:

1. `parseIntent()` membaca kata kunci dari pertanyaan. Contohnya kata "kondangan", "formal", "ngampus", "sport", warna "navy" atau "hitam", dan kategori "kemeja" atau "sepatu". Hasilnya berupa `StylistIntent`.
2. Layanan mengambil item lemari pengguna dari Supabase atau cache. Item yang namanya mengandung "masuk cucian" disaring keluar.
3. Layanan mencoba mengambil katalog dari tabel opsional `catalog_items` atau `partner_items` jika tabelnya ada.
4. Jika `GEMINI_API_KEY` diisi saat build, permintaan dikirim ke Gemini API dengan data lemari dan katalog. Jawaban Gemini diminta dalam bentuk JSON.
5. Jika Gemini gagal atau tidak ada, layanan memakai aturan lokal:
   - Prioritas 1: kombinasi dari lemari pengguna.
   - Prioritas 2: rekomendasi katalog jika tabel katalog ada.
   - Prioritas 3: inspirasi gaya terstruktur jika lemari belum lengkap.
6. Skor tampilan dari jalur lokal dibatasi 50 sampai 94 supaya tidak dibuat-buat menjadi 100.

Jadi AI Stylist bukan model yang dilatih tim. AI Stylist adalah fitur yang memakai LLM eksternal secara opsional, dengan jatuhan ke aturan lokal. Ini penting dikatakan dengan jujur.

### 5.3 Yang benar-benar ML, yang klasik, dan yang aturan

Tabel ini berguna saat dosen bertanya "bagian mana yang AI?"

| Bagian | Jenis | Apakah dilatih tim? |
| --- | --- | --- |
| Detektor pakaian | Deep learning, YOLOv8n detection | Ya, dilatih pada Fashionpedia |
| Classifier jenis pakaian | Deep learning, YOLOv8n-cls 17 kelas | Ya, dilatih pada dataset flat-lay scanner_v2 |
| Pemisah latar | Deep learning, U²-Net small | Tidak, memakai model pra-latih Apache-2.0 |
| Warna dominan | K-Means, algoritma klasik | Tidak, ditulis di Dart |
| Skor kecocokan outfit | Aturan berbobot | Tidak |
| Rekomendasi pasangan item | Aturan berbobot | Tidak |
| AI Stylist | LLM eksternal opsional dan aturan lokal | Tidak ada model yang dilatih tim |

---

## 6. Proses kerja, bukti, dan hal yang belum dikerjakan

### 6.1 Cara tim bekerja

- Repository memakai Git dan GitHub. Pekerjaan dilakukan di branch fitur dan digabung lewat pull request ke branch `develop`.
- Riwayat repository berisi lebih dari 280 commit dari Oktober sampai Desember 2026. Ada 5 anggota kelompok yang tercatat di README.
- Setiap perubahan penting disertai alasan di commit, ADR, atau dokumen di `docs/`.
- Ada checklist review di `docs/review-checklist.md` dan catatan review AI di `docs/ai-review-vs-keputusan.md`. Banyak temuan AI diterima, tetapi ada juga yang ditolak karena salah atau karena merusak data. Contohnya, usulan memakai pemeriksaan hash persis untuk duplikat ditolak setelah diukur karena foto latar kosong bisa punya hash mirip. Contoh lain, klaim bahwa perubahan label tidak memengaruhi kombinasi terbukti salah setelah membaca `labels.json`.
- CI menjalankan format, analyze, dan test untuk setiap pull request.

### 6.2 Perintah untuk membuktikan klaim

Jalankan perintah aplikasi dari folder `flutter_app/`:

```bash
flutter pub get
flutter analyze lib test
dart format --output=none --set-exit-if-changed lib test
flutter test
```

Perintah ML dijalankan dari root repository. Beberapa perintah membutuhkan Python, Kaggle CLI, atau akun Kaggle:

```bash
# membaca kontrak tensor model tanpa TensorFlow
python ml_workspace/scripts/tflite_io.py flutter_app/assets/models/garment_classifier.tflite
python ml_workspace/scripts/tflite_io.py flutter_app/assets/models/garment_detector.tflite
python ml_workspace/scripts/tflite_io.py flutter_app/assets/models/u2netp_320.tflite

# memeriksa apakah label Dart sesuai dengan model 17 kelas yang dikirim
python ml_workspace/scripts/gen_dart_labels.py --check

# melihat laporan hasil latihan
cat ml_workspace/scanner_v2/classifier17_report.md
cat ml_workspace/yolo/artifacts/detector/report.md
cat ml_workspace/yolo/artifacts/crops/report.md
cat ml_workspace/yolo/artifacts/report.md
cat ml_workspace/bootstrap/artifacts/report.md
```

Perintah di atas memakai `cat` untuk contoh di lingkungan Unix. Di Windows PowerShell, gunakan `Get-Content` pada path yang sama.

Berkas bukti utama:

| Klaim | Berkas bukti |
| --- | --- |
| Model dan lisensi | `flutter_app/assets/models/LICENSES.md` |
| Kontrak label 17 kelas | `ml_workspace/scanner_v2/classes.json`, `ml_workspace/scanner_v2/labels.json` |
| Hasil classifier 17 kelas (dikirim) | `ml_workspace/scanner_v2/classifier17_report.md` |
| Hasil detektor | `ml_workspace/yolo/artifacts/detector/report.md` |
| Hasil classifier 12 kelas (generasi sebelumnya) | `ml_workspace/yolo/artifacts/crops/report.md` |
| Hasil model 18 kelas | `ml_workspace/yolo/artifacts/report.md` |
| Hasil model bootstrap 10 kelas | `ml_workspace/bootstrap/artifacts/report.md` |
| Alasan keputusan | `docs/adr/0001` sampai `0013` |
| Kontrak multi item | `docs/multi-item-scan.md` |
| Kontrak database | `supabase/migrations/`, `docs/ERD.md` |
| Panduan Supabase | `supabase/README.md`, `supabase/PANDUAN-ANGGOTA.md` |
| Uji foto aset | `ml_workspace/artifacts/asset_sweep.md` |

### 6.3 Yang belum dikerjakan

- Smart Affiliate dan Missing Piece Detector.
- Outfit Checker sebagai fitur terpisah.
- Admin Partner Catalog.
- Prediksi cuaca.
- Notifikasi terjadwal.
- Pengukuran latensi resmi.
- Evaluasi pengguna nyata dan pengumpulan data preferensi.
- Model yang dilatih khusus untuk skor rekomendasi.
- Perbaikan ambang keyakinan per kelas.
- Pengukuran akurasi end-to-end dengan detektor dan model 17 kelas pada foto flat-lay.
- Pengukuran model 17 kelas pada foto pakaian yang dipakai orang.
- Pemisahan lebih lanjut untuk aksesori atau penolakan yang masih salah.

---

## 7. Skenario demo dan cara menjelaskan

### 7.1 Persiapan sebelum demo

1. Pastikan aplikasi dibangun dengan kredensial Supabase jika ingin memperlihatkan login dan sinkronisasi sungguhan.

   ```bash
   cd flutter_app
   flutter run --dart-define=SUPABASE_URL=https://<project-ref>.supabase.co \
               --dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable-key>
   ```

2. Jika memakai Gemini untuk AI Stylist, tambahkan `--dart-define=GEMINI_API_KEY=...`.
3. Siapkan akun uji dan beberapa item lemari. Jangan mengandalkan data kosong.
4. Siapkan foto uji. Menurut ADR-0013, model 17 kelas dilatih dan diukur pada foto flat-lay, misalnya pakaian yang ditata di latar polos. Pilih foto yang terang dan jelas. Hindari foto dengan banyak aksesori kecil karena aksesori masih ditandai untuk diperiksa.
5. Siapkan cadangan jika jaringan bermasalah. Aplikasi masih bisa membaca cache, tetapi penyimpanan baru membutuhkan koneksi ke Supabase.
6. Jangan menghafal angka tanpa tahu sumbernya. Buka `docs/adr/0013` dan `flutter_app/assets/models/LICENSES.md` jika dosen meminta bukti model yang dikirim.

### 7.2 Urutan demo yang disarankan

| Langkah | Yang dilakukan | Yang dijelaskan |
| --- | --- | --- |
| 1 | Buka aplikasi dari kondisi keluar | Onboarding, intro, lalu login. Jelaskan bahwa sesi tersimpan bisa langsung masuk |
| 2 | Masuk ke Beranda | Sapaan, Today's Look, jumlah item nyata, quick actions, dan navigasi bawah |
| 3 | Buka Pindai dan pilih foto | Panduan foto, model berjalan di perangkat, foto mentah tidak dikirim ke server |
| 4 | Tunjukkan hasil scan | Kotak deteksi, Cutout, kategori, warna, nama, dan keyakinan model |
| 5 | Ubah satu field lalu simpan | Perubahan pengguna dihargai. Jelaskan koreksi manual sebagai pengaman |
| 6 | Buka Lemari | Item baru muncul. Coba pencarian atau filter kategori |
| 7 | Buka detail item lalu buat kombinasi | Skor harmoni warna, formalitas, acara, dan batas minimum |
| 8 | Simpan kombinasi, buka Planner | Pilih kombinasi untuk hari tertentu, lalu lihat Today's Look di Beranda |
| 9 | Buka AI Stylist | Tulis pertanyaan, tunjukkan kartu rekomendasi, dan jelaskan jalur Gemini serta aturan lokal |
| 10 | Buka Profil | Ganti tema atau bahasa, tunjukkan statistik nyata |

### 7.3 Kalimat pembuka yang bisa dipakai

> "GAYAKU adalah aplikasi Flutter untuk mengelola lemari pakaian digital dan menyusun kombinasi outfit. Bagian Machine Learning ada di Smart Scanner: kami melatih detektor YOLOv8 untuk menemukan pakaian, memakai U²-Net untuk menghapus latar, dan melatih classifier 17 kelas untuk menamai potongan pakaian atau menolak foto yang bukan pakaian. Model 17 kelas mencapai top-1 89,84% dan top-5 99,48% pada 1.526 foto uji. Semua inferensi berjalan di perangkat. Rekomendasi outfit saat ini memakai aturan berbobot, sedangkan AI Stylist memakai Gemini secara opsional dengan aturan lokal sebagai cadangan."

Kalimat ini pendek, jujur, dan langsung menyebut batas antara ML dan aturan.

### 7.4 Jika demo gagal

- Jika model gagal dimuat, tampilkan pesan kesalahan dan jelaskan bahwa aplikasi memeriksa kontrak tensor saat memuat.
- Jika kamera tidak tersedia, pakai galeri.
- Jika Supabase tidak terhubung, tunjukkan cache dan pemberitahuan offline. Jelaskan bahwa penyimpanan baru tidak boleh dianggap berhasil saat backend menolak.
- Jika satu foto berisi beberapa pakaian dan hasilnya salah, tunjukkan tombol Edit dan fitur hapus item sebelum simpan. Jangan menyembunyikan kegagalan model.

---

## 8. Latihan menjawab pertanyaan dosen

Bagian ini berisi pertanyaan yang sering muncul saat presentasi proyek mobile dan Machine Learning. Jawaban dibuat pendek supaya mudah diingat. Kembangkan dengan contoh dan bukti dari bagian sebelumnya.

### 8.1 Pertanyaan umum dan konsep produk

**1. Jelaskan proyek Anda dalam satu menit.**

GAYAKU adalah aplikasi mobile untuk mencatat pakaian dan menyusun kombinasi outfit. Pengguna memindai pakaian dengan kamera, aplikasi menghapus latar, mengenali jenis pakaian, membaca warna dominan, lalu menyimpannya ke lemari digital. Dari data itu, pengguna bisa membuat kombinasi, melihat skor kecocokan, merencanakan outfit mingguan, dan bertanya ke AI Stylist. Semua pemrosesan gambar berjalan di perangkat.

**2. Masalah apa yang benar-benar diselesaikan?**

Tiga masalah: pakaian tidak tercatat rapi, pengguna bingung memadukan warna dan formalitas, dan pengguna tidak punya rencana outfit untuk acara tertentu. Solusinya adalah digitalisasi pakaian lewat scan, penilaian kombinasi berbasis aturan, dan planner mingguan.

**3. Apa bedanya dengan aplikasi belanja fashion?**

GAYAKU berpusat pada pakaian yang sudah dimiliki pengguna. Aplikasi belanja berpusat pada produk yang dijual. Fitur afiliasi produk partner memang ada di proposal, tetapi belum diimplementasikan di kode. Jangan mengklaim GAYAKU sebagai aplikasi belanja.

**4. Siapa target pengguna?**

Semua gender yang punya kebutuhan memilih outfit, terutama mahasiswa atau pekerja muda yang punya banyak kegiatan dengan tingkat formalitas berbeda. Aplikasi memakai empat acara: Formal, Smart-Casual, Kasual, dan Sport.

**5. Fitur apa saja yang sudah selesai?**

Yang sudah berjalan: onboarding, autentikasi, profil, beranda, navigasi, Smart Scanner, Wardrobe, pembuat kombinasi, favorit, planner mingguan, AI Stylist, tema, bahasa, Supabase, cache lokal, test, dan CI. Yang belum: Smart Affiliate, Outfit Checker, Admin Partner Catalog, prediksi cuaca, dan notifikasi terjadwal.

**6. Apa kontribusi kelompok, bukan hanya memakai library?**

Kelompok mengerjakan alur aplikasi, skema database dan RLS, jembatan Supabase, cache SQLite, pipeline scan di perangkat, aturan penilaian kombinasi, pelatihan dan evaluasi model, penyaringan data duplikat, kontrak tensor, generasi label, test, dan dokumentasi keputusan. Library memang dipakai, tetapi integrasi, data, aturan, pengujian, dan keputusan desain dikerjakan sendiri.

### 8.2 Pertanyaan mobile dan Flutter

**7. Kenapa memakai Flutter?**

Flutter memungkinkan satu kode untuk Android dan iOS, mendukung `tflite_flutter` untuk model di perangkat, dan cocok dengan keterampilan tim. Semua layar dan model berjalan dari satu proyek Dart.

**8. Kenapa tidak memakai Provider, Riverpod, atau Bloc?**

Aturan tim di `AGENTS.md` meminta aplikasi tetap sederhana: `Navigator` biasa, `StatefulWidget`, dan `ValueNotifier`. Untuk skala proyek ini, `ValueNotifier` cukup untuk data yang perlu didengarkan seperti daftar item, kombinasi, planner, tema, dan bahasa. Menambah paket berarti menambah ketergantungan yang harus dipelajari semua anggota.

**9. Bagaimana alur data dari layar ke database?**

Layar memanggil service, misalnya `saveWardrobeItem()`. Service menulis ke Supabase lebih dulu. Jika berhasil, fungsi itu memperbarui cache SQLite dan `ValueNotifier`. Semua widget yang mendengarkan `wardrobeItems` otomatis menggambar ulang. Jika backend gagal, cache tidak diubah dan pengguna melihat pesan kesalahan.

**10. Kenapa memakai Supabase dan SQLite sekaligus?**

Supabase membuat data mengikuti akun dan bisa dipakai di perangkat lain. SQLite membuat aplikasi bisa dibuka cepat, menampilkan data terakhir saat offline, dan tidak bergantung pada jaringan untuk membaca. Supabase adalah sumber utama, SQLite adalah salinan lokal per akun.

**11. Bagaimana aplikasi menangani kondisi offline?**

Saat aplikasi dibuka, cache dibaca lebih dulu. Setelah itu aplikasi mencoba sinkronisasi. Jika gagal, layar tetap memakai cache dan menandai bahwa data mungkin belum terbaru. Untuk operasi tulis, aplikasi menolak memberi tanda berhasil jika Supabase gagal. Belum ada antrean sinkronisasi offline untuk penulisan.

**12. Bagaimana keamanan data pengguna?**

Supabase Auth menangani login. Semua tabel memakai Row Level Security, jadi pengguna hanya bisa membaca dan mengubah barisnya sendiri. Bucket foto bersifat privat dan diakses dengan signed URL. Kunci rahasia `service_role` tidak pernah masuk aplikasi. Yang dipakai hanya kunci publik.

**13. Kenapa item dan kombinasi memakai ID, bukan nama?**

Nama bisa berubah. Jika kombinasi menyimpan nama, mengganti nama pakaian akan membuat kombinasi kehilangan item. Dengan UUID, mengganti nama tidak memutus referensi. ID yang dibuat di perangkat juga sama dengan ID di Supabase, sehingga tidak ada dua sistem identitas.

**14. Bagaimana tema dan aksesibilitas dijaga?**

Warna, radius, dan durasi animasi disimpan di `lib/theme/app_theme.dart` sebagai token. Tema terang dan gelap memakai palet yang berbeda. Nilai kontras dicatat di komentar dan mengikuti batas WCAG AA. Font dibundel di aplikasi supaya tidak berubah karena unduhan internet.

**15. Bagaimana dukungan bahasa Indonesia dan Inggris?**

Ada `globalLanguage` yang bisa bernilai `id` atau `en`. Layar membaca nilai itu dan memilih teks yang sesuai. Pilihan bahasa disimpan di `SharedPreferences`. Nilai database tetap memakai istilah Inggris seperti `Tops` dan `Bottoms` agar filter dan data tidak perlu dimigrasi.

**16. Bagaimana aplikasi menguji layar tanpa perangkat?**

Widget test menjalankan aplikasi di mesin uji dengan layanan palsu. Contohnya `scan_screen_test.dart` memakai scanner palsu untuk menguji carousel dua pakaian, sedangkan `wardrobe_screen_test.dart` memakai katalog tetap. Untuk database, test memakai `sqflite_common_ffi` pada file sementara.

**17. Apa yang diuji oleh CI?**

CI menjalankan `dart format`, `flutter analyze`, dan `flutter test` pada setiap push dan pull request. Versi Flutter dikunci ke 3.47.2 supaya hasilnya stabil. Saat dokumen ini dibuat, 186 test lulus dan analyze bersih.

**18. Apa keterbatasan aplikasi mobile saat ini?**

Masih ada layar yang membaca Supabase langsung untuk data pelengkap, belum ada antrean tulis offline, belum ada pengiriman notifikasi, dan pengujian belum mencakup semua alur di perangkat fisik. Fitur afiliasi, outfit checker, dan admin katalog juga belum ada.

### 8.3 Pertanyaan Machine Learning dan Computer Vision

**19. Jelaskan pipeline Smart Scanner.**

Foto masuk, lalu detektor YOLOv8n mencari kotak pakaian dan kategori kasar. Setiap kotak dipotong. Potongan dihapus latarnya dengan U²-Net small menjadi Cutout. Cutout dibaca warna dominannya dengan K-Means dan diklasifikasi dengan classifier 17 kelas. Jika classifier memilih kelas penolak, crop dibuang dan pesannya ditampilkan. Hasil lain ditampilkan di layar review untuk dikoreksi pengguna sebelum disimpan.

**20. Bagian mana yang benar-benar Machine Learning?**

Detektor dan classifier adalah model deep learning yang dilatih kelompok. Pemisah latar adalah model deep learning pra-latih. Warna dominan memakai K-Means, algoritma klasik. Skor outfit dan rekomendasi pasangan memakai aturan. AI Stylist memakai LLM eksternal secara opsional, bukan model yang dilatih kelompok.

**21. Kenapa tidak memakai MediaPipe seperti proposal?**

MediaPipe ImageSegmenter belum memiliki integrasi Flutter yang siap dipakai. Kami menggantinya dengan U²-Net small yang berlisensi Apache-2.0 dan bisa dijalankan lewat `tflite_flutter`. Keputusan dan alternatif yang ditolak tercatat di ADR-0002 dan ADR-0005.

**22. Kenapa memilih U²-Net small?**

Ukurannya kecil, sekitar 4,6 MB, lisensinya Apache-2.0, dan sudah tersedia dalam format `.tflite`. Model yang lebih besar bisa lebih bagus di tepi objek, tetapi menambah puluhan MB ke APK. Ini kompromi yang disengaja.

**23. Kenapa memakai YOLOv8?**

YOLOv8 punya varian deteksi dan klasifikasi, toolchain yang mapan, dan mudah dilatih pada data kotak seperti Fashionpedia. Konsekuensinya, bobot YOLOv8 berlisensi AGPL-3.0. Kami menerima konsekuensi itu untuk artefak perkuliahan dan mencatatnya di ADR-0006.

**24. Kenapa classifier dijalankan pada Cutout atau crop, bukan foto mentah?**

Model 17 kelas dilatih pada foto flat-lay pakaian, lalu di aplikasi classifier menerima Cutout atau crop 224 px. Memotong latar lebih dulu membuat objek yang dilihat model lebih fokus, walaupun model 17 kelas sendiri dilatih pada foto flat-lay tanpa tahap matte.

**25. Kenapa sekarang 17 kelas, bukan 10, 12, atau 18 kelas?**

Model 10 kelas adalah model bootstrap dari data CC0. Model 18 kelas adalah hasil penggabungan dua sumber data. Model 12 kelas adalah classifier Fashionpedia sebelumnya. Model yang dikirim sekarang adalah classifier 17 kelas dari dataset flat-lay scanner_v2: 15 jenis pakaian ditambah 2 kelas penolak, `Bukan_Pakaian` dan `Belum_Didukung`. Keputusan ini ada di ADR-0013 dan daftar kelasnya di `ml_workspace/scanner_v2/classes.json`.

**26. Berapa akurasi model yang dikirim sekarang?**

Detektor: mAP50 0,7081 dan mAP50-95 0,5417. Classifier 17 kelas: top-1 89,84%, top-5 99,48%, dan macro-F1 0,8879 pada 1.526 foto test. Angka 67,84% adalah milik classifier 12 kelas generasi sebelumnya.

**27. Apa arti top-1, top-5, macro-F1, dan mAP?**

Top-1 adalah persentase tebakan pertama yang benar. Top-5 adalah persentase jawaban benar ada di lima teratas. Macro-F1 adalah rata-rata F1 semua kelas dengan bobot sama. mAP adalah rata-rata precision deteksi pada ambang IoU tertentu. Penjelasan lengkap ada di bagian 4.5.

**28. Kenapa top-1 89,84% belum boleh disebut sempurna?**

Karena angka itu diukur pada 1.526 foto uji 17 kelas, termasuk 251 foto negatif yang seharusnya ditolak. Pada 992 foto flat-lay berisi pakaian asli, laporan branch mencatat top-1 85,69% dengan 3 penolakan salah (0,30%). Model masih bisa salah pada kelas yang mirip, misalnya Mantel, Kemeja, Sweter, dan Gaun. Karena itu aplikasi tetap menyediakan layar koreksi.

**29. Kenapa akurasi model 10 kelas 91,94% lebih tinggi daripada 89,84%?**

Karena tugasnya berbeda. Model 10 kelas dilatih dan diuji pada foto produk berlatar putih dengan 10 kelas, sedangkan model 17 kelas diuji pada 1.526 foto flat-lay dengan 17 kelas termasuk dua kelas penolak. Jumlah kelas, data, dan tingkat kesulitan berbeda, jadi angka tidak boleh dibandingkan langsung.

**30. Bagaimana mencegah kebocoran data antara train dan test?**

Split dilakukan per foto, bukan per file acak. Untuk data gabungan, script mendeteksi duplikat dengan SHA-256, nama file, tanda tangan gambar 16x16, dan dHash. Script juga menolak menulis folder jika ada duplikat yang masuk ke dua split sekaligus.

**31. Bagaimana warna dominan dihitung?**

Potongan pakaian dibaca pikselnya yang tidak transparan. K-Means dengan 5 klaster dijalankan pada sampel piksel. Centroid yang paling dominan dicocokkan ke 18 nama warna Indonesia menggunakan HSV. Ini algoritma klasik, bukan model yang dilatih.

**32. Bagaimana model dipastikan cocok dengan aplikasi?**

Ada tiga pengaman: daftar kelas model dicatat di `classes.json`, file label Dart dibuat oleh generator, dan `checkContracts()` memeriksa bentuk input, bentuk output, dtype, dan jumlah kelas saat model dimuat. Jika tidak cocok, aplikasi menampilkan kesalahan.

**33. Bagaimana scan banyak pakaian dalam satu foto bekerja?**

Detektor menghasilkan beberapa kotak. Kotak diurutkan dari yang terbesar, duplikat dengan kategori sama dan IoU di atas 0,70 dibuang, dan maksimal 6 item ditampilkan. Setiap kotak diproses terpisah. Crop yang ditolak classifier dibuang, sedangkan item lain tetap diproses. Pengguna bisa menghapus item yang salah sebelum menyimpan.

**34. Kenapa aksesori sulit dikenali?**

Model 17 kelas sekarang punya kelas aksesori sendiri: `Tas`, `Jam_Tangan`, `Kacamata`, dan `Topi`. Recall test-nya tinggi, misalnya `Jam_Tangan` 100% dan `Kacamata` 100%. Namun aksesori kecil tetap mudah tertukar, dan kategori `Accessories` pada detektor masih lemah (AP50 0,3821). Karena itu item `Accessories` tetap ditandai untuk diperiksa pengguna.

**35. Apakah model bisa menolak foto yang bukan pakaian?**

Bisa, secara terbatas. Model 17 kelas punya kelas penolak `Bukan_Pakaian` dan `Belum_Didukung`. Pada data uji, F1 keduanya 0,964. Namun penolakan belum sempurna: laporan branch mencatat 5 botol parfum yang masih dibaca `Jam_Tangan` dan 2 item `Belum_Didukung` yang masuk `Bukan_Pakaian`. Sebaliknya, 3 dari 992 pakaian asli ikut ditolak.

**36. Kenapa kontrak foto kembali ke flat-lay?**

Karena model 17 kelas dilatih dan diukur pada data flat-lay. Akurasi pada foto pakaian yang dipakai orang belum diukur untuk model ini. ADR-0013 menggantikan kontrak foto orang dari ADR-0012 untuk model yang dikirim. Detektor masih dilatih pada foto Fashionpedia yang menampilkan orang memakai pakaian, sehingga domain detektor dan classifier berbeda dan perlu diukur end-to-end.

**37. Apakah Smart Scanner butuh internet?**

Tidak untuk inferensi. Model ada di dalam APK dan berjalan di perangkat. Internet dibutuhkan untuk login dan sinkronisasi Supabase. Foto mentah tidak dikirim ke server model. Saat item disimpan, Cutout diunggah ke Supabase Storage privat.

**38. Berapa ukuran model dan berapa lama prosesnya?**

Tiga model berukuran total sekitar 23,20 MB: detektor 12,8 MB, matting 4,6 MB, classifier 17 kelas 5,9 MB. Latensi per scan belum diukur secara resmi. Jika ditanya, jawab terus terang dan sebutkan cara mengukurnya dengan stopwatch di pipeline lalu uji di perangkat.

**39. Data apa yang dipakai dan bagaimana lisensinya?**

Model 17 kelas dilatih pada dataset flat-lay scanner_v2: 15 jenis pakaian ditambah dua kelas penolak. Pemetaan sumber dan label ada di `ml_workspace/scanner_v2/labels.json`; laporannya di `ml_workspace/scanner_v2/classifier17_report.md`. Detektor memakai Fashionpedia. Data yang pernah dipakai sebelumnya: CC0 `clothing-dataset-small`, `Clothes_Dataset` dari Kaggle, dan crop Fashionpedia. Model matting berlisensi Apache-2.0. Bobot YOLOv8 berlisensi AGPL-3.0 dan hanya untuk artefak perkuliahan. Detail ada di ADR-0002, 0003, 0006, 0007, 0008, 0012, dan 0013.

**40. Apakah rekomendasi outfit memakai Machine Learning?**

Belum. Skor kombinasi memakai aturan berbobot: harmoni warna HSV, formalitas, dan acara. Model rekomendasi berbasis data preferensi pengguna adalah rencana berikutnya, bukan fitur yang sudah ada.

**41. Apakah AI Stylist dilatih sendiri?**

Tidak. AI Stylist memanggil Gemini jika kunci API tersedia. Jika tidak, AI Stylist memakai aturan lokal untuk menyusun kombinasi dari lemari. Jadi yang dibuat tim adalah integrasi, prompt, parsing jawaban, dan jalur cadangan lokal.

**42. Bagaimana mengukur keberhasilan model di aplikasi nyata?**

Yang sudah ada: data test held-out model 17 kelas (1.526 foto), confusion matrix, laporan 992 foto flat-lay nyata di branch, 186 test otomatis, dan uji di emulator. Yang belum ada: evaluasi pengguna nyata, pengukuran latensi, pengukuran akurasi per kelas di perangkat, dan pengukuran end-to-end dengan detektor pada foto flat-lay. Sebutkan dengan jujur jika ditanya.

**43. Apa bukti bahwa konversi model tidak rusak?**

Untuk model bootstrap 10 kelas, akurasi `.tflite` sama dengan PyTorch pada 179 gambar yang sama, dengan 179 dari 179 argmax sama. Selisih ONNX dan PyTorch maksimal 2,68e-7. Untuk model 17 kelas, hasil `tflite_io` menunjukkan input `[1, 224, 224, 3]` NHWC, output `[1, 17]`, dan probe export melihat `Alas_Kaki` dengan skor 0,9998; generator juga mencocokkan 17 kelas model dengan 17 label Dart.

### 8.4 Pertanyaan yang sering menjebak

**44. Jadi angka yang dipakai 89,84%, 67,84%, atau 91,94%?**

Model yang dikirim sekarang adalah classifier 17 kelas dengan top-1 89,84% dan top-5 99,48% pada 1.526 foto uji. Angka 67,84% adalah classifier 12 kelas generasi sebelumnya. Angka 91,94% milik model bootstrap 10 kelas yang lebih lama. Jangan mencampur ketiganya. Bukti model yang dikirim ada di `flutter_app/assets/models/LICENSES.md` dan ADR-0013.

**45. Berarti model 17 kelas lebih baik daripada model 12 kelas?**

Pada data flat-lay, model 17 kelas jauh lebih cocok: top-1 89,84% dibanding model 12 kelas yang hanya mencapai 47,78% ketika diuji lintas domain pada 992 foto flat-lay. Tetapi keduanya tetap tidak bisa dibandingkan langsung tanpa menyebut data, kelas, dan split yang sama. Model 12 kelas dilatih pada crop Fashionpedia pakaian yang dipakai orang, sedangkan model 17 kelas dilatih pada flat-lay.

**46. Kalau foto tidak dikirim ke server, kenapa ada bucket `cutouts`?**

Yang tidak dikirim adalah foto mentah untuk inferensi model. Saat pengguna menyimpan item, gambar Cutout transparan diunggah ke bucket privat Supabase supaya lemari bisa disinkronkan ke perangkat lain. Kedua hal ini berbeda dan perlu dijelaskan dengan urutan yang benar.

**47. Kenapa README atau dokumen lama menyebut model bootstrap, 12 kelas, dan angka 91%?**

Dokumen lama ditulis sebelum model 17 kelas dipasang. Kode, aset model, `LICENSES.md`, dan ADR-0013 adalah sumber kebenaran untuk kondisi sekarang. Lihat bagian 9.

**48. Detektor dan classifier memberi kategori berbeda. Mana yang dipakai?**

Sekarang kategori classifier yang menang jika keduanya berbeda. Ini sesuai `docs/multi-item-scan.md` dan lebih tepat untuk model 17 kelas yang lebih rinci. Kategori detektor tetap disimpan di `ScanResult` untuk audit. Kode dan teks kontrak sudah selaras untuk aturan ini.

**49. Apakah proyek ini hanya memakai model orang?**

Tidak. Model matting memang model pra-latih Apache-2.0, tetapi detektor dan classifier dilatih sendiri dari data yang disiapkan sendiri. Kelompok juga mengerjakan penyaringan duplikat, pelatihan, evaluasi, ekspor, pemeriksaan kontrak tensor, integrasi ke aplikasi, dan test. Penggunaan model pra-latih untuk satu tahap adalah keputusan teknis yang dicatat, bukan satu-satunya isi proyek.

**50. Bagian tersulit apa dan bagaimana mengatasinya?**

Bagian tersulit adalah menyatukan model ke aplikasi tanpa hasil yang menyesatkan. Contohnya, jumlah kelas model dan label Dart bisa tidak cocok, foto bisa masuk ke train dan test sekaligus, dan konversi model bisa rusak tanpa error. Solusinya: generator label yang menolak ketidakcocokan, deduplikasi sebelum split, laporan konversi, pemeriksaan kontrak tensor saat model dimuat, dan layar koreksi pengguna.

**51. Apa yang akan dilakukan jika diberi waktu tambahan?**

Urutan yang masuk akal: ukur akurasi end-to-end dengan detektor dan model 17 kelas pada foto flat-lay, ukur model 17 kelas pada foto pakaian yang dipakai orang, ukur latensi di perangkat, ukur ambang keyakinan per kelas, perbaiki kelas dan penolakan yang masih salah, selesaikan fitur proposal yang belum ada, kumpulkan data preferensi pengguna, lalu ubah skor rekomendasi menjadi model yang dilatih jika datanya sudah ada.

**52. Apakah aplikasi akan crash jika model tidak ada?**

Tidak. `ScanPipeline.load()` menangkap kegagalan dan mengubahnya menjadi pesan pengguna. Jika model detektor tidak ada, pipeline memakai jalur satu item. Jika kontrak tensor salah, aplikasi gagal dengan pesan yang jelas, bukan menghasilkan label acak.

**53. Apakah Smart Affiliate dan Outfit Checker sudah selesai?**

Belum. Keduanya ada di proposal, tetapi belum ada layar dan alurnya di kode. AI Stylist punya jalur opsional ke tabel katalog jika tabel itu ada, tetapi itu bukan fitur afiliasi lengkap. Jangan mengklaim keduanya selesai.

**54. Kenapa kategorinya lima dan bukan ada kategori Dress?**

Lima kategori adalah keputusan produk yang tercatat di `CONTEXT.md`: Tops, Bottoms, Outerwear, Shoes, Accessories. Gaun dipetakan ke Tops karena tidak ada slot lain. Menambah kategori akan mengubah database, filter, dan aturan kombinasi, jadi itu keputusan produk, bukan sekadar perubahan label.

**55. Kenapa katalog Kaggle 80 kelas tidak dipakai?**

Rencana itu dibuat sebelum keputusan model berubah beberapa kali. Keputusan yang berlaku sekarang ada di ADR-0013: model yang dikirim adalah classifier 17 kelas dari dataset flat-lay scanner_v2. Model katalog Kaggle tetap menjadi bahan eksperimen, bukan model yang dikirim. ADR-0011 dan ADR-0012 mencatat riwayat keputusan sebelumnya.

**56. Apakah sudah diuji di HP fisik?**

Bukti yang ada saat ini adalah test otomatis, laporan evaluasi test set, uji di emulator, dan screenshot di folder `screenshots/`. Jangan mengklaim uji fisik yang tidak tercatat. Jika diminta, sebutkan rencana pengujian di perangkat fisik dan apa yang ingin diukur, misalnya latensi dan konsistensi hasil.

**57. Datasetnya berapa banyak?**

Model 17 kelas yang dikirim diuji pada 1.526 foto flat-lay, termasuk 251 foto negatif. Detektor dilatih pada 4.030 foto train Fashionpedia dan diuji pada 2.000 foto test. Classifier 12 kelas sebelumnya dilatih pada 18.157 crop train, 2.286 crop val, dan diuji pada 2.276 crop test. Sebelumnya ada data CC0 3.068/341/372 dan data gabungan 9.728 foto unik. Semua angka ada di laporan masing-masing.

**58. Mengapa memakai ambang keyakinan 60%?**

Itu nilai sementara yang konservatif. Kontrak menyebut ambang akhir perlu diukur per kelas di perangkat karena kelas sulit dan kelas mudah tidak bisa memakai satu ambang yang sama. Nilai 60% dipakai untuk memberi tanda agar pengguna memeriksa, dan kategori `Accessories` juga tetap ditandai.

### 8.5 Strategi menjawab saat tidak tahu atau lupa angka

Gunakan pola ini: sebutkan apa yang sudah diketahui, akui yang belum diukur, lalu sebutkan cara mengukurnya.

Contoh jawaban:

> "Untuk latensi per scan, saya belum mencatat angka resminya. Yang sudah ada adalah waktu pelatihan dan ukuran model. Cara mengukurnya adalah menambahkan pencatat waktu di `scan_pipeline.dart`, lalu menjalankan scan beberapa kali di perangkat dan mengambil median."

> "Saya lupa angka persisnya, tetapi sumbernya ada di `ml_workspace/scanner_v2/classifier17_report.md`. Yang saya ingat, top-1 sekitar 90% dan top-5 sekitar 99% pada 1.526 foto uji."

Hal yang sebaiknya tidak dikatakan:

| Jangan mengatakan | Katakan ini |
| --- | --- |
| "Akurasi aplikasi 91,9%." | "Model 17 kelas yang dikirim top-1 89,84% dan top-5 99,48% pada 1.526 foto uji. Angka 91,9% milik model lama 10 kelas, dan 67,84% milik model 12 kelas sebelumnya." |
| "Semua foto tidak pernah dikirim ke server." | "Foto mentah tidak dikirim untuk inferensi. Cutout yang disimpan diunggah ke bucket privat." |
| "Rekomendasi outfit memakai AI." | "Rekomendasi outfit memakai aturan berbobot. AI Stylist memakai Gemini opsional." |
| "Semua fitur proposal sudah jadi." | "Fitur inti sudah jalan. Smart Affiliate, Outfit Checker, admin katalog, cuaca, dan notifikasi terjadwal belum." |
| "Semua aksesori otomatis benar." | "Model 17 kelas mengenal Tas, Jam_Tangan, Kacamata, dan Topi, tetapi item Accessories tetap ditandai untuk diperiksa." |
| "Modelnya akurat 100%." | "Tidak. Ada confusion matrix, 3 penolakan salah dari 992 pakaian asli, dan keterbatasan yang kami catat." |
| "Latensinya cepat." | "Latensi belum diukur. Semua inferensi berjalan di perangkat." |

### 8.6 Angka penting untuk dihafal

| Hal | Angka |
| --- | --- |
| Jumlah model di aplikasi | 3 |
| Total ukuran model | 23,20 MB |
| Detektor | YOLOv8n, 5 kategori, mAP50 0,7081, mAP50-95 0,5417 |
| Classifier yang dikirim | 17 kelas (15 pakaian + 2 penolak), top-1 89,84%, top-5 99,48%, macro-F1 0,8879 |
| Data uji classifier 17 kelas | 1.526 foto |
| Model 12 kelas (generasi sebelumnya) | top-1 67,84%, top-5 96,31%, macro-F1 0,6675 |
| Model 18 kelas (tidak dikirim) | top-1 81,55%, top-5 98,08%, macro-F1 0,7968 |
| Model 10 kelas (model lama) | test 91,94% |
| Kategori lemari | 5 |
| Jenis acara | 4 |
| Nama warna | 18 |
| Batas item per scan | 6 |
| Ambang skor detektor | 0,25 |
| Ambang IoU duplikat | 0,70 |
| Ambang tanda keyakinan | 60% |
| Jumlah test | 186 lulus |
| File Dart di `lib/` | 48 file, sekitar 19.900 baris |
| File test | 27 file |
| Commit repository | lebih dari 280 commit sampai Desember 2026 |
| Tabel Supabase utama | 4: profiles, wardrobe_items, outfit_looks, planner_entries |
| Bucket Supabase | 2: avatars, cutouts |

---

## 9. Catatan dokumen lama yang perlu diperbarui

Kode adalah sumber kebenaran. Beberapa dokumen di repository belum mengikuti perubahan terakhir. Bagian ini penting supaya tidak salah kutip saat presentasi.

| Dokumen | Perbedaan dengan kondisi sekarang | Yang harus dipakai |
| --- | --- | --- |
| `README.md` | Status Scanner masih menyebut model bootstrap. Status fitur seperti Wardrobe, Planner, dan rekomendasi masih "dalam pengembangan", padahal sudah ada di kode | Laporan ini, `docs/adr/0013`, `LICENSES.md` |
| `docs/PRESENTASI-ML.md` | Ditulis untuk kondisi model 10 kelas yang dikirim dan model 18 kelas yang dilatih. Jumlah test disebut 62, padahal sekarang 186 | Laporan ini untuk angka model sekarang; laporan di `ml_workspace/scanner_v2/classifier17_report.md` dan `ml_workspace/yolo/artifacts/detector/report.md` |
| `ml_workspace/README.md` | Tabel "Where the models stand" masih menyebut classifier bootstrap 10 kelas yang dikirim | `flutter_app/assets/models/LICENSES.md` dan ADR-0013 |
| `supabase/README.md` | Bagian "Not covered yet" masih menyebut avatar belum ada, planner belum ada, dan folder `cutouts` sudah pensiun. Kenyataannya bucket `cutouts` dipakai lagi sebagai bucket privat dengan signed URL, dan planner sudah ada | Migrasi terbaru di `supabase/migrations/` dan `supabase/README.md` bagian yang lebih baru |
| `supabase/PANDUAN-ANGGOTA.md` | Masih menyebut layar wardrobe hanya membaca SQLite dan `occasions` belum punya kolom | Migrasi `20261108120000` dan kode `lib/state/wardrobe_sync.dart` |
| `docs/ERD.md` | Masih menyebut backend belum ada dan kombinasi hanya di memori | Migrasi Supabase, `lib/services/outfit_service.dart`, `lib/state/outfit_store.dart` |
| `design.md` vs `lib/theme/app_theme.dart` | `design.md` menyebut palet pesisir dengan lima anchor. Palet yang dipakai kode sekarang adalah palet terang putih dan palet gelap navy dengan aksen merah | `lib/theme/app_theme.dart` adalah warna yang benar-benar dirender aplikasi |

Jika dosen membuka dokumen lama, katakan terus terang bahwa dokumen itu belum diperbarui dan tunjukkan kode atau laporan terbaru. Jangan berdebat dengan angka lama tanpa menunjukkan sumber yang lebih baru.

---

## 10. Daftar istilah singkat

| Istilah | Arti sederhana |
| --- | --- |
| On-device | Dijalankan di HP, bukan di server |
| TensorFlow Lite / LiteRT | Format dan mesin eksekusi model untuk perangkat mobile |
| TFLite | File model yang dijalankan di aplikasi |
| Detector | Model yang mencari lokasi objek di gambar |
| Classifier | Model yang memilih label untuk satu objek |
| Matting | Pemisahan objek dari latar belakang |
| Cutout | Gambar pakaian dengan latar transparan |
| Bounding box | Kotak yang menandai lokasi pakaian |
| Confidence | Tingkat keyakinan model terhadap jawabannya |
| Softmax | Fungsi yang mengubah skor menjadi probabilitas |
| K-Means | Algoritma pengelompokan untuk mencari warna dominan |
| Top-1 / Top-5 | Akurasi jawaban pertama / lima jawaban teratas |
| Precision / Recall | Seberapa tepat prediksi / seberapa lengkap prediksi ditemukan |
| Macro-F1 | Rata-rata F1 semua kelas dengan bobot sama |
| mAP50 | Rata-rata precision deteksi pada ambang IoU 0,50 |
| Split | Pembagian data train, validation, dan test |
| Data leakage | Data test ikut terlihat saat latihan sehingga skor terlihat lebih bagus |
| RLS | Row Level Security, aturan akses baris di database |
| UUID | ID unik yang dibuat di perangkat atau database |
| Cache | Salinan data lokal untuk membaca cepat |
| ADR | Architecture Decision Record, catatan keputusan desain |
| CI | Continuous Integration, pemeriksaan otomatis di GitHub Actions |
| Widget test | Test yang merender tampilan Flutter dan memeriksa isinya |

---

## 11. Peta berkas yang berguna saat presentasi

| Kebutuhan | Berkas |
| --- | --- |
| Menjelaskan alur scan | `flutter_app/lib/logic/scan_pipeline.dart` |
| Menjelaskan layar scan dan koreksi | `flutter_app/lib/screens/scan_screen.dart` |
| Menjelaskan warna dominan | `flutter_app/lib/logic/color_extraction.dart` |
| Menjelaskan skor kombinasi | `flutter_app/lib/logic/outfit_matcher.dart` |
| Menjelaskan aturan rekomendasi | `flutter_app/lib/logic/rule_based_recommender.dart` |
| Menjelaskan AI Stylist | `flutter_app/lib/services/ai_stylist_service.dart` |
| Menjelaskan data dan sinkronisasi | `flutter_app/lib/state/wardrobe_store.dart`, `wardrobe_sync.dart`, `lib/services/wardrobe_service.dart` |
| Menjelaskan skema database | `supabase/migrations/`, `docs/ERD.md` |
| Menjelaskan model dan lisensi | `flutter_app/assets/models/LICENSES.md` |
| Menjelaskan hasil detektor | `ml_workspace/yolo/artifacts/detector/report.md` |
| Menjelaskan hasil classifier 17 kelas (dikirim) | `ml_workspace/scanner_v2/classifier17_report.md` |
| Menjelaskan kontrak label 17 kelas | `ml_workspace/scanner_v2/classes.json`, `ml_workspace/scanner_v2/labels.json` |
| Menjelaskan hasil classifier 12 kelas (generasi sebelumnya) | `ml_workspace/yolo/artifacts/crops/report.md` |
| Menjelaskan hasil model 18 kelas | `ml_workspace/yolo/artifacts/report.md` |
| Menjelaskan hasil model 10 kelas | `ml_workspace/bootstrap/artifacts/report.md` |
| Menjelaskan data duplikat dan pembersihan | `ml_workspace/scripts/merge_datasets.py`, `ml_workspace/yolo/artifacts/merged_dataset.json` |
| Menjelaskan keputusan desain | `docs/adr/0001` sampai `0013` |
| Menjelaskan kontrak multi pakaian | `docs/multi-item-scan.md` |
| Menjelaskan UI dan tema | `design/`, `design.md`, `flutter_app/lib/theme/app_theme.dart` |
| Menjelaskan pengujian | `flutter_app/test/`, `.github/workflows/ci.yml` |

