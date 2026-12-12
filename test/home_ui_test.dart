import 'package:flutter/material.dart';
import 'package:flutter_application_1/UAS/main.dart';
import 'package:flutter_application_1/UAS/model/country.dart';
import 'package:flutter_application_1/UAS/view/home.dart';
import 'package:flutter_application_1/UAS/viewmodel/favorite_service.dart';
import 'package:flutter_application_1/UAS/widgets/country_flag.dart';
import 'package:flutter_application_1/UAS/widgets/editorial_country_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Country _makeCountry({
  required String name,
  required String code,
  required String capital,
  required String region,
  required String subregion,
  required int population,
  required double area,
}) {
  return Country.fromJson({
    'name': name,
    'alpha2Code': code,
    'alpha3Code': '${code}X',
    'capital': capital,
    'region': region,
    'subregion': subregion,
    'population': population,
    'area': area,
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final sampleCountries = <Country>[
    _makeCountry(
      name: 'Japan',
      code: 'JP',
      capital: 'Tokyo',
      region: 'Asia',
      subregion: 'Eastern Asia',
      population: 125700000,
      area: 377930,
    ),
    _makeCountry(
      name: 'Afghanistan',
      code: 'AF',
      capital: 'Kabul',
      region: 'Asia',
      subregion: 'Southern Asia',
      population: 40200000,
      area: 652230,
    ),
    _makeCountry(
      name: 'France',
      code: 'FR',
      capital: 'Paris',
      region: 'Europe',
      subregion: 'Western Europe',
      population: 67800000,
      area: 551695,
    ),
    _makeCountry(
      name: 'Brazil',
      code: 'BR',
      capital: 'Brasilia',
      region: 'Americas',
      subregion: 'South America',
      population: 214000000,
      area: 8515767,
    ),
  ];

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Home UI/UX Tahap 2', () {
    testWidgets(
      'menampilkan jumlah dinamis pada chip kawasan, filter, pencarian, dan pengurutan valid',
      (tester) async {
        final favs = FavoriteService();
        await favs.setUser(1);

        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: Home(
              countriesFuture: Future<List<Country>>.value(sampleCountries),
              favoriteService: favs,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Jumlah dinamis di chip kawasan dan bar ringkasan
        expect(find.text('Semua (4)'), findsOneWidget);
        expect(find.text('Asia (2)'), findsOneWidget);
        expect(find.text('Eropa (1)'), findsOneWidget);
        expect(find.text('4 Negara'), findsOneWidget);
        expect(find.text('Urutkan: Nama (A–Z)'), findsOneWidget);

        // Default urut A–Z -> Afghanistan pertama
        final cardsAsc = tester
            .widgetList<EditorialCountryCard>(find.byType(EditorialCountryCard))
            .map((c) => c.country.name)
            .toList();
        expect(cardsAsc.first, 'Afghanistan');

        // Ubah pengurutan ke Populasi Terbesar -> Brazil (214 jt) pertama
        await tester.tap(find.byKey(const Key('home_sort_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Populasi Terbesar'));
        await tester.pumpAndSettle();

        expect(find.text('Urutkan: Populasi Terbesar'), findsOneWidget);
        final cardsPop = tester
            .widgetList<EditorialCountryCard>(find.byType(EditorialCountryCard))
            .map((c) => c.country.name)
            .toList();
        expect(cardsPop.first, 'Brazil');

        // Filter kawasan Asia -> hanya 2 negara (Japan lalu Afghanistan berdasarkan populasi)
        await tester.tap(find.byKey(const Key('region_chip_asia')));
        await tester.pumpAndSettle();
        expect(find.text('2 Negara · Asia'), findsOneWidget);
        expect(find.text('Japan'), findsAtLeastNWidgets(1));
        expect(find.text('France'), findsNothing);

        // Pencarian terintegrasi dengan filter kawasan
        await tester.enterText(find.byType(TextField), 'kabul');
        await tester.pumpAndSettle();
        expect(find.text('1 Negara · Asia'), findsOneWidget);
        expect(find.text('Afghanistan'), findsAtLeastNWidgets(1));
        expect(find.text('Japan'), findsNothing);
      },
    );

    testWidgets(
      'tombol favorit di kartu mengubah FavoriteService akun aktif tanpa membuka halaman detail, dan ketuk kartu membuka detail',
      (tester) async {
        final favs = FavoriteService();
        await favs.setUser(7);

        String? openedDetailCode;

        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            routes: {
              '/': (_) => Home(
                countriesFuture: Future<List<Country>>.value(sampleCountries),
                favoriteService: favs,
              ),
              '/detail': (context) {
                openedDetailCode =
                    ModalRoute.of(context)?.settings.arguments as String?;
                return Scaffold(
                  body: Text('Detail: $openedDetailCode'),
                );
              },
            },
          ),
        );
        await tester.pumpAndSettle();

        expect(favs.isFavorite('AF'), isFalse);

        // Ketuk tombol favorit di kartu Afghanistan -> status favorit berubah, TIDAK pindah ke /detail
        final favButton = find.byKey(const Key('country_fav_AF'));
        await tester.ensureVisible(favButton);
        await tester.tap(favButton);
        await tester.pumpAndSettle();

        expect(favs.isFavorite('AF'), isTrue);
        expect(openedDetailCode, isNull);

        // Ketuk ulang tombol favorit -> batal favorit
        await tester.tap(favButton);
        await tester.pumpAndSettle();
        expect(favs.isFavorite('AF'), isFalse);
        expect(openedDetailCode, isNull);

        // Ketuk area kartu Afghanistan -> membuka halaman detail
        await tester.tap(find.text('Kabul • Asia'));
        await tester.pumpAndSettle();
        expect(openedDetailCode, 'AF');
        expect(find.text('Detail: AF'), findsOneWidget);
      },
    );

    testWidgets(
      'Home dan EditorialCountryCard bebas overflow pada layar sempit 320x640 dengan skala font 1.5x',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final favs = FavoriteService();
        await favs.setUser(1);

        final longNameCountries = <Country>[
          _makeCountry(
            name: 'South Georgia and the South Sandwich Islands',
            code: 'GS',
            capital: 'King Edward Point',
            region: 'Americas',
            subregion: 'South-Eastern South America',
            population: 125700000,
            area: 3903,
          ),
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
              countriesFuture: Future<List<Country>>.value(longNameCountries),
              favoriteService: favs,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Gulir ke bawah agar EditorialCountryCard pasti dirender pada layar 320x640 skala 1.5x
        await tester.drag(
          find.byType(CustomScrollView),
          const Offset(0, -450),
        );
        await tester.pumpAndSettle();

        expect(find.byType(EditorialCountryCard), findsOneWidget);

        // Gulir kembali ke bar ringkasan & buka popup pengurutan untuk memastikan bebas overflow
        await tester.drag(
          find.byType(CustomScrollView),
          const Offset(0, 200),
        );
        await tester.pumpAndSettle();
        final sortBtn = find.byKey(const Key('home_sort_button'));
        await tester.ensureVisible(sortBtn);
        await tester.tap(sortBtn);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'CountryFlag menghasilkan fallback URL alpha2Code untuk Afghanistan dan badge glassmorphism tampil rapi',
      (tester) async {
        expect(
          CountryFlag.fallbackUrlForCode('AF'),
          'https://flagcdn.com/w320/af.png',
        );
        expect(
          CountryFlag.fallbackUrlForCode('id'),
          'https://flagcdn.com/w320/id.png',
        );
        expect(CountryFlag.fallbackUrlForCode(''), isNull);
        expect(CountryFlag.fallbackUrlForCode('AFG'), isNull);

        final favs = FavoriteService();
        await favs.setUser(1);
        final afghanistan = Country.fromJson({
          'name': 'Afghanistan',
          'alpha2Code': 'AF',
          'alpha3Code': 'AFG',
          'flag': '🇦🇫',
          'capital': 'Kabul',
          'region': 'Asia',
          'subregion': 'Southern Asia',
          'population': 40218234,
          'area': 652230,
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: buildCoastalTheme(),
            home: Scaffold(
              body: SizedBox(
                width: 340,
                height: 300,
                child: EditorialCountryCard(
                  country: afghanistan,
                  favoriteService: favs,
                  onTap: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(BackdropFilter), findsOneWidget);
        expect(find.byType(CountryFlag), findsAtLeastNWidgets(1));
        expect(find.text('Afghanistan'), findsNWidgets(2));
        expect(tester.takeException(), isNull);
      },
    );
  });
}
