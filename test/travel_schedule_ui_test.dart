import 'package:flutter/material.dart';
import 'package:flutter_application_1/UAS/main.dart';
import 'package:flutter_application_1/UAS/model/country.dart';
import 'package:flutter_application_1/UAS/model/travel_note.dart';
import 'package:flutter_application_1/UAS/view/note_detail.dart';
import 'package:flutter_application_1/UAS/view/note_form.dart';
import 'package:flutter_application_1/UAS/viewmodel/travel_notification_service.dart';
import 'package:flutter_application_1/UAS/viewmodel/travel_service.dart';
import 'package:flutter_application_1/UAS/viewmodel/travel_viewmodel.dart';
import 'package:flutter_application_1/UAS/widgets/travel_card.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

class _TestNotificationAdapter implements TravelNotificationAdapter {
  bool permissionGranted;
  final Map<int, tz.TZDateTime> scheduled = {};

  _TestNotificationAdapter({this.permissionGranted = true});

  @override
  Future<bool> initialize() async => true;

  @override
  Future<bool> areNotificationsEnabled() async => permissionGranted;

  @override
  Future<bool> requestNotificationsPermission() async => permissionGranted;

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
  }) async {
    scheduled[id] = scheduledDate;
  }

  @override
  Future<void> cancel(int id) async {
    scheduled.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    scheduled.clear();
  }
}

