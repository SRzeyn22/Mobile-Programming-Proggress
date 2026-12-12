import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../model/country.dart';
import '../model/travel_map_point.dart';
import '../model/travel_note.dart';
import '../viewmodel/country_repository.dart';
import '../viewmodel/travel_viewmodel.dart';
import '../widgets/app_colors.dart';
import '../widgets/country_flag.dart';
import '../widgets/ui_parts.dart';
import 'note_detail.dart';

enum _MapStatusFilter {
  all('Semua'),
  visited('Sudah Dikunjungi'),
  wantToVisit('Ingin Dikunjungi');

  final String label;
  const _MapStatusFilter(this.label);
}

/// Warna marker Coastal Journey: sage/hijau untuk Sudah Dikunjungi,
/// dark teal untuk Ingin Dikunjungi.
Color _statusColor(TravelStatus status) =>
    status == TravelStatus.visited ? const Color(0xFF3E8E68) : kDeepTeal;

Color _statusSoftBg(TravelStatus status) =>
    status == TravelStatus.visited ? kSoftGreen : kSoftSeafoam;

IconData _statusIcon(TravelStatus status) => status == TravelStatus.visited
    ? Icons.check_rounded
    : Icons.bookmark_border_rounded;

IconData _sourceIcon(LocationMethod method) => method == LocationMethod.detect
    ? Icons.my_location_rounded
    : Icons.search_rounded;

String _coord(double value) => value.toStringAsFixed(6);

/// Halaman World Map (flutter_map + tile OpenStreetMap) bergaya Coastal Journey.
///
/// Menampilkan seluruh catatan di My Travel List yang memiliki koordinat valid,
/// dilengkapi filter status dinamis (Semua / Sudah Dikunjungi / Ingin Dikunjungi),
/// kartu ringkasan destinasi terpilih di bagian bawah, legenda ringkas, serta
/// empty & error state yang jelas.
class WorldMapPage extends StatefulWidget {
  final TravelViewModel? viewModel;

  /// Mengaktifkan pemuatan tile OpenStreetMap (default `true`; dapat
  /// dinonaktifkan pada widget test agar tidak bergantung jaringan eksternal).
  final bool showTiles;

  const WorldMapPage({super.key, this.viewModel, this.showTiles = true});

  @override
  State<WorldMapPage> createState() => _WorldMapPageState();
}

class _WorldMapPageState extends State<WorldMapPage> {
  static const LatLng _worldCenter = LatLng(20, 10);
  static const double _worldZoom = 1.6;
  static const double _singleZoom = 13;
  static const double _maxZoom = 18;
  static const EdgeInsets _fitPadding = EdgeInsets.fromLTRB(48, 120, 48, 160);

  final MapController _mapController = MapController();
  final ValueNotifier<bool> _tileError = ValueNotifier<bool>(false);

  TravelViewModel get _travel => widget.viewModel ?? TravelViewModel.instance;

  MapOptions? _options;
  bool _mapReady = false;
  bool _refreshing = false;
  bool _legendOpen = false;
  int _tileGeneration = 0;
  _MapStatusFilter _filter = _MapStatusFilter.all;
  int? _selectedNoteId;

  @override
  void initState() {
    super.initState();
    if (widget.viewModel == null) {
      _travel.init();
      _warmUpCountries();
    }
  }

