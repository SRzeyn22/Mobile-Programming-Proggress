import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../model/country.dart';
import '../model/country_format.dart';
import '../viewmodel/favorite_service.dart';
import 'app_colors.dart';
import 'country_flag.dart';
import 'destination_photo.dart';

/// Kartu negara bergaya Coastal Journey: foto destinasi besar dengan badge
/// frosted bendera + nama, tombol favorit interaktif di kanan atas, serta
/// ringkasan ibu kota, kawasan, populasi, dan subkawasan.
class EditorialCountryCard extends StatelessWidget {
  final Country country;
  final VoidCallback onTap;
  final FavoriteService? favoriteService;

  const EditorialCountryCard({
    super.key,
    required this.country,
    required this.onTap,
    this.favoriteService,
  });

  static const double photoHeight = 180;

  /// Tinggi area teks pada skala teks 1.0 (dikali skala teks pengguna).
  static const double infoHeight = 108;

  static bool _has(String value) =>
      value.trim().isNotEmpty && value != 'Tidak tersedia';

  @override
  Widget build(BuildContext context) {
    final favorites = favoriteService ?? FavoriteService.instance;
    final population = compactPopulation(country.population);
    final hasCapital = _has(country.capital);
    final hasRegion = _has(country.region);
    final hasSubregion = _has(country.subregion);

    final locationLine = [
      if (hasCapital) country.capital,
      if (hasRegion) country.region,
    ].join(' • ');

    const radius = BorderRadius.all(Radius.circular(18));

    return RepaintBoundary(
      child: Semantics(
        button: true,
        label: 'Buka detail ${country.name}',
        child: Container(
          decoration: BoxDecoration(
            color: kSurface,
            borderRadius: radius,
            border: Border.all(color: kBorder),
            boxShadow: [
              BoxShadow(
                color: kDeepTeal.withValues(alpha: 0.06),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                key: Key('country_card_${country.alpha2Code}'),
                onTap: onTap,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: photoHeight,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          DestinationPhoto(
                            key: ValueKey('photo-${country.alpha2Code}'),
                            country: country,
                            showAttribution: true,
                          ),
                          // Badge glassmorphism (frosted glass) bendera + nama negara di kiri atas.
                          Positioned(
                            top: 12,
                            left: 12,
                            right: 60,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x16000000),
                                      blurRadius: 8,
                                      offset: Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: BackdropFilter(
                                    filter: ImageFilter.blur(
                                      sigmaX: 6,
                                      sigmaY: 6,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.16,
                                        ),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: Colors.white.withValues(
                                            alpha: 0.36,
                                          ),
                                          width: 0.9,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          CountryFlag(
                                            country: country,
                                            width: 22,
                                            height: 15,
                                            radius: 3,
                                          ),
                                          const SizedBox(width: 7),
                                          Flexible(
                                            child: Text(
                                              country.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: kDeepTeal,
                                                fontSize: 12.5,
                                                height: 1.15,
                                                fontWeight: FontWeight.w700,
                                                shadows: [
                                                  Shadow(
                                                    color: Colors.white
                                                        .withValues(
                                                          alpha: 0.72,
                                                        ),
                                                    blurRadius: 5,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          // Tombol favorit bulat interaktif di kanan atas.
                          Positioned(
                            top: 10,
                            right: 10,
                            child: ListenableBuilder(
                              listenable: favorites,
                              builder: (context, _) {
                                final isFav = favorites.isFavorite(
                                  country.alpha2Code,
                                );
                                return Tooltip(
                                  message: isFav
                                      ? 'Hapus dari favorit'
                                      : 'Tambah ke favorit',
                                  child: Semantics(
                                    button: true,
                                    label: isFav
                                        ? 'Hapus ${country.name} dari favorit'
                                        : 'Tambah ${country.name} ke favorit',
                                    child: Material(
                                      color: isFav
                                          ? Colors.white.withValues(alpha: 0.94)
                                          : Colors.black.withValues(
                                              alpha: 0.28,
                                            ),
                                      shape: CircleBorder(
                                        side: BorderSide(
                                          color: isFav
                                              ? kBorder
                                              : Colors.white.withValues(
                                                  alpha: 0.65,
                                                ),
                                        ),
                                      ),
                                      child: InkWell(
                                        key: Key(
                                          'country_fav_${country.alpha2Code}',
                                        ),
                                        customBorder: const CircleBorder(),
                                        onTap: () => favorites.toggle(
                                          country.alpha2Code,
                                        ),
                                        child: SizedBox(
                                          width: 36,
                                          height: 36,
                                          child: Icon(
                                            isFav
                                                ? Icons.favorite_rounded
                                                : Icons.favorite_border_rounded,
                                            color: isFav
                                                ? kCoral
                                                : Colors.white,
                                            size: 19,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              country.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: kDeepTeal,
                                fontSize: 18,
                                height: 1.2,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (locationLine.isNotEmpty) ...[
                              const SizedBox(height: 5),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.location_on_outlined,
                                    size: 15,
                                    color: kTextSecondary,
                                  ),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: Text(
                                      locationLine,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: kTextSecondary,
                                        fontSize: 13.5,
                                        height: 1.25,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            if (population != null || hasSubregion) ...[
                              const SizedBox(height: 5),
                              Row(
                                children: [
                                  if (population != null) ...[
                                    const Icon(
                                      Icons.people_outline_rounded,
                                      size: 15,
                                      color: kTextSecondary,
                                    ),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        '$population penduduk',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: kTextSecondary,
                                          fontSize: 13,
                                          height: 1.25,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                  if (population != null && hasSubregion)
                                    const Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 6,
                                      ),
                                      child: Text(
                                        '•',
                                        style: TextStyle(
                                          color: kTextMuted,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  if (hasSubregion) ...[
                                    const Icon(
                                      Icons.explore_outlined,
                                      size: 15,
                                      color: kTextSecondary,
                                    ),
                                    const SizedBox(width: 5),
                                    Expanded(
                                      child: Text(
                                        country.subregion,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: kTextSecondary,
                                          fontSize: 13,
                                          height: 1.25,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
