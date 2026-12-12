import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart';

import '../model/travel_note.dart';
import '../viewmodel/travel_notification_service.dart';
import 'app_colors.dart';
import 'ui_parts.dart';

const List<String> _indonesianMonths = <String>[
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];

const List<String> _indonesianShortMonths = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

const List<String> _indonesianWeekdays = <String>[
  'Sen',
  'Sel',
  'Rab',
  'Kam',
  'Jum',
  'Sab',
  'Min',
];

/// Memformat tanggal kalender ke format Indonesia lengkap, mis. `15 Desember 2026`.
String formatIndonesianDate(DateTime date) {
  final d = TravelNote.normalizeDate(date);
  return '${d.day} ${_indonesianMonths[d.month - 1]} ${d.year}';
}

/// Memformat tanggal kalender ke format Indonesia ringkas, mis. `15 Des 2026`.
String formatIndonesianShortDate(DateTime date) {
  final d = TravelNote.normalizeDate(date);
  return '${d.day} ${_indonesianShortMonths[d.month - 1]} ${d.year}';
}

/// Memformat bulan dan tahun dalam bahasa Indonesia, mis. `Desember 2026`.
String formatIndonesianMonthYear(DateTime date) {
  return '${_indonesianMonths[date.month - 1]} ${date.year}';
}

/// Mengembalikan tanggal kalender paling awal yang masih boleh dipilih sebagai
/// pengingat berdasarkan waktu lokal [now] dan waktu pengingat pilihan pengguna
/// (`reminderHour`, `reminderMinute`, `reminderSecond`, default `09:00:00`).
///
/// Jika waktu lokal [now] sudah mencapai atau melewati waktu pengingat hari
/// ini, tanggal hari ini tidak lagi dapat dipilih sehingga tanggal paling awal
/// adalah besok.
DateTime earliestSelectableReminderDate(
  DateTime now, {
  int reminderHour = TravelNotificationService.defaultReminderHour,
  int reminderMinute = TravelNotificationService.defaultReminderMinute,
  int reminderSecond = TravelNotificationService.defaultReminderSecond,
}) {
  final today = DateTime(now.year, now.month, now.day);
  final todayCutoff = DateTime(
    now.year,
    now.month,
    now.day,
    TravelNote.clampReminderHour(reminderHour),
    TravelNote.clampReminderMinute(reminderMinute),
    TravelNote.clampReminderSecond(reminderSecond),
  );
  return now.isBefore(todayCutoff)
      ? today
      : DateTime(today.year, today.month, today.day + 1);
}

/// Memeriksa apakah [day] valid untuk dipilih sebagai tanggal pengingat:
/// 1. [plannedVisitDate] harus sudah ditentukan.
/// 2. [day] harus >= [earliestSelectableReminderDate] terhadap waktu pengingat
///    yang dipilih (masa mendatang & hari ini hanya boleh bila waktunya belum
///    lewat).
/// 3. [day] harus lebih awal daripada [plannedVisitDate].
bool isReminderDateSelectable({
  required DateTime day,
  required DateTime? plannedVisitDate,
  required DateTime now,
  int reminderHour = TravelNotificationService.defaultReminderHour,
  int reminderMinute = TravelNotificationService.defaultReminderMinute,
  int reminderSecond = TravelNotificationService.defaultReminderSecond,
}) {
  if (plannedVisitDate == null) return false;
  final normalizedDay = TravelNote.normalizeDate(day);
  final plannedDay = TravelNote.normalizeDate(plannedVisitDate);
  final earliest = earliestSelectableReminderDate(
    now,
    reminderHour: reminderHour,
    reminderMinute: reminderMinute,
    reminderSecond: reminderSecond,
  );
  return !normalizedDay.isBefore(earliest) &&
      normalizedDay.isBefore(plannedDay);
}

/// Mengembalikan daftar tanggal pengingat pada [note] yang benar-benar memenuhi
/// seluruh aturan penjadwalan terhadap waktu lokal [now] dan waktu pengingat
/// catatan (`note.reminderHour/Minute/Second`):
/// - status [TravelStatus.wantToVisit]
/// - `plannedVisitDate` sudah ditentukan
/// - berada di masa mendatang (hari ini hanya bila waktunya belum lewat)
/// - lebih awal daripada `plannedVisitDate`
List<DateTime> activeSchedulableReminders(TravelNote note, {DateTime? now}) {
  if (note.status != TravelStatus.wantToVisit) return const [];
  final planned = note.plannedVisitDate;
  if (planned == null || note.reminderDates.isEmpty) return const [];
  final referenceNow = now ?? DateTime.now();
  return note.reminderDates
      .where(
        (day) => isReminderDateSelectable(
          day: day,
          plannedVisitDate: planned,
          now: referenceNow,
          reminderHour: note.reminderHour,
          reminderMinute: note.reminderMinute,
          reminderSecond: note.reminderSecond,
        ),
      )
      .toList();
}

