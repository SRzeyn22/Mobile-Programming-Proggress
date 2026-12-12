import 'package:flutter_application_1/UAS/model/country.dart';
import 'package:flutter_application_1/UAS/model/travel_note.dart';
import 'package:flutter_application_1/UAS/viewmodel/location_service.dart';
import 'package:flutter_application_1/UAS/viewmodel/travel_service.dart';
import 'package:flutter_application_1/UAS/viewmodel/travel_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

TravelNote _note({
  int id = 101,
  String code = 'JP',
  TravelStatus status = TravelStatus.wantToVisit,
}) {
  return TravelNote(
    id: id,
    title: 'Judul',
    destination: 'Negara',
    countryCode: code,
    description: 'Catatan',
    status: status,
    userId: 1,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LocationInfo (penanganan null GPS)', () {
    test('daftar placemark kosong -> semua alamat "Tidak tersedia"', () {
      final info = LocationInfo.fromPosition(latitude: -7.25, longitude: 112.75);
      expect(info.hasAddress, isFalse);
      expect(info.street, kUnavailable);
      expect(info.city, kUnavailable);
      expect(info.fullAddress, kUnavailable);
      expect(info.countryCode, '');
    });

    test('placemark dengan semua field null tidak menyebabkan error', () {
      final info = LocationInfo.fromPosition(
        latitude: 0,
        longitude: 0,
        placemarks: [Placemark()],
      );
      expect(info.hasAddress, isFalse);
      expect(info.country, kUnavailable);
    });

    test('placemark sebagian terisi', () {
      final info = LocationInfo.fromPosition(
        latitude: -7.25,
        longitude: 112.75,
        placemarks: [
          Placemark(
            street: '  Jl. Contoh 1  ',
            subLocality: '',
            subAdministrativeArea: 'Surabaya',
            country: 'Indonesia',
            isoCountryCode: 'id',
          ),
        ],
      );
      expect(info.hasAddress, isTrue);
      expect(info.street, 'Jl. Contoh 1');
      expect(info.subLocality, kUnavailable);
      expect(info.city, 'Surabaya');
      expect(info.countryCode, 'ID');
      expect(info.fullAddress, 'Jl. Contoh 1, Surabaya, Indonesia');
    });
  });

  group('TravelNote', () {
    test('fromJson aman terhadap null dan memakai body sebagai deskripsi', () {
      final note = TravelNote.fromJson({'id': 3, 'title': null, 'body': 'Isi'});
      expect(note.id, 3);
      expect(note.title, 'Tanpa judul');
      expect(note.description, 'Isi');
      expect(note.countryCode, '');
      expect(note.status, TravelStatus.wantToVisit);
      expect(note.userId, 1);
    });

    test('toJson -> fromJson mempertahankan semua field', () {
      final original = _note(status: TravelStatus.visited).copyWith(
        photos: ['AAEC', 'AAED'],
      );
      final copy = TravelNote.fromJson(original.toJson());
      expect(copy.status, TravelStatus.visited);
      expect(copy.countryCode, 'JP');
      expect(copy.photos, ['AAEC', 'AAED']);
      expect(copy.photoBytesList.length, 2);
    });

    test('foto Base64 rusak dilewati tanpa error', () {
      final note = _note().copyWith(photos: ['###bukan-base64###', 'AAEC']);
      expect(note.photoBytesList.length, 1);
    });

    test('data lama dengan satu foto (photoBase64) tetap terbaca', () {
      final note = TravelNote.fromJson({'id': 2, 'photoBase64': 'AAEC'});
      expect(note.photos, ['AAEC']);
    });

    test('existsOnDemoServer hanya untuk id 1..100', () {
      expect(_note(id: 1).existsOnDemoServer, isTrue);
      expect(_note(id: 100).existsOnDemoServer, isTrue);
      expect(_note(id: 101).existsOnDemoServer, isFalse);
    });

    test('toServerJson tidak mengirim foto dan bisa tanpa id', () {
      final json = _note().copyWith(photos: ['AAEC']).toServerJson(
            includeId: false,
          );
      expect(json.containsKey('id'), isFalse);
      expect(json.containsKey('photos'), isFalse);
      expect(json.containsKey('photoBase64'), isFalse);
      expect(json['body'], 'Catatan');
      expect(json['countryCode'], 'JP');
    });
  });

  group('TravelNote tanggal perjalanan & pengingat', () {
    test('1. membuat TravelNote dengan tanggal rencana (plannedVisitDate)', () {
      final note = TravelNote(
        id: 101,
        title: 'Liburan Tokyo',
        destination: 'Japan',
        countryCode: 'JP',
        description: 'Musim semi',
        status: TravelStatus.wantToVisit,
        userId: 1,
        plannedVisitDate: DateTime(2027, 4, 15, 14, 30),
      );

      expect(note.plannedVisitDate, DateTime(2027, 4, 15));
      expect(note.actualVisitDate, isNull);
      expect(note.reminderDates, isEmpty);
    });

    test('2. membuat TravelNote dengan tanggal aktual (actualVisitDate)', () {
      final note = TravelNote(
        id: 102,
        title: 'Trip Bali',
        destination: 'Indonesia',
        countryCode: 'ID',
        description: 'Selesai',
        status: TravelStatus.visited,
        userId: 1,
        actualVisitDate: DateTime(2026, 8, 20, 21, 45),
      );

      expect(note.actualVisitDate, DateTime(2026, 8, 20));
      expect(note.plannedVisitDate, isNull);
      expect(note.reminderDates, isEmpty);
    });

    test('3. menyimpan beberapa tanggal pengingat (reminderDates)', () {
      final note = TravelNote(
        id: 103,
        title: 'Trip Kyoto',
        destination: 'Japan',
        countryCode: 'JP',
        description: 'Siapkan paspor',
        status: TravelStatus.wantToVisit,
        userId: 1,
        reminderDates: [
          DateTime(2027, 4, 1),
          DateTime(2027, 4, 10),
          DateTime(2027, 4, 14),
        ],
      );

      expect(note.reminderDates, [
        DateTime(2027, 4, 1),
        DateTime(2027, 4, 10),
        DateTime(2027, 4, 14),
      ]);
    });

    test('4. serialisasi dan deserialisasi seluruh properti tanggal', () {
      final original = TravelNote(
        id: 104,
        title: 'Trip Seoul',
        destination: 'South Korea',
        countryCode: 'KR',
        description: 'Rencana perjalanan',
        status: TravelStatus.wantToVisit,
        userId: 2,
        plannedVisitDate: DateTime(2027, 5, 9),
        actualVisitDate: DateTime(2027, 5, 12),
        reminderDates: [DateTime(2027, 5, 1), DateTime(2027, 5, 8)],
      );

      final json = original.toJson();
      expect(json['plannedVisitDate'], '2027-05-09');
      expect(json['actualVisitDate'], '2027-05-12');
      expect(json['reminderDates'], ['2027-05-01', '2027-05-08']);

      final restored = TravelNote.fromJson(json);
      expect(restored.plannedVisitDate, DateTime(2027, 5, 9));
      expect(restored.actualVisitDate, DateTime(2027, 5, 12));
      expect(restored.reminderDates, [
        DateTime(2027, 5, 1),
        DateTime(2027, 5, 8),
      ]);
    });

    test('5. memastikan tanggal tidak bergeser akibat jam atau zona waktu', () {
      final note = TravelNote(
        id: 105,
        title: 'Uji Zona Waktu',
        destination: 'Japan',
        countryCode: 'JP',
        description: '',
        status: TravelStatus.wantToVisit,
        userId: 1,
        plannedVisitDate: DateTime.utc(2027, 1, 1, 23, 59, 59),
        actualVisitDate: DateTime.utc(2026, 12, 31, 0, 0, 1),
        reminderDates: [
          DateTime.utc(2026, 12, 30, 23, 30),
          DateTime(2026, 12, 31, 0, 5),
        ],
      );

      final json = note.toJson();
      expect(json['plannedVisitDate'], '2027-01-01');
      expect(json['actualVisitDate'], '2026-12-31');
      expect(json['reminderDates'], ['2026-12-30', '2026-12-31']);

      final fromIsoZ = TravelNote.fromJson({
        ...json,
        'plannedVisitDate': '2027-01-01T23:59:59.000Z',
        'actualVisitDate': '2026-12-31T00:00:00.000Z',
        'reminderDates': ['2026-12-30T23:30:00.000Z', '2026-12-31'],
      });
      expect(fromIsoZ.plannedVisitDate, DateTime(2027, 1, 1));
      expect(fromIsoZ.actualVisitDate, DateTime(2026, 12, 31));
      expect(fromIsoZ.reminderDates, [
        DateTime(2026, 12, 30),
        DateTime(2026, 12, 31),
      ]);
    });

    test('6. membaca JSON TravelNote versi lama tanpa properti tanggal', () {
      final legacyJson = {
        'id': 7,
        'title': 'Catatan Lama',
        'destination': 'France',
        'countryCode': 'FR',
        'description': 'Dibuat sebelum fitur tanggal',
        'status': 'wantToVisit',
        'photos': ['AAEC'],
        'userId': 3,
      };

      final note = TravelNote.fromJson(legacyJson);
      expect(note.id, 7);
      expect(note.title, 'Catatan Lama');
      expect(note.destination, 'France');
      expect(note.countryCode, 'FR');
      expect(note.photos, ['AAEC']);
      expect(note.userId, 3);
      expect(note.plannedVisitDate, isNull);
      expect(note.actualVisitDate, isNull);
      expect(note.reminderDates, isEmpty);

      // Nilai tanggal tidak valid di JSON tidak menyebabkan error.
      final invalidDates = TravelNote.fromJson({
        ...legacyJson,
        'plannedVisitDate': '2026-02-30',
        'actualVisitDate': 'bukan-tanggal',
        'reminderDates': ['2026-13-01', '2027-03-05', null, ''],
      });
      expect(invalidDates.plannedVisitDate, isNull);
      expect(invalidDates.actualVisitDate, isNull);
      expect(invalidDates.reminderDates, [DateTime(2027, 3, 5)]);
    });

    test('7. mengosongkan plannedVisitDate melalui copyWith()', () {
      final note = _note().copyWith(
        plannedVisitDate: DateTime(2027, 6, 10),
        actualVisitDate: DateTime(2027, 6, 15),
      );

      // Tidak mengirim plannedVisitDate mempertahankan nilai lama.
      final unchanged = note.copyWith(title: 'Judul Baru');
      expect(unchanged.plannedVisitDate, DateTime(2027, 6, 10));
      expect(unchanged.actualVisitDate, DateTime(2027, 6, 15));

      // Mengirim null secara eksplisit mengosongkan plannedVisitDate.
      final cleared = unchanged.copyWith(plannedVisitDate: null);
      expect(cleared.plannedVisitDate, isNull);
      expect(cleared.actualVisitDate, DateTime(2027, 6, 15));
      expect(cleared.toJson().containsKey('plannedVisitDate'), isFalse);
    });

    test('8. mengosongkan actualVisitDate melalui copyWith()', () {
      final note = _note(status: TravelStatus.visited).copyWith(
        plannedVisitDate: DateTime(2027, 6, 10),
        actualVisitDate: DateTime(2027, 6, 15),
      );

      // Tidak mengirim actualVisitDate mempertahankan nilai lama.
      final unchanged = note.copyWith(description: 'Diperbarui');
      expect(unchanged.actualVisitDate, DateTime(2027, 6, 15));

      // Mengirim null secara eksplisit mengosongkan actualVisitDate.
      final cleared = unchanged.copyWith(actualVisitDate: null);
      expect(cleared.actualVisitDate, isNull);
      expect(cleared.plannedVisitDate, DateTime(2027, 6, 10));
      expect(cleared.toJson().containsKey('actualVisitDate'), isFalse);
    });

    test('9. mengosongkan daftar reminderDates melalui copyWith()', () {
      final note = _note().copyWith(
        reminderDates: [DateTime(2027, 7, 1), DateTime(2027, 7, 5)],
      );
      expect(note.reminderDates.length, 2);

      final cleared = note.copyWith(reminderDates: const []);
      expect(cleared.reminderDates, isEmpty);
      expect(cleared.toJson()['reminderDates'], isEmpty);
    });

    test('10. memastikan tanggal pengingat tidak duplikat dan terurut kronologis',
        () {
      final note = TravelNote(
        id: 110,
        title: 'Uji Urutan & Duplikat',
        destination: 'Japan',
        countryCode: 'JP',
        description: '',
        status: TravelStatus.wantToVisit,
        userId: 1,
        reminderDates: [
          DateTime(2027, 9, 20, 18, 0),
          DateTime(2027, 9, 5, 9, 0),
          DateTime(2027, 9, 20, 7, 30), // duplikat beda jam
          DateTime(2027, 8, 31, 23, 59),
          DateTime.utc(2027, 9, 5, 22, 0), // duplikat beda zona waktu
        ],
      );

      expect(note.reminderDates, [
        DateTime(2027, 8, 31),
        DateTime(2027, 9, 5),
        DateTime(2027, 9, 20),
      ]);

      final fromUnsortedJson = TravelNote.fromJson({
        ...note.toJson(),
        'reminderDates': [
          '2027-09-20',
          '2027-09-05',
          '2027-09-20',
          '2027-08-31',
        ],
      });
      expect(fromUnsortedJson.reminderDates, [
        DateTime(2027, 8, 31),
        DateTime(2027, 9, 5),
        DateTime(2027, 9, 20),
      ]);
    });
  });

  group('TravelStats', () {
    test('dihitung per negara dari data Travel List', () {
      final stats = TravelStats.fromNotes([
        _note(id: 1, code: 'JP'),
        _note(id: 2, code: 'JP'), // negara sama dihitung sekali
        _note(id: 3, code: 'FR', status: TravelStatus.visited),
        _note(id: 4, code: 'ID', status: TravelStatus.visited),
        _note(id: 5, code: 'ID'), // sudah dikunjungi -> tidak lagi "ingin"
      ]);
      expect(stats.totalNotes, 5);
      expect(stats.wantCountries, 1);
      expect(stats.visitedCountries, 2);
    });

    test('daftar kosong menghasilkan nol', () {
      final stats = TravelStats.fromNotes(const []);
      expect(stats.totalNotes, 0);
      expect(stats.totalCountries, 0);
    });
  });

  group('TravelViewModel (HTTP + penyimpanan lokal)', () {
    late List<String> calls;
    late TravelViewModel vm;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      calls = [];
      final client = MockClient((request) async {
        calls.add('${request.method} ${request.url.path}');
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
      vm = TravelViewModel(service: TravelService(client: client));
    });

    test('pertama kali dibuka berisi contoh Holiday', () async {
      await vm.init();
      expect(vm.notes.length, 1);
      expect(vm.notes.first.title, 'Holiday');
      expect(vm.notes.first.destination, 'Japan');
      expect(vm.notes.first.countryCode, 'JP');
      expect(vm.notes.first.status, TravelStatus.wantToVisit);
      expect(vm.stats.wantCountries, 1);
    });

    test('create mengirim POST dan statistik ikut berubah', () async {
      await vm.init();
      final result = await vm.create(
        _note(id: 0, code: 'FR', status: TravelStatus.visited),
      );
      expect(result.ok, isTrue);
      expect(calls, contains('POST /posts'));
      expect(vm.notes.length, 2);
      expect(vm.notes.first.id, greaterThan(TravelNote.maxServerId));
      expect(vm.stats.visitedCountries, 1);
    });

    test('update mengirim PUT dan delete mengirim DELETE', () async {
      await vm.init();
      final holiday = vm.notes.first; // id 1 ada di server demo
      final updated = await vm.update(
        holiday.copyWith(status: TravelStatus.visited),
      );
      expect(updated.ok, isTrue);
      expect(calls, contains('PUT /posts/1'));
      expect(vm.stats.visitedCountries, 1);
      expect(vm.stats.wantCountries, 0);

      final deleted = await vm.delete(vm.notes.first);
      expect(deleted.ok, isTrue);
      expect(calls, contains('DELETE /posts/1'));
      expect(vm.notes, isEmpty);
    });

    test('refresh mengirim GET', () async {
      await vm.init();
      final result = await vm.refresh();
      expect(result.ok, isTrue);
      expect(calls, contains('GET /posts/1'));
    });

    test('data tetap ada setelah dibuka kembali (penyimpanan lokal)', () async {
      await vm.init();
      await vm.create(_note(id: 0, code: 'FR'));

      final reopened = TravelViewModel();
      await reopened.init();
      expect(reopened.notes.length, 2);
    });
  });

  group('Country', () {
    test('fromJson aman terhadap field kosong', () {
      final country = Country.fromJson({'name': 'Indonesia'});
      expect(country.name, 'Indonesia');
      expect(country.capital, 'Tidak tersedia');
      expect(country.population, 0);
      expect(country.languages, isEmpty);
      expect(country.hasCoordinates, isFalse);
    });

    test('latlng dibaca bila tersedia', () {
      final country = Country.fromJson({
        'name': 'Japan',
        'latlng': [36, 138],
      });
      expect(country.latitude, 36.0);
      expect(country.longitude, 138.0);
      expect(country.hasCoordinates, isTrue);
    });
  });
}
