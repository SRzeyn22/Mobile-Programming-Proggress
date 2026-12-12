import 'package:flutter/material.dart';
import 'package:flutter_application_1/UAS/main.dart';
import 'package:flutter_application_1/UAS/model/travel_note.dart';
import 'package:flutter_application_1/UAS/view/home.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Integrasi Autentikasi CountryExplorerUasApp (Tahap 4)', () {
    testWidgets(
      'tanpa sesi aktif membuka LoginPage dan tidak menampilkan Home',
      (tester) async {
        await initializeAuthSession(forceReload: true);
        await tester.pumpWidget(const CountryExplorerUasApp());
        await tester.pump();

        expect(find.byType(LoginPage), findsOneWidget);
        expect(find.text('Masuk ke Akun'), findsOneWidget);
        expect(find.byType(Home), findsNothing);
        expect(find.text('Jelajahi Negara'), findsNothing);
      },
      timeout: const Timeout(Duration(seconds: 30)),
    );

    testWidgets(
      'dengan sesi tersimpan memulihkan session + data akun lalu membuka Home',
      (tester) async {
        final travel = TravelViewModel(service: _mockTravelService());
        final favorites = FavoriteService();
        final auth = AuthService();
        await initializeAuthSession(
          authService: auth,
          favoriteService: favorites,
          travelViewModel: travel,
          forceReload: true,
        );

        final reg = await auth.register(
          name: 'Salman Ramadhan',
          email: 'salman@example.com',
          password: 'password123',
        );
        expect(reg.ok, isTrue);
        await favorites.add('JP');
        await travel.create(
          TravelNote(
            id: 0,
            title: 'Tokyo',
            destination: 'Japan',
            countryCode: 'JP',
            description: 'Liburan',
            status: TravelStatus.wantToVisit,
            userId: reg.user!.id,
          ),
        );

        // Simulasi restart aplikasi dengan instance singleton utama.
        await initializeAuthSession(forceReload: true);
        expect(AuthService.instance.isLoggedIn, isTrue);
        expect(AuthService.instance.currentUser?.email, 'salman@example.com');
        expect(FavoriteService.instance.isFavorite('JP'), isTrue);
        expect(TravelViewModel.instance.notes.length, 1);
        expect(TravelViewModel.instance.notes.first.title, 'Tokyo');

        await tester.pumpWidget(const CountryExplorerUasApp());
        await tester.pump();

        expect(find.byType(Home), findsOneWidget);
        expect(find.text('COUNTRY EXPLORER'), findsOneWidget);
        expect(find.text('Jelajahi Negara'), findsOneWidget);
        expect(find.byKey(const Key('home_profile_button')), findsOneWidget);
        expect(find.text('SR'), findsOneWidget);
        // Fitur lama Home tetap tersedia.
        expect(find.text('Lokasi Saya'), findsOneWidget);
        expect(find.text('My Travel List'), findsOneWidget);
        expect(find.text('Favorit'), findsOneWidget);
        expect(find.text('World Map'), findsOneWidget);
      },
      timeout: const Timeout(Duration(seconds: 30)),
    );

    testWidgets(
      'alur registrasi -> Home -> Profile -> Logout -> LoginPage & Back tidak bisa kembali ke Home',
      (tester) async {
        await initializeAuthSession(forceReload: true);
        await tester.pumpWidget(const CountryExplorerUasApp());
        await tester.pump();
        expect(find.byType(LoginPage), findsOneWidget);

        // Navigasi ke halaman registrasi.
        await tester.tap(find.byKey(const Key('login_to_register_button')));
        await tester.pumpAndSettle();
        expect(find.byType(RegisterPage), findsOneWidget);

        // Daftar akun baru.
        await tester.enterText(
          find.byKey(const Key('register_name_field')),
          'Dina Putri',
        );
        await tester.enterText(
          find.byKey(const Key('register_email_field')),
          'dina@example.com',
        );
        await tester.enterText(
          find.byKey(const Key('register_password_field')),
          'rahasia123',
        );
        await tester.enterText(
          find.byKey(const Key('register_confirm_field')),
          'rahasia123',
        );
        await tester.ensureVisible(
          find.byKey(const Key('register_submit_button')),
        );
        await tester.tap(find.byKey(const Key('register_submit_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        // Berhasil daftar -> langsung berada di Home dengan stack bersih.
        expect(find.byType(Home), findsOneWidget);
        expect(find.text('Jelajahi Negara'), findsOneWidget);
        expect(
          Navigator.of(tester.element(find.byType(Home))).canPop(),
          isFalse,
        );

        // Buka halaman Profile melalui tombol di Home.
        await tester.tap(find.byKey(const Key('home_profile_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.byType(ProfilePage), findsOneWidget);
        expect(find.text('Dina Putri'), findsOneWidget);
        expect(find.text('dina@example.com'), findsOneWidget);
        expect(
          tester
              .widget<Text>(find.byKey(const Key('profile_avatar_initials')))
              .data,
          'DP',
        );

        // Logout melalui dialog konfirmasi.
        await tester.ensureVisible(
          find.byKey(const Key('profile_logout_button')),
        );
        await tester.tap(find.byKey(const Key('profile_logout_button')));
        await tester.pumpAndSettle();
        expect(find.text('Keluar dari akun?'), findsOneWidget);

        await tester.tap(find.byKey(const Key('logout_confirm_button')));
        await tester.pumpAndSettle();

        // Kembali ke LoginPage & tombol Back tidak dapat membuka Home lagi.
        expect(find.byType(LoginPage), findsOneWidget);
        expect(find.byType(Home), findsNothing);
        expect(find.byType(ProfilePage), findsNothing);
        expect(AuthService.instance.isLoggedIn, isFalse);

        final loginContext = tester.element(find.byType(LoginPage));
        expect(Navigator.of(loginContext).canPop(), isFalse);
        await Navigator.of(loginContext).maybePop();
        await tester.pump();
        expect(find.byType(LoginPage), findsOneWidget);
        expect(find.byType(Home), findsNothing);
      },
      timeout: const Timeout(Duration(seconds: 30)),
    );

    testWidgets(
      'login berhasil mengarahkan pengguna ke Home',
      (tester) async {
        await initializeAuthSession(forceReload: true);
        await AuthService.instance.register(
          name: 'Budi Santoso',
          email: 'budi@example.com',
          password: 'password123',
        );
        await AuthService.instance.logout();

        await tester.pumpWidget(const CountryExplorerUasApp());
        await tester.pump();
        expect(find.byType(LoginPage), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('login_email_field')),
          'budi@example.com',
        );
        await tester.enterText(
          find.byKey(const Key('login_password_field')),
          'password123',
        );
        await tester.ensureVisible(
          find.byKey(const Key('login_submit_button')),
        );
        await tester.tap(find.byKey(const Key('login_submit_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.byType(Home), findsOneWidget);
        expect(find.text('BS'), findsOneWidget);
      },
      timeout: const Timeout(Duration(seconds: 30)),
    );

    testWidgets(
      'route /profile terlindungi saat belum ada sesi aktif tanpa halaman duplikat',
      (tester) async {
        await initializeAuthSession(forceReload: true);
        await tester.pumpWidget(const CountryExplorerUasApp());
        await tester.pump();

        final ctx = tester.element(find.byType(LoginPage));
        Navigator.of(ctx).pushNamed('/profile');
        await tester.pumpAndSettle();

        expect(find.byType(ProfilePage), findsNothing);
        expect(find.byType(LoginPage), findsOneWidget);
        expect(
          Navigator.of(tester.element(find.byType(LoginPage))).canPop(),
          isFalse,
        );
      },
      timeout: const Timeout(Duration(seconds: 30)),
    );
  });
}