  Future<void> _warmUpCountries() async {
    try {
      await CountryRepository.instance.load();
    } catch (_) {
      // Bendera bersifat pendukung; peta tetap berfungsi tanpa daftar negara.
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

  // ----------------------------------------------------------------- FILTER
  List<TravelNote> _filterNotes(List<TravelNote> notes) {
    return switch (_filter) {
      _MapStatusFilter.all => notes,
      _MapStatusFilter.visited =>
        notes.where((n) => n.status == TravelStatus.visited).toList(),
      _MapStatusFilter.wantToVisit =>
        notes.where((n) => n.status == TravelStatus.wantToVisit).toList(),
    };
  }

  String _headerSubtitle(TravelMapData allData) {
    if (_travel.isLoading) return 'Menyiapkan peta perjalanan...';
    if (allData.locationCount == 0) {
      return 'Peta lokasi destinasi perjalananmu';
    }
    final countries = <String>{
      for (final p in allData.points)
        if (p.location.country.trim().isNotEmpty)
          p.location.country.trim()
        else if (p.note.destination.trim().isNotEmpty)
          p.note.destination.trim(),
    }.toList();
    if (countries.isEmpty) {
      return '${allData.locationCount} lokasi disimpan';
    }
    if (countries.length == 1) {
      return '${allData.locationCount} lokasi disimpan · ${countries.first}';
    }
    if (countries.length == 2) {
      return '${allData.locationCount} lokasi disimpan · ${countries[0]} & ${countries[1]}';
    }
    return '${allData.locationCount} lokasi disimpan · ${countries.length} negara';
  }

  // ----------------------------------------------------------------- KAMERA
  List<LatLng> _pointsOf(TravelMapData data) => [
    for (final g in data.groups) LatLng(g.latitude, g.longitude),
  ];

  MapOptions _buildOptions(TravelMapData data) {
    final points = _pointsOf(data);
    return MapOptions(
      initialCenter: points.length == 1 ? points.first : _worldCenter,
      initialZoom: points.length == 1 ? _singleZoom : _worldZoom,
      initialCameraFit: points.length > 1
          ? CameraFit.coordinates(
              coordinates: points,
              padding: _fitPadding,
              maxZoom: 15,
            )
          : null,
      minZoom: 1,
      maxZoom: _maxZoom,
      onMapReady: () => _mapReady = true,
      onTap: (_, _) {
        if (_selectedNoteId != null || _legendOpen) {
          setState(() {
            _selectedNoteId = null;
            _legendOpen = false;
          });
        }
      },
      interactionOptions: const InteractionOptions(
        flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
      ),
    );
  }

  void _fitAll(TravelMapData data, {bool showFeedback = true}) {
    final points = _pointsOf(data);
    if (points.isEmpty) {
      if (showFeedback) {
        _snack('Belum ada lokasi perjalanan untuk ditampilkan.');
      }
      return;
    }
    if (!_mapReady) return;
    if (points.length == 1) {
      _mapController.move(points.first, _singleZoom);
      return;
    }
    _mapController.fitCamera(
      CameraFit.coordinates(
        coordinates: points,
        padding: _fitPadding,
        maxZoom: 15,
      ),
    );
  }

  void _focusPoint(TravelMapPoint point) {
    if (!_mapReady) return;
    final zoom = _mapController.camera.zoom < 6
        ? 8.0
        : _mapController.camera.zoom;
    _mapController.move(LatLng(point.latitude, point.longitude), zoom);
  }

  // ----------------------------------------------------------------- AKSI
  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() {
      _refreshing = true;
      _tileGeneration++;
    });
    _tileError.value = false;

    final result = await _travel.refresh();
    if (!mounted) return;
    setState(() => _refreshing = false);

    final filteredData = TravelMapData.fromNotes(_filterNotes(_travel.notes));
    _fitAll(filteredData, showFeedback: false);

    _snack(
      result.ok
          ? 'Peta diperbarui (${filteredData.locationCount} lokasi ditampilkan).'
          : result.message,
    );
  }

  void _onTileError() {
    if (!mounted || _tileError.value) return;
    _tileError.value = true;
  }

  void _onSelectGroup(TravelMapGroup group) {
    if (!group.isCluster) {
      final point = group.points.first;
      setState(() {
        _selectedNoteId = point.note.id;
        _legendOpen = false;
      });
      _focusPoint(point);
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: kSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => _GroupSheet(
        group: group,
        onSelect: (point) {
          Navigator.pop(sheetContext);
          setState(() {
            _selectedNoteId = point.note.id;
            _legendOpen = false;
          });
          _focusPoint(point);
        },
      ),
    );
  }

