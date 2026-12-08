import 'package:flutter/material.dart';

/// Model data kualitas udara dari WAQI API.
class AirQuality {
  const AirQuality({
    required this.cityName,
    required this.aqi,
    required this.dominantPollutant,
    this.updatedAt,
    this.iaqi = const {},
  });

  final String cityName;
  final int aqi;
  final String dominantPollutant;
  final String? updatedAt;
  final Map<String, double> iaqi;

  /// Parsing JSON dari response WAQI API (baik objek root maupun objek `data`).
  factory AirQuality.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> data;
    if (json['data'] is Map<String, dynamic>) {
      data = json['data'] as Map<String, dynamic>;
    } else {
      data = json;
    }

    final dynamic rawAqi = data['aqi'];
    final int? parsedAqi = switch (rawAqi) {
      int value => value,
      num value => value.round(),
      String value => int.tryParse(value.trim()),
      _ => null,
    };

    if (parsedAqi == null) {
      throw const FormatException(
        'Nilai AQI belum tersedia untuk stasiun pemantauan di kota ini.',
      );
    }

    final dynamic cityObj = data['city'];
    final String cityName =
        cityObj is Map<String, dynamic> &&
            cityObj['name'] is String &&
            (cityObj['name'] as String).trim().isNotEmpty
        ? (cityObj['name'] as String).trim()
        : 'Lokasi Tidak Diketahui';

    final dynamic rawDominant = data['dominentpol'];
    final String dominantPollutant =
        rawDominant is String && rawDominant.trim().isNotEmpty
        ? rawDominant.trim()
        : '-';

    final dynamic timeObj = data['time'];
    final String? updatedAt =
        timeObj is Map<String, dynamic> &&
            timeObj['s'] is String &&
            (timeObj['s'] as String).trim().isNotEmpty
        ? (timeObj['s'] as String).trim()
        : null;

    final Map<String, double> iaqiMap = {};
    final dynamic rawIaqi = data['iaqi'];
    if (rawIaqi is Map<String, dynamic>) {
      rawIaqi.forEach((key, value) {
        if (value is Map<String, dynamic> && value['v'] is num) {
          iaqiMap[key] = (value['v'] as num).toDouble();
        }
      });
    }

    return AirQuality(
      cityName: cityName,
      aqi: parsedAqi,
      dominantPollutant: dominantPollutant,
      updatedAt: updatedAt,
      iaqi: iaqiMap,
    );
  }

  /// Kategori kualitas udara berdasarkan standar indeks AQI.
  String get category {
    if (aqi <= 50) return 'Baik';
    if (aqi <= 100) return 'Sedang';
    if (aqi <= 150) return 'Tidak Sehat bagi Kelompok Sensitif';
    if (aqi <= 200) return 'Tidak Sehat';
    if (aqi <= 300) return 'Sangat Tidak Sehat';
    return 'Berbahaya';
  }

  /// Warna indikator kategori kualitas udara.
  Color get statusColor {
    if (aqi <= 50) return const Color(0xFF16A34A); // Hijau
    if (aqi <= 100) return const Color(0xFFD97706); // Kuning / Oranye Muda
    if (aqi <= 150) return const Color(0xFFEA580C); // Oranye
    if (aqi <= 200) return const Color(0xFFDC2626); // Merah
    if (aqi <= 300) return const Color(0xFF7C3AED); // Ungu
    return const Color(0xFF6B21A8); // Ungu Gelap (Berbahaya)
  }

  /// Ikon indikator sesuai kategori AQI.
  IconData get statusIcon {
    if (aqi <= 50) return Icons.eco_rounded;
    if (aqi <= 100) return Icons.air_rounded;
    if (aqi <= 150) return Icons.masks_rounded;
    if (aqi <= 200) return Icons.warning_amber_rounded;
    if (aqi <= 300) return Icons.dangerous_rounded;
    return Icons.report_rounded;
  }

  /// Rekomendasi kesehatan singkat berdasarkan nilai AQI.
  String get healthAdvice {
    if (aqi <= 50) {
      return 'Kualitas udara sangat baik. Aman untuk beraktivitas di luar ruangan.';
    }
    if (aqi <= 100) {
      return 'Kualitas udara dapat diterima. Kelompok sensitif sebaiknya mengurangi aktivitas berat di luar.';
    }
    if (aqi <= 150) {
      return 'Kelompok sensitif (anak-anak, lansia, penderita asma) disarankan membatasi aktivitas di luar ruangan.';
    }
    if (aqi <= 200) {
      return 'Setiap orang dapat mulai merasakan dampak kesehatan. Gunakan masker saat berada di luar ruangan.';
    }
    if (aqi <= 300) {
      return 'Peringatan kesehatan serius. Hindari aktivitas luar ruangan dan tutup jendela rumah.';
    }
    return 'Kondisi darurat udara berbahaya. Tetap berada di dalam ruangan dan gunakan pemurni udara jika tersedia.';
  }

  /// Nama polutan dominan yang lebih mudah dibaca.
  String get formattedPollutant {
    return formatPollutantName(dominantPollutant);
  }

  static String formatPollutantName(String code) {
    switch (code.toLowerCase()) {
      case 'pm25':
        return 'PM2.5';
      case 'pm10':
        return 'PM10';
      case 'o3':
        return 'O₃ (Ozon)';
      case 'no2':
        return 'NO₂';
      case 'so2':
        return 'SO₂';
      case 'co':
        return 'CO';
      case '-':
      case '':
        return 'Tidak tersedia';
      default:
        return code.toUpperCase();
    }
  }
}
