import 'dart:async';
import 'dart:convert';

import 'package:flutter_application_1/UAS/model/app_user.dart';
import 'package:flutter_application_1/UAS/model/travel_note.dart';
import 'package:flutter_application_1/UAS/viewmodel/auth_service.dart';
import 'package:flutter_application_1/UAS/viewmodel/favorite_service.dart';
import 'package:flutter_application_1/UAS/viewmodel/travel_service.dart';
import 'package:flutter_application_1/UAS/viewmodel/travel_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

TravelService _mockTravelService({Duration delay = Duration.zero}) {
  final client = MockClient((request) async {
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

TravelNote _draftNote({
  required String title,
  required String destination,
  required String countryCode,
  int userId = 1,
}) {
  return TravelNote(
    id: 0,
    title: title,
    destination: destination,
    countryCode: countryCode,
    description: 'Catatan $title',
    status: TravelStatus.wantToVisit,
    userId: userId,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AppUser', () {
    test('toJson dan fromJson menjaga seluruh field dengan konsisten', () {
      final createdAt = DateTime.utc(2026, 12, 1, 8, 30);
      final user = AppUser(
        id: 7,
        name: 'Salman Ramadhan',
        email: 'salman@example.com',
        passwordHash: 'abcdef123456',
        passwordSalt: 'salt999',
        createdAt: createdAt,
      );

      final restored = AppUser.fromJson(user.toJson());
      expect(restored.id, 7);
      expect(restored.name, 'Salman Ramadhan');
      expect(restored.email, 'salman@example.com');
      expect(restored.passwordHash, 'abcdef123456');
      expect(restored.passwordSalt, 'salt999');
      expect(restored.createdAt, createdAt);
      expect(restored.isValid, isTrue);
      expect(restored.initials, 'SR');
    });

    test('toString tidak membocorkan passwordHash maupun passwordSalt', () {
      final user = AppUser(
        id: 1,
        name: 'Ayu',
        email: 'ayu@example.com',
        passwordHash: 'secret_hash_value',
        passwordSalt: 'secret_salt_value',
        createdAt: DateTime.utc(2026, 12, 1),
      );

      final text = user.toString();
      expect(text.contains('secret_hash_value'), isFalse);
      expect(text.contains('secret_salt_value'), isFalse);
    });
  });

  group('Validasi AuthService', () {
    test('validateName menolak kosong dan nama terlalu pendek', () {
      expect(AuthService.validateName(''), isNotNull);
      expect(AuthService.validateName('   '), isNotNull);
      expect(AuthService.validateName('A'), isNotNull);
      expect(AuthService.validateName('Al'), isNull);
    });

    test('validateEmail menolak format tidak valid dan menerima email valid', () {
      expect(AuthService.validateEmail(''), isNotNull);
      expect(AuthService.validateEmail('bukan-email'), isNotNull);
      expect(AuthService.validateEmail('user@localhost'), isNotNull);
      expect(AuthService.validateEmail('user @example.com'), isNotNull);
      expect(AuthService.validateEmail('  User.Name+1@Example.COM '), isNull);
    });

    test('validatePassword menolak kosong dan kurang dari 6 karakter', () {
      expect(AuthService.validatePassword(''), isNotNull);
      expect(AuthService.validatePassword('     '), isNotNull);
      expect(AuthService.validatePassword('12345'), isNotNull);
      expect(AuthService.validatePassword('123456'), isNull);
    });
  });

  group('Registrasi & keamanan kata sandi', () {
    test('registrasi menghasilkan ID int unik yang kompatibel dengan TravelNote',
        () async {
      final auth = AuthService();

      final r1 = await auth.register(
        name: 'Budi Santoso',
        email: '  Budi@Example.COM ',
        password: 'password123',
      );
      expect(r1.ok, isTrue);
      expect(r1.user, isNotNull);
      expect(r1.user!.id, 1);
      expect(r1.user!.email, 'budi@example.com');
      expect(auth.isLoggedIn, isTrue);
      expect(auth.currentUserId, 1);

      // Verifikasi langsung kompatibel dengan TravelNote.userId (int).
      final note = TravelNote(
        id: 101,
        title: 'Trip Kyoto',
        destination: 'Japan',
        countryCode: 'JP',
        description: 'Musim gugur',
        status: TravelStatus.wantToVisit,
        userId: r1.user!.id,
      );
      expect(note.userId, 1);

      await auth.logout();

      final r2 = await auth.register(
        name: 'Citra Lestari',
        email: 'citra@example.com',
        password: 'password123',
      );
      expect(r2.ok, isTrue);
      expect(r2.user!.id, 2);
      expect(r2.user!.id, isNot(equals(r1.user!.id)));
    });

    test('registrasi menolak email duplikat tanpa membedakan huruf besar/kecil',
        () async {
      final auth = AuthService();
      final first = await auth.register(
        name: 'Budi',
        email: 'budi@example.com',
        password: 'secret123',
      );
      expect(first.ok, isTrue);

      final duplicate = await auth.register(
        name: 'Budi Lain',
        email: '  BUDI@EXAMPLE.COM ',
        password: 'anotherPassword',
      );
      expect(duplicate.ok, isFalse);
      expect(auth.users.length, 1);
    });

    test('kata sandi tidak disimpan plaintext dan memakai salt berbeda per akun',
        () async {
      final auth = AuthService();
      const plainPassword = 'MySuperSecretPassword!99';

      final r1 = await auth.register(
        name: 'Akun Satu',
        email: 'satu@example.com',
        password: plainPassword,
      );
      await auth.logout();
      final r2 = await auth.register(
        name: 'Akun Dua',
        email: 'dua@example.com',
        password: plainPassword,
      );

      expect(r1.ok, isTrue);
      expect(r2.ok, isTrue);
      expect(r1.user!.passwordSalt, isNotEmpty);
      expect(r2.user!.passwordSalt, isNotEmpty);
      expect(r1.user!.passwordSalt, isNot(equals(r2.user!.passwordSalt)));
      expect(r1.user!.passwordHash, isNot(equals(r2.user!.passwordHash)));
      expect(r1.user!.passwordHash, isNot(equals(plainPassword)));

      final prefs = await SharedPreferences.getInstance();
      final rawStored = prefs.getString(AuthService.usersStorageKey) ?? '';
      expect(rawStored, isNotEmpty);
      expect(rawStored.contains(plainPassword), isFalse);
    });
  });

  group('Login, logout, dan persistensi session', () {
    test('login berhasil dengan kredensial benar dan gagal bila salah', () async {
      final auth = AuthService();
      await auth.register(
        name: 'Dina',
        email: 'dina@example.com',
        password: 'rahasia99',
      );
      await auth.logout();
      expect(auth.isLoggedIn, isFalse);

      final wrongPass = await auth.login(
        email: 'dina@example.com',
        password: 'salahpassword',
      );
      expect(wrongPass.ok, isFalse);
      expect(auth.isLoggedIn, isFalse);

      final unknownEmail = await auth.login(
        email: 'tidakada@example.com',
        password: 'rahasia99',
      );
      expect(unknownEmail.ok, isFalse);
      expect(auth.isLoggedIn, isFalse);

      final success = await auth.login(
        email: '  DINA@Example.com ',
        password: 'rahasia99',
      );
      expect(success.ok, isTrue);
      expect(auth.isLoggedIn, isTrue);
      expect(auth.currentUser?.email, 'dina@example.com');
    });

    test('session tetap tersimpan saat aplikasi dibuka ulang dan bersih setelah logout',
        () async {
      final session1 = AuthService();
      final reg = await session1.register(
        name: 'Eko Pratama',
        email: 'eko@example.com',
        password: 'password77',
      );
      expect(reg.ok, isTrue);

      // Simulasi aplikasi ditutup lalu dibuka kembali (instance baru).
      final hookedUsers = <int>[];
      final session2 = AuthService(
        onAuthenticated: (userId) async => hookedUsers.add(userId),
      );
      await session2.loadSession();
      expect(session2.isLoaded, isTrue);
      expect(session2.isLoggedIn, isTrue);
      expect(session2.currentUser?.id, reg.user!.id);
      expect(session2.currentUser?.email, 'eko@example.com');
      expect(hookedUsers, [reg.user!.id]);

      // Logout menghapus session, tetapi akun tetap terdaftar untuk login ulang.
      var logoutHookCalled = 0;
      session2.configureSessionHooks(
        onLoggedOut: () async => logoutHookCalled++,
      );
      await session2.logout();
      expect(session2.isLoggedIn, isFalse);
      expect(session2.currentUser, isNull);
      expect(logoutHookCalled, 1);

      final session3 = AuthService();
      await session3.loadSession();
      expect(session3.isLoggedIn, isFalse);
      expect(session3.currentUser, isNull);

      final relogin = await session3.login(
        email: 'eko@example.com',
        password: 'password77',
      );
      expect(relogin.ok, isTrue);
      expect(session3.currentUser?.id, reg.user!.id);
    });

    test('data SharedPreferences rusak tidak menyebabkan crash saat loadSession',
        () async {
      SharedPreferences.setMockInitialValues({
        AuthService.usersStorageKey: '{{{bukan-json-valid',
        AuthService.sessionStorageKey: 99,
      });

      final auth = AuthService();
      await auth.loadSession();
      expect(auth.isLoaded, isTrue);
      expect(auth.isLoggedIn, isFalse);
      expect(auth.users, isEmpty);
    });

    test('sessionId yang tidak cocok dengan akun terdaftar otomatis dibersihkan',
        () async {
      SharedPreferences.setMockInitialValues({
        AuthService.usersStorageKey: jsonEncode([]),
        AuthService.sessionStorageKey: 42,
      });

      final auth = AuthService();
      await auth.loadSession();
      expect(auth.isLoggedIn, isFalse);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(AuthService.sessionStorageKey), isNull);
    });
  });

  group('Isolasi Favorites & My Travel List berdasarkan userId (Tahap 2)', () {
    test(
      'skenario wajib 10 langkah: Akun A (Jepang/Tokyo) dan Akun B (Prancis/Paris) terpisah total',
      () async {
        final favorites = FavoriteService();
        final travel = TravelViewModel(service: _mockTravelService());
        final auth = AuthService(
          onAuthenticated: (userId) async {
            await favorites.setUser(userId);
            await travel.setUser(userId);
          },
          onLoggedOut: () async {
            await favorites.clearSession();
            await travel.clearSession();
          },
        );

        // 1. Registrasi & login Akun A, pastikan awal kosong tanpa Holiday.
        final regA = await auth.register(
          name: 'Akun A',
          email: 'akuna@example.com',
          password: 'passwordA1',
        );
        expect(regA.ok, isTrue);
        final userA = regA.user!;
        expect(favorites.codes, isEmpty);
        expect(travel.notes, isEmpty);

        // 1. Akun A menambahkan negara Jepang ke Favorites.
        expect(await favorites.add('JP'), isTrue);
        expect(favorites.isFavorite('JP'), isTrue);
        expect(
          favorites.activeStorageKey,
          FavoriteService.storageKeyForUser(userA.id),
        );

        // 2. Akun A membuat catatan perjalanan Tokyo.
        final createTokyo = await travel.create(
          _draftNote(
            title: 'Tokyo',
            destination: 'Japan',
            countryCode: 'JP',
            userId: 999, // harus otomatis diikat ke userA.id
          ),
        );
        expect(createTokyo.ok, isTrue);
        expect(travel.notes.length, 1);
        expect(travel.notes.first.title, 'Tokyo');
        expect(travel.notes.first.userId, userA.id);
        expect(
          travel.activeStorageKey,
          TravelViewModel.storageKeyForUser(userA.id),
        );

        // 3. Logout Akun A.
        await auth.logout();

        // 4. Pastikan data Akun A tidak tersisa dalam memori, namun tetap ada di disk.
        expect(favorites.codes, isEmpty);
        expect(favorites.count, 0);
        expect(favorites.isFavorite('JP'), isFalse);
        expect(travel.notes, isEmpty);

        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getStringList(FavoriteService.storageKeyForUser(userA.id)),
          equals(['JP']),
        );
        expect(
          prefs.getString(TravelViewModel.storageKeyForUser(userA.id)),
          isNotNull,
        );

        // 5. Akun B registrasi & login.
        final regB = await auth.register(
          name: 'Akun B',
          email: 'akunb@example.com',
          password: 'passwordB2',
        );
        expect(regB.ok, isTrue);
        final userB = regB.user!;
        expect(userB.id, isNot(equals(userA.id)));

        // 6. Pastikan Favorites dan Travel List Akun B kosong (tanpa Holiday & tanpa data A).
        expect(favorites.codes, isEmpty);
        expect(favorites.isFavorite('JP'), isFalse);
        expect(travel.notes, isEmpty);

        // 7. Akun B menambahkan Prancis ke Favorites dan membuat catatan Paris.
        expect(await favorites.toggle('FR'), isTrue);
        expect(favorites.codes, equals({'FR'}));

        final createParis = await travel.create(
          _draftNote(
            title: 'Paris',
            destination: 'France',
            countryCode: 'FR',
          ),
        );
        expect(createParis.ok, isTrue);
        expect(travel.notes.length, 1);
        expect(travel.notes.first.title, 'Paris');
        expect(travel.notes.first.userId, userB.id);

        // 8. Logout Akun B -> memori bersih.
        await auth.logout();
        expect(favorites.codes, isEmpty);
        expect(travel.notes, isEmpty);

        // 9. Login kembali Akun A.
        final loginA = await auth.login(
          email: 'akuna@example.com',
          password: 'passwordA1',
        );
        expect(loginA.ok, isTrue);

        // 10. Pastikan Jepang dan Tokyo tetap ada, sedangkan Prancis dan Paris tidak muncul.
        expect(favorites.codes, equals({'JP'}));
        expect(favorites.isFavorite('JP'), isTrue);
        expect(favorites.isFavorite('FR'), isFalse);

        expect(travel.notes.length, 1);
        expect(travel.notes.first.title, 'Tokyo');
        expect(travel.notes.first.countryCode, 'JP');
        expect(travel.notes.first.userId, userA.id);
        expect(travel.notes.any((n) => n.title == 'Paris'), isFalse);
      },
    );

    test('operasi add, remove, toggle Favorites & edit mempertahankan userId pemilik',
        () async {
      final favorites = FavoriteService();
      final travel = TravelViewModel(service: _mockTravelService());

      await favorites.setUser(1);
      expect(await favorites.add('jp'), isTrue);
      expect(await favorites.add('JP'), isFalse); // sudah ada
      expect(await favorites.add('ID'), isTrue);
      expect(favorites.codes, equals({'ID', 'JP'}));
      expect(await favorites.remove('JP'), isTrue);
      expect(await favorites.remove('JP'), isFalse);
      expect(favorites.codes, equals({'ID'}));

      await travel.setUser(1);
      await travel.create(
        _draftNote(title: 'Trip Bali', destination: 'Indonesia', countryCode: 'ID'),
      );
      final created = travel.notes.first;
      expect(created.userId, 1);

      // Edit catatan mempertahankan userId pemilik (1).
      final updated = await travel.update(
        created.copyWith(title: 'Trip Bali Updated', status: TravelStatus.visited),
      );
      expect(updated.ok, isTrue);
      expect(travel.notes.first.title, 'Trip Bali Updated');
      expect(travel.notes.first.userId, 1);

      // Pindah ke user 2: operasi update/delete catatan milik user 1 ditolak.
      await travel.setUser(2);
      final crossEdit = await travel.update(created.copyWith(title: 'Hack'));
      expect(crossEdit.ok, isFalse);
      final crossDelete = await travel.delete(created);
      expect(crossDelete.ok, isFalse);
      expect(travel.notes, isEmpty);
    });

    test('mencegah race condition: logout saat create berjalan tidak membocorkan data ke akun lain',
        () async {
      final postCompleter = Completer<http.Response>();
      final client = MockClient((request) async {
        if (request.method == 'POST') return postCompleter.future;
        return http.Response('{}', 200);
      });
      final travel = TravelViewModel(service: TravelService(client: client));

      await travel.setUser(1);
      final pendingCreate = travel.create(
        _draftNote(title: 'Pending A', destination: 'Japan', countryCode: 'JP'),
      );

      // Sebelum POST selesai, user logout lalu akun B login.
      await travel.clearSession();
      await travel.setUser(2);

      // Sekarang POST milik akun A baru selesai.
      postCompleter.complete(http.Response('{"id":101}', 201));
      final result = await pendingCreate;

      expect(result.ok, isFalse);
      expect(travel.activeUserId, 2);
      expect(travel.notes, isEmpty);

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString(TravelViewModel.storageKeyForUser(2)),
        isNull,
      );
    });

    test('operasi saat sedang logout (session kosong) tidak menulis data ke penyimpanan',
        () async {
      final favorites = FavoriteService();
      final travel = TravelViewModel(service: _mockTravelService());

      await favorites.clearSession();
      await travel.clearSession();

      expect(await favorites.add('JP'), isFalse);
      expect(await favorites.toggle('JP'), isFalse);
      expect(favorites.codes, isEmpty);

      final res = await travel.create(
        _draftNote(title: 'Guest', destination: 'Japan', countryCode: 'JP'),
      );
      expect(res.ok, isFalse);
      expect(travel.notes, isEmpty);
    });
  });
}