/// Membuka bottom sheet kalender multi-tanggal pengingat bergaya Coastal Journey.
///
/// Mengembalikan daftar tanggal terurut kronologis jika pengguna menekan
/// **Simpan**, atau `null` jika dibatalkan (sehingga daftar asli tidak berubah).
Future<List<DateTime>?> showMultiDateCalendarPicker(
  BuildContext context, {
  required DateTime plannedVisitDate,
  List<DateTime> initialSelectedDates = const [],
  int reminderHour = TravelNote.defaultReminderHour,
  int reminderMinute = TravelNote.defaultReminderMinute,
  int reminderSecond = TravelNote.defaultReminderSecond,
  DateTime Function()? clock,
}) {
  return showModalBottomSheet<List<DateTime>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: kSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => MultiDateCalendarPicker(
      plannedVisitDate: plannedVisitDate,
      initialSelectedDates: initialSelectedDates,
      reminderHour: reminderHour,
      reminderMinute: reminderMinute,
      reminderSecond: reminderSecond,
      clock: clock,
    ),
  );
}

/// Kalender multi-tanggal berbasis `table_calendar` untuk memilih tanggal-tanggal
/// pengingat perjalanan sebelum [plannedVisitDate].
class MultiDateCalendarPicker extends StatefulWidget {
  final DateTime plannedVisitDate;
  final List<DateTime> initialSelectedDates;
  final int reminderHour;
  final int reminderMinute;
  final int reminderSecond;
  final DateTime Function()? clock;

  const MultiDateCalendarPicker({
    super.key,
    required this.plannedVisitDate,
    this.initialSelectedDates = const [],
    this.reminderHour = TravelNote.defaultReminderHour,
    this.reminderMinute = TravelNote.defaultReminderMinute,
    this.reminderSecond = TravelNote.defaultReminderSecond,
    this.clock,
  });

  @override
  State<MultiDateCalendarPicker> createState() =>
      _MultiDateCalendarPickerState();
}

class _MultiDateCalendarPickerState extends State<MultiDateCalendarPicker> {
  late final DateTime _now;
  late final DateTime _today;
  late final DateTime _earliestSelectable;
  late final DateTime _plannedDay;
  late final DateTime _firstDay;
  late final DateTime _lastDay;
  late DateTime _focusedDay;
  late final Set<DateTime> _selectedDates;

  String? _disabledFeedback;

  String get _timeDisplay => TravelNote.formatReminderTimeDisplay(
    widget.reminderHour,
    widget.reminderMinute,
    widget.reminderSecond,
  );

  @override
  void initState() {
    super.initState();
    _now = (widget.clock ?? DateTime.now)();
    _today = DateTime(_now.year, _now.month, _now.day);
    _earliestSelectable = earliestSelectableReminderDate(
      _now,
      reminderHour: widget.reminderHour,
      reminderMinute: widget.reminderMinute,
      reminderSecond: widget.reminderSecond,
    );
    _plannedDay = TravelNote.normalizeDate(widget.plannedVisitDate);

    // Salin tanggal awal ke set lokal agar daftar asli tidak pernah berubah
    // sebelum tombol Simpan ditekan.
    _selectedDates = <DateTime>{
      for (final date in widget.initialSelectedDates)
        if (isReminderDateSelectable(
          day: date,
          plannedVisitDate: _plannedDay,
          now: _now,
          reminderHour: widget.reminderHour,
          reminderMinute: widget.reminderMinute,
          reminderSecond: widget.reminderSecond,
        ))
          TravelNote.normalizeDate(date),
    };

    _firstDay = DateTime(_today.year, _today.month, 1);
    final lastMonthAnchor = _plannedDay.isAfter(_today) ? _plannedDay : _today;
    _lastDay = DateTime(lastMonthAnchor.year, lastMonthAnchor.month + 1, 0);

    final initialFocus = _selectedDates.isNotEmpty
        ? (List<DateTime>.of(_selectedDates)..sort()).first
        : _earliestSelectable;
    _focusedDay = _clampDate(initialFocus, _firstDay, _lastDay);
  }

  DateTime _clampDate(DateTime value, DateTime min, DateTime max) {
    if (value.isBefore(min)) return min;
    if (value.isAfter(max)) return max;
    return value;
  }