  void _openPointDetailSheet(TravelMapPoint point) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: kSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => _NoteSheet(
        point: point,
        country: CountryRepository.instance.byCode(point.note.countryCode),
        onOpenDetail: () {
          Navigator.pop(sheetContext);
          _openNoteDetailPage(point.note.id);
        },
      ),
    );
  }

  void _openNoteDetailPage(int noteId) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            NoteDetailPage(noteId: noteId, viewModel: widget.viewModel),
      ),
    );
  }

  // ----------------------------------------------------------------- BUILD
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _travel,
      builder: (context, _) {
        final loading = _travel.isLoading;
        final allData = loading
            ? TravelMapData.empty
            : TravelMapData.fromNotes(_travel.notes);
        final filteredData = loading
            ? TravelMapData.empty
            : TravelMapData.fromNotes(_filterNotes(_travel.notes));

        // Pastikan titik terpilih masih ada pada data terfilter.
        TravelMapPoint? selectedPoint;
        if (_selectedNoteId != null) {
          for (final p in filteredData.points) {
            if (p.note.id == _selectedNoteId) {
              selectedPoint = p;
              break;
            }
          }
        }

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
                  'World Map',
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
                  _headerSubtitle(allData),
                  key: const Key('world_map_subtitle'),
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
            actions: [
              IconButton(
                key: const Key('world_map_refresh_button'),
                tooltip: 'Muat ulang',
                onPressed: (loading || _refreshing) ? null : _refresh,
                icon: _refreshing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: kDeepTeal,
                        ),
                      )
                    : const Icon(Icons.refresh_rounded, color: kDeepTeal),
              ),
            ],
          ),
          body: loading
              ? const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(color: kOcean),
                      SizedBox(height: 12),
                      Text(
                        'Menyiapkan peta...',
                        style: TextStyle(color: kDeepTeal),
                      ),
                    ],
                  ),
                )
              : _buildMapArea(
                  allData: allData,
                  filteredData: filteredData,
                  selectedPoint: selectedPoint,
                ),
        );
      },
    );
  }

  Widget _buildMapArea({
    required TravelMapData allData,
    required TravelMapData filteredData,
    required TravelMapPoint? selectedPoint,
  }) {
    final options = _options ??= _buildOptions(allData);
    final counts = <_MapStatusFilter, int>{
      _MapStatusFilter.all: allData.locationCount,
      _MapStatusFilter.visited: allData.points
          .where((p) => p.status == TravelStatus.visited)
          .length,
      _MapStatusFilter.wantToVisit: allData.points
          .where((p) => p.status == TravelStatus.wantToVisit)
          .length,
    };

    final hasBottomCard =
        selectedPoint != null ||
        allData.totalNotes == 0 ||
        !allData.hasPoints ||
        !filteredData.hasPoints;
    final controlsBottom = hasBottomCard ? 140.0 : 28.0;

    return SafeArea(
      top: false,
      child: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: options,
            children: [
              if (widget.showTiles)
                TileLayer(
                  key: ValueKey(_tileGeneration),
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.flutter_application_1',
                  errorTileCallback: (tile, error, stackTrace) =>
                      _onTileError(),
                ),
              MarkerLayer(
                markers: [
                  for (final group in filteredData.groups)
                    Marker(
                      point: LatLng(group.latitude, group.longitude),
                      width: 56,
                      height: 56,
                      alignment: Alignment.topCenter,
                      child: GestureDetector(
                        key: Key('map_marker_${group.points.first.note.id}'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _onSelectGroup(group),
                        child: _Pin(
                          group: group,
                          selected: group.points.any(
                            (p) => p.note.id == selectedPoint?.note.id,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              if (widget.showTiles)
                const RichAttributionWidget(
                  alignment: AttributionAlignment.bottomLeft,
                  attributions: [
                    TextSourceAttribution('© OpenStreetMap contributors'),
                  ],
                ),
            ],
          ),

          // Filter status dinamis di atas peta.
          Positioned(
            top: 10,
            left: 12,
            right: 12,
            child: _MapFilterBar(
              selected: _filter,
              counts: counts,
              onSelected: (next) {
                setState(() {
                  _filter = next;
                  _legendOpen = false;
                });
                final nextData = TravelMapData.fromNotes(
                  _filterNotes(_travel.notes),
                );
                if (nextData.hasPoints) {
                  _fitAll(nextData, showFeedback: false);
                }
              },
            ),
          ),

          // Popover legenda ringkas (muncul hanya saat tombol legenda ditekan).
          if (_legendOpen)
            Positioned(
              top: 74,
              right: 12,
              left: 12,
              child: Align(
                alignment: Alignment.topRight,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 300),
                  child: _LegendCard(
                    locationCount: filteredData.locationCount,
                    withoutCoordinates: allData.withoutCoordinates,
                    hasClusters: filteredData.hasClusters,
                    onClose: () => setState(() => _legendOpen = false),
                  ),
                ),
              ),
            ),

          // Tombol kontrol peta bulat di sisi kanan (tidak bertumpuk dengan kartu bawah).
          Positioned(
            right: 14,
            bottom: controlsBottom,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _MapCircleButton(
                  key: const Key('map_fit_all_button'),
                  tooltip: 'Tampilkan semua lokasi',
                  icon: Icons.my_location_rounded,
                  onTap: () => _fitAll(filteredData),
                ),
                const SizedBox(height: 10),
                _MapCircleButton(
                  key: const Key('map_legend_button'),
                  tooltip: 'Legenda peta',
                  icon: Icons.map_outlined,
                  active: _legendOpen,
                  onTap: () => setState(() => _legendOpen = !_legendOpen),
                ),
              ],
            ),
          ),

          // Banner peringatan bila tile peta gagal dimuat.
          Positioned(
            left: 14,
            right: 72,
            bottom: controlsBottom,
            child: ValueListenableBuilder<bool>(
              valueListenable: _tileError,
              builder: (context, failed, _) =>
                  failed ? const _TileErrorBanner() : const SizedBox.shrink(),
            ),
          ),

          // Kartu lokasi terpilih atau Empty State di bagian bawah.
          if (allData.totalNotes == 0)
            const Positioned(
              left: 14,
              right: 14,
              bottom: 16,
              child: _EmptyCard(
                key: Key('map_empty_no_notes'),
                title: 'Belum ada lokasi perjalanan',
                message:
                    'Tambahkan catatan perjalanan melalui My Travel List untuk '
                    'melihat lokasinya di World Map.',
              ),
            )
          else if (!allData.hasPoints)
            const Positioned(
              left: 14,
              right: 14,
              bottom: 16,
              child: _EmptyCard(
                key: Key('map_empty_no_coords'),
                title: 'Belum ada koordinat lokasi',
                message:
                    'Catatan Anda belum memiliki koordinat. Pilih Lokasi Saya '
                    '(GPS) atau Masukkan Manual saat menambah atau mengubah '
                    'catatan.',
              ),
            )
          else if (!filteredData.hasPoints)
            Positioned(
              left: 14,
              right: 14,
              bottom: 16,
              child: _EmptyCard(
                key: const Key('map_empty_filter'),
                title: 'Tidak ada lokasi pada filter ini',
                message:
                    'Belum ada lokasi berkoordinat untuk status '
                    '"${_filter.label}".',
                actionLabel: 'Tampilkan semua',
                onAction: () => setState(() => _filter = _MapStatusFilter.all),
              ),
            )
          else if (selectedPoint != null)
            Positioned(
              left: 14,
              right: 14,
              bottom: 16,
              child: _SelectedLocationCard(
                key: const Key('map_selected_card'),
                point: selectedPoint,
                country: CountryRepository.instance.byCode(
                  selectedPoint.note.countryCode,
                ),
                onTap: () => _openPointDetailSheet(selectedPoint),
                onClose: () => setState(() => _selectedNoteId = null),
              ),
            ),
        ],
      ),
    );
  }
}

