import 'package:shared_preferences/shared_preferences.dart';

/// Layanan penyimpanan lokal menggunakan SharedPreferences
/// untuk menyimpan dan memuat kota terakhir yang berhasil dicari.
class StorageService {
  const StorageService();

  static const String lastCityKey = 'last_city';
  static const String defaultCity = 'Jakarta';

  /// Mengambil nama kota terakhir dari SharedPreferences.
  /// Jika belum ada data tersimpan, mengembalikan [defaultCity].
  Future<String> getLastCity() async {
    final prefs = await SharedPreferences.getInstance();
    final savedCity = prefs.getString(lastCityKey);
    if (savedCity == null || savedCity.trim().isEmpty) {
      return defaultCity;
    }
    return savedCity.trim();
  }

  /// Menyimpan nama kota yang berhasil dicari ke SharedPreferences.
  Future<void> saveLastCity(String city) async {
    final cleanedCity = city.trim();
    if (cleanedCity.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(lastCityKey, cleanedCity);
  }
}