TravelService _mockService() {
  return TravelService(
    client: MockClient((request) async {
      switch (request.method) {
        case 'POST':
          return http.Response('{"id":101}', 201);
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

Country _sampleJapan() => Country.fromJson({
  'name': 'Japan',
  'alpha2Code': 'JP',
  'alpha3Code': 'JPN',
  'capital': 'Tokyo',
  'region': 'Asia',
  'subregion': 'Eastern Asia',
  'population': 125000000,
  'area': 377930,
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  DateTime fixedClock() => DateTime(2026, 12, 10, 8, 30);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('TravelViewModel: actualVisitDate & feedback izin notifikasi', () {
    test(
      'toggleStatus auto-set actualVisitDate saat visited, pertahankan bila sudah ada, dan kosongkan saat kembali wantToVisit',
      () async {
        final adapter = _TestNotificationAdapter(permissionGranted: true);
        final notifications = TravelNotificationService(
          adapter: adapter,
          clock: fixedClock,
        );
        final vm = TravelViewModel(
          service: _mockService(),
          notificationService: notifications,
          clock: fixedClock,
        );
        await vm.setUser(1);

        // Buat catatan wantToVisit dengan plannedVisitDate & reminderDates
        await vm.create(
          TravelNote(
            id: 0,
            title: 'Liburan Tokyo',
            destination: 'Japan',
            countryCode: 'JP',
            description: 'Rencana akhir tahun',
            status: TravelStatus.wantToVisit,
            userId: 1,
            plannedVisitDate: DateTime(2026, 12, 25),
            reminderDates: [DateTime(2026, 12, 18), DateTime(2026, 12, 24)],
          ),
        );
        expect(vm.notes.single.actualVisitDate, isNull);
        expect(adapter.scheduled.length, 2);

        // wantToVisit -> visited (actualVisitDate sebelumnya null -> auto-set hari ini 10 Des 2026)
        await vm.toggleStatus(vm.notes.single);
        final visitedNote = vm.notes.single;
        expect(visitedNote.status, TravelStatus.visited);
        expect(visitedNote.actualVisitDate, DateTime(2026, 12, 10));
        expect(visitedNote.plannedVisitDate, DateTime(2026, 12, 25));
        expect(visitedNote.reminderDates, [
          DateTime(2026, 12, 18),
          DateTime(2026, 12, 24),
        ]);
        expect(adapter.scheduled, isEmpty);

        // visited -> wantToVisit: actualVisitDate dikosongkan, planned & reminder tetap utuh & dijadwalkan ulang
        await vm.toggleStatus(visitedNote);
        final wantAgain = vm.notes.single;
        expect(wantAgain.status, TravelStatus.wantToVisit);
        expect(wantAgain.actualVisitDate, isNull);
        expect(wantAgain.plannedVisitDate, DateTime(2026, 12, 25));
        expect(wantAgain.reminderDates, [
          DateTime(2026, 12, 18),
          DateTime(2026, 12, 24),
        ]);
        expect(adapter.scheduled.length, 2);

        // Jika actualVisitDate sudah terisi sebelum toggle ke visited, pertahankan nilainya
        final prefilled = wantAgain.copyWith(
          actualVisitDate: DateTime(2026, 11, 5),
        );
        await vm.update(prefilled);
        await vm.toggleStatus(vm.notes.single);
        expect(vm.notes.single.status, TravelStatus.visited);
        expect(vm.notes.single.actualVisitDate, DateTime(2026, 11, 5));
        expect(adapter.scheduled, isEmpty);
      },
    );

    test(
      'feedback izin notifikasi ditolak tetap menyimpan catatan dan tidak muncul bila izin diberikan',
      () async {
        // 1. Izin ditolak -> catatan tetap tersimpan (ok: true) + pesan khusus
        final deniedAdapter = _TestNotificationAdapter(
          permissionGranted: false,
        );
        final deniedNotif = TravelNotificationService(
          adapter: deniedAdapter,
          clock: fixedClock,
        );
        final vmDenied = TravelViewModel(
          service: _mockService(),
          notificationService: deniedNotif,
          clock: fixedClock,
        );
        await vmDenied.setUser(1);

        final createRes = await vmDenied.create(
          TravelNote(
            id: 0,
            title: 'Trip Kyoto',
            destination: 'Japan',
            countryCode: 'JP',
            description: 'Musim dingin',
            status: TravelStatus.wantToVisit,
            userId: 1,
            plannedVisitDate: DateTime(2026, 12, 25),
            reminderDates: [DateTime(2026, 12, 20)],
          ),
        );
        expect(createRes.ok, isTrue);
        expect(vmDenied.notes.length, 1);
        expect(
          createRes.message,
          'Catatan berhasil disimpan, tetapi pengingat belum aktif karena izin notifikasi belum diberikan.',
        );

        final updateRes = await vmDenied.update(
          vmDenied.notes.single.copyWith(title: 'Trip Kyoto Diubah'),
        );
        expect(updateRes.ok, isTrue);
        expect(
          updateRes.message,
          'Catatan berhasil disimpan, tetapi pengingat belum aktif karena izin notifikasi belum diberikan.',
        );

        // 2. Izin diberikan -> tidak menampilkan pesan izin ditolak
        final grantedAdapter = _TestNotificationAdapter(
          permissionGranted: true,
        );
        final grantedNotif = TravelNotificationService(
          adapter: grantedAdapter,
          clock: fixedClock,
        );
        final vmGranted = TravelViewModel(
          service: _mockService(),
          notificationService: grantedNotif,
          clock: fixedClock,
        );
        await vmGranted.setUser(2);

        final okRes = await vmGranted.create(
          TravelNote(
            id: 0,
            title: 'Trip Osaka',
            destination: 'Japan',
            countryCode: 'JP',
            description: '',
            status: TravelStatus.wantToVisit,
            userId: 2,
            plannedVisitDate: DateTime(2026, 12, 25),
            reminderDates: [DateTime(2026, 12, 20)],
          ),
        );
        expect(okRes.ok, isTrue);
        expect(okRes.message.contains('izin notifikasi'), isFalse);
      },
    );
  });

  group('NoteFormPage: input, edit, dan hapus actualVisitDate', () {
    testWidgets(
      'menampilkan, mengedit, dan menghapus actualVisitDate tanpa mengubah plannedVisitDate maupun reminderDates',
      (tester) async {
        final existing = TravelNote(
          id: 101,
          title: 'Trip Hokkaido',
          destination: 'Japan',
          countryCode: 'JP',
          description: 'Sangat berkesan',
          status: TravelStatus.visited,
          userId: 1,
          plannedVisitDate: DateTime(2026, 12, 25),
          actualVisitDate: DateTime(2026, 12, 8),
          reminderDates: [DateTime(2026, 12, 20)],
        );

        TravelNote? submitted;

        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  key: const Key('open_form'),
                  onPressed: () async {
                    submitted = await Navigator.push<TravelNote>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => NoteFormPage(
                          existing: existing,
                          clock: fixedClock,
                        ),
                      ),
                    );
                  },
                  child: const Text('Buka'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const Key('open_form')));
        await tester.pumpAndSettle();

        final actualField = find.byKey(const Key('actual_date_field'));
        await tester.scrollUntilVisible(
          actualField,
          240,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        // Tanggal aktual lama & tanggal rencana tampil dalam format Indonesia
        expect(find.text('8 Desember 2026'), findsOneWidget);
        expect(find.text('25 Desember 2026'), findsOneWidget);

        // Ubah tanggal aktual lewat DatePicker ke tanggal 5 Desember 2026
        await tester.tap(actualField);
        await tester.pumpAndSettle();
        await tester.tap(find.text('5'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pilih'));
        await tester.pumpAndSettle();

        expect(find.text('5 Desember 2026'), findsOneWidget);
        // plannedVisitDate dan reminderDates tetap tidak berubah
        expect(find.text('25 Desember 2026'), findsOneWidget);
        expect(find.text('20 Des 2026'), findsOneWidget);

        // Hapus tanggal aktual via tombol clear
        await tester.tap(find.byKey(const Key('actual_date_clear_button')));
        await tester.pumpAndSettle();
        expect(find.text('5 Desember 2026'), findsNothing);
        expect(find.text('25 Desember 2026'), findsOneWidget);
        expect(find.text('20 Des 2026'), findsOneWidget);

        // Isi ulang ke tanggal 9 Desember 2026 lalu Perbarui
        await tester.tap(actualField);
        await tester.pumpAndSettle();
        await tester.tap(find.text('9'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pilih'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Perbarui'));
        await tester.pumpAndSettle();

        expect(submitted, isNotNull);
        expect(submitted!.actualVisitDate, DateTime(2026, 12, 9));
        expect(submitted!.plannedVisitDate, DateTime(2026, 12, 25));
        expect(submitted!.reminderDates, [DateTime(2026, 12, 20)]);
      },
    );
  });

  group('TravelCard & NoteDetailPage: tampilan jadwal, navigasi, & anti-overflow',
      () {
    testWidgets(
      'TravelCard menampilkan tanggal & pengingat valid untuk wantToVisit, menyembunyikan pengingat untuk visited, dan tombol tidak saling bentrok',
      (tester) async {
        var tappedCard = 0;
        var tappedEdit = 0;
        var tappedDelete = 0;
        var tappedToggle = 0;

        final wantNote = TravelNote(
          id: 201,
          title: 'Eksplorasi Kyoto',
          destination: 'Japan',
          countryCode: 'JP',
          description: 'Melihat kuil',
          status: TravelStatus.wantToVisit,
          userId: 1,
          plannedVisitDate: DateTime(2026, 12, 25),
          reminderDates: [
            DateTime(2026, 12, 5), // sudah lewat -> tidak dihitung
            DateTime(2026, 12, 18), // valid
            DateTime(2026, 12, 24), // valid
          ],
        );

        final visitedNote = TravelNote(
          id: 202,
          title: 'Wisata Tokyo',
          destination: 'Japan',
          countryCode: 'JP',
          description: 'Sudah selesai',
          status: TravelStatus.visited,
          userId: 1,
          plannedVisitDate: DateTime(2026, 12, 25),
          actualVisitDate: DateTime(2026, 12, 8),
          reminderDates: [DateTime(2026, 12, 18)],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: Scaffold(
              body: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  TravelCard(
                    note: wantNote,
                    country: _sampleJapan(),
                    clock: fixedClock,
                    onTap: () => tappedCard++,
                    onEdit: () => tappedEdit++,
                    onDelete: () => tappedDelete++,
                    onToggleStatus: () => tappedToggle++,
                  ),
                  TravelCard(
                    note: visitedNote,
                    country: _sampleJapan(),
                    clock: fixedClock,
                    onTap: () {},
                    onEdit: () {},
                    onDelete: () {},
                    onToggleStatus: () {},
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // wantNote: Rencana + hanya 2 pengingat valid (tanggal 5 Des lewat tidak dihitung)
        expect(find.text('Rencana: 25 Des 2026'), findsOneWidget);
        expect(find.text('2 pengingat'), findsOneWidget);

        // visitedNote: Dikunjungi + tidak ada badge pengingat aktif
        expect(find.text('Dikunjungi: 8 Des 2026'), findsOneWidget);
        expect(find.text('1 pengingat'), findsNothing);

        // Ketuk area konten kartu -> membuka detail
        await tester.tap(find.text('Eksplorasi Kyoto'));
        await tester.pumpAndSettle();
        expect(tappedCard, 1);

        // Ketuk tombol toggle status -> TIDAK memicu onTap kartu
        await tester.tap(find.byKey(const Key('travel_card_toggle_201')));
        await tester.pumpAndSettle();
        expect(tappedToggle, 1);
        expect(tappedCard, 1);

        // Menu tiga titik: Ubah -> TIDAK memicu onTap kartu
        await tester.tap(find.byKey(const Key('travel_card_menu_201')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ubah'));
        await tester.pumpAndSettle();
        expect(tappedEdit, 1);
        expect(tappedCard, 1);

        // Menu tiga titik: Hapus -> TIDAK memicu onTap kartu
        await tester.tap(find.byKey(const Key('travel_card_menu_201')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Hapus'));
        await tester.pumpAndSettle();
        expect(tappedDelete, 1);
        expect(tappedCard, 1);

        // Menu tiga titik: Detail Lokasi -> membuka LocationDetailSheet, TIDAK memicu onTap kartu
        await tester.tap(find.byKey(const Key('travel_card_menu_201')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Detail Lokasi'));
        await tester.pumpAndSettle();
        expect(find.text('Detail Lokasi'), findsOneWidget);
        expect(tappedCard, 1);

        // Tutup bottom sheet lalu uji menu Lihat Detail -> memicu onTap kartu
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('travel_card_menu_201')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lihat Detail'));
        await tester.pumpAndSettle();
        expect(tappedCard, 2);
      },
    );

    testWidgets(
      'NoteDetailPage menampilkan Jadwal & Pengingat akurat untuk wantToVisit aktif, visited, dan tanpa pengingat valid tanpa overflow pada layar sempit',
      (tester) async {
        // Uji pada viewport sempit 320x640 untuk memastikan tidak ada layout overflow.
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final adapter = _TestNotificationAdapter();
        final vm = TravelViewModel(
          service: _mockService(),
          notificationService: TravelNotificationService(
            adapter: adapter,
            clock: fixedClock,
          ),
          clock: fixedClock,
        );
        await vm.setUser(1);

        // 1. wantToVisit aktif
        await vm.create(
          TravelNote(
            id: 0,
            title: 'Trip Aktif',
            destination: 'Japan',
            countryCode: 'JP',
            description: 'Catatan aktif',
            status: TravelStatus.wantToVisit,
            userId: 1,
            plannedVisitDate: DateTime(2026, 12, 25),
            reminderDates: [DateTime(2026, 12, 18), DateTime(2026, 12, 24)],
          ),
        );
        final activeId = vm.notes.first.id;

        // 2. visited dengan actualVisitDate
        await vm.create(
          TravelNote(
            id: 0,
            title: 'Trip Selesai',
            destination: 'Japan',
            countryCode: 'JP',
            description: 'Sudah dikunjungi',
            status: TravelStatus.visited,
            userId: 1,
            plannedVisitDate: DateTime(2026, 12, 25),
            actualVisitDate: DateTime(2026, 12, 9),
            reminderDates: [DateTime(2026, 12, 20)],
          ),
        );
        final visitedId = vm.notes.first.id;

        // 3. wantToVisit tanpa tanggal rencana / pengingat
        await vm.create(
          TravelNote(
            id: 0,
            title: 'Trip Tanpa Jadwal',
            destination: 'Japan',
            countryCode: 'JP',
            description: '',
            status: TravelStatus.wantToVisit,
            userId: 1,
          ),
        );
        final noScheduleId = vm.notes.first.id;

        // Cek 1: wantToVisit aktif
        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: NoteDetailPage(
              noteId: activeId,
              viewModel: vm,
              clock: fixedClock,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Jadwal & Pengingat'), findsOneWidget);
        expect(find.text('25 Desember 2026'), findsOneWidget);
        expect(find.text('Aktif terjadwal pukul 09.00'), findsOneWidget);
        expect(find.text('18 Desember 2026'), findsOneWidget);
        expect(find.text('24 Desember 2026'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Cek 2: visited
        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: NoteDetailPage(
              noteId: visitedId,
              viewModel: vm,
              clock: fixedClock,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('25 Desember 2026'), findsOneWidget);
        expect(find.text('9 Desember 2026'), findsOneWidget);
        expect(
          find.text('Nonaktif — perjalanan sudah dikunjungi'),
          findsOneWidget,
        );
        expect(find.text('Aktif terjadwal pukul 09.00'), findsNothing);
        expect(tester.takeException(), isNull);

        // Cek 3: tanpa tanggal rencana & pengingat
        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: NoteDetailPage(
              noteId: noScheduleId,
              viewModel: vm,
              clock: fixedClock,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Belum ditentukan'), findsOneWidget);
        expect(find.text('Aktif terjadwal pukul 09.00'), findsNothing);
        expect(find.text('Belum ada pengingat yang diatur'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