// =========================================================== FILTER BAR
class _MapFilterBar extends StatelessWidget {
  final _MapStatusFilter selected;
  final Map<_MapStatusFilter, int> counts;
  final ValueChanged<_MapStatusFilter> onSelected;

  const _MapFilterBar({
    required this.selected,
    required this.counts,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.6);
    return Container(
      height: 52 + (scale - 1.0) * 22,
      decoration: BoxDecoration(
        color: kSurface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kBorder),
        boxShadow: const [
          BoxShadow(color: kShadow, blurRadius: 10, offset: Offset(0, 3)),
        ],
      ),
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(
          dragDevices: {
            PointerDeviceKind.touch,
            PointerDeviceKind.mouse,
            PointerDeviceKind.trackpad,
          },
        ),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          itemCount: _MapStatusFilter.values.length,
          separatorBuilder: (_, _) => const SizedBox(width: 6),
          itemBuilder: (context, index) {
            final item = _MapStatusFilter.values[index];
            final active = item == selected;
            final count = counts[item] ?? 0;

            final IconData? icon = switch (item) {
              _MapStatusFilter.all => null,
              _MapStatusFilter.visited => Icons.check_rounded,
              _MapStatusFilter.wantToVisit => Icons.bookmark_border_rounded,
            };

            return ChoiceChip(
              key: Key('map_filter_${item.name}'),
              selected: active,
              showCheckmark: false,
              onSelected: (_) => onSelected(item),
              avatar: icon == null
                  ? null
                  : Icon(
                      icon,
                      size: 15,
                      color: active
                          ? Colors.white
                          : (item == _MapStatusFilter.visited
                                ? const Color(0xFF3E8E68)
                                : kDeepTeal),
                    ),
              label: Text('${item.label} ($count)'),
              labelStyle: TextStyle(
                color: active ? Colors.white : kDeepTeal,
                fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                fontSize: 12.5,
              ),
              selectedColor: kDeepTeal,
              backgroundColor: kCream,
              side: BorderSide(color: active ? kDeepTeal : kBorder),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 6),
            );
          },
        ),
      ),
    );
  }
}