  bool _isSameCalendarDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  bool _isSelectable(DateTime day) => isReminderDateSelectable(
    day: day,
    plannedVisitDate: _plannedDay,
    now: _now,
    reminderHour: widget.reminderHour,
    reminderMinute: widget.reminderMinute,
    reminderSecond: widget.reminderSecond,
  );

  void _onDaySelected(DateTime selectedDay, DateTime focusedDay) {
    final normalized = TravelNote.normalizeDate(selectedDay);
    if (!_isSelectable(normalized)) {
      _onDisabledDayTapped(normalized);
      return;
    }
    setState(() {
      _disabledFeedback = null;
      _focusedDay = _clampDate(
        TravelNote.normalizeDate(focusedDay),
        _firstDay,
        _lastDay,
      );
      if (!_selectedDates.remove(normalized)) {
        _selectedDates.add(normalized);
      }
    });
  }

  void _onDisabledDayTapped(DateTime day) {
    final normalized = TravelNote.normalizeDate(day);
    final String reason;
    if (_isSameCalendarDay(normalized, _plannedDay)) {
      reason =
          'Tanggal rencana (${formatIndonesianShortDate(_plannedDay)}) tidak dapat dipilih. Pengingat harus lebih awal.';
    } else if (normalized.isAfter(_plannedDay)) {
      reason =
          'Tanggal pengingat harus lebih awal daripada tanggal rencana kunjungan.';
    } else if (_isSameCalendarDay(normalized, _today) &&
        !_earliestSelectable.isAtSameMomentAs(_today)) {
      reason =
          'Waktu pengingat hari ini (pukul $_timeDisplay) sudah lewat. Pilih mulai besok.';
    } else {
      reason =
          'Tanggal yang sudah lewat tidak dapat dipilih sebagai pengingat.';
    }
    setState(() => _disabledFeedback = reason);
  }

  void _save() {
    final sorted = TravelNote.normalizeReminderDates(_selectedDates);
    Navigator.of(context).pop(sorted);
  }

