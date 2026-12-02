# JADWALIN

**JADWALIN** merupakan aplikasi mobile berbasis Flutter yang dikembangkan untuk membantu pengguna mengelola jadwal, tugas, dan aktivitas belajar secara lebih terstruktur. Aplikasi ini dilengkapi dengan fitur pengingat, kecerdasan buatan (AI), serta pengelolaan waktu belajar dalam satu platform.

## Deskripsi Aplikasi

Pengelolaan jadwal dan tugas yang kurang terorganisasi dapat menyebabkan pengguna melewatkan kegiatan maupun deadline. JADWALIN dikembangkan sebagai solusi untuk membantu pengguna mengatur aktivitas akademik, memantau pengerjaan tugas, dan meningkatkan produktivitas belajar.

Aplikasi ini mengintegrasikan Firebase sebagai layanan backend dan Google Gemini sebagai teknologi kecerdasan buatan untuk mendukung fitur AI Tutor dan Scan Jadwal.

## Fitur Utama

### 1. Login dan Registrasi
- Registrasi akun pengguna.
- Login menggunakan akun yang terdaftar.
- Autentikasi pengguna menggunakan Firebase Authentication.
- Pengelolaan sesi autentikasi.

### 2. Dashboard
- Menampilkan halaman utama aplikasi.
- Menyajikan informasi dan ringkasan aktivitas pengguna.
- Menjadi pusat navigasi menuju fitur-fitur JADWALIN.

### 3. Pengelolaan Jadwal
- Menambahkan jadwal baru.
- Mengedit informasi jadwal.
- Menghapus jadwal.
- Menampilkan jadwal berdasarkan tampilan mingguan dan bulanan.
- Mendukung pengulangan jadwal satu kali, harian, mingguan, bulanan, dan interval dua minggu.
- Menyediakan pengingat jadwal.
- Memeriksa kemungkinan bentrok jadwal.

### 4. Pengelolaan Tugas
- Menambahkan dan mengedit tugas.
- Menghapus tugas.
- Menentukan deadline dan prioritas tugas.
- Mengelola status pengerjaan tugas.
- Menggunakan checklist untuk memantau penyelesaian tugas.
- Menyimpan perubahan data tugas.

### 5. AI Tutor
- Membantu pengguna menjawab pertanyaan seputar pembelajaran.
- Menggunakan Google Gemini sebagai model kecerdasan buatan.
- Mendukung konteks percakapan berdasarkan informasi jadwal pengguna.
- Menyimpan riwayat percakapan agar dapat diakses kembali.

### 6. Scan Jadwal
- Memindai jadwal melalui gambar.
- Menganalisis informasi jadwal menggunakan Google Gemini.
- Mengekstraksi informasi seperti hari, waktu, dan mata pelajaran.
- Menghasilkan data terstruktur untuk diproses menjadi jadwal di aplikasi.
- Mendukung pengenalan pola pengulangan jadwal yang tersedia.

### 7. Notifikasi
- Menampilkan pengingat jadwal.
- Memberikan pengingat deadline tugas.
- Menjadwalkan notifikasi secara lokal pada perangkat.
- Menggunakan pengaturan zona waktu Asia/Jakarta.

### 8. Focus Mode
- Menyediakan timer untuk sesi fokus belajar.
- Memungkinkan pengguna mengatur durasi fokus.
- Mendukung integrasi alarm dengan sistem Android.

### 9. Riwayat Aktivitas
- Menampilkan informasi riwayat aktivitas yang tersedia.
- Memudahkan pengguna melihat kembali aktivitas sebelumnya.

### 10. Profil dan Pengaturan Akun
- Menampilkan informasi profil pengguna.
- Mengedit informasi profil.
- Mengelola informasi akun.

## Teknologi yang Digunakan

| Teknologi | Fungsi |
|---|---|
| Flutter | Framework pengembangan aplikasi mobile |
| Dart | Bahasa pemrograman |
| Firebase Core | Inisialisasi layanan Firebase |
| Firebase Authentication | Autentikasi pengguna |
| Cloud Firestore | Penyimpanan data aplikasi |
| Firebase AI Logic | Integrasi layanan Google Gemini |
| Firebase App Check | Perlindungan akses layanan Firebase |
| Flutter Local Notifications | Pengelolaan notifikasi lokal |
| Timezone | Pengaturan zona waktu notifikasi |
| Image Picker | Mengakses gambar dari perangkat |
| Image Cropper | Pemotongan gambar |
| Google Sign-In | Dukungan autentikasi Google |
| Intl | Pengolahan format tanggal dan informasi lokal |

## Integrasi Kecerdasan Buatan

JADWALIN menggunakan Google Gemini melalui Firebase AI Logic SDK. Integrasi dilakukan menggunakan package `firebase_ai` pada Flutter.

Model yang dideklarasikan dalam source code:

`gemini-3.5-flash-lite`

Model tersebut digunakan untuk mendukung dua fitur utama:

1. **AI Tutor:** Memproses pertanyaan pengguna dan menghasilkan jawaban berdasarkan konteks percakapan.
2. **Scan Jadwal:** Menganalisis gambar jadwal dan menghasilkan informasi terstruktur agar dapat diproses oleh aplikasi.