// =============================================================== MARKER
class _Pin extends StatelessWidget {
  final TravelMapGroup group;
  final bool selected;

  const _Pin({required this.group, this.selected = false});

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(group.status);
    final badge = group.isCluster
        ? Text(
            group.count > 99 ? '99+' : '${group.count}',
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              height: 1,
            ),
          )
        : Icon(_statusIcon(group.status), size: 13, color: color);

    return AnimatedScale(
      scale: selected ? 1.15 : 1.0,
      duration: const Duration(milliseconds: 160),
      child: Stack(
        alignment: Alignment.topCenter,
        clipBehavior: Clip.none,
        children: [
          Icon(
            Icons.location_on_rounded,
            color: color,
            size: 48,
            shadows: const [Shadow(blurRadius: 6, color: Colors.black38)],
          ),
          Positioned(
            top: 8,
            child: Container(
              width: 20,
              height: 20,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: selected ? Border.all(color: kSand, width: 1.5) : null,
              ),
              child: badge,
            ),
          ),
        ],
      ),
    );
  }
}

// ====================================================== KONTROL & LEGENDA
class _MapCircleButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final bool active;

  const _MapCircleButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? kDeepTeal : kSurface,
        shape: CircleBorder(
          side: BorderSide(color: active ? kDeepTeal : kBorder),
        ),
        elevation: 3,
        shadowColor: kShadow,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(
              icon,
              size: 21,
              color: active ? Colors.white : kDeepTeal,
            ),
          ),
        ),
      ),
    );
  }
}

class _LegendCard extends StatelessWidget {
  final int locationCount;
  final int withoutCoordinates;
  final bool hasClusters;
  final VoidCallback onClose;

