import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/UAS/main.dart';
import 'package:flutter_application_1/UAS/model/travel_note.dart';
import 'package:flutter_application_1/UAS/view/profile_page.dart';
import 'package:flutter_application_1/UAS/view/travel_list.dart';
import 'package:flutter_application_1/UAS/viewmodel/auth_service.dart';
import 'package:flutter_application_1/UAS/viewmodel/favorite_service.dart';
import 'package:flutter_application_1/UAS/viewmodel/travel_notification_service.dart';
import 'package:flutter_application_1/UAS/viewmodel/travel_service.dart';
import 'package:flutter_application_1/UAS/viewmodel/travel_viewmodel.dart';
import 'package:flutter_application_1/UAS/widgets/travel_card.dart';
import 'package:flutter_application_1/UAS/widgets/travel_stats_card.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

/// 1x1 PNG transparan valid untuk menguji preview foto 2 kolom di TravelCard.
const String _tinyPngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';

class _NoopNotificationAdapter implements TravelNotificationAdapter {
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
  var nextId = 300;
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  DateTime fixedClock() => DateTime(2026, 12, 10, 8, 30);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<TravelViewModel> buildSeededViewModel() async {
    final vm = TravelViewModel(
      service: _mockTravelService(),
      notificationService: TravelNotificationService(
        adapter: _NoopNotificationAdapter(),
        clock: fixedClock,
      ),
      clock: fixedClock,
    );
    await vm.setUser(1);

    await vm.create(
      TravelNote(
        id: 0,
        title: 'Holiday in Malaysia',
        destination: 'Malaysia',
        countryCode: 'MY',
        description: 'Ingin mengunjungi Kuala Lumpur dan Penang.',
        status: TravelStatus.wantToVisit,
        userId: 1,
        plannedVisitDate: DateTime(2026, 12, 31),
        reminderDates: [DateTime(2026, 12, 20), DateTime(2026, 12, 28)],
      ),
    );
    await vm.create(
      TravelNote(
        id: 0,
        title: 'Holiday in Malang',
        destination: 'Indonesia',
        countryCode: 'ID',
        description: 'Seru bersama teman-teman.',
        status: TravelStatus.visited,
        userId: 1,
        actualVisitDate: DateTime(2026, 12, 8),
        photos: const [_tinyPngBase64, _tinyPngBase64],
        location: const NoteLocation(
          method: LocationMethod.custom,
          country: 'Indonesia',
          countryCode: 'ID',
          province: 'Jawa Timur',
          city: 'Malang',
        ),
      ),
    );
    return vm;
  }

  group('TravelList UI/UX Tahap 3', () {
    testWidgets(
      'menampilkan header dinamis, filter status dengan jumlah akurat, TravelStatsCard ring, foto 2 kolom, jadwal, dan pengurutan',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1100);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final vm = await buildSeededViewModel();

        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: TravelList(viewModel: vm, clock: fixedClock),
          ),
        );
        await tester.pumpAndSettle();

        // Header & tombol utama
        expect(find.text('My Travel List'), findsOneWidget);
        expect(find.text('2 Perjalanan · 1 dikunjungi'), findsOneWidget);
        expect(find.byTooltip('Peta dunia'), findsOneWidget);
        expect(find.byTooltip('Muat ulang'), findsOneWidget);
        expect(find.byKey(const Key('travel_add_fab')), findsOneWidget);

        // Filter status dinamis
        expect(find.text('Semua (2)'), findsOneWidget);
        expect(find.text('Ingin Dikunjungi (1)'), findsOneWidget);
        expect(find.text('Sudah Dikunjungi (1)'), findsOneWidget);

        // TravelStatsCard ring + 3 kolom statistik
        expect(find.text('50%'), findsOneWidget);
        expect(find.text('1 dari 2 negara sudah dikunjungi'), findsOneWidget);

        // Kartu Holiday in Malang (visited, 2 foto, provinsi Jawa Timur, tanggal aktual)
        expect(find.text('Holiday in Malang'), findsOneWidget);
        expect(find.text('Indonesia • Jawa Timur'), findsOneWidget);
        expect(find.text('2 Foto'), findsOneWidget);
        expect(find.text('Dikunjungi: 8 Des 2026'), findsOneWidget);
        expect(find.text('Pindahkan ke Ingin Dikunjungi'), findsOneWidget);

        // Filter ke Ingin Dikunjungi -> hanya Holiday in Malaysia tampil
        await tester.tap(find.byKey(const Key('travel_filter_wantToVisit')));
        await tester.pumpAndSettle();
        expect(find.byType(TravelCard), findsOneWidget);
        expect(find.text('Holiday in Malaysia'), findsOneWidget);
        expect(find.text('Holiday in Malang'), findsNothing);
        expect(find.text('Rencana: 31 Des 2026'), findsOneWidget);
        expect(find.text('2 pengingat'), findsOneWidget);
        expect(find.text('Tandai Sudah Dikunjungi'), findsOneWidget);

