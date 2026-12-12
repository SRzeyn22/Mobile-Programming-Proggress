import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';

import '../model/travel_note.dart';
import '../viewmodel/country_repository.dart';
import '../viewmodel/favorite_service.dart';
import '../viewmodel/travel_viewmodel.dart';
import '../widgets/app_colors.dart';
import '../widgets/state_message.dart';
import '../widgets/travel_card.dart';
import '../widgets/travel_stats_card.dart';
import 'note_detail.dart';
import 'note_form.dart';

enum _TravelStatusFilter {
  all('Semua'),
  wantToVisit('Ingin Dikunjungi'),
  visited('Sudah Dikunjungi');

  final String label;
  const _TravelStatusFilter(this.label);
}

enum _TravelSort {
  newest('Terbaru'),
  titleAsc('Judul (A–Z)'),
  plannedDate('Tanggal Rencana');

  final String label;
  const _TravelSort(this.label);
}

/// Halaman My Travel List: CRUD catatan perjalanan (Modul XIII) + statistik.
class TravelList extends StatefulWidget {
  final TravelViewModel? viewModel;
  final DateTime Function()? clock;

  const TravelList({super.key, this.viewModel, this.clock});

  @override
  State<TravelList> createState() => _TravelListState();
}

class _TravelListState extends State<TravelList> {
  TravelViewModel get _vm => widget.viewModel ?? TravelViewModel.instance;
  _TravelStatusFilter _statusFilter = _TravelStatusFilter.all;
  _TravelSort _sort = _TravelSort.newest;

  @override
  void initState() {
    super.initState();
    if (widget.viewModel == null) {
      _vm.init();
      FavoriteService.instance.load();
      _warmUpCountries();
    }
  }

  /// Data negara dipakai untuk menampilkan bendera pada kartu.
  Future<void> _warmUpCountries() async {
    try {
      await CountryRepository.instance.load();
    } catch (_) {
      // Tanpa data negara, kartu memakai ikon pengganti bendera.
    }
    if (!mounted) return;
    setState(() {});
  }

