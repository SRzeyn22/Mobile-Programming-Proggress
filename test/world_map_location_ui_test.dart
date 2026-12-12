import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_application_1/UAS/main.dart';
import 'package:flutter_application_1/UAS/model/travel_note.dart';
import 'package:flutter_application_1/UAS/view/location.dart';
import 'package:flutter_application_1/UAS/view/world_map.dart';
import 'package:flutter_application_1/UAS/viewmodel/location_service.dart';
import 'package:flutter_application_1/UAS/viewmodel/travel_notification_service.dart';
import 'package:flutter_application_1/UAS/viewmodel/travel_service.dart';
import 'package:flutter_application_1/UAS/viewmodel/travel_viewmodel.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

const String _tinyPngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';

class _NoopNotifAdapter implements TravelNotificationAdapter {
  @override
  Future<bool> initialize() async => true;

  @override
  Future<bool> areNotificationsEnabled() async => true;

  @override
  Future<bool> requestNotificationsPermission() async => true;

  @override
  Future<bool> canScheduleExactNotifications() async => true;

  @override
  Future<bool> requestExactAlarmsPermission() async => true;

  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required AndroidScheduleMode scheduleMode,
    String? payload,
  }) async {}

  @override
  Future<void> cancel(int id) async {}

  @override
  Future<void> cancelAll() async {}
}

TravelService _mockTravelService() {
  var nextId = 500;
  return TravelService(
    client: MockClient((request) async {
      switch (request.method) {
        case 'POST':
          nextId++;
          return http.Response(jsonEncode({'id': nextId}), 201);
        case 'PUT':
          return http.Response('{"id":1}', 200);
        case 'DELETE':
          return http.Response('{}', 200);
        default:
          return http.Response('{"id":1,"userId":1}', 200);
      }
    }),
  );
}

Future<TravelViewModel> _buildViewModel(List<TravelNote> notes) async {
  final vm = TravelViewModel(
    service: _mockTravelService(),
    notificationService: TravelNotificationService(
      adapter: _NoopNotifAdapter(),
    ),
  );
  await vm.setUser(1);
  for (final note in notes) {
    await vm.create(note);
  }
  return vm;
}

