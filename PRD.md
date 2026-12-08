# PRD: Aplikasi Pengecek Kualitas Udara (Air Quality App)

## 1. Tujuan & Ruang Lingkup
Aplikasi mobile berbasis Flutter untuk menampilkan indeks kualitas udara (AQI) secara real-time berdasarkan pencarian nama kota, dengan penyimpanan lokal untuk kota terakhir yang dicari.

## 2. Kriteria Teknis Wajib
- **REST API:** Mengambil data dari WAQI API (`https://api.waqi.info/feed/{city}/?token=TOKEN_KAMU`).
- **Asynchronous UI:** Menggunakan `FutureBuilder` untuk mengelola siklus tampilan (`Loading`, `Success`, `Error`).
- **Local Storage:** Menggunakan `shared_preferences` untuk menyimpan dan memuat otomatis nama kota terakhir yang berhasil dicari.

## 3. Struktur Data (Model `AirQuality`)
- `cityName` (String): Nama stasiun/kota dari `data.city.name`.
- `aqi` (int): Nilai indeks kualitas udara dari `data.aqi`.
- `dominantPollutant` (String): Polutan utama dari `data.dominentpol` (misal: `pm25`, `pm10`, `o3`).
- `category` & `statusColor`:
  - `0–50`: Baik (Hijau)
  - `51–100`: Sedang (Kuning/Oranye Muda)
  - `101–150`: Tidak Sehat bagi Kelompok Sensitif (Oranye)
  - `151–200`: Tidak Sehat (Merah)
  - `>200`: Sangat Tidak Sehat / Berbahaya (Ungu)

## 4. Alur Pengguna (User Flow)
1. **Inisialisasi:** Aplikasi membaca key `last_city` dari `SharedPreferences`. Jika kosong, default ke `"Makassar"`.
2. **Fetch Data (`Loading`):** `FutureBuilder` memanggil API WAQI dan menampilkan `CircularProgressIndicator`.
3. **Hasil (`Success`):** Menampilkan kartu skor AQI, kategori udara, nama kota, dan polutan dominan. Nama kota disimpan ke `SharedPreferences`.
4. **Gagal (`Error`):** Jika jaringan terputus atau kota tidak ditemukan (`status != "ok"`), tampilkan pesan error dan tombol `Coba Lagi`.
5. **Pencarian Baru:** User mengetik nama kota di `TextField` dan menekan tombol cari untuk memicu pembaruan `FutureBuilder`.

## 5. Struktur Folder (`lib/`)
- `main.dart`: Entry point & tema Material 3.
- `models/air_quality_model.dart`: Parsing JSON & logika kategori AQI.
- `services/air_quality_service.dart`: HTTP request ke WAQI API.
- `services/storage_service.dart`: Read/write `SharedPreferences`.
- `screens/home_screen.dart`: UI utama dengan `SearchBar` & `FutureBuilder`.