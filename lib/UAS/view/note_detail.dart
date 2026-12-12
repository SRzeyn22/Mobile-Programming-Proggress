import 'package:flutter/material.dart';

import '../model/travel_note.dart';
import '../viewmodel/country_repository.dart';
import '../viewmodel/travel_viewmodel.dart';
import '../widgets/app_colors.dart';
import '../widgets/country_flag.dart';
import '../widgets/multi_date_calendar_picker.dart';
import '../widgets/photo_strip.dart';
import '../widgets/state_message.dart';
import '../widgets/ui_parts.dart';

/// Halaman detail (hanya baca) satu catatan perjalanan.
///
/// Catatan dicari berdasarkan [noteId] langsung dari [TravelViewModel],
/// sehingga selalu menampilkan data terbaru dan aman bila catatan sudah
/// dihapus. Dibuka dari World Map lewat tombol "Lihat Detail Catatan".
class NoteDetailPage extends StatelessWidget {
  final int noteId;
  final TravelViewModel? viewModel;
  final DateTime Function()? clock;

  const NoteDetailPage({
    super.key,
    required this.noteId,
    this.viewModel,
    this.clock,
  });

  static TravelNote? _find(List<TravelNote> notes, int id) {
    for (final note in notes) {
      if (note.id == id) return note;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final vm = viewModel ?? TravelViewModel.instance;
    return ListenableBuilder(
      listenable: vm,
      builder: (context, _) {
        final note = _find(vm.notes, noteId);
        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Detail Catatan',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          body: note == null
              ? const StateMessage(
                  icon: Icons.search_off_rounded,
                  title: 'Catatan tidak ditemukan',
                  message:
                      'Catatan ini mungkin sudah dihapus dari My Travel List.',
                )
              : _NoteDetailBody(note: note, clock: clock),
        );
      },
    );
  }
}

class _NoteDetailBody extends StatelessWidget {
  final TravelNote note;
  final DateTime Function()? clock;
  const _NoteDetailBody({required this.note, this.clock});

