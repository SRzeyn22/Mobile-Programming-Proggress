import 'package:flutter/material.dart';

import '../model/country.dart';
import 'app_colors.dart';

/// Bendera negara dengan fallback URL berbasis `alpha2Code` bila URL utama
/// gagal dimuat, serta fallback emoji/ikon yang aman saat offline.
class CountryFlag extends StatelessWidget {
  final Country? country;
  final double width;
  final double height;
  final double radius;

  const CountryFlag({
    super.key,
    required this.country,
    this.width = 40,
    this.height = 28,
    this.radius = 6,
  });

  static final RegExp _alpha2Pattern = RegExp(r'^[A-Za-z]{2}$');

  /// Menghasilkan URL bendera PNG cadangan yang seragam berdasarkan kode ISO
  /// alpha-2 (mis. `AF` -> `https://flagcdn.com/w320/af.png`).
  static String? fallbackUrlForCode(String? alpha2Code) {
    final code = alpha2Code?.trim() ?? '';
    if (!_alpha2Pattern.hasMatch(code)) return null;
    return 'https://flagcdn.com/w320/${code.toLowerCase()}.png';
  }

  @override
  Widget build(BuildContext context) {
    final data = country;
    final primaryUrl = data?.flagImage.trim() ?? '';
    final fallbackUrl = fallbackUrlForCode(data?.alpha2Code);

    final int? decodeWidth = width.isFinite
        ? (width * 2).round().clamp(40, 320)
        : null;

    final Widget content;
    if (primaryUrl.isNotEmpty) {
      content = Image.network(
        primaryUrl,
        fit: BoxFit.cover,
        cacheWidth: decodeWidth,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) {
          if (fallbackUrl != null && fallbackUrl != primaryUrl) {
            return Image.network(
              fallbackUrl,
              fit: BoxFit.cover,
              cacheWidth: decodeWidth,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, _, _) => _fallback(data),
            );
          }
          return _fallback(data);
        },
      );
    } else if (fallbackUrl != null) {
      content = Image.network(
        fallbackUrl,
        fit: BoxFit.cover,
        cacheWidth: decodeWidth,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => _fallback(data),
      );
    } else {
      content = _fallback(data);
    }

    final borderRadius = BorderRadius.circular(radius);
    return Container(
      width: width,
      height: height,
      foregroundDecoration: radius > 0
          ? BoxDecoration(
              borderRadius: borderRadius,
              border: Border.all(
                color: Colors.black.withValues(alpha: 0.08),
                width: 0.5,
              ),
            )
          : null,
      child: ClipRRect(borderRadius: borderRadius, child: content),
    );
  }

  Widget _fallback(Country? data) {
    final emoji = data?.flagEmoji ?? '';
    return Container(
      color: kSoftSeafoam,
      alignment: Alignment.center,
      child: emoji.isNotEmpty
          ? Text(emoji, style: TextStyle(fontSize: height * 0.6))
          : Icon(Icons.public_rounded, size: height * 0.6, color: kOcean),
    );
  }
}
