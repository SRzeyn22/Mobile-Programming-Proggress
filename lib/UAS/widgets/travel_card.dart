import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../model/country.dart';
import '../model/travel_note.dart';
import 'app_colors.dart';
import 'country_flag.dart';
import 'location_detail_sheet.dart';
import 'multi_date_calendar_picker.dart';
import 'photo_strip.dart';

enum _TravelCardAction { viewDetail, edit, locationDetail, delete }

/// Kartu satu catatan perjalanan bergaya Coastal Journey:
/// judul, menu tindakan tiga titik, bendera + negara/wilayah, status pill
/// bertitik, preview foto dua kolom + badge jumlah foto, informasi jadwal/
/// pengingat atau tanggal aktual, kotak catatan krem lembut, serta tombol aksi
/// perubahan status.
class TravelCard extends StatelessWidget {
  final TravelNote note;
  final Country? country;
  final VoidCallback? onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onToggleStatus;
  final bool enabled;
  final DateTime Function()? clock;

  const TravelCard({
    super.key,
    required this.note,
    required this.country,
    this.onTap,
    required this.onEdit,
    required this.onDelete,
    required this.onToggleStatus,
    this.enabled = true,
    this.clock,
  });

  static const Color _wantPillBg = Color(0xFFF6ECDD);
  static const Color _wantPillFg = Color(0xFF9A5B32);
  static const Color _noteBoxBg = Color(0xFFF7F3EA);

  String _locationSubtitle() {
    final dest = note.destination.trim();
    if (dest.isEmpty) return 'Destinasi belum dipilih';
    final sub = _subLocation(dest);
    return sub == null ? dest : '$dest • $sub';
  }

  String? _subLocation(String destination) {
    final province = note.location?.province?.trim() ?? '';
    if (province.isNotEmpty &&
        province.toLowerCase() != destination.toLowerCase()) {
      return province;
    }
    final city = note.location?.city?.trim() ?? '';
    if (city.isNotEmpty && city.toLowerCase() != destination.toLowerCase()) {
      return city;
    }
    return null;
  }

  void _handleMenuAction(BuildContext context, _TravelCardAction action) {
    switch (action) {
      case _TravelCardAction.viewDetail:
        onTap?.call();
      case _TravelCardAction.edit:
        onEdit();
      case _TravelCardAction.locationDetail:
        showLocationDetail(context, note: note, country: country);
      case _TravelCardAction.delete:
        onDelete();
    }
  }