LocationInfo _malangLocation() => const LocationInfo(
  latitude: -7.94218,
  longitude: 112.61836,
  street: 'Jl. Kenanga Indah No.1',
  subLocality: 'Jatimulyo',
  city: 'Kota Malang',
  province: 'Jawa Timur',
  country: 'Indonesia',
  countryCode: 'ID',
  postalCode: '65143',
  fullAddress: 'Jl. Kenanga Indah No.1, Jatimulyo, Kota Malang, Jawa Timur 65143, Indonesia',
  hasAddress: true,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('WorldMapPage UI/UX Tahap 5', () {
    testWidgets(
      'menampilkan FlutterMap, header dinamis, filter Semua/Sudah/Ingin Dikunjungi, marker sesuai data, dan kartu detail lokasi terpilih',
      (tester) async {
        final vm = await _buildViewModel([
          TravelNote(
            id: 0,
            title: 'Holiday in Malaysia',
            destination: 'Malaysia',
            countryCode: 'MY',
            description: 'Kuala Lumpur trip',
            status: TravelStatus.wantToVisit,
            userId: 1,
            location: const NoteLocation(
              method: LocationMethod.custom,
              country: 'Malaysia',
              countryCode: 'MY',
              placeName: 'Kuala Lumpur',
              city: 'Kuala Lumpur',
              latitude: 3.1390,
              longitude: 101.6869,
            ),
          ),
          TravelNote(
            id: 0,
            title: 'Holiday in Malang',
            destination: 'Indonesia',
            countryCode: 'ID',
            description: 'Kuliner & foto',
            status: TravelStatus.visited,
            userId: 1,
            photos: const [_tinyPngBase64],
            location: const NoteLocation(
              method: LocationMethod.detect,
              country: 'Indonesia',
              countryCode: 'ID',
              province: 'Jawa Timur',
              city: 'Kota Malang',
              address: 'Dinoyo, Kota Malang',
              latitude: -7.953294,
              longitude: 112.607298,
            ),
          ),
          // Catatan tanpa koordinat -> tidak boleh menghasilkan marker
          TravelNote(
            id: 0,
            title: 'Catatan Tanpa Koordinat',
            destination: 'Japan',
            countryCode: 'JP',
            description: '',
            status: TravelStatus.wantToVisit,
            userId: 1,
          ),
        ]);

        final malangId = vm.notes
            .firstWhere((n) => n.title == 'Holiday in Malang')
            .id;
        final malaysiaId = vm.notes
            .firstWhere((n) => n.title == 'Holiday in Malaysia')
            .id;
        final noCoordId = vm.notes
            .firstWhere((n) => n.title == 'Catatan Tanpa Koordinat')
            .id;

        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: WorldMapPage(viewModel: vm, showTiles: false),
          ),
        );
        await tester.pumpAndSettle();

        // Peta & header tampil
        expect(find.byType(FlutterMap), findsOneWidget);
        expect(find.text('World Map'), findsOneWidget);
        expect(find.text('Semua (2)'), findsOneWidget);
        expect(find.text('Sudah Dikunjungi (1)'), findsOneWidget);
        expect(find.text('Ingin Dikunjungi (1)'), findsOneWidget);

        // Marker hanya untuk catatan berkoordinat valid
        expect(find.byKey(Key('map_marker_$malangId')), findsOneWidget);
        expect(find.byKey(Key('map_marker_$malaysiaId')), findsOneWidget);
        expect(find.byKey(Key('map_marker_$noCoordId')), findsNothing);

        // Ketuk marker Holiday in Malang -> kartu preview bawah tampil
        await tester.tap(find.byKey(Key('map_marker_$malangId')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('map_selected_card')), findsOneWidget);
        expect(find.text('Holiday in Malang'), findsOneWidget);
        expect(find.text('Indonesia • Jawa Timur'), findsOneWidget);
        expect(find.text('1 Foto'), findsOneWidget);

        // Ketuk kartu preview bawah -> bottom sheet detail lokasi + tombol Lihat Detail Catatan
        await tester.tap(find.byKey(const Key('map_selected_card')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('map_sheet_open_detail_button')),
          findsOneWidget,
        );
        expect(find.text('Dinoyo, Kota Malang'), findsOneWidget);

        // Tutup bottom sheet
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        // Filter ke Ingin Dikunjungi -> marker Malang hilang, marker Malaysia tetap tampil
        await tester.tap(find.byKey(const Key('map_filter_wantToVisit')));
        await tester.pumpAndSettle();
        expect(find.byKey(Key('map_marker_$malaysiaId')), findsOneWidget);
        expect(find.byKey(Key('map_marker_$malangId')), findsNothing);
        expect(find.byKey(const Key('map_selected_card')), findsNothing);

        // Filter ke Sudah Dikunjungi -> hanya Malang tampil
        await tester.tap(find.byKey(const Key('map_filter_visited')));
        await tester.pumpAndSettle();
        expect(find.byKey(Key('map_marker_$malangId')), findsOneWidget);
        expect(find.byKey(Key('map_marker_$malaysiaId')), findsNothing);

        // Kembali ke Semua
        await tester.tap(find.byKey(const Key('map_filter_all')));
        await tester.pumpAndSettle();
        expect(find.byKey(Key('map_marker_$malangId')), findsOneWidget);
        expect(find.byKey(Key('map_marker_$malaysiaId')), findsOneWidget);
      },
    );

    testWidgets(
      'menampilkan empty state saat belum ada catatan dan saat filter tidak memiliki hasil',
      (tester) async {
        // 1. Belum ada catatan sama sekali
        final emptyVm = await _buildViewModel(const []);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: WorldMapPage(viewModel: emptyVm, showTiles: false),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(FlutterMap), findsOneWidget);
        expect(find.byKey(const Key('map_empty_no_notes')), findsOneWidget);
        expect(find.text('Belum ada lokasi perjalanan'), findsOneWidget);

        // 2. Hanya ada 1 catatan wantToVisit, lalu filter ke Sudah Dikunjungi -> empty filter state
        final wantOnlyVm = await _buildViewModel([
          TravelNote(
            id: 0,
            title: 'Trip Tokyo',
            destination: 'Japan',
            countryCode: 'JP',
            description: '',
            status: TravelStatus.wantToVisit,
            userId: 1,
            location: const NoteLocation(
              method: LocationMethod.custom,
              country: 'Japan',
              countryCode: 'JP',
              city: 'Tokyo',
              latitude: 35.6762,
              longitude: 139.6503,
            ),
          ),
        ]);

        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: WorldMapPage(viewModel: wantOnlyVm, showTiles: false),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('map_filter_visited')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('map_empty_filter')), findsOneWidget);
        expect(find.text('Tidak ada lokasi pada filter ini'), findsOneWidget);

        await tester.tap(find.text('Tampilkan semua'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('map_empty_filter')), findsNothing);
      },
    );
  });

  group('LocationPage UI/UX Tahap 5', () {
    testWidgets(
      'menampilkan peta, informasi alamat + koordinat, tombol salin alamat, dan tombol perbarui lokasi',
      (tester) async {
        String? copiedClipboardText;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                final args = call.arguments as Map<dynamic, dynamic>;
                copiedClipboardText = args['text'] as String?;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        var calls = 0;
        Future<LocationInfo> loader() async {
          calls++;
          if (calls == 1) return _malangLocation();
          return const LocationInfo(
            latitude: -6.20000,
            longitude: 106.81666,
            street: 'Jl. MH Thamrin No.1',
            subLocality: 'Menteng',
            city: 'Jakarta Pusat',
            province: 'DKI Jakarta',
            country: 'Indonesia',
            countryCode: 'ID',
            postalCode: '10310',
            fullAddress: 'Jl. MH Thamrin No.1, Menteng, Jakarta Pusat, DKI Jakarta 10310, Indonesia',
            hasAddress: true,
          );
        }

        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: LocationPage(locationLoader: loader, showTiles: false),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Lokasi Saya'), findsOneWidget);
        expect(find.byKey(const Key('location_map_card')), findsOneWidget);
        expect(find.byType(FlutterMap), findsOneWidget);
        expect(find.text('GPS Aktif'), findsOneWidget);
        expect(find.text('Jl. Kenanga Indah No.1'), findsOneWidget);
        expect(find.text('Jatimulyo'), findsOneWidget);
        expect(find.text('Kota Malang'), findsOneWidget);
        expect(find.text('Jawa Timur'), findsOneWidget);
        expect(find.text('65143'), findsOneWidget);
        expect(find.text('-7.94218, 112.61836'), findsOneWidget);
        expect(find.text('GPS Perangkat (Akurasi Tinggi)'), findsOneWidget);

        // Uji salin alamat + feedback SnackBar
        await tester.tap(find.byKey(const Key('location_copy_button')));
        await tester.pumpAndSettle();
        expect(
          copiedClipboardText,
          'Jl. Kenanga Indah No.1, Jatimulyo, Kota Malang, Jawa Timur 65143, Indonesia',
        );
        expect(
          find.text('Alamat berhasil disalin ke papan klip.'),
          findsOneWidget,
        );

        // Uji perbarui lokasi -> data berubah ke Jakarta Pusat
        await tester.tap(find.byKey(const Key('location_refresh_button')));
        await tester.pumpAndSettle();
        expect(calls, 2);
        expect(find.text('Jl. MH Thamrin No.1'), findsOneWidget);
        expect(find.text('Jakarta Pusat'), findsOneWidget);
        expect(find.text('-6.20000, 106.81666'), findsOneWidget);
      },
    );

    testWidgets(
      'menangani koordinat tidak valid dengan empty state peta serta error GPS & izin dengan tombol coba lagi',
      (tester) async {
        // 1. Koordinat tidak valid (NaN) -> tampil empty state peta
        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: LocationPage(
              showTiles: false,
              locationLoader: () async => const LocationInfo(
                latitude: double.nan,
                longitude: double.nan,
                street: kUnavailable,
                subLocality: kUnavailable,
                city: kUnavailable,
                province: kUnavailable,
                country: kUnavailable,
                countryCode: '',
                postalCode: kUnavailable,
                fullAddress: kUnavailable,
                hasAddress: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('location_map_empty')), findsOneWidget);
        expect(find.text('Koordinat lokasi tidak tersedia'), findsOneWidget);

        // 2. Error GPS mati -> tampil pesan + tombol pengaturan lokasi, lalu retry berhasil
        var attempt = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: LocationPage(
              key: const ValueKey('location_error_test'),
              showTiles: false,
              locationLoader: () async {
                attempt++;
                if (attempt == 1) {
                  throw const LocationException(
                    LocationFailure.serviceDisabled,
                    'Layanan lokasi (GPS) perangkat tidak aktif.',
                  );
                }
                return _malangLocation();
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('location_error_panel')), findsOneWidget);
        expect(find.text('GPS tidak aktif'), findsOneWidget);
        expect(find.text('Buka pengaturan lokasi'), findsOneWidget);

        await tester.tap(find.byKey(const Key('location_retry_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('location_map_card')), findsOneWidget);
        expect(find.text('Jl. Kenanga Indah No.1'), findsOneWidget);
      },
    );
  });

  group('Responsivitas WorldMapPage & LocationPage (Tahap 5)', () {
    for (final config in <({String name, Size size, double textScale})>[
      (name: '320x640 skala 1.0', size: const Size(320, 640), textScale: 1.0),
      (name: '320x640 skala 1.5', size: const Size(320, 640), textScale: 1.5),
      (name: '412x915 skala 1.0', size: const Size(412, 915), textScale: 1.0),
    ]) {
      testWidgets(
        'WorldMapPage dan LocationPage bebas RenderFlex overflow pada ${config.name}',
        (tester) async {
          tester.view.physicalSize = config.size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          // 1. Uji WorldMapPage (termasuk legenda & kartu lokasi terpilih)
          final vm = await _buildViewModel([
            TravelNote(
              id: 0,
              title: 'Holiday in Malang Raya Jawa Timur',
              destination: 'Indonesia',
              countryCode: 'ID',
              description: 'Wisata kota',
              status: TravelStatus.visited,
              userId: 1,
              photos: const [_tinyPngBase64],
              location: const NoteLocation(
                method: LocationMethod.detect,
                country: 'Indonesia',
                countryCode: 'ID',
                province: 'Jawa Timur',
                city: 'Kota Malang',
                latitude: -7.953294,
                longitude: 112.607298,
              ),
            ),
          ]);
          final noteId = vm.notes.first.id;

          await tester.pumpWidget(
            MaterialApp(
              theme: buildCoastalTheme(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(config.textScale)),
                child: child!,
              ),
              home: WorldMapPage(viewModel: vm, showTiles: false),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(Key('map_marker_$noteId')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('map_legend_button')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // 2. Uji LocationPage (peta + kartu informasi alamat + tombol bawah)
          await tester.pumpWidget(
            MaterialApp(
              theme: buildCoastalTheme(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(config.textScale)),
                child: child!,
              ),
              home: LocationPage(
                locationLoader: () async => _malangLocation(),
                showTiles: false,
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.drag(find.byType(ListView), const Offset(0, -250));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    }
  });
}