  @override
  Widget build(BuildContext context) {
    final sortedSelected = TravelNote.normalizeReminderDates(_selectedDates);
    final maxSheetHeight = MediaQuery.sizeOf(context).height * 0.88;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxSheetHeight, maxWidth: 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Pilih Tanggal Pengingat',
                      style: TextStyle(
                        color: kDeepTeal,
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Notifikasi pukul $_timeDisplay sebelum rencana ${formatIndonesianDate(_plannedDay)}.',
                      style: const TextStyle(
                        color: kTextSecondary,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const _CalendarLegend(),
                    const SizedBox(height: 10),
                    Container(
                      decoration: cardDecoration(radius: 18),
                      padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
                      child: TableCalendar<void>(
                        key: const Key('reminder_table_calendar'),
                        firstDay: _firstDay,
                        lastDay: _lastDay,
                        focusedDay: _focusedDay,
                        currentDay: _today,
                        startingDayOfWeek: StartingDayOfWeek.monday,
                        availableCalendarFormats: const {
                          CalendarFormat.month: 'Bulan',
                        },
                        headerStyle: HeaderStyle(
                          formatButtonVisible: false,
                          titleCentered: true,
                          titleTextFormatter: (date, _) =>
                              formatIndonesianMonthYear(date),
                          titleTextStyle: const TextStyle(
                            color: kDeepTeal,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                          ),
                          leftChevronIcon: const Icon(
                            Icons.chevron_left_rounded,
                            key: Key('calendar_prev_month'),
                            color: kDeepTeal,
                          ),
                          rightChevronIcon: const Icon(
                            Icons.chevron_right_rounded,
                            key: Key('calendar_next_month'),
                            color: kDeepTeal,
                          ),
                          headerPadding: const EdgeInsets.symmetric(
                            vertical: 6,
                          ),
                        ),
                        daysOfWeekStyle: DaysOfWeekStyle(
                          dowTextFormatter: (date, _) =>
                              _indonesianWeekdays[date.weekday - 1],
                          weekdayStyle: const TextStyle(
                            color: kTextSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                          weekendStyle: const TextStyle(
                            color: kOcean,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        daysOfWeekHeight: 24,
                        rowHeight: 44,
                        calendarStyle: CalendarStyle(
                          outsideDaysVisible: false,
                          defaultTextStyle: const TextStyle(
                            color: kDeepTeal,
                            fontWeight: FontWeight.w600,
                          ),
                          weekendTextStyle: const TextStyle(
                            color: kDeepTeal,
                            fontWeight: FontWeight.w600,
                          ),
                          selectedDecoration: const BoxDecoration(
                            color: kDeepTeal,
                            shape: BoxShape.circle,
                          ),
                          selectedTextStyle: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                          todayDecoration: BoxDecoration(
                            color: kSoftSeafoam,
                            shape: BoxShape.circle,
                            border: Border.all(color: kOcean, width: 1.5),
                          ),
                          todayTextStyle: const TextStyle(
                            color: kDeepTeal,
                            fontWeight: FontWeight.w800,
                          ),
                          disabledTextStyle: TextStyle(
                            color: kTextMuted.withValues(alpha: 0.45),
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                        calendarBuilders: CalendarBuilders<void>(
                          disabledBuilder: (context, day, focusedDay) {
                            final normalized = TravelNote.normalizeDate(day);
                            final isPlanned = _isSameCalendarDay(
                              normalized,
                              _plannedDay,
                            );
                            final isToday = _isSameCalendarDay(
                              normalized,
                              _today,
                            );
                            if (isPlanned) {
                              return Center(
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: kSoftSand,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: kCoral,
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Text(
                                    '${day.day}',
                                    style: const TextStyle(
                                      color: kDeepTeal,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              );
                            }
                            if (isToday) {
                              return Center(
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: kSoftSeafoam.withValues(alpha: 0.45),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: kOcean.withValues(alpha: 0.5),
                                    ),
                                  ),
                                  child: Text(
                                    '${day.day}',
                                    style: TextStyle(
                                      color: kTextMuted.withValues(alpha: 0.75),
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              );
                            }
                            return null;
                          },
                        ),
                        selectedDayPredicate: (day) => _selectedDates.contains(
                          TravelNote.normalizeDate(day),
                        ),
                        enabledDayPredicate: _isSelectable,
                        onDaySelected: _onDaySelected,
                        onDisabledDayTapped: _onDisabledDayTapped,
                        onPageChanged: (focusedDay) {
                          setState(() {
                            _focusedDay = _clampDate(
                              TravelNote.normalizeDate(focusedDay),
                              _firstDay,
                              _lastDay,
                            );
                          });
                        },
                      ),
                    ),
                    if (_disabledFeedback != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        key: const Key('calendar_disabled_feedback'),
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: kWarningBackground,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.info_outline_rounded,
                              size: 18,
                              color: kWarningText,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _disabledFeedback!,
                                style: const TextStyle(
                                  color: kWarningTextDark,
                                  fontSize: 12.5,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            sortedSelected.isEmpty
                                ? 'Belum ada tanggal pengingat dipilih'
                                : '${sortedSelected.length} tanggal pengingat dipilih',
                            key: const Key('calendar_selected_count'),
                            style: const TextStyle(
                              color: kDeepTeal,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (sortedSelected.isNotEmpty)
                          TextButton(
                            key: const Key('calendar_clear_all'),
                            onPressed: () =>
                                setState(() => _selectedDates.clear()),
                            child: const Text('Hapus semua'),
                          ),
                      ],
                    ),
                    if (sortedSelected.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final date in sortedSelected)
                            SoftChip(
                              icon: Icons.notifications_active_outlined,
                              label: formatIndonesianShortDate(date),
                              background: kSoftSeafoam,
                              foreground: kDeepTeal,
                              onTap: () =>
                                  setState(() => _selectedDates.remove(date)),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Container(
              decoration: const BoxDecoration(
                color: kSurface,
                border: Border(top: BorderSide(color: kBorder)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('calendar_cancel_button'),
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: kDeepTeal,
                        minimumSize: const Size.fromHeight(48),
                        side: const BorderSide(color: kBorder),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text('Batal'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      key: const Key('calendar_save_button'),
                      onPressed: _save,
                      style: FilledButton.styleFrom(
                        backgroundColor: kDeepTeal,
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        'Simpan',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CalendarLegend extends StatelessWidget {
  const _CalendarLegend();

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      children: [
        _LegendItem(
          color: kDeepTeal,
          borderColor: kDeepTeal,
          label: 'Terpilih',
        ),
        _LegendItem(
          color: kSoftSeafoam,
          borderColor: kOcean,
          label: 'Hari ini',
        ),
        _LegendItem(
          color: kSoftSand,
          borderColor: kCoral,
          label: 'Tanggal rencana',
        ),
      ],
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final Color borderColor;
  final String label;

  const _LegendItem({
    required this.color,
    required this.borderColor,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: borderColor, width: 1.3),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(color: kTextSecondary, fontSize: 12),
        ),
      ],
    );
  }
}
