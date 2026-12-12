import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../model/travel_map_point.dart';
import '../viewmodel/country_repository.dart';
import '../viewmodel/location_service.dart';
import '../widgets/app_colors.dart';
import '../widgets/country_flag.dart';

enum _Status { loading, success, error }

/// Halaman Lokasi Saya (Modul XII): GPS + reverse geocoding + peta lokasi,
/// kartu informasi alamat terstruktur, salin alamat, dan perbarui lokasi.
class LocationPage extends StatefulWidget {
  /// Hook opsional untuk memuat lokasi pada pengujian widget tanpa mengubah
  /// alur [LocationService] bawaan di aplikasi.
  final Future<LocationInfo> Function()? locationLoader;

  /// Mengaktifkan pemuatan tile OpenStreetMap (default `true`).
  final bool showTiles;

  const LocationPage({
    super.key,
    this.locationLoader,
    this.showTiles = true,
  });

  @override
  State<LocationPage> createState() => _LocationPageState();
}

class _LocationPageState extends State<LocationPage> {
  final LocationService _service = LocationService();
  final MapController _mapController = MapController();
  final ValueNotifier<bool> _tileError = ValueNotifier<bool>(false);

  _Status _status = _Status.loading;
  LocationInfo? _info;
  LocationException? _error;
  bool _busy = false;
  bool _mapReady = false;
  int _tileGeneration = 0;

  @override
  void initState() {
    super.initState();
    if (widget.locationLoader == null) {
      _warmUpCountries();
    }
    _loadLocation();
  }

