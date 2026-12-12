import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_application_1/UAS/main.dart';
import 'package:flutter_application_1/UAS/model/travel_note.dart';
import 'package:flutter_application_1/UAS/viewmodel/auth_service.dart';
import 'package:flutter_application_1/UAS/viewmodel/favorite_service.dart';
import 'package:flutter_application_1/UAS/viewmodel/travel_notification_service.dart';
import 'package:flutter_application_1/UAS/viewmodel/travel_service.dart';
import 'package:flutter_application_1/UAS/viewmodel/travel_viewmodel.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

class _ScheduledEntry {
  final int id;
  final String title;
  final String body;
  final tz.TZDateTime scheduledDate;
  final AndroidScheduleMode scheduleMode;
  final String? payload;

  const _ScheduledEntry({
    required this.id,
    required this.title,
    required this.body,
    required this.scheduledDate,
    required this.scheduleMode,
    this.payload,
  });
}

class _FakeNotificationAdapter implements TravelNotificationAdapter {
  bool initialized = false;
  bool notificationsEnabled = true;
  bool requestPermissionResult = true;
  bool canScheduleExact = true;
  bool throwOnExactSchedule = false;
  Duration scheduleDelay = Duration.zero;
  Completer<void>? scheduleGate;

  int initializeCalls = 0;
  int requestPermissionCalls = 0;
  int cancelAllCalls = 0;
  final List<int> cancelledIds = [];
  final Map<int, _ScheduledEntry> scheduled = {};

  @override
  Future<bool> initialize() async {
    initializeCalls++;
    initialized = true;
    return true;
  }

  @override
  Future<bool> areNotificationsEnabled() async => notificationsEnabled;

  @override
  Future<bool> requestNotificationsPermission() async {
    requestPermissionCalls++;
    notificationsEnabled = requestPermissionResult;
    return requestPermissionResult;
  }

  @override
  Future<bool> canScheduleExactNotifications() async => canScheduleExact;

  @override
  Future<bool> requestExactAlarmsPermission() async => canScheduleExact;

  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required AndroidScheduleMode scheduleMode,
    String? payload,
  }) async {
    if (scheduleGate != null) {
      await scheduleGate!.future;
    }
    if (scheduleDelay > Duration.zero) {
      await Future<void>.delayed(scheduleDelay);
    }
    if (throwOnExactSchedule &&
        scheduleMode == AndroidScheduleMode.exactAllowWhileIdle) {
      throw PlatformException(
        code: 'exact_alarms_not_permitted',
        message: 'Exact alarms are not permitted',
      );
    }
    scheduled[id] = _ScheduledEntry(
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduledDate,
      scheduleMode: scheduleMode,
      payload: payload,
    );
  }

  @override
  Future<void> cancel(int id) async {
    cancelledIds.add(id);
    scheduled.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCalls++;
    scheduled.clear();
  }
}

TravelService _mockTravelService({
  Duration delay = Duration.zero,
  Completer<void>? postGate,
}) {
  final client = MockClient((request) async {
    if (request.method == 'POST' && postGate != null) {
      await postGate.future;
    }
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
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
  });
  return TravelService(client: client);
}

