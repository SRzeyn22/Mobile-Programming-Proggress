import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_application_1/UAS/main.dart';
import 'package:flutter_application_1/UAS/model/country.dart';
import 'package:flutter_application_1/UAS/model/travel_note.dart';
import 'package:flutter_application_1/UAS/view/note_detail.dart';
import 'package:flutter_application_1/UAS/view/note_form.dart';
import 'package:flutter_application_1/UAS/viewmodel/travel_notification_service.dart';
import 'package:flutter_application_1/UAS/viewmodel/travel_service.dart';
import 'package:flutter_application_1/UAS/viewmodel/travel_viewmodel.dart';
import 'package:flutter_application_1/UAS/widgets/multi_date_calendar_picker.dart';
import 'package:flutter_application_1/UAS/widgets/travel_card.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

class _ScheduledEntry {
  final int id;
  final tz.TZDateTime date;
  final AndroidScheduleMode mode;
  final String body;
  const _ScheduledEntry({
    required this.id,
    required this.date,
    required this.mode,
    required this.body,
  });
}

class _FakeNotificationAdapter implements TravelNotificationAdapter {
  bool canExact;
  bool throwExactOnce;
  final Map<int, _ScheduledEntry> scheduled = {};
  final List<int> cancelledIds = [];
  int cancelAllCount = 0;

  _FakeNotificationAdapter({this.canExact = true, this.throwExactOnce = false});

  @override
  Future<bool> initialize() async => true;

  @override
  Future<bool> areNotificationsEnabled() async => true;

  @override
  Future<bool> requestNotificationsPermission() async => true;

  @override
  Future<bool> canScheduleExactNotifications() async => canExact;

  @override
  Future<bool> requestExactAlarmsPermission() async => canExact;

  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required AndroidScheduleMode scheduleMode,
    String? payload,
  }) async {
    if (throwExactOnce &&
        scheduleMode == AndroidScheduleMode.exactAllowWhileIdle) {
      throwExactOnce = false;
      throw PlatformException(code: 'exact_alarms_not_permitted');
    }
    scheduled[id] = _ScheduledEntry(
      id: id,
      date: scheduledDate,
      mode: scheduleMode,
      body: body,
    );
  }

  @override
  Future<void> cancel(int id) async {
    cancelledIds.add(id);
    scheduled.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCount++;
    scheduled.clear();
  }
}

