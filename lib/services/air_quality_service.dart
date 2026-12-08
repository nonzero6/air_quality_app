import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/air_quality_model.dart';

/// Exception khusus untuk kegagalan pengambilan data kualitas udara.
class AirQualityException implements Exception {
  const AirQualityException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Layanan HTTP untuk mengambil data kualitas udara dari WAQI API
/// melalui 2 tahap: pencarian stasiun (`/search/`) lalu detail AQI (`/feed/@uid/`).
class AirQualityService {
  AirQualityService({http.Client? client}) : _client = client ?? http.Client();

  static const String _apiHost = 'https://api.waqi.info';
  static const String _token = '9958719731c9ebb9e5285329cc62a8bebc169bf7';
  static const Duration _timeout = Duration(seconds: 15);

  final http.Client _client;

  /// Mengambil data kualitas udara berdasarkan [city] dalam 2 tahap:
  /// 1. Cari stasiun melalui `/search/?keyword=...` dan pilih `uid` dengan AQI valid.
  /// 2. Ambil detail kualitas udara melalui `/feed/@$uid/`.
  Future<AirQuality> fetchAirQuality(String city) async {
    final trimmedCity = city.trim();
    if (trimmedCity.isEmpty) {
      throw const AirQualityException('Masukkan nama kota terlebih dahulu.');
    }

    // Tahap 1: Cari stasiun pemantauan di WAQI.
    final searchUri = Uri.parse(
      '$_apiHost/search/?keyword=${Uri.encodeComponent(trimmedCity)}&token=$_token',
    );
    final searchJson = await _getJsonMap(searchUri);

    if (searchJson['status'] != 'ok') {
      throw const AirQualityException(
        'Kota tidak ditemukan atau gagal memuat data.',
      );
    }

    final dynamic rawStations = searchJson['data'];
    final stations = rawStations is List
        ? rawStations.whereType<Map<String, dynamic>>().toList()
        : <Map<String, dynamic>>[];

    if (stations.isEmpty) {
      throw AirQualityException(
        'Kota "$trimmedCity" tidak ditemukan atau belum memiliki sensor di WAQI.',
      );
    }

    // Pilih stasiun pertama yang memiliki uid dan nilai AQI numerik valid (bukan "-").
    Map<String, dynamic>? selectedStation;
    for (final station in stations) {
      if (station['uid'] != null && _hasValidAqi(station['aqi'])) {
        selectedStation = station;
        break;
      }
    }

    if (selectedStation == null) {
      throw AirQualityException(
        'Sensor kualitas udara untuk "$trimmedCity" sedang tidak aktif atau tidak tersedia.',
      );
    }

    final uid = selectedStation['uid'];

    // Tahap 2: Ambil detail AQI berdasarkan uid stasiun terpilih.
    final feedUri = Uri.parse('$_apiHost/feed/@$uid/?token=$_token');
    final feedJson = await _getJsonMap(feedUri);

    if (feedJson['status'] != 'ok') {
      throw const AirQualityException(
        'Kota tidak ditemukan atau gagal memuat data.',
      );
    }

    if (feedJson['data'] is! Map<String, dynamic>) {
      throw const AirQualityException(
        'Data kualitas udara tidak tersedia untuk kota ini.',
      );
    }

    try {
      return AirQuality.fromJson(feedJson);
    } on FormatException catch (e) {
      throw AirQualityException(
        e.message.isNotEmpty
            ? e.message
            : 'Gagal memproses data kualitas udara.',
      );
    } catch (_) {
      throw const AirQualityException(
        'Terjadi kesalahan saat memproses data dari server.',
      );
    }
  }

  /// Mengecek apakah nilai `aqi` pada hasil pencarian valid (bukan "-").
  bool _hasValidAqi(dynamic rawAqi) {
    if (rawAqi is num) return true;
    if (rawAqi is String) {
      final cleaned = rawAqi.trim();
      if (cleaned.isEmpty || cleaned == '-') return false;
      return num.tryParse(cleaned) != null;
    }
    return false;
  }

  Future<Map<String, dynamic>> _getJsonMap(Uri uri) async {
    final http.Response response;
    try {
      response = await _client.get(uri).timeout(_timeout);
    } on TimeoutException {
      throw const AirQualityException(
        'Koneksi habis waktu. Periksa jaringan internet Anda lalu coba lagi.',
      );
    } on http.ClientException {
      throw const AirQualityException(
        'Tidak dapat terhubung ke server. Periksa koneksi internet Anda.',
      );
    } catch (_) {
      throw const AirQualityException(
        'Gagal memuat data kualitas udara. Periksa koneksi internet Anda.',
      );
    }

    if (response.statusCode != 200) {
      throw AirQualityException(
        'Gagal memuat data dari server (Status HTTP ${response.statusCode}).',
      );
    }

    try {
      final dynamic decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const AirQualityException('Format respons API tidak valid.');
      }
      return decoded;
    } on AirQualityException {
      rethrow;
    } catch (_) {
      throw const AirQualityException('Format respons API tidak valid.');
    }
  }
}