  Future<void> _warmUpCountries() async {
    try {
      await CountryRepository.instance.load();
    } catch (_) {
      // Bendera bersifat pendukung; lokasi tetap tampil tanpa data negara.
    }
    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    _tileError.dispose();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _loadLocation() async {
    if (_busy) return;
    _busy = true;

    if (_status != _Status.loading) {
      setState(() {
        _status = _Status.loading;
        _error = null;
        _tileGeneration++;
      });
    }
    _tileError.value = false;

    try {
      final info = widget.locationLoader != null
          ? await widget.locationLoader!()
          : await _service.getCurrentLocation();
      if (!mounted) return;
      setState(() {
        _info = info;
        _error = null;
        _status = _Status.success;
      });
      if (_mapReady && isValidMapCoordinate(info.latitude, info.longitude)) {
        _mapController.move(LatLng(info.latitude, info.longitude), 15);
      }
    } on LocationException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _status = _Status.error;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = const LocationException(
          LocationFailure.unknown,
          'Terjadi kesalahan saat mengambil lokasi. Silakan coba lagi.',
        );
        _status = _Status.error;
      });
    } finally {
      _busy = false;
    }
  }

  Future<void> _copyAddress(LocationInfo info) async {
    final hasValidCoords = isValidMapCoordinate(info.latitude, info.longitude);
    final String textToCopy;
    final String feedback;
    if (info.hasAddress && info.fullAddress != kUnavailable) {
      textToCopy = info.fullAddress;
      feedback = 'Alamat berhasil disalin ke papan klip.';
    } else if (hasValidCoords) {
      textToCopy =
          '${info.latitude.toStringAsFixed(6)}, ${info.longitude.toStringAsFixed(6)}';
      feedback = 'Koordinat berhasil disalin ke papan klip.';
    } else {
      _snack('Alamat dan koordinat belum tersedia untuk disalin.');
      return;
    }

    await Clipboard.setData(ClipboardData(text: textToCopy));
    if (!mounted) return;
    _snack(feedback);
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _headerSubtitle() {
    if (_status == _Status.loading) {
      return 'Mendeteksi lokasi perangkat...';
    }
    if (_status == _Status.error) {
      return 'Tidak dapat mendeteksi lokasi perangkat';
    }
    final info = _info;
    if (info == null) return 'Lokasi perangkat saat ini';
    final parts = <String>[
      if (_hasText(info.city)) info.city,
      if (_hasText(info.province)) info.province,
    ];
    if (parts.isEmpty) return 'Lokasi perangkat saat ini';
    return 'Lokasi perangkat saat ini · ${parts.join(', ')}';
  }

  static bool _hasText(String value) =>
      value.trim().isNotEmpty && value.trim() != kUnavailable;

  @override
  Widget build(BuildContext context) {
    final info = _info;
    return Scaffold(
      backgroundColor: kCream,
      appBar: AppBar(
        backgroundColor: kCream,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 4,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Lokasi Saya',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: kDeepTeal,
                fontWeight: FontWeight.w800,
                fontSize: 20,
                height: 1.15,
              ),
            ),
            Text(
              _headerSubtitle(),
              key: const Key('location_header_subtitle'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: kTextSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        bottom: _status != _Status.success,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [_buildContent()],
            ),
          ),
        ),
      ),
      bottomNavigationBar: _status == _Status.success && info != null
          ? _buildBottomActions(info)
          : null,
    );
  }

  Widget _buildBottomActions(LocationInfo info) {
    return Container(
      decoration: const BoxDecoration(
        color: kCream,
        border: Border(top: BorderSide(color: kBorder)),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('location_copy_button'),
                      onPressed: () => _copyAddress(info),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: kDeepTeal,
                        backgroundColor: kSurface,
                        minimumSize: const Size.fromHeight(48),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        side: const BorderSide(color: kDeepTeal, width: 1.1),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.copy_rounded, size: 18),
                          SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Salin Alamat',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      key: const Key('location_refresh_button'),
                      onPressed: _busy ? null : _loadLocation,
                      style: FilledButton.styleFrom(
                        backgroundColor: kDeepTeal,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(48),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.my_location_rounded, size: 18),
                          SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Perbarui Lokasi',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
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
    );
  }

  Widget _buildContent() {
    switch (_status) {
      case _Status.loading:
        return _Panel(
          child: Column(
            children: const [
              SizedBox(height: 20),
              CircularProgressIndicator(color: kOcean),
              SizedBox(height: 16),
              Text(
                'Sedang mengambil lokasi perangkat...',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: kDeepTeal,
                  fontWeight: FontWeight.w700,
                  fontSize: 14.5,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'Pastikan GPS aktif dan izin lokasi telah diberikan.',
                textAlign: TextAlign.center,
                style: TextStyle(color: kTextSecondary, fontSize: 12.5),
              ),
              SizedBox(height: 20),
            ],
          ),
        );
      case _Status.error:
        return _buildError();
      case _Status.success:
        final info = _info;
        if (info == null) {
          return _buildError(
            const LocationException(
              LocationFailure.unknown,
              'Data lokasi tidak tersedia. Silakan coba lagi.',
            ),
          );
        }
        return _buildSuccess(info);
    }
  }

  Widget _buildError([LocationException? override]) {
    final error =
        override ??
        _error ??
        const LocationException(
          LocationFailure.unknown,
          'Terjadi kesalahan saat mengambil lokasi.',
        );

    final (IconData icon, String title) = switch (error.failure) {
      LocationFailure.serviceDisabled => (
        Icons.location_disabled_rounded,
        'GPS tidak aktif',
      ),
      LocationFailure.permissionDenied => (
        Icons.lock_outline_rounded,
        'Izin lokasi ditolak',
      ),
      LocationFailure.permissionDeniedForever => (
        Icons.block_rounded,
        'Izin lokasi diblokir',
      ),
      LocationFailure.timeout => (
        Icons.timer_off_outlined,
        'Lokasi belum didapat',
      ),
      LocationFailure.unknown => (
        Icons.error_outline_rounded,
        'Gagal mengambil lokasi',
      ),
    };

    return _Panel(
      key: const Key('location_error_panel'),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(
              color: kSoftRed,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 30, color: kRed),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: kDeepTeal,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            error.message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: kTextSecondary,
              fontSize: 13.5,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const Key('location_retry_button'),
              onPressed: _loadLocation,
              style: FilledButton.styleFrom(
                backgroundColor: kDeepTeal,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text(
                'Coba lagi',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          if (error.failure == LocationFailure.serviceDisabled) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _service.openLocationSettings,
                style: OutlinedButton.styleFrom(
                  foregroundColor: kDeepTeal,
                  minimumSize: const Size.fromHeight(46),
                  side: const BorderSide(color: kBorder),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.settings_rounded),
                label: const Text('Buka pengaturan lokasi'),
              ),
            ),
          ],
          if (error.failure == LocationFailure.permissionDeniedForever) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _service.openAppSettings,
                style: OutlinedButton.styleFrom(
                  foregroundColor: kDeepTeal,
                  minimumSize: const Size.fromHeight(46),
                  side: const BorderSide(color: kBorder),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.settings_rounded),
                label: const Text('Buka pengaturan aplikasi'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSuccess(LocationInfo info) {
    final hasValidCoords = isValidMapCoordinate(info.latitude, info.longitude);
    final headline = _hasText(info.street)
        ? info.street
        : (info.hasAddress && _hasText(info.fullAddress)
              ? info.fullAddress
              : 'Alamat tidak tersedia');
    final coordsText = hasValidCoords
        ? '${info.latitude.toStringAsFixed(5)}, ${info.longitude.toStringAsFixed(5)}'
        : kUnavailable;
    final mapLabel = [
      if (_hasText(info.subLocality)) info.subLocality,
      if (_hasText(info.city)) info.city,
    ].join(', ');
    final country = info.countryCode.isEmpty
        ? null
        : CountryRepository.instance.byCode(info.countryCode);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Peta Lokasi Aktual
        _buildMapCard(
          info: info,
          hasValidCoords: hasValidCoords,
          mapLabel: mapLabel,
        ),
        const SizedBox(height: 14),

        // 2. Kartu Informasi Alamat Terstruktur
        _Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.location_on_outlined, color: kDeepTeal, size: 18),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Informasi Alamat',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: kDeepTeal,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                headline,
                style: const TextStyle(
                  color: kDeepTeal,
                  fontSize: 19,
                  height: 1.25,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                info.hasAddress && _hasText(info.fullAddress)
                    ? info.fullAddress
                    : (info.addressNote ??
                          'Data alamat untuk lokasi ini tidak ditemukan.'),
                style: const TextStyle(
                  color: kTextSecondary,
                  fontSize: 13.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (info.countryCode.isNotEmpty) ...[
                        CountryFlag(
                          country: country,
                          width: 22,
                          height: 15,
                          radius: 3,
                        ),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: Text(
                          info.country,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: kDeepTeal,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (info.countryCode.isNotEmpty)
                    TextButton(
                      key: const Key('location_country_detail_button'),
                      onPressed: () => Navigator.pushNamed(
                        context,
                        '/detail',
                        arguments: info.countryCode,
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: kOcean,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              'Detail Negara',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          SizedBox(width: 2),
                          Icon(Icons.chevron_right_rounded, size: 16),
                        ],
                      ),
                    ),
                ],
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Divider(height: 1, color: kBorder),
              ),
              _MetaPairRow(
                leftLabel: 'Kelurahan / Kec.',
                leftValue: info.subLocality,
                rightLabel: 'Kota / Kabupaten',
                rightValue: info.city,
              ),
              const SizedBox(height: 14),
              _MetaPairRow(
                leftLabel: 'Provinsi',
                leftValue: info.province,
                rightLabel: 'Kode Pos',
                rightValue: info.postalCode,
              ),
              const SizedBox(height: 14),
              _MetaPairRow(
                leftLabel: 'Koordinat',
                leftValue: coordsText,
                rightLabel: 'Status GPS',
                rightValue: hasValidCoords
                    ? 'GPS Perangkat (Akurasi Tinggi)'
                    : 'Koordinat tidak tersedia',
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMapCard({
    required LocationInfo info,
    required bool hasValidCoords,
    required String mapLabel,
  }) {
    if (!hasValidCoords) {
      return Container(
        key: const Key('location_map_empty'),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 28),
        decoration: BoxDecoration(
          color: kSurface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: kBorder),
          boxShadow: const [
            BoxShadow(
              color: kShadow,
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: const Column(
          children: [
            Icon(Icons.location_off_outlined, size: 36, color: kTextMuted),
            SizedBox(height: 10),
            Text(
              'Koordinat lokasi tidak tersedia',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: kDeepTeal,
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            SizedBox(height: 4),
            Text(
              'Peta tidak dapat menampilkan titik lokasi karena koordinat GPS belum valid.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: kTextSecondary,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
          ],
        ),
      );
    }

    final point = LatLng(info.latitude, info.longitude);
    return Container(
      key: const Key('location_map_card'),
      height: 215,
      decoration: BoxDecoration(
        color: kSoftSeafoam.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kBorder),
        boxShadow: const [
          BoxShadow(
            color: kShadow,
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: Stack(
          fit: StackFit.expand,
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: point,
                initialZoom: 15,
                minZoom: 3,
                maxZoom: 18,
                onMapReady: () => _mapReady = true,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
              ),
              children: [
                if (widget.showTiles)
                  TileLayer(
                    key: ValueKey(_tileGeneration),
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.example.flutter_application_1',
                    errorTileCallback: (_, _, _) {
                      if (mounted && !_tileError.value) {
                        _tileError.value = true;
                      }
                    },
                  ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: point,
                      width: 60,
                      height: 60,
                      alignment: Alignment.center,
                      child: const _GpsTargetMarker(),
                    ),
                  ],
                ),
              ],
            ),
            // Badge status GPS aktif di kanan atas.
            Positioned(
              top: 10,
              right: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: kSurface.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: kBorder),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.sensors_rounded, size: 14, color: kGreen),
                    SizedBox(width: 5),
                    Text(
                      'GPS Aktif',
                      style: TextStyle(
                        color: kDeepTeal,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Pill akurasi GPS di atas titik lokasi.
            Positioned(
              top: 44,
              left: 14,
              right: 14,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: kSurface.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: kBorder),
                    boxShadow: const [
                      BoxShadow(
                        color: kShadow,
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.location_on_rounded,
                        size: 14,
                        color: kOcean,
                      ),
                      SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          'Lokasi Anda · Akurasi Tinggi',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: kDeepTeal,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Label wilayah ringkas di bagian bawah peta.
            if (mapLabel.isNotEmpty)
              Positioned(
                bottom: 10,
                left: 12,
                right: 12,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: kSurface.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: kBorder),
                    ),
                    child: Text(
                      mapLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: kDeepTeal,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            // Indikator offline bila tile peta tidak termuat.
            Positioned(
              top: 10,
              left: 10,
              child: ValueListenableBuilder<bool>(
                valueListenable: _tileError,
                builder: (context, failed, _) {
                  if (!failed) return const SizedBox.shrink();
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: kWarningBackground,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.wifi_off_rounded,
                          size: 13,
                          color: kWarningText,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'Peta offline',
                          style: TextStyle(
                            color: kWarningTextDark,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GpsTargetMarker extends StatelessWidget {
  const _GpsTargetMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 54,
      height: 54,
      decoration: BoxDecoration(
        color: kOcean.withValues(alpha: 0.22),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: kDeepTeal,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2.5),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: const Icon(
          Icons.my_location_rounded,
          color: Colors.white,
          size: 16,
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  final Widget child;
  const _Panel({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kBorder),
        boxShadow: const [
          BoxShadow(
            color: kShadow,
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _MetaPairRow extends StatelessWidget {
  final String leftLabel;
  final String leftValue;
  final String rightLabel;
  final String rightValue;

  const _MetaPairRow({
    required this.leftLabel,
    required this.leftValue,
    required this.rightLabel,
    required this.rightValue,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _MetaCell(label: leftLabel, value: leftValue)),
        const SizedBox(width: 14),
        Expanded(child: _MetaCell(label: rightLabel, value: rightValue)),
      ],
    );
  }
}

class _MetaCell extends StatelessWidget {
  final String label;
  final String value;

  const _MetaCell({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final missing = value.trim().isEmpty || value.trim() == kUnavailable;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: kTextSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          missing ? kUnavailable : value,
          style: TextStyle(
            color: missing ? kTextMuted : kDeepTeal,
            fontSize: 13.5,
            height: 1.3,
            fontWeight: missing ? FontWeight.w400 : FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