  @override
  Widget build(BuildContext context) {
    final photos = note.photoBytesList;
    final visited = note.status == TravelStatus.visited;
    final location = note.location;
    final country = CountryRepository.instance.byCode(note.countryCode);

    final place = location?.placeName;
    final city = location?.city;
    final province = location?.province;
    final address = location?.address;
    final hasCoordinates = location?.hasCoordinates ?? false;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          if (photos.isNotEmpty) ...[
            PhotoStrip(photos: photos, height: 180),
            const SizedBox(height: 14),
          ],
          Text(
            note.title,
            style: const TextStyle(
              color: kDeepTeal,
              fontSize: 22,
              fontWeight: FontWeight.w800,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              CountryFlag(country: country, width: 28, height: 20, radius: 4),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  note.destination.isEmpty
                      ? 'Destinasi belum dipilih'
                      : note.destination,
                  style: const TextStyle(
                    color: kTextSecondary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SoftChip(
                icon: visited
                    ? Icons.check_circle_rounded
                    : Icons.bookmark_rounded,
                label: note.status.label,
                background: visited ? kSoftGreen : kSoftSeafoam,
                foreground: visited ? kGreen : kDeepTeal,
              ),
              if (location != null)
                SoftChip(
                  icon: location.method == LocationMethod.detect
                      ? Icons.my_location_rounded
                      : Icons.search_rounded,
                  label: location.method.label,
                  background: kSoftSand,
                  foreground: kDeepTeal,
                ),
            ],
          ),
          const SizedBox(height: 16),
          _Section(
            title: 'Catatan',
            child: Text(
              note.description.isEmpty
                  ? 'Tidak ada deskripsi.'
                  : note.description,
              style: TextStyle(
                fontSize: 14,
                height: 1.5,
                color: note.description.isEmpty ? kTextMuted : kTextBody,
              ),
            ),
          ),
          const SizedBox(height: 12),
          _ScheduleDetailSection(note: note, now: (clock ?? DateTime.now)()),
          const SizedBox(height: 12),
          _Section(
            title: 'Lokasi',
            child: location == null
                ? const Text(
                    'Catatan ini dibuat sebelum detail lokasi tersedia. '
                    'Ubah catatan di My Travel List untuk menambahkan lokasi.',
                    style: TextStyle(
                      color: kTextSecondary,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  )
                : Column(
                    children: [
                      if (place != null) _Row('Nama tempat', place),
                      if (city != null) _Row('Kota', city),
                      if (province != null) _Row('Provinsi', province),
                      if (address != null) _Row('Alamat', address),
                      if (place == null &&
                          city == null &&
                          province == null &&
                          address == null)
                        const _Row('Alamat', null),
                      _Row(
                        'Latitude',
                        hasCoordinates
                            ? location.latitude?.toStringAsFixed(6)
                            : null,
                      ),
                      _Row(
                        'Longitude',
                        hasCoordinates
                            ? location.longitude?.toStringAsFixed(6)
                            : null,
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final Widget child;
  const _Section({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: cardDecoration(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: kDeepTeal,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _ScheduleDetailSection extends StatelessWidget {
  final TravelNote note;
  final DateTime now;
  const _ScheduleDetailSection({required this.note, required this.now});

  @override
  Widget build(BuildContext context) {
    final visited = note.status == TravelStatus.visited;
    final activeReminders = activeSchedulableReminders(note, now: now);
    final activeSet = activeReminders.toSet();

    final IconData statusIcon;
    final String statusLabel;
    final Color statusBg;
    final Color statusFg;

    if (visited) {
      statusIcon = Icons.notifications_off_outlined;
      statusLabel = 'Nonaktif — perjalanan sudah dikunjungi';
      statusBg = kSoftSand;
      statusFg = kTextSecondary;
    } else if (activeReminders.isNotEmpty) {
      statusIcon = Icons.notifications_active_rounded;
      statusLabel =
          'Aktif terjadwal pukul ${note.formattedReminderTimeDisplay}';
      statusBg = kSoftSeafoam;
      statusFg = kDeepTeal;
    } else if (note.reminderDates.isEmpty) {
      statusIcon = Icons.notifications_none_rounded;
      statusLabel = 'Belum ada pengingat yang diatur';
      statusBg = kSoftSand;
      statusFg = kTextSecondary;
    } else if (note.plannedVisitDate == null) {
      statusIcon = Icons.notifications_off_outlined;
      statusLabel = 'Nonaktif — tanggal rencana belum ditentukan';
      statusBg = kSoftSand;
      statusFg = kTextSecondary;
    } else {
      statusIcon = Icons.notifications_off_outlined;
      statusLabel = 'Tidak ada pengingat mendatang yang dapat dijadwalkan';
      statusBg = kSoftSand;
      statusFg = kTextSecondary;
    }

    return _Section(
      title: 'Jadwal & Pengingat',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Row(
            'Tanggal rencana',
            note.plannedVisitDate == null
                ? null
                : formatIndonesianDate(note.plannedVisitDate!),
            fallback: 'Belum ditentukan',
          ),
          if (note.actualVisitDate != null)
            _Row('Tanggal aktual', formatIndonesianDate(note.actualVisitDate!)),
          if (note.reminderDates.isNotEmpty)
            _Row('Waktu pengingat', note.formattedReminderTime),
          const SizedBox(height: 6),
          const Text(
            'Status pengingat',
            style: TextStyle(color: kTextSecondary, fontSize: 13),
          ),
          const SizedBox(height: 6),
          Container(
            key: const Key('detail_reminder_status'),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: statusBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(statusIcon, size: 16, color: statusFg),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    statusLabel,
                    style: TextStyle(
                      color: statusFg,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (note.reminderDates.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text(
              'Tanggal pengingat',
              style: TextStyle(color: kTextSecondary, fontSize: 13),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final date in note.reminderDates)
                  SoftChip(
                    icon: (!visited && activeSet.contains(date))
                        ? Icons.event_available_rounded
                        : Icons.event_busy_outlined,
                    label: formatIndonesianDate(date),
                    background: (!visited && activeSet.contains(date))
                        ? kSoftSeafoam
                        : kSoftSand,
                    foreground: (!visited && activeSet.contains(date))
                        ? kDeepTeal
                        : kTextSecondary,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final String label;
  final String? value;
  final String fallback;
  const _Row(this.label, this.value, {this.fallback = 'Tidak tersedia'});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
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
              value ?? fallback,
              style: TextStyle(
                color: value == null ? kTextMuted : kDeepTeal,
                fontSize: 14,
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
