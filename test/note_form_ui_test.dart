import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/UAS/main.dart';
import 'package:flutter_application_1/UAS/model/travel_note.dart';
import 'package:flutter_application_1/UAS/view/note_form.dart';
import 'package:flutter_application_1/UAS/viewmodel/location_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// 1x1 PNG valid untuk pengujian Album Foto.
final Uint8List _samplePng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

Future<void> _scrollDetailTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    220,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

void main() {
  DateTime fixedClock() => DateTime(2026, 12, 10, 8, 30);

  group('NoteFormPage UI/UX Tahap 4', () {
    testWidgets(
      'mode tambah: deteksi GPS dengan mini map preview, perpindahan tab mempertahankan state, tambah/hapus foto hingga batas 8 foto, dan simpan',
      (tester) async {
        TravelNote? submitted;
        var batchToReturn = <Uint8List>[];

        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  key: const Key('launch_add_form'),
                  onPressed: () async {
                    submitted = await Navigator.push<TravelNote>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => NoteFormPage(
                          clock: fixedClock,
                          locationDetector: () async => const LocationInfo(
                            latitude: -7.953294,
                            longitude: 112.607298,
                            street: 'Jl. MT. Haryono',
                            subLocality: 'Dinoyo',
                            city: 'Kota Malang',
                            province: 'Jawa Timur',
                            country: 'Indonesia',
                            countryCode: 'ID',
                            postalCode: '65149',
                            fullAddress:
                                'Dinoyo, Kota Malang, Jawa Timur 65149',
                            hasAddress: true,
                          ),
                          photoPicker: (_) async => batchToReturn,
                        ),
                      ),
                    );
                  },
                  child: const Text('Tambah'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const Key('launch_add_form')));
        await tester.pumpAndSettle();

        // Header mode tambah & tombol Simpan
        expect(find.text('Tambah Catatan'), findsOneWidget);
        expect(find.text('Simpan'), findsOneWidget);

        // Isi judul & beralih ke mode GPS
        await tester.enterText(
          find.byKey(const Key('note_title_field')),
          'Holiday in Malang',
        );
        await tester.tap(find.byKey(const Key('location_method_gps')));
        await tester.pumpAndSettle();

        // Deteksi GPS -> tampil info lokasi + mini map + tombol Deteksi Ulang Lokasi
        await tester.tap(find.byKey(const Key('gps_detect_button')));
        await tester.pumpAndSettle();

        expect(find.text('Indonesia'), findsOneWidget);
        expect(find.text('Jawa Timur • Kota Malang'), findsOneWidget);
        expect(
          find.text('Dinoyo, Kota Malang, Jawa Timur 65149'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('gps_mini_map_preview')), findsOneWidget);
        expect(find.text('Deteksi Ulang Lokasi'), findsOneWidget);

        // Isi catatan opsional
        final descField = find.byKey(const Key('note_description_field'));
        await _scrollDetailTo(tester, descField);
        await tester.enterText(descField, 'Kuliner dan wisata kota.');
        await tester.pumpAndSettle();

        // Pindah ke tab Album Foto -> pastikan tidak ada klaim drag-reorder
        await tester.tap(find.byKey(const Key('note_tab_album')));
        await tester.pumpAndSettle();

        expect(find.text('Unggah Foto Perjalanan'), findsOneWidget);
        expect(find.text('Maksimal 8 foto • Format JPG, PNG'), findsOneWidget);
        expect(find.text('Foto Terunggah (0 dari 8)'), findsOneWidget);
        expect(find.textContaining('Seret untuk'), findsNothing);

        // Tambah 2 foto lewat tombol Pilih dari Galeri
        batchToReturn = [_samplePng, _samplePng];
        await tester.tap(find.byKey(const Key('album_gallery_button')));
        await tester.pumpAndSettle();

        expect(find.text('Foto Terunggah (2 dari 8)'), findsOneWidget);
        expect(find.byKey(const Key('note_tab_album_count')), findsOneWidget);

        // Hapus 1 foto lewat tombol silang -> tersisa 1 foto
        await tester.tap(find.byKey(const Key('album_delete_photo_0')));
        await tester.pumpAndSettle();
        expect(find.text('Foto Terunggah (1 dari 8)'), findsOneWidget);

        // Tambah 10 foto lewat slot '+' -> dibatasi maksimal tepat 8 foto
        batchToReturn = List<Uint8List>.filled(10, _samplePng);
        await tester.tap(find.byKey(const Key('album_add_slot_0')));
        await tester.pumpAndSettle();

        expect(find.text('Foto Terunggah (8 dari 8)'), findsOneWidget);
        expect(find.byKey(const Key('album_add_slot_0')), findsNothing);
        final galleryBtn = tester.widget<FilledButton>(
          find.byKey(const Key('album_gallery_button')),
        );
        expect(galleryBtn.onPressed, isNull);

        // Kembali ke tab Detail Perjalanan -> semua isian tetap terjaga
        await tester.tap(find.byKey(const Key('note_tab_detail')));
        await tester.pumpAndSettle();

        expect(find.text('Holiday in Malang'), findsOneWidget);
        expect(find.text('Indonesia'), findsOneWidget);

        // Simpan -> mengembalikan TravelNote lengkap
        await tester.tap(find.byKey(const Key('note_submit_button')));
        await tester.pumpAndSettle();

        expect(submitted, isNotNull);
        expect(submitted!.id, 0);
        expect(submitted!.title, 'Holiday in Malang');
        expect(submitted!.destination, 'Indonesia');
        expect(submitted!.countryCode, 'ID');
        expect(submitted!.description, 'Kuliner dan wisata kota.');
        expect(submitted!.location?.method, LocationMethod.detect);
        expect(submitted!.photos.length, 8);
      },
    );

    testWidgets(
      'mode edit: perpindahan status, input tanggal aktual tetap utuh lintas tab, dan pemilihan banyak tanggal pengingat',
      (tester) async {
        final existing = TravelNote(
          id: 55,
          title: 'Trip Jepang',
          destination: 'Japan',
          countryCode: 'JP',
          description: 'Catatan awal',
          status: TravelStatus.wantToVisit,
          userId: 3,
          plannedVisitDate: DateTime(2026, 12, 28),
          reminderDates: [DateTime(2026, 12, 15)],
        );

        TravelNote? submitted;

        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  key: const Key('launch_edit_form'),
                  onPressed: () async {
                    submitted = await Navigator.push<TravelNote>(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            NoteFormPage(existing: existing, clock: fixedClock),
                      ),
                    );
                  },
                  child: const Text('Edit'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const Key('launch_edit_form')));
        await tester.pumpAndSettle();

        expect(find.text('Ubah Catatan'), findsOneWidget);
        expect(find.text('Perbarui'), findsOneWidget);
        // Mode manual tampil dengan negara Japan
        expect(find.byKey(const Key('manual_country_field')), findsOneWidget);
        expect(find.text('Japan'), findsOneWidget);

        // Buka kalender multi-tanggal dan tambah 2 tanggal lagi -> total 3 tanggal
        final calendarBtn = find.byKey(
          const Key('open_reminder_calendar_button'),
        );
        await _scrollDetailTo(tester, calendarBtn);
        await tester.tap(calendarBtn);
        await tester.pumpAndSettle();

        for (final day in ['18', '22']) {
          final cell = find.descendant(
            of: find.byKey(const Key('reminder_table_calendar')),
            matching: find.text(day),
          );
          await tester.ensureVisible(cell.first);
          await tester.tap(cell.first);
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byKey(const Key('calendar_save_button')));
        await tester.pumpAndSettle();

        expect(find.text('3 aktif'), findsOneWidget);
        expect(find.text('15 Des 2026'), findsOneWidget);
        expect(find.text('18 Des 2026'), findsOneWidget);
        expect(find.text('22 Des 2026'), findsOneWidget);

        // Ubah status ke Sudah Dikunjungi -> input tanggal aktual muncul
        final visitedCard = find.byKey(const Key('status_visited_card'));
        await tester.scrollUntilVisible(
          visitedCard,
          -240,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(visitedCard);
        await tester.pumpAndSettle();

        final actualField = find.byKey(const Key('actual_date_field'));
        await _scrollDetailTo(tester, actualField);
        await tester.tap(actualField);
        await tester.pumpAndSettle();
        await tester.tap(find.text('8'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pilih'));
        await tester.pumpAndSettle();
        expect(find.text('8 Desember 2026'), findsOneWidget);

        // Pindah ke Album Foto lalu kembali ke Detail Perjalanan -> tanggal aktual tetap ada
        await tester.tap(find.byKey(const Key('note_tab_album')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('note_tab_detail')));
        await tester.pumpAndSettle();
        expect(find.text('8 Desember 2026'), findsOneWidget);

        // Kembali ke Ingin Dikunjungi dan Perbarui
        final wantCard = find.byKey(const Key('status_want_card'));
        await tester.scrollUntilVisible(
          wantCard,
          -240,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(wantCard);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('note_submit_button')));
        await tester.pumpAndSettle();

        expect(submitted, isNotNull);
        expect(submitted!.id, 55);
        expect(submitted!.status, TravelStatus.wantToVisit);
        expect(submitted!.actualVisitDate, DateTime(2026, 12, 8));
        expect(submitted!.reminderDates, [
          DateTime(2026, 12, 15),
          DateTime(2026, 12, 18),
          DateTime(2026, 12, 22),
        ]);
      },
    );

    for (final config in <({String name, Size size, double textScale})>[
      (name: '320x640 skala 1.0', size: const Size(320, 640), textScale: 1.0),
      (name: '320x640 skala 1.5', size: const Size(320, 640), textScale: 1.5),
      (name: 'normal 412x915', size: const Size(412, 915), textScale: 1.0),
    ]) {
      testWidgets(
        'bebas RenderFlex overflow pada viewport ${config.name} (Detail Perjalanan & Album Foto)',
        (tester) async {
          tester.view.physicalSize = config.size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          final note = TravelNote(
            id: 77,
            title: 'Liburan Panjang ke Kota Malang dan Sekitarnya',
            destination: 'Indonesia',
            countryCode: 'ID',
            description: 'Mengunjungi pantai, gunung, dan kuliner khas lokal.',
            status: TravelStatus.wantToVisit,
            userId: 1,
            photos: [base64Encode(_samplePng), base64Encode(_samplePng)],
            location: const NoteLocation(
              method: LocationMethod.detect,
              country: 'Indonesia',
              countryCode: 'ID',
              province: 'Jawa Timur',
              city: 'Kota Malang',
              address: 'Dinoyo, Kota Malang, Jawa Timur 65149',
              latitude: -7.953294,
              longitude: 112.607298,
            ),
            plannedVisitDate: DateTime(2026, 12, 31),
            reminderDates: [
              DateTime(2026, 12, 14),
              DateTime(2026, 12, 21),
              DateTime(2026, 12, 28),
            ],
          );

          await tester.pumpWidget(
            MaterialApp(
              theme: buildCoastalTheme(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(config.textScale)),
                child: child!,
              ),
              home: NoteFormPage(existing: note, clock: fixedClock),
            ),
          );
          await tester.pumpAndSettle();

          // Gulir seluruh Tab Detail Perjalanan
          await tester.drag(
            find.byType(Scrollable).first,
            const Offset(0, -450),
          );
          await tester.pumpAndSettle();
          await tester.drag(
            find.byType(Scrollable).first,
            const Offset(0, -450),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // Beralih ke Tab Album Foto dan gulir ListView-nya
          await tester.tap(find.byKey(const Key('note_tab_album')));
          await tester.pumpAndSettle();
          await tester.drag(find.byType(ListView).last, const Offset(0, -250));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    }
  });
}
