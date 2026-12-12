import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/UAS/main.dart';
import 'package:flutter_application_1/UAS/model/travel_note.dart';
import 'package:flutter_application_1/UAS/view/note_form.dart';
import 'package:flutter_application_1/UAS/widgets/multi_date_calendar_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:table_calendar/table_calendar.dart';

/// Helper untuk menggulir `ListView` pada [NoteFormPage] sampai [target]
/// terpasang dan terlihat di layar.
Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    240,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

/// Helper untuk mengetuk angka tanggal di dalam [TableCalendar] secara aman.
Future<void> _tapCalendarDay(WidgetTester tester, int day) async {
  final cell = find.descendant(
    of: find.byKey(const Key('reminder_table_calendar')),
    matching: find.text('$day'),
  );
  expect(cell, findsAtLeastNWidgets(1));
  await tester.ensureVisible(cell.first);
  await tester.tap(cell.first);
  await tester.pumpAndSettle();
}

/// Membuka [MultiDateCalendarPicker] melalui bottom sheet dan mengembalikan
/// hasil [List<DateTime>?] ketika ditutup.
Future<List<DateTime>?> _openPickerHost(
  WidgetTester tester, {
  required DateTime plannedVisitDate,
  required DateTime Function() clock,
  List<DateTime> initialSelectedDates = const [],
  required Future<void> Function(WidgetTester tester) interact,
}) async {
  List<DateTime>? result;
  var completed = false;

  await tester.pumpWidget(
    MaterialApp(
      theme: buildCoastalTheme(),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              key: const Key('launch_picker'),
              onPressed: () async {
                result = await showMultiDateCalendarPicker(
                  context,
                  plannedVisitDate: plannedVisitDate,
                  initialSelectedDates: initialSelectedDates,
                  clock: clock,
                );
                completed = true;
              },
              child: const Text('Buka'),
            ),
          ),
        ),
      ),
    ),
  );

  await tester.tap(find.byKey(const Key('launch_picker')));
  await tester.pumpAndSettle();
  expect(find.byType(TableCalendar<void>), findsOneWidget);

  await interact(tester);
  expect(completed, isTrue);
  return result;
}

