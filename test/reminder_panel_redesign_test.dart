import 'package:flutter/material.dart';
import 'package:flutter_application_1/UAS/main.dart';
import 'package:flutter_application_1/UAS/model/travel_note.dart';
import 'package:flutter_application_1/UAS/view/note_form.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    220,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

void main() {
  // Waktu referensi: 9 Des 2026 pukul 02:14:00 (seperti skenario screenshot referensi)
  DateTime referenceClock() => DateTime(2026, 12, 9, 2, 14, 0);

  TravelNote sampleNoteWithExpired() => TravelNote(
    id: 201,
    title: 'Liburan Akhir Tahun',
    destination: 'Japan',
    countryCode: 'JP',
    description: 'Rencana perjalanan musim dingin',
    status: TravelStatus.wantToVisit,
    userId: 1,
    plannedVisitDate: DateTime(2026, 12, 31),
    reminderDates: [
      DateTime(2026, 12, 9), // lewat karena waktu 02:11:00 < 02:14:00
      DateTime(2026, 12, 14),
      DateTime(2026, 12, 17),
      DateTime(2026, 12, 21),
      DateTime(2026, 12, 24),
      DateTime(2026, 12, 28),
    ],
    reminderHour: 2,
    reminderMinute: 11,
    reminderSecond: 0,
  );

  group('UI/UX Tahap 5.5D — Redesign Panel Tanggal & Waktu Pengingat', () {
    testWidgets(
      '1-4. panel tanggal tampil 2 kolom, membedakan tanggal aktif vs lewat, tombol Ubah membuka kalender, dan roda waktu tersembunyi sebelum tombol pill ditekan',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: NoteFormPage(
              existing: sampleNoteWithExpired(),
              clock: referenceClock,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final panel = find.byKey(const Key('reminder_panel_card'));
        await _scrollTo(tester, panel);
        await _scrollTo(tester, find.byKey(const Key('reminder_time_section')));

        // Header & ringkasan aktif/lewat
        expect(find.text('Tanggal Pengingat'), findsOneWidget);
        expect(find.text('5 aktif • 1 sudah lewat'), findsOneWidget);
        expect(find.text('Ubah'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('open_reminder_calendar_button')),
            matching: find.byIcon(Icons.edit_outlined),
          ),
          findsOneWidget,
        );

        // 1. Verifikasi layout 2 kolom: 9 Des & 14 Des berada di baris yang sama,
        //    17 Des & 21 Des berada di baris di bawahnya.
        final rect09 = tester.getRect(
          find.byKey(const Key('reminder_date_chip_2026-12-09')),
        );
        final rect14 = tester.getRect(
          find.byKey(const Key('reminder_date_chip_2026-12-14')),
        );
        final rect17 = tester.getRect(
          find.byKey(const Key('reminder_date_chip_2026-12-17')),
        );
        final rect21 = tester.getRect(
          find.byKey(const Key('reminder_date_chip_2026-12-21')),
        );

        expect((rect09.top - rect14.top).abs(), lessThan(1.0));
        expect(rect14.left, greaterThan(rect09.right));
        expect((rect17.top - rect21.top).abs(), lessThan(1.0));
        expect(rect17.top, greaterThan(rect09.bottom));

        // 2. Verifikasi pembedaan visual tanggal lewat (tanpa titik hijau + coret)
        //    vs tanggal aktif (ada titik hijau + tanpa coret).
        expect(
          find.byKey(const Key('reminder_date_active_dot_2026-12-09')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('reminder_date_active_dot_2026-12-14')),
          findsOneWidget,
        );

        final expiredText = tester.widget<Text>(find.text('9 Des 2026'));
        expect(expiredText.style?.decoration, TextDecoration.lineThrough);

        final activeText = tester.widget<Text>(find.text('14 Des 2026'));
        expect(activeText.style?.decoration, isNull);

        // Peringatan tanggal lewat tampil ringkas
        expect(
          find.byKey(const Key('reminder_time_past_warning')),
          findsOneWidget,
        );
        expect(
          find.text('9 Des 2026 sudah lewat dan tidak akan dijadwalkan.'),
          findsOneWidget,
        );

        // 4. Bagian Waktu Pengingat tampil ringkas (02:11 karena detik 00) dan
        //    roda Jam/Menit/Detik TIDAK muncul permanen di halaman utama.
        expect(find.text('Waktu Pengingat'), findsOneWidget);
        expect(find.text('Berlaku untuk semua tanggal'), findsOneWidget);
        expect(find.text('02:11'), findsOneWidget);
        expect(find.byKey(const Key('time_wheel_sheet')), findsNothing);
        expect(find.byType(ListWheelScrollView), findsNothing);

        // 3. Tombol Ubah membuka kalender multi-tanggal.
        final ubahBtn = find.byKey(const Key('open_reminder_calendar_button'));
        await tester.ensureVisible(ubahBtn);
        await tester.pumpAndSettle();
        await tester.tap(ubahBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('reminder_table_calendar')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('calendar_cancel_button')));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'tidak menampilkan peringatan tanggal lewat ketika semua tanggal pengingat masih aktif',
      (tester) async {
        final allActive = TravelNote(
          id: 202,
          title: 'Trip Aktif',
          destination: 'Japan',
          countryCode: 'JP',
          description: '',
          status: TravelStatus.wantToVisit,
          userId: 1,
          plannedVisitDate: DateTime(2026, 12, 31),
          reminderDates: [DateTime(2026, 12, 14), DateTime(2026, 12, 17)],
          reminderHour: 9,
          reminderMinute: 0,
          reminderSecond: 0,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: NoteFormPage(existing: allActive, clock: referenceClock),
          ),
        );
        await tester.pumpAndSettle();

        await _scrollTo(tester, find.byKey(const Key('reminder_time_section')));
        expect(find.text('2 aktif'), findsOneWidget);
        expect(
          find.byKey(const Key('reminder_time_past_warning')),
          findsNothing,
        );
      },
    );

    testWidgets(
      '5-9. dropdown membuka bottom sheet, roda Jam/Menit/Detik independen, Batal tidak mengubah waktu, Terapkan Waktu memperbarui nilai & tersimpan saat dibuka kembali',
      (tester) async {
        var currentNote = sampleNoteWithExpired();
        TravelNote? savedResult;

        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  key: const Key('open_note_form'),
                  onPressed: () async {
                    final res = await Navigator.push<TravelNote>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => NoteFormPage(
                          existing: currentNote,
                          clock: referenceClock,
                        ),
                      ),
                    );
                    if (res != null) {
                      savedResult = res;
                      // Simulasi round-trip JSON (penyimpanan lokal)
                      currentNote = TravelNote.fromJson(res.toJson());
                    }
                  },
                  child: const Text('Buka Form'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const Key('open_note_form')));
        await tester.pumpAndSettle();
        await _scrollTo(tester, find.byKey(const Key('reminder_time_section')));

        // 5. Ketuk tombol waktu pill -> membuka bottom sheet dengan nilai awal 02:11:00
        await tester.tap(find.byKey(const Key('reminder_time_picker_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('time_wheel_sheet')), findsOneWidget);
        expect(find.text('Atur Waktu Pengingat'), findsOneWidget);
        expect(find.text('02:11:00'), findsOneWidget);
        expect(find.text('Jam'), findsOneWidget);
        expect(find.text('Menit'), findsOneWidget);
        expect(find.text('Detik'), findsOneWidget);

        // 6 & 7. Gulir roda Jam (+1 -> 03), lalu tekan Batal -> waktu tetap 02:11
        await tester.drag(
          find.byKey(const Key('time_wheel_hour')),
          const Offset(0, -42),
        );
        await tester.pumpAndSettle();
        expect(find.text('03:11:00'), findsOneWidget);

        await tester.tap(find.byKey(const Key('time_wheel_cancel')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('time_wheel_sheet')), findsNothing);
        expect(find.text('02:11'), findsOneWidget);

        // 6 & 8. Buka kembali -> gulir Jam (+1 -> 03), Menit (+2 -> 13), Detik (+3 -> 03)
        //        -> preview 03:13:03 -> tekan Terapkan Waktu
        await tester.tap(find.byKey(const Key('reminder_time_picker_button')));
        await tester.pumpAndSettle();
        expect(find.text('02:11:00'), findsOneWidget);

        await tester.drag(
          find.byKey(const Key('time_wheel_hour')),
          const Offset(0, -42),
        );
        await tester.pumpAndSettle();
        await tester.drag(
          find.byKey(const Key('time_wheel_minute')),
          const Offset(0, -84),
        );
        await tester.pumpAndSettle();
        await tester.drag(
          find.byKey(const Key('time_wheel_second')),
          const Offset(0, -126),
        );
        await tester.pumpAndSettle();

        expect(find.text('03:13:03'), findsOneWidget);

        await tester.tap(find.byKey(const Key('time_wheel_save')));
        await tester.pumpAndSettle();

        // Tombol ringkas di halaman utama langsung menampilkan 03:13:03 &
        // 9 Des 2026 kini aktif (03:13:03 > 02:14:00) -> 6 aktif, tanpa peringatan lewat!
        expect(find.byKey(const Key('time_wheel_sheet')), findsNothing);
        expect(find.text('03:13:03'), findsOneWidget);
        expect(find.text('6 aktif'), findsOneWidget);
        expect(
          find.byKey(const Key('reminder_time_past_warning')),
          findsNothing,
        );

        // 9. Simpan catatan -> nilai HH:mm:ss tersimpan & tetap ada saat dibuka kembali
        await tester.tap(find.byKey(const Key('note_submit_button')));
        await tester.pumpAndSettle();

        expect(savedResult, isNotNull);
        expect(savedResult!.reminderHour, 3);
        expect(savedResult!.reminderMinute, 13);
        expect(savedResult!.reminderSecond, 3);

        // Buka kembali form dengan catatan hasil deserialisasi JSON
        await tester.tap(find.byKey(const Key('open_note_form')));
        await tester.pumpAndSettle();
        await _scrollTo(tester, find.byKey(const Key('reminder_time_section')));

        expect(find.text('03:13:03'), findsOneWidget);

        // Buka bottom sheet lagi -> roda langsung menunjukkan 03:13:03
        await tester.tap(find.byKey(const Key('reminder_time_picker_button')));
        await tester.pumpAndSettle();
        expect(
          tester.widget<Text>(find.byKey(const Key('time_wheel_preview'))).data,
          '03:13:03',
        );
      },
    );

    for (final config
        in <
          ({
            String name,
            Size size,
            double textScale,
            double navBarInset,
            int second,
          })
        >[
          (
            name: '320x640 skala 1.0 (detik 00)',
            size: const Size(320, 640),
            textScale: 1.0,
            navBarInset: 24,
            second: 0,
          ),
          (
            name: '320x640 skala 1.5 (detik 45 + navBar 48)',
            size: const Size(320, 640),
            textScale: 1.5,
            navBarInset: 48,
            second: 45,
          ),
          (
            name: '412x915 skala 1.0 (Android normal)',
            size: const Size(412, 915),
            textScale: 1.0,
            navBarInset: 34,
            second: 0,
          ),
        ]) {
      testWidgets(
        '10. bebas overflow pada ${config.name} untuk panel tanggal, tombol waktu, dan bottom sheet roda waktu',
        (tester) async {
          tester.view.physicalSize = config.size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          final note = sampleNoteWithExpired().copyWith(
            reminderSecond: config.second,
          );

          await tester.pumpWidget(
            MaterialApp(
              theme: buildCoastalTheme(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(config.textScale),
                  padding: EdgeInsets.only(bottom: config.navBarInset),
                  viewPadding: EdgeInsets.only(bottom: config.navBarInset),
                ),
                child: child!,
              ),
              home: NoteFormPage(existing: note, clock: referenceClock),
            ),
          );
          await tester.pumpAndSettle();

          await _scrollTo(
            tester,
            find.byKey(const Key('reminder_time_section')),
          );
          expect(tester.takeException(), isNull);

          // Buka bottom sheet roda waktu dan pastikan tidak ada overflow serta
          // tombol aksi berada di atas area navigation bar Android.
          await tester.tap(
            find.byKey(const Key('reminder_time_picker_button')),
          );
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('time_wheel_sheet')), findsOneWidget);
          expect(tester.takeException(), isNull);

          final saveRect = tester.getRect(
            find.byKey(const Key('time_wheel_save')),
          );
          expect(
            saveRect.bottom,
            lessThanOrEqualTo(config.size.height - config.navBarInset),
          );

          await tester.tap(find.byKey(const Key('time_wheel_cancel')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    }
  });
}