TravelService _mockTravelService() {
  var nextId = 700;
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
  tz_data.initializeTimeZones();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Model TravelNote & kompatibilitas waktu pengingat (Tahap 5.5B)', () {
    test(
      'catatan baru menggunakan default 09:00:00 dan klem rentang valid',
      () {
        final note = TravelNote(
          id: 1,
          title: 'Trip Tokyo',
          destination: 'Japan',
          countryCode: 'JP',
          description: '',
          status: TravelStatus.wantToVisit,
          userId: 1,
        );
        expect(note.reminderHour, 9);
        expect(note.reminderMinute, 0);
        expect(note.reminderSecond, 0);
        expect(note.formattedReminderTime, '09:00:00');
        expect(note.formattedReminderTimeDisplay, '09.00');

        final clamped = TravelNote(
          id: 2,
          title: 'Uji klem',
          destination: 'Japan',
          countryCode: 'JP',
          description: '',
          status: TravelStatus.wantToVisit,
          userId: 1,
          reminderHour: 99,
          reminderMinute: -5,
          reminderSecond: 75,
        );
        expect(clamped.reminderHour, 23);
        expect(clamped.reminderMinute, 0);
        expect(clamped.reminderSecond, 59);
      },
    );

    test(
      'catatan lama tanpa properti jam dapat dibaca dengan default 09:00:00',
      () {
        final legacyJson = <String, dynamic>{
          'id': 12,
          'title': 'Trip Lama',
          'destination': 'Japan',
          'countryCode': 'JP',
          'description': 'Dari versi sebelumnya',
          'status': 'wantToVisit',
          'userId': 1,
          'plannedVisitDate': '2026-12-25',
          'reminderDates': ['2026-12-15', '2026-12-20'],
        };
        final parsed = TravelNote.fromJson(legacyJson);
        expect(parsed.reminderHour, 9);
        expect(parsed.reminderMinute, 0);
        expect(parsed.reminderSecond, 0);
        expect(parsed.reminderDates, [
          DateTime(2026, 12, 15),
          DateTime(2026, 12, 20),
        ]);
      },
    );

    test(
      'data custom 08:30:15 tersimpan, dibaca ulang, dan terjaga saat copyWith',
      () {
        final original = TravelNote(
          id: 20,
          title: 'Trip Kyoto',
          destination: 'Japan',
          countryCode: 'JP',
          description: 'Musim dingin',
          status: TravelStatus.wantToVisit,
          userId: 2,
          plannedVisitDate: DateTime(2026, 12, 25),
          reminderDates: [
            DateTime(2026, 12, 10),
            DateTime(2026, 12, 15),
            DateTime(2026, 12, 20),
          ],
          reminderHour: 8,
          reminderMinute: 30,
          reminderSecond: 15,
        );

        final roundTrip = TravelNote.fromJson(original.toJson());
        expect(roundTrip.reminderHour, 8);
        expect(roundTrip.reminderMinute, 30);
        expect(roundTrip.reminderSecond, 15);
        expect(roundTrip.formattedReminderTime, '08:30:15');
        expect(roundTrip.formattedReminderTimeDisplay, '08:30:15');

        final edited = roundTrip.copyWith(title: 'Trip Kyoto Diubah');
        expect(edited.reminderHour, 8);
        expect(edited.reminderMinute, 30);
        expect(edited.reminderSecond, 15);
      },
    );
  });

  group('Validasi waktu & tanggal kalender dinamis (Tahap 5.5B)', () {
    final planned = DateTime(2026, 12, 25);
    final today = DateTime(2026, 12, 10);
    final tomorrow = DateTime(2026, 12, 11);

    test(
      'hari ini 08:30:15 valid pada 08:00:00, ditolak pada 08:30:15 & 08:31:00, besok selalu valid',
      () {
        expect(
          isReminderDateSelectable(
            day: today,
            plannedVisitDate: planned,
            now: DateTime(2026, 12, 10, 8, 0, 0),
            reminderHour: 8,
            reminderMinute: 30,
            reminderSecond: 15,
          ),
          isTrue,
        );
        expect(
          isReminderDateSelectable(
            day: today,
            plannedVisitDate: planned,
            now: DateTime(2026, 12, 10, 8, 30, 15),
            reminderHour: 8,
            reminderMinute: 30,
            reminderSecond: 15,
          ),
          isFalse,
        );
        expect(
          isReminderDateSelectable(
            day: today,
            plannedVisitDate: planned,
            now: DateTime(2026, 12, 10, 8, 31, 0),
            reminderHour: 8,
            reminderMinute: 30,
            reminderSecond: 15,
          ),
          isFalse,
        );
        expect(
          isReminderDateSelectable(
            day: tomorrow,
            plannedVisitDate: planned,
            now: DateTime(2026, 12, 10, 23, 59, 59),
            reminderHour: 8,
            reminderMinute: 30,
            reminderSecond: 15,
          ),
          isTrue,
        );
      },
    );

    test('activeSchedulableReminders memakai waktu custom dari TravelNote', () {
      final note = TravelNote(
        id: 1,
        title: 'Trip Demo',
        destination: 'Japan',
        countryCode: 'JP',
        description: '',
        status: TravelStatus.wantToVisit,
        userId: 1,
        plannedVisitDate: planned,
        reminderDates: [today, tomorrow],
        reminderHour: 8,
        reminderMinute: 30,
        reminderSecond: 15,
      );

      expect(
        activeSchedulableReminders(
          note,
          now: DateTime(2026, 12, 10, 8, 30, 14),
        ),
        [today, tomorrow],
      );
      expect(
        activeSchedulableReminders(
          note,
          now: DateTime(2026, 12, 10, 8, 30, 15),
        ),
        [tomorrow],
      );
    });
  });

  group('Penjadwalan Notifikasi Custom HH:mm:ss (Tahap 5.5B)', () {
    test(
      'semua tanggal dijadwalkan pada 08:30:15, perubahan waktu menjadwalkan ulang, hapus tanggal/catatan membatalkan, dan waktu lewat dilewati',
      () async {
        final adapter = _FakeNotificationAdapter();
        final jakarta = tz.getLocation('Asia/Jakarta');
        var currentNow = DateTime(2026, 12, 10, 8, 0, 0);
        final notifications = TravelNotificationService(
          adapter: adapter,
          clock: () => currentNow,
          locationOverride: jakarta,
        );
        final vm = TravelViewModel(
          service: _mockTravelService(),
          notificationService: notifications,
          clock: () => currentNow,
        );
        await vm.setUser(1);

        // 1. Buat catatan dengan 3 tanggal (10, 15, 20 Des) pukul 08:30:15
        await vm.create(
          TravelNote(
            id: 0,
            title: 'Trip Musim Dingin',
            destination: 'Japan',
            countryCode: 'JP',
            description: '',
            status: TravelStatus.wantToVisit,
            userId: 1,
            plannedVisitDate: DateTime(2026, 12, 25),
            reminderDates: [
              DateTime(2026, 12, 10),
              DateTime(2026, 12, 15),
              DateTime(2026, 12, 20),
            ],
            reminderHour: 8,
            reminderMinute: 30,
            reminderSecond: 15,
          ),
        );

        final created = vm.notes.single;
        expect(adapter.scheduled.length, 3);
        for (final entry in adapter.scheduled.values) {
          expect(entry.date.hour, 8);
          expect(entry.date.minute, 30);
          expect(entry.date.second, 15);
          expect(entry.mode, AndroidScheduleMode.exactAllowWhileIdle);
        }

        // 2. Ubah waktu menjadi 14:45:30 -> batalkan lama & jadwalkan ulang semua tanggal ke 14:45:30
        final previousIds = adapter.scheduled.keys.toSet();
        await vm.update(
          created.copyWith(
            reminderHour: 14,
            reminderMinute: 45,
            reminderSecond: 30,
          ),
        );
        expect(adapter.cancelledIds, containsAll(previousIds));
        expect(adapter.scheduled.length, 3);
        for (final entry in adapter.scheduled.values) {
          expect(entry.date.hour, 14);
          expect(entry.date.minute, 45);
          expect(entry.date.second, 30);
        }

        // 3. Hapus 1 tanggal (20 Des) -> hanya 2 tanggal aktif tersisa
        final removedId = TravelNotificationService.notificationIdFor(
          userId: 1,
          noteId: created.id,
          reminderDate: DateTime(2026, 12, 20),
        );
        await vm.update(
          vm.notes.single.copyWith(
            reminderDates: [DateTime(2026, 12, 10), DateTime(2026, 12, 15)],
          ),
        );
        expect(adapter.scheduled.length, 2);
        expect(adapter.scheduled.containsKey(removedId), isFalse);

        // 4. Ubah waktu ke 07:59:59 (sudah lewat terhadap 08:00:00) -> 10 Des dilewati, hanya 15 Des dijadwalkan
        await vm.update(
          vm.notes.single.copyWith(
            reminderHour: 7,
            reminderMinute: 59,
            reminderSecond: 59,
          ),
        );
        expect(adapter.scheduled.length, 1);
        expect(adapter.scheduled.values.single.date.day, 15);
        expect(adapter.scheduled.values.single.date.hour, 7);
        expect(adapter.scheduled.values.single.date.minute, 59);
        expect(adapter.scheduled.values.single.date.second, 59);

        // 5. Hapus catatan -> seluruh notifikasi catatan dibatalkan
        await vm.delete(vm.notes.single);
        expect(adapter.scheduled, isEmpty);
      },
    );

    test(
      'isolasi antar-akun dan fallback inexact alarm tetap meneruskan komponen detik',
      () async {
        final adapter = _FakeNotificationAdapter(
          canExact: true,
          throwExactOnce: true,
        );
        final jakarta = tz.getLocation('Asia/Jakarta');
        DateTime now() => DateTime(2026, 12, 10, 8, 0, 0);
        final notifications = TravelNotificationService(
          adapter: adapter,
          clock: now,
          locationOverride: jakarta,
        );
        final vm = TravelViewModel(
          service: _mockTravelService(),
          notificationService: notifications,
          clock: now,
        );

        // Akun 1: waktu 08:30:15 (memicu fallback exact -> inexact)
        await vm.setUser(1);
        await vm.create(
          TravelNote(
            id: 0,
            title: 'Akun 1',
            destination: 'Japan',
            countryCode: 'JP',
            description: '',
            status: TravelStatus.wantToVisit,
            userId: 1,
            plannedVisitDate: DateTime(2026, 12, 25),
            reminderDates: [DateTime(2026, 12, 15)],
            reminderHour: 8,
            reminderMinute: 30,
            reminderSecond: 15,
          ),
        );
        expect(adapter.scheduled.length, 1);
        final u1Entry = adapter.scheduled.values.single;
        expect(u1Entry.mode, AndroidScheduleMode.inexactAllowWhileIdle);
        expect(u1Entry.date.hour, 8);
        expect(u1Entry.date.minute, 30);
        expect(u1Entry.date.second, 15);

        // Pindah ke Akun 2: waktu 19:20:45 -> notifikasi Akun 1 dibersihkan
        await vm.setUser(2);
        expect(adapter.scheduled, isEmpty);
        await vm.create(
          TravelNote(
            id: 0,
            title: 'Akun 2',
            destination: 'Indonesia',
            countryCode: 'ID',
            description: '',
            status: TravelStatus.wantToVisit,
            userId: 2,
            plannedVisitDate: DateTime(2026, 12, 25),
            reminderDates: [DateTime(2026, 12, 18)],
            reminderHour: 19,
            reminderMinute: 20,
            reminderSecond: 45,
          ),
        );
        expect(adapter.scheduled.length, 1);
        final u2Entry = adapter.scheduled.values.single;
        expect(u2Entry.date.hour, 19);
        expect(u2Entry.date.minute, 20);
        expect(u2Entry.date.second, 45);

        // Kembali ke Akun 1 -> resync otomatis memakai 08:30:15
        await vm.setUser(1);
        expect(adapter.scheduled.length, 1);
        expect(adapter.scheduled.values.single.date.hour, 8);
        expect(adapter.scheduled.values.single.date.minute, 30);
        expect(adapter.scheduled.values.single.date.second, 15);
      },
    );
  });

  group('UI Pemilih Waktu, Validasi Live, NoteDetail & TravelCard (Tahap 5.5B)', () {
    testWidgets(
      'mengubah jam/menit/detik di NoteForm, menjaga waktu saat ganti tab & ubah tanggal, memperbarui validasi hari ini, dan batal tidak mengubah data lama',
      (tester) async {
        // Waktu fake: 10 Desember 2026 pukul 09:05:00
        DateTime fakeNow() => DateTime(2026, 12, 10, 9, 5, 0);

        final existing = TravelNote(
          id: 90,
          title: 'Trip Demo Waktu',
          destination: 'Japan',
          countryCode: 'JP',
          description: 'Uji custom waktu',
          status: TravelStatus.wantToVisit,
          userId: 1,
          plannedVisitDate: DateTime(2026, 12, 25),
          reminderDates: [DateTime(2026, 12, 10), DateTime(2026, 12, 15)],
          reminderHour: 9,
          reminderMinute: 30,
          reminderSecond: 15,
        );

        TravelNote? saved;

        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: Scaffold(
              body: Builder(
                builder: (context) => Column(
                  children: [
                    ElevatedButton(
                      key: const Key('open_edit_1'),
                      onPressed: () async {
                        saved = await Navigator.push<TravelNote>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => NoteFormPage(
                              existing: existing,
                              clock: fakeNow,
                            ),
                          ),
                        );
                      },
                      child: const Text('Buka Edit'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        // 1. Buka edit -> menampilkan waktu sebelumnya 09:30:15
        await tester.tap(find.byKey(const Key('open_edit_1')));
        await tester.pumpAndSettle();

        final timeSection = find.byKey(const Key('reminder_time_section'));
        await tester.scrollUntilVisible(
          timeSection,
          220,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(find.text('09:30:15'), findsOneWidget);
        expect(
          find.byKey(const Key('reminder_time_past_warning')),
          findsNothing,
        );

        // 2. Ubah jam ke 08:30:15 lewat bottom sheet -> hari ini (10 Des) menjadi masa lalu -> peringatan muncul!
        await tester.tap(find.byKey(const Key('reminder_time_picker_button')));
        await tester.pumpAndSettle();
        await tester.drag(
          find.byKey(const Key('time_wheel_hour')),
          const Offset(0, 42),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('time_wheel_save')));
        await tester.pumpAndSettle();
        expect(find.text('08:30:15'), findsOneWidget);
        expect(
          find.byKey(const Key('reminder_time_past_warning')),
          findsOneWidget,
        );

        // 3. Tekan Batal -> mengembalikan null, data existing tidak berubah
        await tester.tap(find.byKey(const Key('note_cancel_button')));
        await tester.pumpAndSettle();
        expect(saved, isNull);
        expect(existing.formattedReminderTime, '09:30:15');

        // 4. Buka lagi, ubah jam (+1 -> 10), menit (+1 -> 31), detik (+1 -> 16) lewat bottom sheet => 10:31:16
        await tester.tap(find.byKey(const Key('open_edit_1')));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const Key('reminder_time_section')),
          220,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('reminder_time_picker_button')));
        await tester.pumpAndSettle();
        await tester.drag(
          find.byKey(const Key('time_wheel_hour')),
          const Offset(0, -42),
        );
        await tester.pumpAndSettle();
        await tester.drag(
          find.byKey(const Key('time_wheel_minute')),
          const Offset(0, -42),
        );
        await tester.pumpAndSettle();
        await tester.drag(
          find.byKey(const Key('time_wheel_second')),
          const Offset(0, -42),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('time_wheel_save')));
        await tester.pumpAndSettle();
        expect(find.text('10:31:16'), findsOneWidget);

        // 5. Pindah ke Tab Album Foto lalu kembali -> waktu tetap 10:31:16
        await tester.tap(find.byKey(const Key('note_tab_album')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('note_tab_detail')));
        await tester.pumpAndSettle();
        expect(find.text('10:31:16'), findsOneWidget);

        // 6. Tambah tanggal 20 Des di kalender multi-tanggal -> waktu tetap 10:31:16
        final calBtn = find.byKey(const Key('open_reminder_calendar_button'));
        await tester.scrollUntilVisible(
          calBtn,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(calBtn);
        await tester.pumpAndSettle();
        final day20 = find.descendant(
          of: find.byKey(const Key('reminder_table_calendar')),
          matching: find.text('20'),
        );
        await tester.ensureVisible(day20.first);
        await tester.tap(day20.first);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('calendar_save_button')));
        await tester.pumpAndSettle();
        expect(find.text('10:31:16'), findsOneWidget);

        // 7. Perbarui -> mengembalikan catatan dengan waktu 10:31:16 & 3 tanggal
        await tester.tap(find.byKey(const Key('note_submit_button')));
        await tester.pumpAndSettle();
        expect(saved, isNotNull);
        expect(saved!.reminderHour, 10);
        expect(saved!.reminderMinute, 31);
        expect(saved!.reminderSecond, 16);
        expect(saved!.reminderDates, [
          DateTime(2026, 12, 10),
          DateTime(2026, 12, 15),
          DateTime(2026, 12, 20),
        ]);
      },
    );

    testWidgets(
      'TravelCard dan NoteDetailPage menampilkan waktu custom HH:mm:ss',
      (tester) async {
        DateTime fakeNow() => DateTime(2026, 12, 10, 8, 0, 0);
        final adapter = _FakeNotificationAdapter();
        final vm = TravelViewModel(
          service: _mockTravelService(),
          notificationService: TravelNotificationService(
            adapter: adapter,
            clock: fakeNow,
          ),
          clock: fakeNow,
        );
        await vm.setUser(1);
        await vm.create(
          TravelNote(
            id: 0,
            title: 'Trip Custom Jam',
            destination: 'Japan',
            countryCode: 'JP',
            description: 'Pengingat presisi',
            status: TravelStatus.wantToVisit,
            userId: 1,
            plannedVisitDate: DateTime(2026, 12, 25),
            reminderDates: [DateTime(2026, 12, 15)],
            reminderHour: 8,
            reminderMinute: 30,
            reminderSecond: 15,
          ),
        );
        final note = vm.notes.single;

        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: Scaffold(
              body: TravelCard(
                note: note,
                country: _sampleJapan(),
                clock: fakeNow,
                onEdit: () {},
                onDelete: () {},
                onToggleStatus: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('1 pengingat'), findsOneWidget);
        expect(find.text('Pukul 08:30:15'), findsOneWidget);

        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: NoteDetailPage(
              noteId: note.id,
              viewModel: vm,
              clock: fakeNow,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Aktif terjadwal pukul 08:30:15'), findsOneWidget);
        expect(find.text('08:30:15'), findsOneWidget);
      },
    );
  });
}