## Database

JADWALIN menggunakan **Cloud Firestore**, yaitu database NoSQL dari Firebase.

Data pengguna dikelompokkan berdasarkan UID yang diperoleh melalui Firebase Authentication.

Gambaran struktur penyimpanan:

```text
users/
└── {uid}/
    ├── schedules/
    │   └── {scheduleId}
    │
    ├── tasks/
    │   └── {taskId}
    │
    └── ai_chats/
        └── {chatId}/
            └── messages/
                └── {messageId}
```

Keterangan:

- `users`: Menyimpan data yang dikelompokkan berdasarkan identitas pengguna.
- `schedules`: Menyimpan data jadwal pengguna.
- `tasks`: Menyimpan data tugas, deadline, prioritas, dan status pengerjaan.
- `ai_chats`: Menyimpan data percakapan AI.
- `messages`: Menyimpan pesan pengguna dan respons AI.

## Sistem Notifikasi

JADWALIN menggunakan sistem **Local Notification** dengan package `flutter_local_notifications`.

Package `timezone` digunakan untuk membantu pengaturan waktu notifikasi berdasarkan zona waktu Asia/Jakarta.

Notifikasi dijadwalkan pada perangkat pengguna, sehingga implementasinya berbeda dengan Firebase Cloud Messaging (FCM).

## Struktur Project

Struktur utama project JADWALIN:

```text
JADWALIN/
├── assets/
│   └── images/
│
├── lib/
│   ├── core/
│   ├── models/
│   ├── screens/
│   ├── services/
│   ├── widgets/
│   └── main.dart
│
├── android/
├── pubspec.yaml
└── README.md
```

Keterangan folder:

- `assets/`: Menyimpan gambar dan aset aplikasi.
- `core/`: Menyimpan konfigurasi dan komponen inti aplikasi.
- `models/`: Mendefinisikan struktur data.
- `screens/`: Menyimpan halaman atau tampilan aplikasi.
- `services/`: Menangani proses layanan seperti autentikasi, Firestore, AI, dan notifikasi.
- `widgets/`: Menyimpan komponen antarmuka yang dapat digunakan kembali.
- `main.dart`: Titik awal eksekusi aplikasi.
- `pubspec.yaml`: Menyimpan konfigurasi project dan daftar dependency.

## Persyaratan Pengembangan

Sebelum menjalankan project, pastikan perangkat pengembangan telah memiliki:

- Flutter SDK.
- Dart SDK yang sesuai dengan batas versi pada `pubspec.yaml`.
- Android SDK.
- Visual Studio Code atau Android Studio.
- Perangkat Android atau emulator.
- Koneksi internet untuk mengakses layanan Firebase dan Google Gemini.

## Instalasi dan Menjalankan Project

### 1. Clone Repository

```bash
git clone <URL_REPOSITORY>
```

Masuk ke direktori project:

```bash
cd JADWALIN
```

### 2. Menginstal Dependency

Jalankan perintah:

```bash
flutter pub get
```

### 3. Konfigurasi Firebase

Sebelum menjalankan aplikasi, lakukan konfigurasi Firebase:

1. Buat atau gunakan project melalui Firebase Console.
2. Hubungkan aplikasi Flutter dengan project Firebase.
3. Konfigurasikan Firebase Authentication.
4. Aktifkan Cloud Firestore.
5. Siapkan Firebase AI Logic untuk integrasi Gemini.
6. Konfigurasikan Firebase App Check sesuai kebutuhan pengembangan.

Untuk Android, pastikan file konfigurasi Firebase dan konfigurasi Gradle tersedia pada project lengkap.

### 4. Menjalankan Aplikasi

Gunakan perintah:

```bash
flutter run
```

## Build APK Android

Untuk menghasilkan APK release, jalankan:

```bash
flutter clean
flutter pub get
flutter build apk --release
```

File APK hasil build dapat ditemukan pada:

```text
build/app/outputs/flutter-apk/app-release.apk
```

## Keamanan Data

JADWALIN menggunakan Firebase Authentication dan Cloud Firestore untuk pengelolaan data pengguna.

Data dikelompokkan berdasarkan UID pengguna. Firestore Security Rules perlu dikonfigurasikan untuk memastikan setiap pengguna hanya dapat mengakses data miliknya.

Firebase App Check juga digunakan sebagai bagian dari perlindungan akses layanan Firebase.

Informasi kredensial dan konfigurasi rahasia tidak boleh disertakan dalam repository publik.

## Pengembangan Selanjutnya

Pengembangan JADWALIN dapat dilanjutkan melalui:
- Penyempurnaan antarmuka dan pengalaman pengguna.
- Peningkatan akurasi pemindaian jadwal.
- Pengembangan fitur AI Tutor.
- Optimalisasi performa aplikasi.
- Peningkatan pengelolaan notifikasi.
- Pengembangan fitur produktivitas belajar.

---

**JADWALIN**  
*Aplikasi pengelolaan jadwal, tugas, dan produktivitas belajar.*