void main() {
  // Waktu tetap: 10 Desember 2026 pukul 10:00 (sudah lewat 09:00 -> mulai besok 11 Des).
  DateTime fixedClockAfterNine() => DateTime(2026, 12, 10, 10, 0);
  // Waktu tetap: 10 Desember 2026 pukul 08:30 (belum 09:00 -> hari ini 10 Des boleh dipilih).
  DateTime fixedClockBeforeNine() => DateTime(2026, 12, 10, 8, 30);

  group('Helper aturan tanggal kalender', () {
    test('hari ini sebelum 09:00 valid, setelah 09:00 ditolak', () {
      final planned = DateTime(2026, 12, 20);
      expect(
        isReminderDateSelectable(
          day: DateTime(2026, 12, 10),
          plannedVisitDate: planned,
          now: fixedClockBeforeNine(),
        ),
        isTrue,
      );
      expect(
        isReminderDateSelectable(
          day: DateTime(2026, 12, 10),
          plannedVisitDate: planned,
          now: fixedClockAfterNine(),
        ),
        isFalse,
      );
      expect(
        isReminderDateSelectable(
          day: DateTime(2026, 12, 10),
          plannedVisitDate: planned,
          now: DateTime(2026, 12, 10, 9, 0),
        ),
        isFalse,
      );
    });
  });

  group('MultiDateCalendarPicker (Tahap 4)', () {
    testWidgets('1. memilih satu tanggal dan menyimpannya', (tester) async {
      final picked = await _openPickerHost(
        tester,
        plannedVisitDate: DateTime(2026, 12, 25),
        clock: fixedClockAfterNine,
        interact: (tester) async {
          await _tapCalendarDay(tester, 15);
          expect(find.text('1 tanggal pengingat dipilih'), findsOneWidget);
          await tester.tap(find.byKey(const Key('calendar_save_button')));
          await tester.pumpAndSettle();
        },
      );

      expect(picked, [DateTime(2026, 12, 15)]);
    });

    testWidgets(
      '2. memilih beberapa tanggal dan tersimpan terurut kronologis',
      (tester) async {
        final picked = await _openPickerHost(
          tester,
          plannedVisitDate: DateTime(2026, 12, 25),
          clock: fixedClockAfterNine,
          interact: (tester) async {
            // Pilih tidak berurutan (20, 12, 16)
            await _tapCalendarDay(tester, 20);
            await _tapCalendarDay(tester, 12);
            await _tapCalendarDay(tester, 16);
            expect(find.text('3 tanggal pengingat dipilih'), findsOneWidget);
            await tester.tap(find.byKey(const Key('calendar_save_button')));
            await tester.pumpAndSettle();
          },
        );

        expect(picked, [
          DateTime(2026, 12, 12),
          DateTime(2026, 12, 16),
          DateTime(2026, 12, 20),
        ]);
      },
    );

    testWidgets(
      '3. membatalkan tanggal yang sudah dipilih dengan ketuk ulang',
      (tester) async {
        final picked = await _openPickerHost(
          tester,
          plannedVisitDate: DateTime(2026, 12, 25),
          clock: fixedClockAfterNine,
          interact: (tester) async {
            await _tapCalendarDay(tester, 14);
            await _tapCalendarDay(tester, 18);
            expect(find.text('2 tanggal pengingat dipilih'), findsOneWidget);

            // Ketuk ulang 14 untuk membatalkan pilihan
            await _tapCalendarDay(tester, 14);
            expect(find.text('1 tanggal pengingat dipilih'), findsOneWidget);

            await tester.tap(find.byKey(const Key('calendar_save_button')));
            await tester.pumpAndSettle();
          },
        );

        expect(picked, [DateTime(2026, 12, 18)]);
      },
    );

    testWidgets('4. mempertahankan pilihan saat berpindah bulan', (
      tester,
    ) async {
      final picked = await _openPickerHost(
        tester,
        plannedVisitDate: DateTime(2027, 1, 20),
        clock: fixedClockAfterNine,
        interact: (tester) async {
          expect(find.text('Desember 2026'), findsOneWidget);
          await _tapCalendarDay(tester, 15);
          expect(find.text('1 tanggal pengingat dipilih'), findsOneWidget);

          // Pindah ke Januari 2027
          await tester.tap(find.byKey(const Key('calendar_next_month')));
          await tester.pumpAndSettle();
          expect(find.text('Januari 2027'), findsOneWidget);

          // Pilih 5 Januari 2027
          await _tapCalendarDay(tester, 5);
          expect(find.text('2 tanggal pengingat dipilih'), findsOneWidget);

          // Kembali ke Desember 2026 -> pilihan tetap 2
          await tester.tap(find.byKey(const Key('calendar_prev_month')));
          await tester.pumpAndSettle();
          expect(find.text('Desember 2026'), findsOneWidget);
          expect(find.text('2 tanggal pengingat dipilih'), findsOneWidget);

          await tester.tap(find.byKey(const Key('calendar_save_button')));
          await tester.pumpAndSettle();
        },
      );

      expect(picked, [DateTime(2026, 12, 15), DateTime(2027, 1, 5)]);
    });

    testWidgets(
      '6, 7, 8. menolak tanggal lampau, hari ini lewat 09:00, sama dengan plannedVisitDate, dan setelah plannedVisitDate',
      (tester) async {
        final picked = await _openPickerHost(
          tester,
          plannedVisitDate: DateTime(2026, 12, 20),
          clock: fixedClockAfterNine,
          interact: (tester) async {
            // 6a. Tanggal lampau (5 Des)
            await _tapCalendarDay(tester, 5);
            expect(
              find.text('Belum ada tanggal pengingat dipilih'),
              findsOneWidget,
            );
            expect(
              find.byKey(const Key('calendar_disabled_feedback')),
              findsOneWidget,
            );

            // 6b. Hari ini lewat pukul 09:00 (10 Des pukul 10:00)
            await _tapCalendarDay(tester, 10);
            expect(
              find.text('Belum ada tanggal pengingat dipilih'),
              findsOneWidget,
            );
            expect(find.textContaining('09.00'), findsAtLeastNWidgets(1));

            // 7. Sama dengan plannedVisitDate (20 Des)
            await _tapCalendarDay(tester, 20);
            expect(
              find.text('Belum ada tanggal pengingat dipilih'),
              findsOneWidget,
            );
            expect(find.textContaining('lebih awal'), findsAtLeastNWidgets(1));

            // 8. Setelah plannedVisitDate (25 Des)
            await _tapCalendarDay(tester, 25);
            expect(
              find.text('Belum ada tanggal pengingat dipilih'),
              findsOneWidget,
            );

            // Tanggal valid (15 Des) tetap dapat dipilih
            await _tapCalendarDay(tester, 15);
            expect(find.text('1 tanggal pengingat dipilih'), findsOneWidget);

            await tester.tap(find.byKey(const Key('calendar_save_button')));
            await tester.pumpAndSettle();
          },
        );

        expect(picked, [DateTime(2026, 12, 15)]);
      },
    );

    testWidgets(
      '12. membatalkan perubahan kalender tidak mengubah daftar tanggal asli',
      (tester) async {
        final originalDates = [DateTime(2026, 12, 15)];
        final picked = await _openPickerHost(
          tester,
          plannedVisitDate: DateTime(2026, 12, 25),
          initialSelectedDates: originalDates,
          clock: fixedClockAfterNine,
          interact: (tester) async {
            // Tambah tanggal baru 18 Des, lalu tekan Batal
            await _tapCalendarDay(tester, 18);
            expect(find.text('2 tanggal pengingat dipilih'), findsOneWidget);
            await tester.tap(find.byKey(const Key('calendar_cancel_button')));
            await tester.pumpAndSettle();
          },
        );

        expect(picked, isNull);
        expect(originalDates, [DateTime(2026, 12, 15)]);
      },
    );
  });

  group('Integrasi NoteFormPage (Tahap 4)', () {
    testWidgets(
      '9. menonaktifkan tombol kalender ketika plannedVisitDate masih kosong',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: NoteFormPage(clock: fixedClockAfterNine),
          ),
        );
        await tester.pumpAndSettle();

        final calendarButton = find.byKey(
          const Key('open_reminder_calendar_button'),
        );
        await _scrollTo(tester, calendarButton);

        final button = tester.widget<ButtonStyleButton>(calendarButton);
        expect(button.onPressed, isNull);
        expect(
          find.byKey(const Key('reminder_disabled_no_planned_info')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '10. menonaktifkan kalender untuk status visited meskipun plannedVisitDate terisi',
      (tester) async {
        final existing = TravelNote(
          id: 101,
          title: 'Trip Jepang',
          destination: 'Japan',
          countryCode: 'JP',
          description: 'Catatan lama',
          status: TravelStatus.visited,
          userId: 1,
          plannedVisitDate: DateTime(2026, 12, 25),
          reminderDates: [DateTime(2026, 12, 15)],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: NoteFormPage(existing: existing, clock: fixedClockAfterNine),
          ),
        );
        await tester.pumpAndSettle();

        final calendarButton = find.byKey(
          const Key('open_reminder_calendar_button'),
        );
        await _scrollTo(tester, calendarButton);

        final button = tester.widget<ButtonStyleButton>(calendarButton);
        expect(button.onPressed, isNull);
        expect(
          find.byKey(const Key('reminder_disabled_visited_info')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '5, 11, 12. edit catatan menampilkan tanggal lama, batal tidak mengubah data, simpan menyimpan tanggal baru & mempertahankan data lain',
      (tester) async {
        // 1x1 PNG transparan minimal sebagai contoh foto yang sudah tersimpan
        final samplePhoto = base64Encode(
          Uint8List.fromList(const [
            137,
            80,
            78,
            71,
            13,
            10,
            26,
            10,
            0,
            0,
            0,
            13,
            73,
            72,
            68,
            82,
            0,
            0,
            0,
            1,
            0,
            0,
            0,
            1,
            8,
            6,
            0,
            0,
            0,
            31,
            21,
            196,
            137,
            0,
            0,
            0,
            11,
            73,
            68,
            65,
            84,
            120,
            156,
            99,
            96,
            0,
            2,
            0,
            0,
            5,
            0,
            1,
            13,
            10,
            45,
            180,
            0,
            0,
            0,
            0,
            73,
            69,
            78,
            68,
            174,
            66,
            96,
            130,
          ]),
        );
        final existing = TravelNote(
          id: 105,
          title: 'Liburan Musim Dingin',
          destination: 'Japan',
          countryCode: 'JP',
          description: 'Mengunjungi Tokyo dan Sapporo',
          status: TravelStatus.wantToVisit,
          photos: [samplePhoto],
          userId: 7,
          location: const NoteLocation(
            method: LocationMethod.custom,
            country: 'Japan',
            countryCode: 'JP',
            placeName: 'Shibuya',
            city: 'Tokyo',
            latitude: 35.6595,
            longitude: 139.7004,
          ),
          plannedVisitDate: DateTime(2026, 12, 25),
          reminderDates: [DateTime(2026, 12, 15), DateTime(2026, 12, 20)],
        );

        TravelNote? savedNote;

        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  key: const Key('open_edit_form'),
                  onPressed: () async {
                    savedNote = await Navigator.push<TravelNote>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => NoteFormPage(
                          existing: existing,
                          clock: fixedClockAfterNine,
                        ),
                      ),
                    );
                  },
                  child: const Text('Edit'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const Key('open_edit_form')));
        await tester.pumpAndSettle();

        // 5. Menampilkan tanggal rencana & jumlah pengingat lama
        final calendarButton = find.byKey(
          const Key('open_reminder_calendar_button'),
        );
        await _scrollTo(tester, calendarButton);

        expect(find.text('25 Desember 2026'), findsOneWidget);
        expect(find.text('2 aktif'), findsOneWidget);
        expect(find.text('15 Des 2026'), findsOneWidget);
        expect(find.text('20 Des 2026'), findsOneWidget);

        // 12. Buka kalender -> ubah pilihan lalu tekan Batal -> data tidak berubah
        await tester.tap(calendarButton);
        await tester.pumpAndSettle();
        expect(find.text('2 tanggal pengingat dipilih'), findsOneWidget);
        await _tapCalendarDay(tester, 22);
        expect(find.text('3 tanggal pengingat dipilih'), findsOneWidget);
        await tester.tap(find.byKey(const Key('calendar_cancel_button')));
        await tester.pumpAndSettle();
        expect(find.text('2 aktif'), findsOneWidget);

        // 11. Buka lagi -> batalkan 15 Des, tambah 23 Des, lalu tekan Simpan kalender
        await tester.tap(calendarButton);
        await tester.pumpAndSettle();
        await _tapCalendarDay(tester, 15);
        await _tapCalendarDay(tester, 23);
        expect(find.text('2 tanggal pengingat dipilih'), findsOneWidget);
        await tester.tap(find.byKey(const Key('calendar_save_button')));
        await tester.pumpAndSettle();

        expect(find.text('20 Des 2026'), findsOneWidget);
        expect(find.text('23 Des 2026'), findsOneWidget);

        // Tekan tombol Perbarui di NoteFormPage
        await tester.tap(find.text('Perbarui'));
        await tester.pumpAndSettle();

        expect(savedNote, isNotNull);
        expect(savedNote!.id, 105);
        expect(savedNote!.userId, 7);
        expect(savedNote!.title, 'Liburan Musim Dingin');
        expect(savedNote!.description, 'Mengunjungi Tokyo dan Sapporo');
        expect(savedNote!.status, TravelStatus.wantToVisit);
        expect(savedNote!.photos, [samplePhoto]);
        expect(savedNote!.location?.placeName, 'Shibuya');
        expect(savedNote!.plannedVisitDate, DateTime(2026, 12, 25));
        expect(savedNote!.reminderDates, [
          DateTime(2026, 12, 20),
          DateTime(2026, 12, 23),
        ]);
      },
    );

    testWidgets(
      'menghapus tanggal rencana pada NoteFormPage membersihkan pengingat dengan penjelasan jelas',
      (tester) async {
        final existing = TravelNote(
          id: 106,
          title: 'Trip Bali',
          destination: 'Indonesia',
          countryCode: 'ID',
          description: '',
          status: TravelStatus.wantToVisit,
          userId: 1,
          plannedVisitDate: DateTime(2026, 12, 25),
          reminderDates: [DateTime(2026, 12, 15), DateTime(2026, 12, 20)],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: NoteFormPage(existing: existing, clock: fixedClockAfterNine),
          ),
        );
        await tester.pumpAndSettle();

        final clearBtn = find.byKey(const Key('planned_date_clear_button'));
        await _scrollTo(tester, clearBtn);

        await tester.tap(clearBtn);
        await tester.pumpAndSettle();

        expect(find.text('Belum ada tanggal pengingat'), findsOneWidget);
        expect(
          find.byKey(const Key('reminder_adjustment_warning')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('reminder_disabled_no_planned_info')),
          findsOneWidget,
        );
      },
    );
  });
}