  @override
  Widget build(BuildContext context) {
    final photos = note.photoBytesList;
    final visited = note.status == TravelStatus.visited;
    final now = (clock ?? DateTime.now)();
    final activeReminderCount = activeSchedulableReminders(
      note,
      now: now,
    ).length;

    final scheduleItems = <Widget>[
      if (!visited && note.plannedVisitDate != null)
        _MetaItem(
          icon: Icons.calendar_today_outlined,
          label:
              'Rencana: ${formatIndonesianShortDate(note.plannedVisitDate!)}',
          color: kDeepTeal,
        ),
      if (!visited && activeReminderCount > 0) ...[
        _MetaItem(
          icon: Icons.notifications_active_outlined,
          label: '$activeReminderCount pengingat',
          color: kDeepTeal,
        ),
        _MetaItem(
          icon: Icons.schedule_rounded,
          label: 'Pukul ${note.formattedReminderTimeDisplay}',
          color: kOcean,
        ),
      ],
      if (visited && note.actualVisitDate != null)
        _MetaItem(
          icon: Icons.event_available_rounded,
          label:
              'Dikunjungi: ${formatIndonesianShortDate(note.actualVisitDate!)}',
          color: kGreen,
        ),
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kBorder),
        boxShadow: const [
          BoxShadow(color: kShadow, blurRadius: 12, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              key: Key('travel_card_body_${note.id}'),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 10, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Baris 1: Judul perjalanan + menu tindakan tiga titik.
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              note.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: kDeepTeal,
                                fontWeight: FontWeight.w800,
                                fontSize: 17,
                                height: 1.25,
                              ),
                            ),
                          ),
                        ),
                        PopupMenuButton<_TravelCardAction>(
                          key: Key('travel_card_menu_${note.id}'),
                          tooltip: 'Menu tindakan',
                          enabled: enabled,
                          padding: EdgeInsets.zero,
                          iconSize: 22,
                          icon: const Icon(
                            Icons.more_horiz_rounded,
                            color: kTextMuted,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: const BorderSide(color: kBorder),
                          ),
                          onSelected: (action) =>
                              _handleMenuAction(context, action),
                          itemBuilder: (context) => [
                            if (onTap != null)
                              const PopupMenuItem<_TravelCardAction>(
                                value: _TravelCardAction.viewDetail,
                                child: _MenuRow(
                                  icon: Icons.visibility_outlined,
                                  label: 'Lihat Detail',
                                  color: kDeepTeal,
                                ),
                              ),
                            const PopupMenuItem<_TravelCardAction>(
                              value: _TravelCardAction.edit,
                              child: _MenuRow(
                                icon: Icons.edit_outlined,
                                label: 'Ubah',
                                color: kDeepTeal,
                              ),
                            ),
                            if (note.hasCountry)
                              const PopupMenuItem<_TravelCardAction>(
                                value: _TravelCardAction.locationDetail,
                                child: _MenuRow(
                                  icon: Icons.place_outlined,
                                  label: 'Detail Lokasi',
                                  color: kDeepTeal,
                                ),
                              ),
                            const PopupMenuItem<_TravelCardAction>(
                              value: _TravelCardAction.delete,
                              child: _MenuRow(
                                icon: Icons.delete_outline_rounded,
                                label: 'Hapus',
                                color: kRed,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    // Baris 2: Bendera + negara & wilayah.
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Row(
                        children: [
                          CountryFlag(
                            country: country,
                            width: 22,
                            height: 15,
                            radius: 3,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _locationSubtitle(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: kTextSecondary,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Baris 3: Status pill dengan indikator titik.
                    _StatusPill(
                      label: note.status.label,
                      dotColor: visited ? kGreen : kCoral,
                      background: visited ? kSoftGreen : _wantPillBg,
                      foreground: visited ? kGreen : _wantPillFg,
                      borderColor: (visited ? kGreen : kCoral).withValues(
                        alpha: 0.28,
                      ),
                    ),
                    // Preview foto perjalanan 2 kolom + badge jumlah foto.
                    if (photos.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: _PhotoPreviewGrid(photos: photos),
                      ),
                    ],
                    // Jadwal rencana & pengingat / tanggal kunjungan aktual.
                    if (scheduleItems.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Wrap(
                          spacing: 14,
                          runSpacing: 6,
                          children: scheduleItems,
                        ),
                      ),
                    ],
                    // Kotak catatan dengan latar krem lembut.
                    if (note.description.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: _noteBoxBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: kBorder.withValues(alpha: 0.75),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 1),
                                child: Icon(
                                  Icons.edit_note_rounded,
                                  size: 17,
                                  color: kTextSecondary,
                                ),
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text.rich(
                                  TextSpan(
                                    children: [
                                      const TextSpan(
                                        text: 'Catatan: ',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: kDeepTeal,
                                        ),
                                      ),
                                      TextSpan(text: note.description),
                                    ],
                                  ),
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    height: 1.4,
                                    color: kTextBody,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          // Tombol aksi perubahan status sesuai kondisi perjalanan.
          if (visited) ...[
            const Divider(height: 1, color: kBorder),
            Material(
              color: Colors.transparent,
              child: InkWell(
                key: Key('travel_card_toggle_${note.id}'),
                onTap: enabled ? onToggleStatus : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 16,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.undo_rounded,
                        size: 17,
                        color: enabled ? kDeepTeal : kTextMuted,
                      ),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          'Pindahkan ke Ingin Dikunjungi',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: enabled ? kDeepTeal : kTextMuted,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ] else
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 14),
              child: Material(
                color: kSurface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: const BorderSide(color: kBorder),
                ),
                child: InkWell(
                  key: Key('travel_card_toggle_${note.id}'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: enabled ? onToggleStatus : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 9,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.check_rounded,
                          size: 17,
                          color: enabled ? kDeepTeal : kTextMuted,
                        ),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            'Tandai Sudah Dikunjungi',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: enabled ? kDeepTeal : kTextMuted,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _MenuRow({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String label;
  final Color dotColor;
  final Color background;
  final Color foreground;
  final Color borderColor;

  const _StatusPill({
    required this.label,
    required this.dotColor,
    required this.background,
    required this.foreground,
    required this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: foreground,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _MetaItem({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _PhotoPreviewGrid extends StatelessWidget {
  final List<Uint8List> photos;

  const _PhotoPreviewGrid({required this.photos});

  @override
  Widget build(BuildContext context) {
    final badgeText = '${photos.length} Foto';
    if (photos.length == 1) {
      return _PhotoTile(
        bytes: photos[0],
        height: 146,
        badgeText: badgeText,
        onTap: () => showPhotoViewer(context, photos, 0),
      );
    }
    return Row(
      children: [
        Expanded(
          child: _PhotoTile(
            bytes: photos[0],
            height: 132,
            onTap: () => showPhotoViewer(context, photos, 0),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _PhotoTile(
            bytes: photos[1],
            height: 132,
            badgeText: badgeText,
            onTap: () => showPhotoViewer(context, photos, 1),
          ),
        ),
      ],
    );
  }
}

class _PhotoTile extends StatelessWidget {
  final Uint8List bytes;
  final double height;
  final String? badgeText;
  final VoidCallback onTap;

  const _PhotoTile({
    required this.bytes,
    required this.height,
    this.badgeText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(
                bytes,
                fit: BoxFit.cover,
                cacheWidth: 480,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => Container(
                  color: kSoftSeafoam,
                  alignment: Alignment.center,
                  child: const Icon(Icons.broken_image_outlined, color: kOcean),
                ),
              ),
            ),
            if (badgeText != null)
              Positioned(
                right: 8,
                bottom: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.62),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    badgeText!,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