  const _LegendCard({
    required this.locationCount,
    required this.withoutCoordinates,
    required this.hasClusters,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kSurface.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kBorder),
        boxShadow: const [
          BoxShadow(color: kShadow, blurRadius: 12, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.pin_drop_rounded, color: kOcean, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Lokasi ditampilkan: $locationCount',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: kDeepTeal,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              InkWell(
                onTap: onClose,
                borderRadius: BorderRadius.circular(12),
                child: const Padding(
                  padding: EdgeInsets.all(2),
                  child: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: kTextSecondary,
                  ),
                ),
              ),
            ],
          ),
          if (withoutCoordinates > 0) ...[
            const SizedBox(height: 6),
            Text(
              '$withoutCoordinates catatan belum memiliki koordinat lokasi.',
              style: const TextStyle(
                color: kWarningText,
                fontSize: 11.5,
                height: 1.35,
              ),
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1, color: kBorder),
          ),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _LegendItem(
                color: _statusColor(TravelStatus.visited),
                label: 'Sudah Dikunjungi',
              ),
              _LegendItem(
                color: _statusColor(TravelStatus.wantToVisit),
                label: 'Ingin Dikunjungi',
              ),
            ],
          ),
          if (hasClusters) ...[
            const SizedBox(height: 6),
            const Text(
              'Angka pada marker menandakan beberapa catatan di titik yang sama.',
              style: TextStyle(color: kTextSecondary, fontSize: 11.5),
            ),
          ],
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendItem({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.location_on_rounded, color: color, size: 18),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              color: kDeepTeal,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

// =============================================== KARTU LOKASI TERPILIH
class _SelectedLocationCard extends StatelessWidget {
  final TravelMapPoint point;
  final Country? country;
  final VoidCallback onTap;
  final VoidCallback onClose;

  const _SelectedLocationCard({
    super.key,
    required this.point,
    required this.country,
    required this.onTap,
    required this.onClose,
  });

  String _subtitle() {
    final loc = point.location;
    final countryName = loc.country.trim().isNotEmpty
        ? loc.country.trim()
        : point.note.destination.trim();
    final area = (loc.province?.trim().isNotEmpty ?? false)
        ? loc.province!.trim()
        : (loc.city?.trim().isNotEmpty ?? false)
        ? loc.city!.trim()
        : '';
    if (countryName.isEmpty) return 'Lokasi tidak tersedia';
    if (area.isEmpty || area.toLowerCase() == countryName.toLowerCase()) {
      return countryName;
    }
    return '$countryName • $area';
  }

  @override
  Widget build(BuildContext context) {
    final note = point.note;
    final photos = note.photoBytesList;
    final status = point.status;
    final color = _statusColor(status);

    return Container(
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kBorder),
        boxShadow: const [
          BoxShadow(color: kShadow, blurRadius: 14, offset: Offset(0, 4)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  // Thumbnail foto atau ikon lokasi Coastal Journey.
                  SizedBox(
                    width: 72,
                    height: 72,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: photos.isNotEmpty
                          ? Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.memory(
                                  photos.first,
                                  fit: BoxFit.cover,
                                  cacheWidth: 220,
                                  gaplessPlayback: true,
                                  errorBuilder: (_, _, _) =>
                                      _placeholderThumb(color),
                                ),
                                Positioned(
                                  right: 4,
                                  bottom: 4,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(
                                        alpha: 0.62,
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '${photos.length} Foto',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : _placeholderThumb(color),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                note.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: kDeepTeal,
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            InkWell(
                              key: const Key('map_selected_close_button'),
                              onTap: onClose,
                              borderRadius: BorderRadius.circular(12),
                              child: const Padding(
                                padding: EdgeInsets.all(2),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: kTextMuted,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            CountryFlag(
                              country: country,
                              width: 18,
                              height: 13,
                              radius: 2,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                _subtitle(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: kTextSecondary,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: _statusSoftBg(status),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: color.withValues(alpha: 0.28),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(_statusIcon(status), size: 13, color: color),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  status.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: color,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: kTextSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _placeholderThumb(Color color) {
    return Container(
      color: kSoftSeafoam,
      alignment: Alignment.center,
      child: Icon(Icons.location_on_rounded, color: color, size: 30),
    );
  }
}

// =========================================================== PESAN / INFO
class _EmptyCard extends StatelessWidget {
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _EmptyCard({
    super.key,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kBorder),
        boxShadow: const [
          BoxShadow(color: kShadow, blurRadius: 14, offset: Offset(0, 4)),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const IconTile(icon: Icons.pin_drop_outlined, size: 42, radius: 12),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: kDeepTeal,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: const TextStyle(
                    color: kTextSecondary,
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: onAction,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: kDeepTeal,
                      side: const BorderSide(color: kDeepTeal),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      actionLabel!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TileErrorBanner extends StatelessWidget {
  const _TileErrorBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: kWarningBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kWarningText.withValues(alpha: 0.25)),
      ),
      child: const Row(
        children: [
          Icon(Icons.wifi_off_rounded, color: kWarningText, size: 18),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Gambar peta tidak dapat dimuat. Periksa koneksi internet. '
              'Catatan dan koordinat Anda tetap aman.',
              style: TextStyle(
                fontSize: 12,
                color: kWarningTextDark,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================ BOTTOM SHEET
class _NoteSheet extends StatelessWidget {
  final TravelMapPoint point;
  final Country? country;
  final VoidCallback onOpenDetail;

  const _NoteSheet({
    required this.point,
    required this.country,
    required this.onOpenDetail,
  });

  static String? _text(String? value) {
    final result = value?.trim() ?? '';
    return result.isEmpty ? null : result;
  }

  @override
  Widget build(BuildContext context) {
    final note = point.note;
    final photos = note.photoBytesList;
    final location = point.location;
    final status = point.status;
    final color = _statusColor(status);

    final countryName = _text(location.country) ?? _text(note.destination);
    final place = _text(location.placeName);
    final city = _text(location.city);
    final province = _text(location.province);
    final address = _text(location.address);
    final noAddressInfo =
        place == null && city == null && province == null && address == null;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (photos.isNotEmpty) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  height: 140,
                  width: double.infinity,
                  child: Image.memory(
                    photos.first,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => Container(
                      color: kSoftSeafoam,
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.broken_image_outlined,
                        color: kOcean,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                CountryFlag(country: country, width: 28, height: 20, radius: 4),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    note.title,
                    style: const TextStyle(
                      color: kDeepTeal,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      height: 1.25,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                SoftChip(
                  icon: _statusIcon(status),
                  label: status.label,
                  background: _statusSoftBg(status),
                  foreground: color,
                ),
                SoftChip(
                  icon: _sourceIcon(point.method),
                  label: point.method.label,
                  background: kSoftSand,
                  foreground: kDeepTeal,
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1, color: kBorder),
            if (countryName != null) _InfoRow('Negara', countryName),
            if (place != null) _InfoRow('Nama tempat', place),
            if (city != null) _InfoRow('Kota', city),
            if (province != null) _InfoRow('Provinsi', province),
            if (address != null) _InfoRow('Alamat', address),
            if (noAddressInfo) const _InfoRow('Alamat', null),
            _InfoRow(
              'Koordinat',
              '${_coord(point.latitude)}, ${_coord(point.longitude)}',
            ),
            _InfoRow('Sumber lokasi', point.method.label),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('map_sheet_open_detail_button'),
                onPressed: onOpenDetail,
                style: FilledButton.styleFrom(
                  backgroundColor: kDeepTeal,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
                icon: const Icon(Icons.article_outlined),
                label: const Text(
                  'Lihat Detail Catatan',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupSheet extends StatelessWidget {
  final TravelMapGroup group;
  final ValueChanged<TravelMapPoint> onSelect;
  const _GroupSheet({required this.group, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.55;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${group.count} catatan di lokasi ini',
              style: const TextStyle(
                color: kDeepTeal,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '${_coord(group.latitude)}, ${_coord(group.longitude)}',
              style: const TextStyle(color: kTextSecondary, fontSize: 12.5),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: group.points.length,
                separatorBuilder: (_, _) =>
                    const Divider(height: 1, color: kBorder),
                itemBuilder: (context, index) {
                  final point = group.points[index];
                  final color = _statusColor(point.status);
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    onTap: () => onSelect(point),
                    leading: Icon(
                      Icons.location_on_rounded,
                      color: color,
                      size: 30,
                    ),
                    title: Text(
                      point.note.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: kDeepTeal,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      '${point.status.label} · ${point.method.label}',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                    trailing: Icon(
                      _sourceIcon(point.method),
                      size: 18,
                      color: kTextSecondary,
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

class _InfoRow extends StatelessWidget {
  final String label;
  final String? value;
  const _InfoRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(color: kTextSecondary, fontSize: 13),
            ),
          ),
          Expanded(
            child: Text(
              value ?? 'Tidak tersedia',
              style: TextStyle(
                color: value == null ? kTextMuted : kDeepTeal,
                fontSize: 13.5,
                height: 1.35,
                fontWeight: value == null ? FontWeight.w400 : FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
