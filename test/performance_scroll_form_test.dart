import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/UAS/main.dart';
import 'package:flutter_application_1/UAS/model/country.dart';
import 'package:flutter_application_1/UAS/model/travel_note.dart';
import 'package:flutter_application_1/UAS/view/home.dart';
import 'package:flutter_application_1/UAS/view/note_form.dart';
import 'package:flutter_application_1/UAS/view/travel_list.dart';
import 'package:flutter_application_1/UAS/viewmodel/favorite_service.dart';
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

/// Dua PNG 1x1 berbeda untuk memverifikasi urutan dan kesegaran cache foto.
final Uint8List _pngA = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);
final Uint8List _pngB = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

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
  var nextId = 800;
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

  group('Optimasi cache decoding foto Base64 (Tahap 5.5C)', () {
    test(
      'photoBytesList di-memoize per instance, langsung segar saat tambah/hapus/ubah urutan, dan mengabaikan Base64 rusak',
      () {
        final base64A = base64Encode(_pngA);
        final base64B = base64Encode(_pngB);

        final note1 = TravelNote(
          id: 1,
          title: 'Trip A',
          destination: 'Japan',
          countryCode: 'JP',
          description: '',
          status: TravelStatus.wantToVisit,
          userId: 1,
          photos: [base64A, '!!!invalid_base64!!!'],
        );

        // Memoized: panggilan kedua mengembalikan referensi list yang sama.
        final firstRead = note1.photoBytesList;
        final secondRead = note1.photoBytesList;
        expect(identical(firstRead, secondRead), isTrue);
        expect(firstRead.length, 1);
        expect(firstRead.first, _pngA);

        // Tambah foto -> instance baru langsung memunculkan foto baru.
        final noteAdded = note1.copyWith(photos: [base64A, base64B]);
        expect(noteAdded.photoBytesList.length, 2);
        expect(noteAdded.photoBytesList[0], _pngA);
        expect(noteAdded.photoBytesList[1], _pngB);

        // Ubah urutan foto -> urutan byte mengikuti urutan baru (tidak stale).
        final noteReordered = noteAdded.copyWith(photos: [base64B, base64A]);
        expect(noteReordered.photoBytesList[0], _pngB);
        expect(noteReordered.photoBytesList[1], _pngA);

        // Hapus foto -> daftar byte langsung terbarui.
        final noteRemoved = noteReordered.copyWith(photos: [base64B]);
        expect(noteRemoved.photoBytesList.length, 1);
        expect(noteRemoved.photoBytesList.single, _pngB);
      },
    );
  });

  group('Lazy rendering TravelList untuk banyak catatan (Tahap 5.5C)', () {
    testWidgets(
      'membangun kartu secara lazy pada 20 catatan, dapat di-scroll lancar, filter & menu hapus tetap bekerja',
      (tester) async {
        final vm = TravelViewModel(
          service: _mockTravelService(),
          notificationService: TravelNotificationService(
            adapter: _NoopNotifAdapter(),
            clock: fixedClock,
          ),
          clock: fixedClock,
        );
        await vm.setUser(1);

        final photoBase64 = base64Encode(_pngA);
        for (var i = 1; i <= 20; i++) {
          await vm.create(
            TravelNote(
              id: 0,
              title: 'Perjalanan #$i',
              destination: i.isEven ? 'Indonesia' : 'Japan',
              countryCode: i.isEven ? 'ID' : 'JP',
              description: 'Catatan ke-$i',
              status: i.isEven
                  ? TravelStatus.visited
                  : TravelStatus.wantToVisit,
              userId: 1,
              photos: i <= 5 ? [photoBase64] : const [],
            ),
          );
        }

        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: TravelList(viewModel: vm, clock: fixedClock),
          ),
        );
        await tester.pumpAndSettle();

        // Lazy rendering: tidak semua 20 kartu langsung dipasang di pohon widget.
        final initialCardCount = tester
            .widgetList<TravelCard>(find.byType(TravelCard))
            .length;
        expect(initialCardCount, greaterThan(0));
        expect(initialCardCount, lessThan(20));

        final mainScrollable = find
            .descendant(
              of: find.byKey(const Key('travel_list_scroll_view')),
              matching: find.byType(Scrollable),
            )
            .first;

        // Scroll ke bawah sampai catatan awal (#1) terlihat
        await tester.scrollUntilVisible(
          find.text('Perjalanan #1'),
          400,
          scrollable: mainScrollable,
        );
        await tester.pumpAndSettle();
        expect(find.text('Perjalanan #1'), findsOneWidget);

        // Kembali ke atas & uji filter status
        await tester.scrollUntilVisible(
          find.byKey(const Key('travel_filter_visited')),
          -500,
          scrollable: mainScrollable,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('travel_filter_visited')));
        await tester.pumpAndSettle();
        expect(find.text('Sudah Dikunjungi (10)'), findsOneWidget);

        // Uji menu tiga titik -> Hapus pada kartu pertama yang terlihat
        final firstCard = tester.widget<TravelCard>(
          find.byType(TravelCard).first,
        );
        await tester.tap(
          find.byKey(Key('travel_card_menu_${firstCard.note.id}')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Hapus'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Hapus').last);
        await tester.pumpAndSettle();

        expect(vm.notes.length, 19);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('NoteForm tombol Batal/Simpan, keyboard, validasi & scroll (Tahap 5.5C)', () {
    testWidgets(
      'Batal & Simpan bekerja mulus baik saat keyboard tertutup maupun terbuka, validasi mengarahkan ke field bermasalah, dan custom HH:mm:ss terjaga',
      (tester) async {
        final existing = TravelNote(
          id: 40,
          title: 'Liburan Tokyo',
          destination: 'Japan',
          countryCode: 'JP',
          description: 'Catatan lama',
          status: TravelStatus.wantToVisit,
          userId: 1,
          photos: [base64Encode(_pngA)],
          plannedVisitDate: DateTime(2026, 12, 25),
          reminderDates: [DateTime(2026, 12, 15)],
          reminderHour: 8,
          reminderMinute: 30,
          reminderSecond: 15,
        );

        TravelNote? result;
        var popCount = 0;

        Widget buildHost({
          required TravelNote? note,
          double keyboardInset = 0,
        }) {
          return MaterialApp(
            theme: buildCoastalTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(viewInsets: EdgeInsets.only(bottom: keyboardInset)),
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  key: const Key('open_form_btn'),
                  onPressed: () async {
                    result = await Navigator.push<TravelNote>(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            NoteFormPage(existing: note, clock: fixedClock),
                      ),
                    );
                    popCount++;
                  },
                  child: const Text('Buka'),
                ),
              ),
            ),
          );
        }

        // 1. Batal saat keyboard tertutup -> null, tanpa error
        await tester.pumpWidget(buildHost(note: existing, keyboardInset: 0));
        await tester.tap(find.byKey(const Key('open_form_btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('note_cancel_button')));
        await tester.pumpAndSettle();
        expect(result, isNull);
        expect(popCount, 1);

        // 2. Batal saat keyboard terbuka (fokus di catatan + viewInsets 220) -> null, tanpa scroll jump/error
        await tester.pumpWidget(buildHost(note: existing, keyboardInset: 220));
        await tester.tap(find.byKey(const Key('open_form_btn')));
        await tester.pumpAndSettle();
        final descFinder = find.byKey(const Key('note_description_field'));
        await tester.scrollUntilVisible(
          descFinder,
          220,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(descFinder);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('note_cancel_button')));
        await tester.pumpAndSettle();
        expect(result, isNull);
        expect(popCount, 2);
        expect(tester.takeException(), isNull);

        // 3. Validasi gagal ketika judul kosong (saat berada di bawah) -> mengarahkan kembali ke judul
        await tester.pumpWidget(buildHost(note: existing, keyboardInset: 0));
        await tester.tap(find.byKey(const Key('open_form_btn')));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('note_title_field')), '');
        await tester.scrollUntilVisible(
          find.byKey(const Key('note_description_field')),
          240,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('note_submit_button')));
        await tester.pumpAndSettle();
        expect(find.text('Judul wajib diisi'), findsOneWidget);
        expect(popCount, 2); // belum menutup halaman

        // 4. Isi kembali judul, pindah tab, lalu Simpan saat keyboard terbuka -> foto lama & 08:30:15 terjaga, tanpa submit ganda
        await tester.enterText(
          find.byKey(const Key('note_title_field')),
          'Liburan Tokyo Baru',
        );
        await tester.tap(find.byKey(const Key('note_tab_album')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('note_tab_detail')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('note_submit_button')));
        await tester.pumpAndSettle();
        expect(popCount, 3);
        expect(result, isNotNull);
        expect(result!.title, 'Liburan Tokyo Baru');
        expect(result!.photos, [base64Encode(_pngA)]);
        expect(result!.reminderHour, 8);
        expect(result!.reminderMinute, 30);
        expect(result!.reminderSecond, 15);
      },
    );
  });

  group('Scrolling & responsivitas 320x640 skala 1.5x (Tahap 5.5C)', () {
    testWidgets(
      'Home, TravelList, dan NoteForm (dengan keyboard terbuka) bebas overflow saat di-scroll pada 320x640 skala 1.5x',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        // 1. Scroll Home berulang kali
        final favs = FavoriteService();
        await favs.setUser(1);
        final countries = [
          for (var i = 0; i < 8; i++)
            Country.fromJson({
              'name': 'Negara $i',
              'alpha2Code': 'N$i',
              'alpha3Code': 'NG$i',
              'capital': 'Kota $i',
              'region': 'Asia',
              'subregion': 'South-Eastern Asia',
              'population': 1000000 * (i + 1),
              'area': 50000,
            }),
        ];
        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: Home(
              countriesFuture: Future<List<Country>>.value(countries),
              favoriteService: favs,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
        await tester.pumpAndSettle();
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // 2. Scroll NoteForm dengan simulasi keyboard terbuka (viewInsets 180) pada 320x640 skala 1.5x
        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.5),
                viewInsets: const EdgeInsets.only(bottom: 180),
              ),
              child: child!,
            ),
            home: NoteFormPage(clock: fixedClock),
          ),
        );
        await tester.pumpAndSettle();
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -350));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  });
}