TravelNote _makeNote({
  int id = 101,
  int userId = 1,
  String title = 'Liburan Jepang',
  String destination = 'Japan',
  String countryCode = 'JP',
  TravelStatus status = TravelStatus.wantToVisit,
  DateTime? plannedVisitDate,
  DateTime? actualVisitDate,
  List<DateTime> reminderDates = const [],
}) {
  return TravelNote(
    id: id,
    title: title,
    destination: destination,
    countryCode: countryCode,
    description: 'Catatan $title',
    status: status,
    userId: userId,
    plannedVisitDate: plannedVisitDate,
    actualVisitDate: actualVisitDate,
    reminderDates: reminderDates,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('TravelNotificationService unit tests', () {
    test('1. inisialisasi service menyiapkan adapter dan zona waktu lokal',
        () async {
      final adapter = _FakeNotificationAdapter();
      final service = TravelNotificationService(
        adapter: adapter,
        clock: () => DateTime(2026, 12, 10, 8, 0),
      );

      expect(service.isInitialized, isFalse);
      final ok = await service.initialize();
      expect(ok, isTrue);
      expect(service.isInitialized, isTrue);
      expect(adapter.initializeCalls, 1);

      // Panggilan ulang bersifat idempoten.
      await service.initialize();
      expect(adapter.initializeCalls, 1);
      expect(service.localLocation.name, isNotEmpty);
    });

    test(
      '2. penjadwalan tanggal mendatang yang lebih awal dari plannedVisitDate pukul 09.00',
      () async {
        final adapter = _FakeNotificationAdapter();
        final service = TravelNotificationService(
          adapter: adapter,
          clock: () => DateTime(2026, 12, 10, 10, 0),
        );
        await service.initialize();

        final note = _makeNote(
          id: 101,
          userId: 1,
          destination: 'Japan',
          plannedVisitDate: DateTime(2026, 12, 20),
          reminderDates: [
            DateTime(2026, 12, 15), // H-5 (valid)
            DateTime(2026, 12, 19), // H-1 ("Besok", valid)
            DateTime(2026, 12, 20), // == plannedVisitDate (ditolak)
            DateTime(2026, 12, 21), // > plannedVisitDate (ditolak)
          ],
        );

        final result = await service.syncForNote(note);
        expect(result.permissionGranted, isTrue);
        expect(result.scheduledCount, 2);
        expect(result.skippedPastCount, 0);
        expect(result.skippedInvalidDateCount, 2);
        expect(adapter.scheduled.length, 2);

        final idH5 = TravelNotificationService.notificationIdFor(
          userId: 1,
          noteId: 101,
          reminderDate: DateTime(2026, 12, 15),
        );
        final idH1 = TravelNotificationService.notificationIdFor(
          userId: 1,
          noteId: 101,
          reminderDate: DateTime(2026, 12, 19),
        );

        expect(idH5, greaterThan(0));
        expect(idH1, greaterThan(0));
        expect(idH5, isNot(equals(idH1)));

        final entryH5 = adapter.scheduled[idH5]!;
        expect(entryH5.title, 'Pengingat Perjalanan');
        expect(entryH5.body.toLowerCase().contains('besok'), isFalse);
        expect(entryH5.body, contains('5 hari lagi'));
        expect(entryH5.scheduledDate.year, 2026);
        expect(entryH5.scheduledDate.month, 12);
        expect(entryH5.scheduledDate.day, 15);
        expect(entryH5.scheduledDate.hour, 9);
        expect(entryH5.scheduledDate.minute, 0);

        final entryH1 = adapter.scheduled[idH1]!;
        expect(
          entryH1.body,
          'Besok kamu memiliki rencana perjalanan ke Japan.',
        );
        expect(entryH1.scheduledDate.day, 19);
        expect(entryH1.scheduledDate.hour, 9);
      },
    );

    test(
      'aturan tanggal: plannedVisitDate kosong tidak mengizinkan penjadwalan pengingat',
      () async {
        final adapter = _FakeNotificationAdapter();
        final service = TravelNotificationService(
          adapter: adapter,
          clock: () => DateTime(2026, 12, 10, 8, 0),
        );

        final withoutPlanned = _makeNote(
          plannedVisitDate: null,
          reminderDates: [DateTime(2026, 12, 15), DateTime(2026, 12, 16)],
        );
        final res = await service.syncForNote(
          withoutPlanned,
          requestPermissionIfNeeded: true,
        );
        expect(res.scheduledCount, 0);
        expect(res.skippedInvalidDateCount, 2);
        expect(adapter.scheduled, isEmpty);
        expect(adapter.requestPermissionCalls, 0);
      },
    );

    test(
      'aturan tanggal: mengubah/menghapus plannedVisitDate membatalkan pengingat lama yang tidak lagi valid',
      () async {
        final adapter = _FakeNotificationAdapter();
        final notifications = TravelNotificationService(
          adapter: adapter,
          clock: () => DateTime(2026, 12, 10, 8, 0),
        );
        final vm = TravelViewModel(
          service: _mockTravelService(),
          notificationService: notifications,
        );
        await vm.setUser(1);

        await vm.create(
          _makeNote(
            id: 0,
            userId: 1,
            destination: 'Japan',
            plannedVisitDate: DateTime(2026, 12, 20),
            reminderDates: [
              DateTime(2026, 12, 14),
              DateTime(2026, 12, 17),
              DateTime(2026, 12, 19),
            ],
          ),
        );
        expect(adapter.scheduled.length, 3);

        // Tanggal rencana dimajukan ke 17 Des -> pengingat 17 & 19 Des tidak lagi valid dan wajib batal.
        await vm.update(
          vm.notes.first.copyWith(plannedVisitDate: DateTime(2026, 12, 17)),
        );
        expect(adapter.scheduled.length, 1);
        expect(adapter.scheduled.values.single.scheduledDate.day, 14);

        // Tanggal rencana dikosongkan -> seluruh pengingat aktif dibatalkan.
        await vm.update(vm.notes.first.copyWith(plannedVisitDate: null));
        expect(adapter.scheduled, isEmpty);
      },
    );

    test('3. pengingat tanggal yang sudah lewat tidak dijadwalkan', () async {
      final adapter = _FakeNotificationAdapter();
      final service = TravelNotificationService(
        adapter: adapter,
        clock: () => DateTime(2026, 12, 10, 8, 0),
      );

      final note = _makeNote(
        plannedVisitDate: DateTime(2026, 12, 20),
        reminderDates: [
          DateTime(2026, 12, 8),
          DateTime(2026, 12, 9),
          DateTime(2026, 12, 12),
        ],
      );

      final result = await service.syncForNote(note);
      expect(result.scheduledCount, 1);
      expect(result.skippedPastCount, 2);
      expect(adapter.scheduled.length, 1);
      expect(adapter.scheduled.values.single.scheduledDate.day, 12);
    });

    test(
      '4. pengingat hari ini setelah pukul 09.00 tidak dijadwalkan, sebelum 09.00 dijadwalkan',
      () async {
        final adapterAfter = _FakeNotificationAdapter();
        final serviceAfter = TravelNotificationService(
          adapter: adapterAfter,
          clock: () => DateTime(2026, 12, 10, 9, 1),
        );
        final note = _makeNote(
          plannedVisitDate: DateTime(2026, 12, 20),
          reminderDates: [DateTime(2026, 12, 10), DateTime(2026, 12, 11)],
        );

        final resAfter = await serviceAfter.syncForNote(note);
        expect(resAfter.scheduledCount, 1);
        expect(resAfter.skippedPastCount, 1);
        expect(adapterAfter.scheduled.values.single.scheduledDate.day, 11);

        // Tepat pukul 09:00 juga tidak dijadwalkan.
        final adapterExact9 = _FakeNotificationAdapter();
        final serviceExact9 = TravelNotificationService(
          adapter: adapterExact9,
          clock: () => DateTime(2026, 12, 10, 9, 0),
        );
        final resExact9 = await serviceExact9.syncForNote(
          _makeNote(
            plannedVisitDate: DateTime(2026, 12, 20),
            reminderDates: [DateTime(2026, 12, 10)],
          ),
        );
        expect(resExact9.scheduledCount, 0);
        expect(resExact9.skippedPastCount, 1);

        // Sebelum 09:00 (08:59) masih dijadwalkan untuk hari ini pukul 09:00.
        final adapterBefore = _FakeNotificationAdapter();
        final serviceBefore = TravelNotificationService(
          adapter: adapterBefore,
          clock: () => DateTime(2026, 12, 10, 8, 59),
        );
        final resBefore = await serviceBefore.syncForNote(
          _makeNote(
            plannedVisitDate: DateTime(2026, 12, 20),
            reminderDates: [DateTime(2026, 12, 10)],
          ),
        );
        expect(resBefore.scheduledCount, 1);
        expect(adapterBefore.scheduled.values.single.scheduledDate.day, 10);
        expect(adapterBefore.scheduled.values.single.scheduledDate.hour, 9);
      },
    );

    test('5. pembatalan notifikasi sebuah catatan menghapus seluruh jadwalnya',
        () async {
      final adapter = _FakeNotificationAdapter();
      final service = TravelNotificationService(
        adapter: adapter,
        clock: () => DateTime(2026, 12, 10, 8, 0),
      );
      final noteA = _makeNote(
        id: 101,
        plannedVisitDate: DateTime(2026, 12, 25),
        reminderDates: [DateTime(2026, 12, 15), DateTime(2026, 12, 16)],
      );
      final noteB = _makeNote(
        id: 102,
        plannedVisitDate: DateTime(2026, 12, 25),
        reminderDates: [DateTime(2026, 12, 18)],
      );

      await service.syncForNote(noteA);
      await service.syncForNote(noteB);
      expect(adapter.scheduled.length, 3);

      await service.cancelForNote(noteA);
      expect(adapter.scheduled.length, 1);
      expect(adapter.scheduled.values.single.scheduledDate.day, 18);
    });

    test(
      'benturan hash ID diselesaikan dengan linear probing tanpa membatalkan catatan lain',
      () async {
        final adapter = _FakeNotificationAdapter();
        // Paksa hash selalu mengembalikan angka sama (777) untuk menguji kolisi.
        final service = TravelNotificationService(
          adapter: adapter,
          clock: () => DateTime(2026, 12, 10, 8, 0),
          idHasher: (_) => 777,
        );

        final note1 = _makeNote(
          id: 101,
          destination: 'Japan',
          plannedVisitDate: DateTime(2026, 12, 25),
          reminderDates: [DateTime(2026, 12, 15)],
        );
        final note2 = _makeNote(
          id: 102,
          destination: 'France',
          plannedVisitDate: DateTime(2026, 12, 25),
          reminderDates: [DateTime(2026, 12, 15)],
        );

        await service.syncForNote(note1);
        await service.syncForNote(note2);

        // Keduanya terjadwal dengan ID berbeda (777 dan 778), tidak saling menimpa.
        expect(adapter.scheduled.keys.toSet(), {777, 778});

        // Membatalkan note1 hanya menghapus ID 777; ID 778 milik note2 tetap aman.
        await service.cancelForNote(note1);
        expect(adapter.scheduled.keys.toSet(), {778});
        expect(adapter.scheduled[778]!.body, contains('France'));
      },
    );

    test(
      'izin notifikasi ditolak tidak crash dan tidak menjadwalkan notifikasi',
      () async {
        final adapter = _FakeNotificationAdapter()
          ..notificationsEnabled = false
          ..requestPermissionResult = false;
        final service = TravelNotificationService(
          adapter: adapter,
          clock: () => DateTime(2026, 12, 10, 8, 0),
        );

        final res = await service.syncForNote(
          _makeNote(
            plannedVisitDate: DateTime(2026, 12, 20),
            reminderDates: [DateTime(2026, 12, 15)],
          ),
          requestPermissionIfNeeded: true,
        );
        expect(adapter.requestPermissionCalls, 1);
        expect(res.permissionGranted, isFalse);
        expect(res.scheduledCount, 0);
        expect(adapter.scheduled, isEmpty);
      },
    );

    test(
      'exact alarm tidak diizinkan otomatis fallback ke inexactAllowWhileIdle',
      () async {
        // Kasus 1: canScheduleExactNotifications() == false
        final adapterNoExact = _FakeNotificationAdapter()
          ..canScheduleExact = false;
        final serviceNoExact = TravelNotificationService(
          adapter: adapterNoExact,
          clock: () => DateTime(2026, 12, 10, 8, 0),
        );
        final res1 = await serviceNoExact.syncForNote(
          _makeNote(
            plannedVisitDate: DateTime(2026, 12, 20),
            reminderDates: [DateTime(2026, 12, 15)],
          ),
        );
        expect(res1.scheduledCount, 1);
        expect(res1.usedInexactFallback, isTrue);
        expect(
          adapterNoExact.scheduled.values.single.scheduleMode,
          AndroidScheduleMode.inexactAllowWhileIdle,
        );

        // Kasus 2: exactAllowWhileIdle melempar PlatformException saat schedule
        final adapterThrowExact = _FakeNotificationAdapter()
          ..canScheduleExact = true
          ..throwOnExactSchedule = true;
        final serviceThrowExact = TravelNotificationService(
          adapter: adapterThrowExact,
          clock: () => DateTime(2026, 12, 10, 8, 0),
        );
        final res2 = await serviceThrowExact.syncForNote(
          _makeNote(
            plannedVisitDate: DateTime(2026, 12, 20),
            reminderDates: [DateTime(2026, 12, 16)],
          ),
        );
        expect(res2.scheduledCount, 1);
        expect(res2.usedInexactFallback, isTrue);
        expect(
          adapterThrowExact.scheduled.values.single.scheduleMode,
          AndroidScheduleMode.inexactAllowWhileIdle,
        );
      },
    );
  });

  group('Integrasi TravelViewModel, AuthService, dan Isolasi Akun', () {
    test(
      '6, 7, 8, 9, 10. lifecycle create, update, visited, wantToVisit, delete, dan logout',
      () async {
        final adapter = _FakeNotificationAdapter();
        final notifications = TravelNotificationService(
          adapter: adapter,
          clock: () => DateTime(2026, 12, 10, 8, 0),
        );
        final vm = TravelViewModel(
          service: _mockTravelService(),
          notificationService: notifications,
        );
        await vm.setUser(1);

        // 7. Create -> menjadwalkan pengingat valid (< plannedVisitDate)
        final createdRes = await vm.create(
          _makeNote(
            id: 0,
            userId: 1,
            destination: 'Japan',
            plannedVisitDate: DateTime(2026, 12, 25),
            reminderDates: [DateTime(2026, 12, 18), DateTime(2026, 12, 19)],
          ),
        );
        expect(createdRes.ok, isTrue);
        final note = vm.notes.first;
        expect(adapter.scheduled.length, 2);

        // 8. Update -> tanggal lama dibatalkan, tanggal baru dijadwalkan
        final updatedRes = await vm.update(
          note.copyWith(
            reminderDates: [DateTime(2026, 12, 19), DateTime(2026, 12, 22)],
          ),
        );
        expect(updatedRes.ok, isTrue);
        expect(adapter.scheduled.length, 2);
        final daysAfterUpdate =
            adapter.scheduled.values.map((e) => e.scheduledDate.day).toList()
              ..sort();
        expect(daysAfterUpdate, [19, 22]);

        // 9. Status menjadi visited -> batalkan pengingat aktif,
        //    tetapi plannedVisitDate & reminderDates tetap tersimpan.
        final visitedRes = await vm.toggleStatus(vm.notes.first);
        expect(visitedRes.ok, isTrue);
        expect(vm.notes.first.status, TravelStatus.visited);
        expect(vm.notes.first.plannedVisitDate, DateTime(2026, 12, 25));
        expect(vm.notes.first.reminderDates, [
          DateTime(2026, 12, 19),
          DateTime(2026, 12, 22),
        ]);
        expect(adapter.scheduled, isEmpty);

        // 10. Status kembali wantToVisit -> pengingat valid dijadwalkan ulang.
        final wantAgainRes = await vm.toggleStatus(vm.notes.first);
        expect(wantAgainRes.ok, isTrue);
        expect(vm.notes.first.status, TravelStatus.wantToVisit);
        expect(adapter.scheduled.length, 2);

        // 6. Logout (clearSession) -> seluruh notifikasi OS dibatalkan,
        //    tetapi reminderDates tetap utuh di SharedPreferences.
        await vm.clearSession();
        expect(adapter.scheduled, isEmpty);
        expect(adapter.cancelAllCalls, greaterThanOrEqualTo(1));

        // Login kembali -> pengingat dipulihkan dari SharedPreferences.
        await vm.setUser(1);
        expect(vm.notes.length, 1);
        expect(vm.notes.first.reminderDates.length, 2);
        expect(adapter.scheduled.length, 2);

        // Delete -> membatalkan seluruh notifikasi catatan.
        final deleteRes = await vm.delete(vm.notes.first);
        expect(deleteRes.ok, isTrue);
        expect(adapter.scheduled, isEmpty);
      },
    );

    test(
      '11. isolasi Account A dan Account B: notifikasi tidak pernah tercampur & ID tidak bentrok',
      () async {
        final adapter = _FakeNotificationAdapter();
        final notifications = TravelNotificationService(
          adapter: adapter,
          clock: () => DateTime(2026, 12, 10, 8, 0),
        );
        final auth = AuthService();
        final favorites = FavoriteService();
        final travel = TravelViewModel(
          service: _mockTravelService(),
          notificationService: notifications,
        );

        await initializeAuthSession(
          authService: auth,
          favoriteService: favorites,
          travelViewModel: travel,
          notificationService: notifications,
        );

        // Register Account A -> buat catatan Jepang dengan pengingat 2026-12-19
        final regA = await auth.register(
          name: 'Akun A',
          email: 'a@example.com',
          password: 'password123',
        );
        expect(regA.ok, isTrue);
        final userAId = regA.user!.id;

        await travel.create(
          _makeNote(
            id: 0,
            userId: userAId,
            title: 'Tokyo Trip',
            destination: 'Japan',
            countryCode: 'JP',
            plannedVisitDate: DateTime(2026, 12, 20),
            reminderDates: [DateTime(2026, 12, 19)],
          ),
        );
        final noteAId = travel.notes.single.id;
        expect(adapter.scheduled.length, 1);
        final notifIdA = adapter.scheduled.keys.single;
        expect(adapter.scheduled[notifIdA]!.body, contains('Japan'));

        // Account A logout -> seluruh notifikasi Account A dibatalkan dari OS
        await auth.logout();
        expect(adapter.scheduled, isEmpty);

        // Register Account B -> buat catatan Prancis dengan tanggal pengingat SAMA
        final regB = await auth.register(
          name: 'Akun B',
          email: 'b@example.com',
          password: 'password123',
        );
        expect(regB.ok, isTrue);
        final userBId = regB.user!.id;
        expect(adapter.scheduled, isEmpty);

        await travel.create(
          _makeNote(
            id: 0,
            userId: userBId,
            title: 'Paris Trip',
            destination: 'France',
            countryCode: 'FR',
            plannedVisitDate: DateTime(2026, 12, 20),
            reminderDates: [DateTime(2026, 12, 19)],
          ),
        );
        final noteBId = travel.notes.single.id;
        // note.id lokal sama (101), tanggal sama, tetapi notification ID wajib berbeda.
        expect(noteAId, noteBId);
        expect(adapter.scheduled.length, 1);
        final notifIdB = adapter.scheduled.keys.single;
        expect(notifIdB, isNot(equals(notifIdA)));
        expect(adapter.scheduled[notifIdB]!.body, contains('France'));
        expect(adapter.scheduled.containsKey(notifIdA), isFalse);

        // Account B logout -> Account A login kembali -> hanya pengingat Account A yang aktif
        await auth.logout();
        expect(adapter.scheduled, isEmpty);

        final loginA = await auth.login(
          email: 'a@example.com',
          password: 'password123',
        );
        expect(loginA.ok, isTrue);
        expect(travel.notes.length, 1);
        expect(travel.notes.single.reminderDates, [DateTime(2026, 12, 19)]);
        expect(adapter.scheduled.length, 1);
        expect(adapter.scheduled.keys.single, notifIdA);
        expect(adapter.scheduled[notifIdA]!.body, contains('Japan'));
        expect(adapter.scheduled.containsKey(notifIdB), isFalse);
      },
    );

    test(
      '12. pencegahan race condition saat pergantian akun di tengah operasi asinkron',
      () async {
        // Skenario A: create() Akun A tertahan di network, sementara pengguna berpindah ke Akun B.
        final postGate = Completer<void>();
        final adapter = _FakeNotificationAdapter();
        final notifications = TravelNotificationService(
          adapter: adapter,
          clock: () => DateTime(2026, 12, 10, 8, 0),
        );
        final vm = TravelViewModel(
          service: _mockTravelService(postGate: postGate),
          notificationService: notifications,
        );
        await vm.setUser(1);

        final slowCreateA = vm.create(
          _makeNote(
            id: 0,
            userId: 1,
            destination: 'Japan',
            plannedVisitDate: DateTime(2026, 12, 20),
            reminderDates: [DateTime(2026, 12, 19)],
          ),
        );

        // Sebelum POST Akun A selesai, berpindah ke Akun B.
        await vm.setUser(2);
        postGate.complete();
        final resA = await slowCreateA;

        expect(resA.ok, isFalse);
        expect(vm.activeUserId, 2);
        expect(vm.notes, isEmpty);
        expect(adapter.scheduled, isEmpty);

        // Skenario B: penjadwalan 1-tanggal Akun A tertahan di adapter,
        // lalu Akun B mulai aktif (beginAccountSwitch) -> jadwal Akun A langsung di-rollback.
        final scheduleGate = Completer<void>();
        final adapterB = _FakeNotificationAdapter()..scheduleGate = scheduleGate;
        final notifB = TravelNotificationService(
          adapter: adapterB,
          clock: () => DateTime(2026, 12, 10, 8, 0),
        );
        final tokenA = notifB.beginAccountSwitch(1);

        final noteA = _makeNote(
          id: 101,
          userId: 1,
          destination: 'Japan',
          plannedVisitDate: DateTime(2026, 12, 20),
          reminderDates: [DateTime(2026, 12, 15)],
        );
        final noteB = _makeNote(
          id: 101,
          userId: 2,
          destination: 'France',
          plannedVisitDate: DateTime(2026, 12, 25),
          reminderDates: [DateTime(2026, 12, 21)],
        );

        final syncA = notifB.syncForNote(noteA);
        await Future<void>.delayed(Duration.zero);

        // Ganti akun ke Akun B saat syncA (1 tanggal) masih tertahan di scheduleGate.
        final tokenB = notifB.beginAccountSwitch(2);
        adapterB.scheduleGate = null;
        scheduleGate.complete();
        await syncA;

        // Jadwal Akun A tidak boleh tertinggal meski resync Akun B belum dijalankan.
        expect(adapterB.scheduled, isEmpty);
        expect(notifB.activeUserId, 2);

        // Skenario C: resyncForUser stale dari Akun A (tokenA) setelah Akun B aktif diabaikan.
        await notifB.resyncForUser(2, [noteB], switchToken: tokenB);
        await notifB.resyncForUser(1, [noteA], switchToken: tokenA);

        final expectedIdB = TravelNotificationService.notificationIdFor(
          userId: 2,
          noteId: 101,
          reminderDate: DateTime(2026, 12, 21),
        );
        expect(notifB.activeUserId, 2);
        expect(adapterB.scheduled.keys, [expectedIdB]);
        expect(adapterB.scheduled[expectedIdB]!.body, contains('France'));
      },
    );
  });
}