  void _showResult(TravelResult result) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor: result.ok ? kGreen : kRed,
        ),
      );
  }

  Future<void> _openForm({TravelNote? existing}) async {
    final draft = await Navigator.push<TravelNote>(
      context,
      MaterialPageRoute(builder: (_) => NoteFormPage(existing: existing)),
    );
    if (draft == null || !mounted) return;
    final result = existing == null
        ? await _vm.create(draft)
        : await _vm.update(draft);
    _showResult(result);
  }

  Future<void> _confirmDelete(TravelNote note) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus catatan?'),
        content: Text('Catatan "${note.title}" akan dihapus dari daftar.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: kRed),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    _showResult(await _vm.delete(note));
  }

  Future<void> _refresh() async {
    _showResult(await _vm.refresh());
  }

  List<TravelNote> _applyFilterAndSort(List<TravelNote> notes) {
    final filtered = switch (_statusFilter) {
      _TravelStatusFilter.all => List<TravelNote>.of(notes),
      _TravelStatusFilter.wantToVisit =>
        notes.where((n) => n.status == TravelStatus.wantToVisit).toList(),
      _TravelStatusFilter.visited =>
        notes.where((n) => n.status == TravelStatus.visited).toList(),
    };

    switch (_sort) {
      case _TravelSort.newest:
        return filtered;
      case _TravelSort.titleAsc:
        filtered.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
        return filtered;
      case _TravelSort.plannedDate:
        filtered.sort((a, b) {
          final da = a.plannedVisitDate;
          final db = b.plannedVisitDate;
          if (da == null && db == null) return 0;
          if (da == null) return 1;
          if (db == null) return -1;
          return da.compareTo(db);
        });
        return filtered;
    }
  }

  String _headerSubtitle(List<TravelNote> notes) {
    if (_vm.isLoading) return 'Memuat perjalanan...';
    if (notes.isEmpty) return 'Belum ada perjalanan';
    final visited = _vm.stats.visitedCountries;
    return '${notes.length} Perjalanan · $visited dikunjungi';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final busy = _vm.isLoading || _vm.isSaving;
        final notes = _vm.notes;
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
                  'My Travel List',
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
                  _headerSubtitle(notes),
                  key: const Key('travel_list_subtitle'),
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
                tooltip: 'Peta dunia',
                onPressed: () => Navigator.pushNamed(context, '/map'),
                icon: const Icon(Icons.map_outlined, color: kDeepTeal),
              ),
              IconButton(
                tooltip: 'Muat ulang',
                onPressed: busy ? null : _refresh,
                icon: const Icon(Icons.refresh_rounded, color: kDeepTeal),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            key: const Key('travel_add_fab'),
            onPressed: busy ? null : () => _openForm(),
            backgroundColor: kDeepTeal,
            foregroundColor: Colors.white,
            elevation: 3,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            icon: const Icon(Icons.add_rounded),
            label: const Text(
              'Tambah',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          body: SafeArea(
            child: Column(
              children: [
                if (_vm.isSaving) const LinearProgressIndicator(minHeight: 3),
                Expanded(child: _buildBody()),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBody() {
    if (_vm.isLoading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: kOcean),
            SizedBox(height: 12),
            Text(
              'Memuat catatan perjalanan...',
              style: TextStyle(color: kDeepTeal),
            ),
          ],
        ),
      );
    }

    final notes = _vm.notes;
    final warning = _vm.storageWarning;
    final counts = <_TravelStatusFilter, int>{
      _TravelStatusFilter.all: notes.length,
      _TravelStatusFilter.wantToVisit: notes
          .where((n) => n.status == TravelStatus.wantToVisit)
          .length,
      _TravelStatusFilter.visited: notes
          .where((n) => n.status == TravelStatus.visited)
          .length,
    };
    final visibleNotes = _applyFilterAndSort(notes);

    return RefreshIndicator(
      onRefresh: _refresh,
      child: CustomScrollView(
        key: const Key('travel_list_scroll_view'),
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _StatusFilterBar(
                    selected: _statusFilter,
                    counts: counts,
                    onSelected: (value) =>
                        setState(() => _statusFilter = value),
                  ),
                  const SizedBox(height: 12),
                  TravelStatsCard(stats: _vm.stats, showTitle: false),
                  const SizedBox(height: 12),
                  if (warning != null)
                    _InfoBanner(text: warning, isWarning: true),
                  const SizedBox(height: 6),
                  _SectionSortHeader(
                    count: visibleNotes.length,
                    sort: _sort,
                    onSortChanged: (value) => setState(() => _sort = value),
                  ),
                ],
              ),
            ),
          ),
          if (notes.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 96),
              sliver: SliverToBoxAdapter(
                child: StateMessage(
                  icon: Icons.luggage_outlined,
                  title: 'Belum ada catatan',
                  message:
                      'Ketuk tombol Tambah untuk membuat catatan perjalanan, atau '
                      'tampilkan kembali contoh daftar Holiday.',
                  buttonText: 'Tampilkan contoh Holiday',
                  onPressed: () async => _showResult(await _vm.restoreSample()),
                ),
              ),
            )
          else if (visibleNotes.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 96),
              sliver: SliverToBoxAdapter(
                child: StateMessage(
                  icon: Icons.filter_list_off_rounded,
                  title: 'Tidak ada perjalanan',
                  message:
                      'Belum ada catatan pada filter "${_statusFilter.label}".',
                  buttonText: 'Tampilkan semua',
                  onPressed: () =>
                      setState(() => _statusFilter = _TravelStatusFilter.all),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
              sliver: SliverList.builder(
                itemCount: visibleNotes.length,
                itemBuilder: (context, index) {
                  final note = visibleNotes[index];
                  return RepaintBoundary(
                    child: TravelCard(
                      key: ValueKey(note.id),
                      note: note,
                      country: CountryRepository.instance.byCode(
                        note.countryCode,
                      ),
                      enabled: !_vm.isSaving,
                      clock: widget.clock,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => NoteDetailPage(
                            noteId: note.id,
                            viewModel: widget.viewModel,
                            clock: widget.clock,
                          ),
                        ),
                      ),
                      onEdit: () => _openForm(existing: note),
                      onDelete: () => _confirmDelete(note),
                      onToggleStatus: () async =>
                          _showResult(await _vm.toggleStatus(note)),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _StatusFilterBar extends StatelessWidget {
  final _TravelStatusFilter selected;
  final Map<_TravelStatusFilter, int> counts;
  final ValueChanged<_TravelStatusFilter> onSelected;

  const _StatusFilterBar({
    required this.selected,
    required this.counts,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.6);
    return SizedBox(
      height: 44 + (scale - 1.0) * 24,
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
          itemCount: _TravelStatusFilter.values.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final filter = _TravelStatusFilter.values[index];
            final isSelected = filter == selected;
            final count = counts[filter] ?? 0;
            return ChoiceChip(
              key: Key('travel_filter_${filter.name}'),
              label: Text('${filter.label} ($count)'),
              selected: isSelected,
              showCheckmark: false,
              onSelected: (_) => onSelected(filter),
              labelStyle: TextStyle(
                color: isSelected ? Colors.white : kDeepTeal,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                fontSize: 12.5,
              ),
              selectedColor: kDeepTeal,
              backgroundColor: kSurface,
              side: BorderSide(color: isSelected ? kDeepTeal : kBorder),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            );
          },
        ),
      ),
    );
  }
}

class _SectionSortHeader extends StatelessWidget {
  final int count;
  final _TravelSort sort;
  final ValueChanged<_TravelSort> onSortChanged;

  const _SectionSortHeader({
    required this.count,
    required this.sort,
    required this.onSortChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                const TextSpan(
                  text: 'Daftar Perjalanan ',
                  style: TextStyle(
                    color: kDeepTeal,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                TextSpan(
                  text: '($count Catatan)',
                  style: const TextStyle(
                    color: kTextSecondary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          flex: 0,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 165),
            child: PopupMenuButton<_TravelSort>(
              key: const Key('travel_sort_button'),
              tooltip: 'Urutkan daftar perjalanan',
              initialValue: sort,
              onSelected: onSortChanged,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: kBorder),
              ),
              itemBuilder: (context) => [
                for (final option in _TravelSort.values)
                  PopupMenuItem<_TravelSort>(
                    value: option,
                    child: Row(
                      children: [
                        Icon(
                          option == sort
                              ? Icons.check_rounded
                              : Icons.sort_rounded,
                          size: 18,
                          color: option == sort ? kDeepTeal : kTextMuted,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            option.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: kDeepTeal,
                              fontSize: 13.5,
                              fontWeight: option == sort
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: kSurface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: kBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        sort.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: kDeepTeal,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.arrow_downward_rounded,
                      size: 14,
                      color: kDeepTeal,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _InfoBanner extends StatelessWidget {
  final String text;
  final bool isWarning;
  const _InfoBanner({required this.text, this.isWarning = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isWarning ? kErrorBackground : kWarningBackground,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isWarning
                ? Icons.warning_amber_rounded
                : Icons.info_outline_rounded,
            size: 20,
            color: isWarning ? kErrorText : kWarningText,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: isWarning ? kErrorTextDark : kWarningTextDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
