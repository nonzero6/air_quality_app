import 'dart:async';
import 'dart:convert';

import 'package:air_quality_app/models/air_quality_model.dart';
import 'package:air_quality_app/screens/home_screen.dart';
import 'package:air_quality_app/services/air_quality_service.dart';
import 'package:air_quality_app/services/storage_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const expectedToken = '9958719731c9ebb9e5285329cc62a8bebc169bf7';

  group('AirQuality model', () {
    test('parses WAQI JSON and maps AQI categories accurately', () {
      final good = AirQuality.fromJson({
        'status': 'ok',
        'data': {
          'aqi': 35,
          'city': {'name': 'Jakarta, Indonesia'},
          'dominentpol': 'pm25',
          'time': {'s': '2026-12-08 19:00:00'},
          'iaqi': {
            'pm25': {'v': 35},
            't': {'v': 29.5},
          },
        },
      });

      expect(good.cityName, 'Jakarta, Indonesia');
      expect(good.aqi, 35);
      expect(good.dominantPollutant, 'pm25');
      expect(good.formattedPollutant, 'PM2.5');
      expect(good.category, 'Baik');
      expect(good.iaqi['pm25'], 35.0);
      expect(good.iaqi['t'], 29.5);

      expect(
        const AirQuality(
          cityName: 'A',
          aqi: 75,
          dominantPollutant: 'pm10',
        ).category,
        'Sedang',
      );
      expect(
        const AirQuality(
          cityName: 'B',
          aqi: 125,
          dominantPollutant: 'o3',
        ).category,
        'Tidak Sehat bagi Kelompok Sensitif',
      );
      expect(
        const AirQuality(
          cityName: 'C',
          aqi: 180,
          dominantPollutant: 'no2',
        ).category,
        'Tidak Sehat',
      );
      expect(
        const AirQuality(
          cityName: 'D',
          aqi: 250,
          dominantPollutant: 'pm25',
        ).category,
        'Sangat Tidak Sehat',
      );
      expect(
        const AirQuality(
          cityName: 'E',
          aqi: 340,
          dominantPollutant: 'pm25',
        ).category,
        'Berbahaya',
      );
    });

    test('throws FormatException when aqi is unavailable ("-")', () {
      expect(
        () => AirQuality.fromJson({
          'status': 'ok',
          'data': {
            'aqi': '-',
            'city': {'name': 'Unknown'},
            'dominentpol': '',
          },
        }),
        throwsFormatException,
      );
    });
  });

  group('AirQualityService (2-stage search & feed/@uid)', () {
    test(
      'searches station, prioritizes valid AQI over "-", then fetches /feed/@uid/',
      () async {
        final requestedUrls = <Uri>[];

        final client = MockClient((request) async {
          requestedUrls.add(request.url);
          expect(request.url.host, 'api.waqi.info');
          expect(request.url.queryParameters['token'], expectedToken);

          if (request.url.path == '/search/') {
            expect(request.url.queryParameters['keyword'], 'Jakarta');
            return http.Response(
              jsonEncode({
                'status': 'ok',
                'data': [
                  {
                    'uid': 1001,
                    'aqi': '-',
                    'station': {'name': 'Jakarta Offline Sensor'},
                  },
                  {
                    'uid': 8642,
                    'aqi': '72',
                    'station': {'name': 'Jakarta Central, Indonesia'},
                  },
                ],
              }),
              200,
            );
          }

          if (request.url.path == '/feed/@8642/') {
            return http.Response(
              jsonEncode({
                'status': 'ok',
                'data': {
                  'aqi': 72,
                  'city': {'name': 'Jakarta Central, Indonesia'},
                  'dominentpol': 'pm25',
                },
              }),
              200,
            );
          }

          fail('Unexpected URL: ${request.url}');
        });

        final service = AirQualityService(client: client);
        final result = await service.fetchAirQuality('Jakarta');

        expect(requestedUrls.length, 2);
        expect(requestedUrls[0].path, '/search/');
        expect(requestedUrls[1].path, '/feed/@8642/');
        expect(result.aqi, 72);
        expect(result.cityName, 'Jakarta Central, Indonesia');
        expect(result.dominantPollutant, 'pm25');
      },
    );

    test(
      'throws clear AirQualityException when search data list is empty',
      () async {
        final client = MockClient((request) async {
          expect(request.url.path, '/search/');
          return http.Response(jsonEncode({'status': 'ok', 'data': []}), 200);
        });

        final service = AirQualityService(client: client);
        expect(
          () => service.fetchAirQuality('KotaKhayalan'),
          throwsA(
            isA<AirQualityException>().having(
              (e) => e.message,
              'message',
              'Kota "KotaKhayalan" tidak ditemukan atau belum memiliki sensor di WAQI.',
            ),
          ),
        );
      },
    );

    test(
      'throws AirQualityException when all search stations have inactive ("-") AQI',
      () async {
        var requestCount = 0;
        final client = MockClient((request) async {
          requestCount++;
          expect(request.url.path, '/search/');
          return http.Response(
            jsonEncode({
              'status': 'ok',
              'data': [
                {'uid': 1001, 'aqi': '-'},
                {'uid': 1002, 'aqi': '-'},
              ],
            }),
            200,
          );
        });

        final service = AirQualityService(client: client);
        await expectLater(
          service.fetchAirQuality('Bandung'),
          throwsA(
            isA<AirQualityException>().having(
              (e) => e.message,
              'message',
              'Sensor kualitas udara untuk "Bandung" sedang tidak aktif atau tidak tersedia.',
            ),
          ),
        );
        expect(requestCount, 1);
      },
    );

    test('throws AirQualityException when search status is not ok', () async {
      final client = MockClient((_) async {
        return http.Response(
          jsonEncode({'status': 'error', 'data': 'Invalid key'}),
          200,
        );
      });

      final service = AirQualityService(client: client);
      expect(
        () => service.fetchAirQuality('Jakarta'),
        throwsA(isA<AirQualityException>()),
      );
    });

    test('throws AirQualityException when feed/@uid status is not ok', () async {
      final client = MockClient((request) async {
        if (request.url.path == '/search/') {
          return http.Response(
            jsonEncode({
              'status': 'ok',
              'data': [
                {'uid': 555, 'aqi': '45'},
              ],
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({'status': 'error', 'data': 'Unknown station'}),
          200,
        );
      });

      final service = AirQualityService(client: client);
      expect(
        () => service.fetchAirQuality('Surabaya'),
        throwsA(isA<AirQualityException>()),
      );
    });
  });

  group('StorageService', () {
    test('returns Jakarta by default and persists updated city', () async {
      SharedPreferences.setMockInitialValues({});
      const storage = StorageService();

      expect(await storage.getLastCity(), 'Jakarta');

      await storage.saveLastCity('Surabaya');
      expect(await storage.getLastCity(), 'Surabaya');
    });
  });

  group('HomeScreen widget', () {
    testWidgets(
      'shows loading indicator, loads default Jakarta, and searches new city',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final jakartaSearchCompleter = Completer<http.Response>();

        final client = MockClient((request) async {
          if (request.url.path == '/search/') {
            final keyword = request.url.queryParameters['keyword'];
            if (keyword == 'Jakarta') {
              return jakartaSearchCompleter.future;
            }
            if (keyword == 'Surabaya') {
              return http.Response(
                jsonEncode({
                  'status': 'ok',
                  'data': [
                    {'uid': 2002, 'aqi': '162'},
                  ],
                }),
                200,
              );
            }
            return http.Response(jsonEncode({'status': 'ok', 'data': []}), 200);
          }

          if (request.url.path == '/feed/@1001/') {
            return http.Response(
              jsonEncode({
                'status': 'ok',
                'data': {
                  'aqi': 40,
                  'city': {'name': 'Jakarta, Indonesia'},
                  'dominentpol': 'pm25',
                },
              }),
              200,
            );
          }

          if (request.url.path == '/feed/@2002/') {
            return http.Response(
              jsonEncode({
                'status': 'ok',
                'data': {
                  'aqi': 162,
                  'city': {'name': 'Surabaya, Indonesia'},
                  'dominentpol': 'pm25',
                },
              }),
              200,
            );
          }

          return http.Response(
            jsonEncode({'status': 'error', 'data': 'Unknown station'}),
            200,
          );
        });

        await tester.pumpWidget(
          MaterialApp(
            home: HomeScreen(
              airQualityService: AirQualityService(client: client),
              storageService: const StorageService(),
            ),
          ),
        );

        // Waiting state
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(find.text('Memuat data kualitas udara...'), findsOneWidget);

        // Complete initial Jakarta search request
        jakartaSearchCompleter.complete(
          http.Response(
            jsonEncode({
              'status': 'ok',
              'data': [
                {'uid': 1001, 'aqi': '40'},
              ],
            }),
            200,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Jakarta, Indonesia'), findsOneWidget);
        expect(find.text('40'), findsOneWidget);
        expect(find.text('Baik'), findsOneWidget);
        expect(find.text('PM2.5'), findsOneWidget);

        // Verify quick city chips match Jakarta, Surabaya, Medan
        expect(find.widgetWithText(ActionChip, 'Jakarta'), findsOneWidget);
        expect(find.widgetWithText(ActionChip, 'Surabaya'), findsOneWidget);
        expect(find.widgetWithText(ActionChip, 'Medan'), findsOneWidget);
        expect(find.widgetWithText(ActionChip, 'Bandung'), findsNothing);

        // Search a new city: Surabaya
        await tester.enterText(find.byType(TextField), 'Surabaya');
        await tester.tap(find.text('Cari'));
        await tester.pumpAndSettle();

        expect(find.text('Surabaya, Indonesia'), findsOneWidget);
        expect(find.text('162'), findsOneWidget);
        expect(find.text('Tidak Sehat'), findsOneWidget);

        // Verify Surabaya was saved to SharedPreferences
        const storage = StorageService();
        expect(await storage.getLastCity(), 'Surabaya');
      },
    );

    testWidgets('shows error message and Coba Lagi button when API fails', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'last_city': 'Bandung'});
      var searchAttempts = 0;

      final client = MockClient((request) async {
        if (request.url.path == '/search/') {
          searchAttempts++;
          if (searchAttempts == 1) {
            return http.Response(jsonEncode({'status': 'ok', 'data': []}), 200);
          }
          return http.Response(
            jsonEncode({
              'status': 'ok',
              'data': [
                {'uid': 3003, 'aqi': '85'},
              ],
            }),
            200,
          );
        }

        if (request.url.path == '/feed/@3003/') {
          return http.Response(
            jsonEncode({
              'status': 'ok',
              'data': {
                'aqi': 85,
                'city': {'name': 'Bandung, Indonesia'},
                'dominentpol': 'pm10',
              },
            }),
            200,
          );
        }

        return http.Response(
          jsonEncode({'status': 'error', 'data': 'Unknown station'}),
          200,
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            airQualityService: AirQualityService(client: client),
            storageService: const StorageService(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Kota tidak ditemukan atau gagal memuat data'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Kota "Bandung" tidak ditemukan atau belum memiliki sensor di WAQI.',
        ),
        findsOneWidget,
      );
      expect(find.text('Coba Lagi'), findsOneWidget);

      // Tap Coba Lagi -> succeeds on 2nd attempt
      await tester.tap(find.text('Coba Lagi'));
      await tester.pumpAndSettle();

      expect(find.text('Bandung, Indonesia'), findsOneWidget);
      expect(find.text('85'), findsOneWidget);
      expect(find.text('Sedang'), findsOneWidget);
      expect(find.text('PM10'), findsOneWidget);
    });
  });
}