        // Filter ke Sudah Dikunjungi -> hanya Holiday in Malang tampil
        await tester.tap(find.byKey(const Key('travel_filter_visited')));
        await tester.pumpAndSettle();
        expect(find.byType(TravelCard), findsOneWidget);
        expect(find.text('Holiday in Malang'), findsOneWidget);
        expect(find.text('Holiday in Malaysia'), findsNothing);

        // Kembali ke Semua & uji pengurutan Judul (A-Z)
        await tester.tap(find.byKey(const Key('travel_filter_all')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('travel_sort_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Judul (A–Z)'));
        await tester.pumpAndSettle();

        final titles = tester
            .widgetList<TravelCard>(find.byType(TravelCard))
            .map((c) => c.note.title)
            .toList();
        expect(titles, ['Holiday in Malang', 'Holiday in Malaysia']);
      },
    );

    testWidgets(
      'TravelList dan ProfilePage bebas overflow pada layar sempit 320x640 dengan skala font 1.5x',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final vm = await buildSeededViewModel();

        // 1. Uji TravelList pada 320x640 skala 1.5x
        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: TravelList(viewModel: vm, clock: fixedClock),
          ),
        );
        await tester.pumpAndSettle();

        // Gulir melewati kedua kartu & buka popup menu sort untuk memastikan bebas overflow
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
        await tester.pumpAndSettle();
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -350));
        await tester.pumpAndSettle();
        await tester.drag(find.byType(CustomScrollView), const Offset(0, 650));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('travel_sort_button')));
        await tester.pumpAndSettle();
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // 2. Uji TravelStatsCard mode ProfilePage (showTitle: true) pada 320x640 skala 1.5x
        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: TravelStatsCard(stats: vm.stats),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Travel Statistics'), findsOneWidget);
        expect(find.text('50%'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // 3. Uji ProfilePage utuh (memuat TravelStatsCard) pada layar sempit 320x640
        final favorites = FavoriteService();
        final auth = AuthService(
          onAuthenticated: (userId) async {
            await favorites.setUser(userId);
          },
          onLoggedOut: () async {
            await favorites.clearSession();
          },
        );
        await auth.register(
          name: 'Salman Ramadhan Zein',
          email: 'salman@example.com',
          password: 'password123',
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: ProfilePage(
              authService: auth,
              favoriteService: favorites,
              travelViewModel: vm,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.drag(find.byType(ListView), const Offset(0, -300));
        await tester.pumpAndSettle();

        expect(find.text('Travel Statistics'), findsOneWidget);
        expect(find.text('50%'), findsOneWidget);
        expect(find.text('1 dari 2 negara sudah dikunjungi'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    test(
      'pesan TravelViewModel untuk create, update, delete, dan refresh bebas istilah teknis/DEMO',
      () async {
        final vm = TravelViewModel(
          service: _mockTravelService(),
          notificationService: TravelNotificationService(
            adapter: _NoopNotificationAdapter(),
            clock: fixedClock,
          ),
          clock: fixedClock,
        );
        await vm.setUser(1);

        final forbidden = RegExp(
          r'\b(demo|get|post|put|delete|http|simulasi|server)\b',
          caseSensitive: false,
        );

        final created = await vm.create(
          TravelNote(
            id: 0,
            title: 'Trip Bandung',
            destination: 'Indonesia',
            countryCode: 'ID',
            description: '',
            status: TravelStatus.wantToVisit,
            userId: 1,
          ),
        );
        expect(created.ok, isTrue);
        expect(created.message, 'Catatan berhasil ditambahkan.');
        expect(forbidden.hasMatch(created.message), isFalse);

        final updated = await vm.update(
          vm.notes.first.copyWith(title: 'Trip Bandung Baru'),
        );
        expect(updated.ok, isTrue);
        expect(updated.message, 'Catatan berhasil diperbarui.');
        expect(forbidden.hasMatch(updated.message), isFalse);

        final refreshed = await vm.refresh();
        expect(refreshed.ok, isTrue);
        expect(refreshed.message, 'Data berhasil dimuat ulang.');
        expect(forbidden.hasMatch(refreshed.message), isFalse);

        final deleted = await vm.delete(vm.notes.first);
        expect(deleted.ok, isTrue);
        expect(deleted.message, 'Catatan berhasil dihapus.');
        expect(forbidden.hasMatch(deleted.message), isFalse);
      },
    );
  });
}
