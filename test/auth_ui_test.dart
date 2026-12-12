import 'package:flutter/material.dart';
import 'package:flutter_application_1/UAS/main.dart';
import 'package:flutter_application_1/UAS/model/travel_note.dart';
import 'package:flutter_application_1/UAS/view/login_page.dart';
import 'package:flutter_application_1/UAS/view/profile_page.dart';
import 'package:flutter_application_1/UAS/view/register_page.dart';
import 'package:flutter_application_1/UAS/viewmodel/auth_service.dart';
import 'package:flutter_application_1/UAS/viewmodel/favorite_service.dart';
import 'package:flutter_application_1/UAS/viewmodel/travel_service.dart';
import 'package:flutter_application_1/UAS/viewmodel/travel_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

TravelService _mockTravelService() {
  final client = MockClient((request) async {
    switch (request.method) {
      case 'POST':
        return http.Response('{"id":101}', 201);
      default:
        return http.Response('{}', 200);
    }
  });
  return TravelService(client: client);
}

Widget _wrap(Widget child) =>
    MaterialApp(theme: buildCoastalTheme(), home: child);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('LoginPage', () {
    testWidgets('validasi input kosong & format email tidak valid', (
      tester,
    ) async {
      final auth = AuthService();
      await tester.pumpWidget(_wrap(LoginPage(authService: auth)));

      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pump();
      expect(find.text('Email wajib diisi.'), findsOneWidget);
      expect(find.text('Kata sandi wajib diisi.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('login_email_field')),
        'format-salah',
      );
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pump();
      expect(find.text('Format email tidak valid.'), findsOneWidget);
    });

    testWidgets('tombol show/hide password mengubah visibilitas teks', (
      tester,
    ) async {
      final auth = AuthService();
      await tester.pumpWidget(_wrap(LoginPage(authService: auth)));

      EditableText editable() => tester.widget<EditableText>(
        find.descendant(
          of: find.byKey(const Key('login_password_field')),
          matching: find.byType(EditableText),
        ),
      );

      expect(editable().obscureText, isTrue);
      await tester.tap(find.byKey(const Key('login_toggle_password')));
      await tester.pump();
      expect(editable().obscureText, isFalse);
    });

    testWidgets('menampilkan pesan error AuthService & berhasil login', (
      tester,
    ) async {
      final auth = AuthService();
      await auth.register(
        name: 'Salman Ramadhan',
        email: 'salman@example.com',
        password: 'password123',
      );
      await auth.logout();

      var loggedInCallback = 0;
      await tester.pumpWidget(
        _wrap(
          LoginPage(
            authService: auth,
            onLoginSuccess: () => loggedInCallback++,
          ),
        ),
      );

      // Login dengan password salah.
      await tester.enterText(
        find.byKey(const Key('login_email_field')),
        'salman@example.com',
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'salah999',
      );
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Email atau kata sandi salah.'), findsOneWidget);
      expect(loggedInCallback, 0);

      // Login dengan password benar.
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'password123',
      );
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(auth.isLoggedIn, isTrue);
      expect(loggedInCallback, 1);
    });

    testWidgets('tombol Daftar membuka RegisterPage', (tester) async {
      final auth = AuthService();
      await tester.pumpWidget(_wrap(LoginPage(authService: auth)));

      await tester.tap(find.byKey(const Key('login_to_register_button')));
      await tester.pumpAndSettle();

      expect(find.byType(RegisterPage), findsOneWidget);
      expect(find.text('Buat Akun Baru'), findsOneWidget);
    });
  });

  group('RegisterPage', () {
    testWidgets('validasi seluruh input termasuk konfirmasi kata sandi', (
      tester,
    ) async {
      final auth = AuthService();
      await tester.pumpWidget(_wrap(RegisterPage(authService: auth)));

      await tester.tap(find.byKey(const Key('register_submit_button')));
      await tester.pump();
      expect(find.text('Nama lengkap wajib diisi.'), findsOneWidget);
      expect(find.text('Email wajib diisi.'), findsOneWidget);
      expect(find.text('Kata sandi wajib diisi.'), findsOneWidget);
      expect(find.text('Konfirmasi kata sandi wajib diisi.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('register_name_field')),
        'Ayu Lestari',
      );
      await tester.enterText(
        find.byKey(const Key('register_email_field')),
        'ayu@example.com',
      );
      await tester.enterText(
        find.byKey(const Key('register_password_field')),
        'rahasia123',
      );
      await tester.enterText(
        find.byKey(const Key('register_confirm_field')),
        'berbeda123',
      );
      await tester.tap(find.byKey(const Key('register_submit_button')));
      await tester.pump();
      expect(find.text('Konfirmasi kata sandi tidak sesuai.'), findsOneWidget);
    });

    testWidgets('menolak email duplikat & berhasil daftar tanpa plaintext', (
      tester,
    ) async {
      final auth = AuthService();
      await auth.register(
        name: 'Akun Lama',
        email: 'lama@example.com',
        password: 'password123',
      );
      await auth.logout();

      var registeredCallback = 0;
      await tester.pumpWidget(
        _wrap(
          RegisterPage(
            authService: auth,
            onRegisterSuccess: () => registeredCallback++,
          ),
        ),
      );

      // Uji email duplikat.
      await tester.enterText(
        find.byKey(const Key('register_name_field')),
        'Pengguna Baru',
      );
      await tester.enterText(
        find.byKey(const Key('register_email_field')),
        'LAMA@example.com',
      );
      await tester.enterText(
        find.byKey(const Key('register_password_field')),
        'RahasiaAman!9',
      );
      await tester.enterText(
        find.byKey(const Key('register_confirm_field')),
        'RahasiaAman!9',
      );
      await tester.tap(find.byKey(const Key('register_submit_button')));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Email sudah terdaftar. Silakan masuk atau gunakan email lain.',
        ),
        findsOneWidget,
      );
      expect(registeredCallback, 0);

      // Uji email baru yang valid.
      await tester.enterText(
        find.byKey(const Key('register_email_field')),
        'baru@example.com',
      );
      await tester.tap(find.byKey(const Key('register_submit_button')));
      await tester.pumpAndSettle();

      expect(registeredCallback, 1);
      expect(auth.isLoggedIn, isTrue);
      expect(auth.currentUser?.email, 'baru@example.com');

      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(AuthService.usersStorageKey) ?? '';
      expect(raw.contains('RahasiaAman!9'), isFalse);
    });
  });

  group('ProfilePage', () {
    testWidgets(
      'menampilkan inisial, nama, email, jumlah favorit, statistik Travel List, dan dialog logout',
      (tester) async {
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

        final reg = await auth.register(
          name: 'Salman Ramadhan',
          email: 'salman@example.com',
          password: 'password123',
        );
        final userId = reg.user!.id;

        await favorites.add('JP');
        await favorites.add('ID');
        await travel.create(
          TravelNote(
            id: 0,
            title: 'Tokyo',
            destination: 'Japan',
            countryCode: 'JP',
            description: 'Liburan',
            status: TravelStatus.wantToVisit,
            userId: userId,
          ),
        );
        await travel.create(
          TravelNote(
            id: 0,
            title: 'Bali',
            destination: 'Indonesia',
            countryCode: 'ID',
            description: 'Sudah dikunjungi',
            status: TravelStatus.visited,
            userId: userId,
          ),
        );

        var logoutCallback = 0;
        await tester.pumpWidget(
          _wrap(
            ProfilePage(
              authService: auth,
              favoriteService: favorites,
              travelViewModel: travel,
              onLoggedOut: () => logoutCallback++,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('profile_avatar_initials')), findsOneWidget);
        expect(find.text('SR'), findsOneWidget);
        expect(find.text('Salman Ramadhan'), findsOneWidget);
        expect(find.text('salman@example.com'), findsOneWidget);
        expect(find.byKey(const Key('profile_favorites_count')), findsOneWidget);
        expect(
          tester
              .widget<Text>(find.byKey(const Key('profile_favorites_count')))
              .data,
          '2',
        );
        expect(find.text('Travel Statistics'), findsOneWidget);
        expect(find.text('1 dari 2 negara sudah dikunjungi'), findsOneWidget);

        // Tekan tombol logout lalu pilih Batal -> tetap login & data utuh.
        await tester.ensureVisible(
          find.byKey(const Key('profile_logout_button')),
        );
        await tester.tap(find.byKey(const Key('profile_logout_button')));
        await tester.pumpAndSettle();
        expect(find.text('Keluar dari akun?'), findsOneWidget);

        await tester.tap(find.byKey(const Key('logout_cancel_button')));
        await tester.pumpAndSettle();
        expect(auth.isLoggedIn, isTrue);
        expect(logoutCallback, 0);

        // Tekan logout lagi lalu konfirmasi Keluar -> sesi & memori dibersihkan.
        await tester.tap(find.byKey(const Key('profile_logout_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('logout_confirm_button')));
        await tester.pumpAndSettle();

        expect(logoutCallback, 1);
        expect(auth.isLoggedIn, isFalse);
        expect(favorites.codes, isEmpty);
        expect(travel.notes, isEmpty);

        // Data permanen di SharedPreferences tetap aman untuk login ulang.
        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getStringList(FavoriteService.storageKeyForUser(userId)),
          equals(['ID', 'JP']),
        );
        expect(
          prefs.getString(TravelViewModel.storageKeyForUser(userId)),
          isNotNull,
        );
      },
    );

    testWidgets('menampilkan pesan aman saat belum ada pengguna yang login', (
      tester,
    ) async {
      final auth = AuthService();
      await tester.pumpWidget(_wrap(ProfilePage(authService: auth)));
      await tester.pump();

      expect(find.text('Belum masuk akun'), findsOneWidget);
    });
  });
}
