import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../model/country.dart';
import '../model/travel_note.dart';
import '../viewmodel/auth_service.dart';
import '../viewmodel/country_repository.dart';
import '../viewmodel/location_service.dart';
import '../viewmodel/place_search_service.dart';
import '../viewmodel/travel_service.dart';
import '../widgets/app_colors.dart';
import '../widgets/country_flag.dart';
import '../widgets/multi_date_calendar_picker.dart';
import '../widgets/photo_strip.dart';
import 'country_picker.dart';
import 'place_search_page.dart';

/// Form tambah/ubah catatan perjalanan bergaya Coastal Journey dengan dua tab:
/// Detail Perjalanan dan Album Foto. Mengembalikan [TravelNote] (id 0 untuk
/// catatan baru) lewat Navigator.pop, atau null bila dibatalkan.
class NoteFormPage extends StatefulWidget {
  final TravelNote? existing;
  final DateTime Function()? clock;

  /// Hook opsional untuk pemilihan foto pada pengujian widget tanpa mengubah
  /// alur ImagePicker bawaan di aplikasi.
  final Future<List<Uint8List>> Function(ImageSource source)? photoPicker;

  /// Hook opsional untuk deteksi GPS pada pengujian widget tanpa mengubah
  /// alur LocationService bawaan di aplikasi.
  final Future<LocationInfo> Function()? locationDetector;

  const NoteFormPage({
    super.key,
    this.existing,
    this.clock,
    this.photoPicker,
    this.locationDetector,
  });

  @override
  State<NoteFormPage> createState() => _NoteFormPageState();
}

class _NoteFormPageState extends State<NoteFormPage> {
  static const int _maxPhotoBytes = 1500 * 1024;
  static const int _maxPhotos = 8;

  static const Color _softInputBg = Color(0xFFF8F4EC);
  static const Color _softCardBg = Color(0xFFFAF7F0);
  static const Color _tabTrackBg = Color(0xFFEDE6D8);
  static const Color _sageActiveBg = Color(0xFFE7F0EA);

  final _formKey = GlobalKey<FormState>();
  final _titleSectionKey = GlobalKey();
  final _locationSectionKey = GlobalKey();
  final ImagePicker _picker = ImagePicker();
  late final TextEditingController _titleController;
  late final TextEditingController _destinationController;
  late final TextEditingController _descriptionController;

  final LocationService _locationService = LocationService();

  // Mode Manual (Custom Location)
  String _countryCode = '';
  String _countryName = '';
  NoteLocation? _customPlace;

  // Mode GPS (Lokasi Saya)
  LocationMethod _method = LocationMethod.custom;
  NoteLocation? _detected;
  bool _detecting = false;
  LocationException? _detectError;
  bool _detectMissing = false;

  TravelStatus _status = TravelStatus.wantToVisit;
  DateTime? _plannedVisitDate;
  DateTime? _actualVisitDate;
  List<DateTime> _reminderDates = const [];
  int _reminderHour = TravelNote.defaultReminderHour;
  int _reminderMinute = TravelNote.defaultReminderMinute;
  int _reminderSecond = TravelNote.defaultReminderSecond;
  String? _reminderWarning;
  final List<_PhotoEntry> _photos = [];
  bool _pickingPhoto = false;
  bool _submitting = false;

  // Tab aktif: 0 = Detail Perjalanan, 1 = Album Foto. Seluruh state berada di
  // State ini dan dijaga IndexedStack sehingga berpindah tab tidak menghapus
  // isian pengguna.
  int _tab = 0;

  bool get _isEdit => widget.existing != null;
  DateTime get _now => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    final note = widget.existing;
    _titleController = TextEditingController(text: note?.title ?? '');
    _descriptionController = TextEditingController(
      text: note?.description ?? '',
    );
    final saved = note?.location;
    if (saved != null && saved.method == LocationMethod.detect) {
      _method = LocationMethod.detect;
      _detected = saved;
    }
    _countryCode = note?.countryCode ?? '';
    _countryName = note?.destination ?? '';
    if (saved != null &&
        saved.method == LocationMethod.custom &&
        saved.placeName != null) {
      _customPlace = saved;
    }
    _destinationController = TextEditingController(text: _countryName);
    _status = note?.status ?? TravelStatus.wantToVisit;
    _plannedVisitDate = note?.plannedVisitDate;
    _actualVisitDate = note?.actualVisitDate;
    _reminderDates = List<DateTime>.of(note?.reminderDates ?? const []);
    _reminderHour = note?.reminderHour ?? TravelNote.defaultReminderHour;
    _reminderMinute = note?.reminderMinute ?? TravelNote.defaultReminderMinute;
    _reminderSecond = note?.reminderSecond ?? TravelNote.defaultReminderSecond;
    if (note != null && note.photos.isNotEmpty) {
      for (final encoded in note.photos) {
        if (encoded.isEmpty) continue;
        try {
          _photos.add(
            _PhotoEntry(bytes: base64Decode(encoded), base64: encoded),
          );
        } catch (_) {
          // Lewati foto dengan Base64 rusak.
        }
      }
    }
    _warmUpCountries();
  }

  /// Memuat data negara agar bendera pada kolom destinasi dapat tampil.
  Future<void> _warmUpCountries() async {
    try {
      await CountryRepository.instance.load();
    } catch (_) {
      // Bendera bersifat pendukung; kegagalan ditangani saat memilih negara.
    }
    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    _titleController.dispose();
    _destinationController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------------ FOTO
  void _snack(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Menambah foto dari galeri (boleh banyak sekaligus) atau kamera.
  Future<void> _addPhotos(ImageSource source) async {
    if (_pickingPhoto) return;
    final remaining = _maxPhotos - _photos.length;
    if (remaining <= 0) {
      _snack('Maksimal $_maxPhotos foto per catatan.');
      return;
    }

    setState(() => _pickingPhoto = true);
    try {
      final List<Uint8List> rawList;
      final customPicker = widget.photoPicker;
      if (customPicker != null) {
        rawList = await customPicker(source);
      } else {
        final List<XFile> files;
        if (source == ImageSource.gallery) {
          files = await _picker.pickMultiImage(
            maxWidth: 1024,
            maxHeight: 1024,
            imageQuality: 70,
          );
        } else {
          final single = await _picker.pickImage(
            source: source,
            maxWidth: 1024,
            maxHeight: 1024,
            imageQuality: 70,
          );
          files = single == null ? const <XFile>[] : [single];
        }
        rawList = <Uint8List>[];
        for (final file in files) {
          rawList.add(await file.readAsBytes());
        }
      }

      if (rawList.isEmpty) return; // pengguna membatalkan

      final added = <_PhotoEntry>[];
      var tooLarge = 0;
      for (final bytes in rawList.take(remaining)) {
        if (bytes.length > _maxPhotoBytes) {
          tooLarge++;
        } else {
          // Encode Base64 sekali saat foto ditambahkan agar _submit tidak
          // mengulang encoding di UI thread.
          added.add(_PhotoEntry(bytes: bytes, base64: base64Encode(bytes)));
        }
      }
      if (!mounted) return;
      setState(() => _photos.addAll(added));

      if (rawList.length > remaining) {
        _snack(
          'Hanya $remaining foto yang ditambahkan (maksimal $_maxPhotos).',
        );
      } else if (tooLarge > 0) {
        _snack('$tooLarge foto dilewati karena lebih dari 1,5 MB.');
      }
    } catch (_) {
      if (!mounted) return;
      _snack('Foto tidak dapat dipilih. Periksa izin kamera/galeri.');
    } finally {
      if (mounted) setState(() => _pickingPhoto = false);
    }
  }

  // ------------------------------------------------------------- DESTINASI
  Future<void> _pickCountry() async {
    final picked = await Navigator.push<Country>(
      context,
      MaterialPageRoute(
        builder: (_) => CountryPickerPage(selectedCode: _countryCode),
      ),
    );
    if (!mounted || picked == null) return;
    setState(() {
      if (picked.alpha2Code != _countryCode) _customPlace = null;
      _countryCode = picked.alpha2Code;
      _countryName = picked.name;
      _destinationController.text = picked.name;
    });
    _formKey.currentState?.validate();
  }

  Future<void> _pickPlace() async {
    if (_countryCode.isEmpty) {
      _snack('Pilih negara terlebih dahulu.');
      return;
    }
    final picked = await Navigator.push<PlaceResult>(
      context,
      MaterialPageRoute(
        builder: (_) => PlaceSearchPage(
          countryCode: _countryCode,
          countryName: _countryName,
        ),
      ),
    );
    if (!mounted || picked == null) return;
    setState(() => _customPlace = picked.toNoteLocation());
  }

  /// Mendeteksi posisi lewat GPS + reverse geocoding. Hasil ditampilkan dulu
  /// kepada pengguna dan baru tersimpan saat tombol Simpan/Perbarui ditekan.
  Future<void> _detectLocation() async {
    if (_detecting) return;
    setState(() {
      _detecting = true;
      _detectError = null;
      _detectMissing = false;
    });
    try {
      final info = widget.locationDetector != null
          ? await widget.locationDetector!()
          : await _locationService.getCurrentLocation();
      try {
        await CountryRepository.instance.load();
      } catch (_) {
        // Nama negara memakai hasil geocoding bila daftar negara gagal dimuat.
      }
      if (!mounted) return;

      if (info.countryCode.isEmpty) {
        setState(() {
          _detected = null;
          _detectError = LocationException(
            LocationFailure.unknown,
            info.addressNote ??
                'Posisi berhasil didapat, tetapi negara tidak dapat '
                    'diidentifikasi (alamat tidak tersedia). Coba lagi, atau '
                    'gunakan Masukkan Manual.',
          );
        });
        return;
      }

      final country = CountryRepository.instance.byCode(info.countryCode);
      String? value(String text) => text == kUnavailable ? null : text;
      setState(() {
        _detected = NoteLocation(
          method: LocationMethod.detect,
          country: country?.name ?? value(info.country) ?? info.countryCode,
          countryCode: info.countryCode,
          province: value(info.province),
          city: value(info.city),
          address: info.hasAddress ? value(info.fullAddress) : null,
          latitude: info.latitude,
          longitude: info.longitude,
        );
      });
    } on LocationException catch (e) {
      if (!mounted) return;
      setState(() {
        _detected = null;
        _detectError = e;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _detected = null;
        _detectError = const LocationException(
          LocationFailure.unknown,
          'Lokasi gagal dideteksi. Coba lagi atau gunakan Masukkan Manual.',
        );
      });
    } finally {
      if (mounted) setState(() => _detecting = false);
    }
  }

  // ---------------------------------------------------- JADWAL & PENGINGAT
  String get _formattedReminderTime => TravelNote.formatReminderTimeFull(
    _reminderHour,
    _reminderMinute,
    _reminderSecond,
  );

  /// Label ringkas untuk tombol pill di form utama: tampilkan `HH:mm` bila
  /// detik 00, atau `HH:mm:ss` bila detik tidak nol. Nilai detik di state dan
  /// model tetap terjaga penuh.
  String get _compactReminderTimeLabel {
    if (_reminderSecond == 0) {
      final hh = _reminderHour.toString().padLeft(2, '0');
      final mm = _reminderMinute.toString().padLeft(2, '0');
      return '$hh:$mm';
    }
    return _formattedReminderTime;
  }

  bool get _canOpenReminderCalendar {
    if (_status != TravelStatus.wantToVisit) return false;
    final planned = _plannedVisitDate;
    if (planned == null) return false;
    final earliest = earliestSelectableReminderDate(
      _now,
      reminderHour: _reminderHour,
      reminderMinute: _reminderMinute,
      reminderSecond: _reminderSecond,
    );
    return earliest.isBefore(TravelNote.normalizeDate(planned));
  }

  bool _isReminderDayValidForCurrentTime(DateTime day) {
    final planned = _plannedVisitDate;
    if (_status != TravelStatus.wantToVisit || planned == null) return false;
    return isReminderDateSelectable(
      day: day,
      plannedVisitDate: planned,
      now: _now,
      reminderHour: _reminderHour,
      reminderMinute: _reminderMinute,
      reminderSecond: _reminderSecond,
    );
  }

  String _formatExpiredDatesMessage(List<DateTime> expired) {
    if (expired.length == 1) {
      return '${formatIndonesianShortDate(expired.first)} sudah lewat dan tidak akan dijadwalkan.';
    }
    if (expired.length == 2) {
      return '${formatIndonesianShortDate(expired[0])} dan ${formatIndonesianShortDate(expired[1])} sudah lewat dan tidak akan dijadwalkan.';
    }
    final rest = expired.length - 2;
    return '${formatIndonesianShortDate(expired[0])}, ${formatIndonesianShortDate(expired[1])}, dan $rest tanggal lainnya sudah lewat dan tidak akan dijadwalkan.';
  }

  void _updateReminderTime({int? hour, int? minute, int? second}) {
    setState(() {
      if (hour != null) {
        _reminderHour = (hour % 24 + 24) % 24;
      }
      if (minute != null) {
        _reminderMinute = (minute % 60 + 60) % 60;
      }
      if (second != null) {
        _reminderSecond = (second % 60 + 60) % 60;
      }
    });
  }

  Future<void> _openReminderTimeWheelSheet() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final result = await showModalBottomSheet<({int h, int m, int s})>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: kSurface,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _ReminderTimeWheelSheet(
        initialHour: _reminderHour,
        initialMinute: _reminderMinute,
        initialSecond: _reminderSecond,
      ),
    );
    if (!mounted || result == null) return;
    _updateReminderTime(hour: result.h, minute: result.m, second: result.s);
  }

  Future<void> _pickPlannedVisitDate() async {
    final now = _now;
    final today = DateTime(now.year, now.month, now.day);
    final initialDate =
        _plannedVisitDate ?? DateTime(today.year, today.month, today.day + 1);
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2000, 1, 1),
      lastDate: DateTime(2100, 12, 31),
      currentDate: today,
      helpText: 'Pilih Tanggal Rencana Perjalanan',
      cancelText: 'Batal',
      confirmText: 'Pilih',
    );
    if (!mounted || picked == null) return;
    _applyPlannedVisitDate(picked);
  }

  void _applyPlannedVisitDate(DateTime? nextDate) {
    final normalizedNext = nextDate == null
        ? null
        : TravelNote.normalizeDate(nextDate);
    String? warning;
    var nextReminders = _reminderDates;

    if (normalizedNext == null) {
      if (_reminderDates.isNotEmpty) {
        final removed = _reminderDates.length;
        nextReminders = const [];
        warning =
            '$removed tanggal pengingat dihapus karena tanggal rencana perjalanan dikosongkan.';
      }
    } else if (_reminderDates.isNotEmpty) {
      final valid = _reminderDates
          .where((d) => TravelNote.normalizeDate(d).isBefore(normalizedNext))
          .toList();
      final removed = _reminderDates.length - valid.length;
      if (removed > 0) {
        nextReminders = valid;
        warning =
            '$removed tanggal pengingat dihapus karena tidak lebih awal dari tanggal rencana (${formatIndonesianDate(normalizedNext)}).';
      }
    }

    setState(() {
      _plannedVisitDate = normalizedNext;
      _reminderDates = nextReminders;
      _reminderWarning = warning;
    });
    if (warning != null) {
      _snack(warning);
    }
  }

  Future<void> _pickActualVisitDate() async {
    final now = _now;
    final today = DateTime(now.year, now.month, now.day);
    final initialDate = _actualVisitDate ?? today;
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2000, 1, 1),
      lastDate: DateTime(2100, 12, 31),
      currentDate: today,
      helpText: 'Pilih Tanggal Aktual Kunjungan',
      cancelText: 'Batal',
      confirmText: 'Pilih',
    );
    if (!mounted || picked == null) return;
    setState(() => _actualVisitDate = TravelNote.normalizeDate(picked));
  }

  Future<void> _openReminderCalendar() async {
    if (!_canOpenReminderCalendar) return;
    final planned = _plannedVisitDate;
    if (planned == null) return;

    final picked = await showMultiDateCalendarPicker(
      context,
      plannedVisitDate: planned,
      initialSelectedDates: _reminderDates,
      reminderHour: _reminderHour,
      reminderMinute: _reminderMinute,
      reminderSecond: _reminderSecond,
      clock: widget.clock,
    );
    if (!mounted || picked == null) return;
    setState(() {
      _reminderDates = picked;
      _reminderWarning = null;
    });
  }

  // ---------------------------------------------------------------- SIMPAN
  String? _required(String? value, String label, int minLength) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return '$label wajib diisi';
    if (text.length < minLength) return '$label minimal $minLength karakter';
    return null;
  }

  /// Menutup form tanpa mengubah data dan tanpa memicu scroll jump.
  void _cancel() {
    if (_submitting) return;
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.pop(context);
  }

  void _revealSection(GlobalKey sectionKey) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final sectionContext = sectionKey.currentContext;
      if (sectionContext == null) return;
      Scrollable.ensureVisible(
        sectionContext,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: 0.15,
      );
    });
  }

  void _submit() {
    if (_submitting) return;

    final form = _formKey.currentState;
    if (form == null || !form.validate()) {
      final titleInvalid = _required(_titleController.text, 'Judul', 3) != null;
      if (_tab != 0) setState(() => _tab = 0);
      _revealSection(titleInvalid ? _titleSectionKey : _locationSectionKey);
      return;
    }

    final NoteLocation location;
    if (_method == LocationMethod.detect) {
      final detected = _detected;
      if (detected == null) {
        setState(() {
          _detectMissing = true;
          _tab = 0;
        });
        _revealSection(_locationSectionKey);
        _snack('Deteksi lokasi Anda terlebih dahulu.');
        return;
      }
      location = detected;
    } else {
      final place = _customPlace;
      location = NoteLocation(
        method: LocationMethod.custom,
        country: _countryName,
        countryCode: _countryCode,
        placeName: place?.placeName,
        city: place?.city,
        province: place?.province,
        address: place?.address,
        latitude: place?.latitude,
        longitude: place?.longitude,
      );
    }

    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _submitting = true);

    final existing = widget.existing;
    final normalizedPlanned = _plannedVisitDate == null
        ? null
        : TravelNote.normalizeDate(_plannedVisitDate!);
    final validReminders = normalizedPlanned == null
        ? const <DateTime>[]
        : TravelNote.normalizeReminderDates(
            _reminderDates.where(
              (d) => TravelNote.normalizeDate(d).isBefore(normalizedPlanned),
            ),
          );

    Navigator.pop(
      context,
      TravelNote(
        id: existing?.id ?? 0,
        title: _titleController.text.trim(),
        destination: location.country,
        countryCode: location.countryCode,
        description: _descriptionController.text.trim(),
        status: _status,
        photos: [for (final photo in _photos) photo.base64],
        userId:
            existing?.userId ??
            AuthService.instance.currentUserId ??
            TravelService.demoUserId,
        location: location,
        plannedVisitDate: normalizedPlanned,
        actualVisitDate: _actualVisitDate == null
            ? null
            : TravelNote.normalizeDate(_actualVisitDate!),
        reminderDates: validReminders,
        reminderHour: _reminderHour,
        reminderMinute: _reminderMinute,
        reminderSecond: _reminderSecond,
      ),
    );
  }

  // -------------------------------------------------------------------- UI
  InputDecoration _decoration(
    String? label,
    IconData? icon, {
    String? hint,
    bool alignTop = false,
    Widget? prefix,
    Widget? suffix,
    Color fillColor = _softInputBg,
    EdgeInsetsGeometry? contentPadding,
  }) {
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color, width: width),
        );
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(
        color: kTextSecondary,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
      hintText: hint,
      hintStyle: const TextStyle(
        color: kTextMuted,
        fontSize: 13.5,
        fontWeight: FontWeight.w400,
      ),
      alignLabelWithHint: alignTop,
      floatingLabelBehavior: label != null
          ? FloatingLabelBehavior.always
          : FloatingLabelBehavior.never,
      prefixIcon:
          prefix ??
          (alignTop || icon == null
              ? null
              : Icon(icon, color: kTextSecondary, size: 20)),
      suffixIcon: suffix,
      filled: true,
      fillColor: fillColor,
      contentPadding:
          contentPadding ??
          const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      border: border(kBorder),
      enabledBorder: border(kBorder),
      focusedBorder: border(kOcean, 1.5),
      errorBorder: border(kRed),
      focusedErrorBorder: border(kRed, 1.5),
    );
  }

  Widget _fieldLabel(String title, {String? subtitle}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: kDeepTeal,
            fontSize: 14.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 3),
          Text(
            subtitle,
            style: const TextStyle(
              color: kTextSecondary,
              fontSize: 12.5,
              height: 1.35,
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // Bottom bar ditaruh di Scaffold.bottomNavigationBar sebagai widget
    // terpisah (_KeyboardAwareBottomBar) agar MediaQuery.viewInsetsOf hanya
    // me-rebuild bar bawah (bukan seluruh form/peta/foto) dan SnackBar tetap
    // muncul di atas tombol Batal/Simpan.
    return Scaffold(
      backgroundColor: kCream,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                _buildHeader(),
                _buildTabBar(),
                Expanded(
                  child: Form(
                    key: _formKey,
                    // IndexedStack menjaga kedua tab tetap hidup sehingga
                    // seluruh input & validasi tidak hilang saat pindah tab.
                    child: IndexedStack(
                      index: _tab,
                      children: [_buildDetailTab(), _buildAlbumTab()],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: _KeyboardAwareBottomBar(
        isEdit: _isEdit,
        disabled: _submitting,
        onCancel: _cancel,
        onSubmit: _submit,
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Kembali',
            onPressed: _submitting ? null : _cancel,
            icon: const Icon(Icons.arrow_back_rounded, color: kDeepTeal),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isEdit ? 'Ubah Catatan' : 'Tambah Catatan',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: kDeepTeal,
                    fontSize: 21,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Lengkapi informasi perjalananmu.',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: kTextSecondary, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar() {
    Widget tab(int index, IconData icon, String label, Key key) {
      final active = _tab == index;
      return Expanded(
        child: GestureDetector(
          key: key,
          behavior: HitTestBehavior.opaque,
          onTap: () {
            FocusScope.of(context).unfocus();
            setState(() => _tab = index);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            decoration: BoxDecoration(
              color: active ? kSurface : Colors.transparent,
              borderRadius: BorderRadius.circular(11),
              boxShadow: active
                  ? const [
                      BoxShadow(
                        color: kShadow,
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: active ? kDeepTeal : kTextSecondary,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: active ? kDeepTeal : kTextSecondary,
                      fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
                if (index == 1 && _photos.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Container(
                    key: const Key('note_tab_album_count'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: active ? _tabTrackBg : kSoftSand,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${_photos.length}',
                      style: const TextStyle(
                        color: kDeepTeal,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _tabTrackBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          tab(
            0,
            Icons.location_on_outlined,
            'Detail Perjalanan',
            const Key('note_tab_detail'),
          ),
          tab(
            1,
            Icons.photo_library_outlined,
            'Album Foto',
            const Key('note_tab_album'),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------- TAB 1: DETAIL PERJALANAN
  Widget _buildDetailTab() {
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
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
              // 1. Judul Perjalanan
              KeyedSubtree(
                key: _titleSectionKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fieldLabel('Judul Perjalanan'),
                    const SizedBox(height: 8),
                    TextFormField(
                      key: const Key('note_title_field'),
                      controller: _titleController,
                      textInputAction: TextInputAction.next,
                      style: const TextStyle(
                        color: kDeepTeal,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: _decoration(
                        null,
                        null,
                        hint: 'Contoh: Liburan ke Jepang',
                        suffix: const Icon(
                          Icons.edit_outlined,
                          color: kTextMuted,
                          size: 20,
                        ),
                      ),
                      validator: (v) => _required(v, 'Judul', 3),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // 2. Metode Penentuan Lokasi + Informasi Lokasi
              KeyedSubtree(
                key: _locationSectionKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fieldLabel(
                      'Metode Penentuan Lokasi',
                      subtitle: 'Pilih cara menentukan lokasi perjalanan.',
                    ),
                    const SizedBox(height: 10),
                    _buildDestinationSection(),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // 3. Status Perjalanan
              _fieldLabel('Status Perjalanan'),
              const SizedBox(height: 10),
              _buildStatusSelector(),
              const SizedBox(height: 20),

              // 4. Jadwal & Pengingat
              _fieldLabel(
                'Jadwal & Pengingat',
                subtitle:
                    'Atur tanggal rencana perjalanan dan pengingat kunjungan.',
              ),
              const SizedBox(height: 12),
              _buildScheduleSection(),
              const SizedBox(height: 20),

              // 5. Catatan (Opsional)
              _fieldLabel('Catatan (Opsional)'),
              const SizedBox(height: 8),
              TextFormField(
                key: const Key('note_description_field'),
                controller: _descriptionController,
                minLines: 3,
                maxLines: 5,
                style: const TextStyle(color: kDeepTeal, fontSize: 14),
                decoration: _decoration(
                  null,
                  null,
                  hint: 'Mis. Ingin mengunjungi Tokyo dan Kyoto.',
                  alignTop: true,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDestinationSection() {
    Widget segment({
      required Key key,
      required IconData icon,
      required String label,
      required bool selected,
      required bool isLeft,
      required VoidCallback onTap,
    }) {
      final radius = BorderRadius.horizontal(
        left: isLeft ? const Radius.circular(11) : Radius.zero,
        right: isLeft ? Radius.zero : const Radius.circular(11),
      );
      return Expanded(
        child: Material(
          color: selected ? _sageActiveBg : _softInputBg,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(
              color: selected ? kOcean : kBorder,
              width: selected ? 1.4 : 1,
            ),
          ),
          child: InkWell(
            key: key,
            onTap: onTap,
            borderRadius: radius,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color: selected ? kDeepTeal : kTextSecondary,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: selected ? kDeepTeal : kTextSecondary,
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w600,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            segment(
              key: const Key('location_method_gps'),
              icon: Icons.my_location_rounded,
              label: 'Lokasi Saya (GPS)',
              selected: _method == LocationMethod.detect,
              isLeft: true,
              onTap: () => setState(() => _method = LocationMethod.detect),
            ),
            segment(
              key: const Key('location_method_manual'),
              icon: Icons.edit_location_alt_outlined,
              label: 'Masukkan Manual',
              selected: _method == LocationMethod.custom,
              isLeft: false,
              onTap: () => setState(() => _method = LocationMethod.custom),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const Text(
          'Informasi Lokasi',
          style: TextStyle(
            color: kDeepTeal,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        if (_method == LocationMethod.detect)
          _buildDetectPanel()
        else
          _buildCustomPanel(),
      ],
    );
  }

  Widget _buildCustomPanel() {
    final hasCountry = _countryCode.isNotEmpty;
    final place = _customPlace;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Negara',
          style: TextStyle(
            color: kTextSecondary,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          key: const Key('manual_country_field'),
          controller: _destinationController,
          readOnly: true,
          onTap: _pickCountry,
          style: const TextStyle(
            color: kDeepTeal,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
          decoration: _decoration(
            null,
            Icons.public_rounded,
            hint: 'Ketuk untuk mencari negara',
            fillColor: kSurface,
            prefix: hasCountry
                ? Padding(
                    padding: const EdgeInsets.all(12),
                    child: CountryFlag(
                      country: CountryRepository.instance.byCode(_countryCode),
                      width: 28,
                      height: 20,
                      radius: 4,
                    ),
                  )
                : null,
            suffix: const Icon(Icons.search_rounded, color: kTextSecondary),
          ),
          validator: (_) =>
              _method == LocationMethod.custom && _countryCode.isEmpty
              ? 'Pilih negara dari hasil pencarian'
              : null,
        ),
        const SizedBox(height: 14),
        InkWell(
          key: const Key('manual_place_field'),
          onTap: _pickPlace,
          borderRadius: BorderRadius.circular(12),
          child: InputDecorator(
            decoration: _decoration(
              'Lokasi Tambahan (opsional)',
              Icons.location_on_outlined,
              fillColor: kSurface,
              suffix: place == null
                  ? const Icon(Icons.search_rounded, color: kTextSecondary)
                  : IconButton(
                      tooltip: 'Hapus lokasi',
                      onPressed: () => setState(() => _customPlace = null),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: kTextSecondary,
                      ),
                    ),
            ),
            child: Text(
              place?.placeName ?? 'Ketuk untuk mencari kota atau tempat...',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: place == null ? kTextMuted : kDeepTeal,
                fontWeight: place == null ? FontWeight.w400 : FontWeight.w600,
              ),
            ),
          ),
        ),
        if (place != null &&
            (place.city != null || place.province != null)) ...[
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(
              [place.city, place.province].whereType<String>().join(', '),
              style: const TextStyle(color: kTextSecondary, fontSize: 12),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildDetectPanel() {
    final detected = _detected;
    final error = _detectError;
    final areaLine = detected == null
        ? ''
        : [
            detected.province,
            detected.city,
          ].whereType<String>().where((s) => s.trim().isNotEmpty).join(' • ');

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: _softCardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kBorder),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (detected != null) ...[
            Row(
              children: [
                CountryFlag(
                  country: CountryRepository.instance.byCode(
                    detected.countryCode,
                  ),
                  width: 32,
                  height: 22,
                  radius: 4,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        detected.country,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: kDeepTeal,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      if (areaLine.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          areaLine,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: kTextSecondary,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(height: 1, color: kBorder),
            ),
            if (detected.address != null && detected.address!.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 1),
                      child: Icon(
                        Icons.location_on_outlined,
                        size: 16,
                        color: kTextSecondary,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        detected.address!,
                        style: const TextStyle(
                          color: kDeepTeal,
                          fontSize: 12.5,
                          height: 1.35,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (detected.hasCoordinates) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.my_location_rounded,
                      size: 15,
                      color: kTextSecondary,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'Koordinat: ${detected.latitude!.toStringAsFixed(6)}, '
                      '${detected.longitude!.toStringAsFixed(6)}',
                      style: const TextStyle(
                        color: kTextSecondary,
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _GpsMiniMapPreview(
                key: const Key('gps_mini_map_preview'),
                latitude: detected.latitude!,
                longitude: detected.longitude!,
              ),
            ],
          ] else if (error != null) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: kErrorText,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    error.message,
                    style: const TextStyle(
                      color: kErrorTextDark,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ] else ...[
            Text(
              'Gunakan GPS untuk mengisi negara, wilayah, alamat, dan '
              'koordinat secara otomatis.',
              style: TextStyle(
                color: _detectMissing ? kErrorText : kTextSecondary,
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const Key('gps_detect_button'),
                onPressed: _detecting ? null : _detectLocation,
                style: OutlinedButton.styleFrom(
                  foregroundColor: kDeepTeal,
                  backgroundColor: kSurface,
                  side: const BorderSide(color: kDeepTeal, width: 1.1),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                ),
                icon: _detecting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: kDeepTeal,
                        ),
                      )
                    : const Icon(Icons.my_location_rounded, size: 17),
                label: Text(
                  _detecting
                      ? 'Mendeteksi...'
                      : (detected != null || error != null)
                      ? 'Deteksi Ulang Lokasi'
                      : 'Deteksi Lokasi Saya',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
              if (error?.failure == LocationFailure.serviceDisabled)
                OutlinedButton(
                  onPressed: _locationService.openLocationSettings,
                  child: const Text('Buka pengaturan lokasi'),
                ),
              if (error?.failure == LocationFailure.permissionDeniedForever)
                OutlinedButton(
                  onPressed: _locationService.openAppSettings,
                  child: const Text('Buka pengaturan aplikasi'),
                ),
              if (error != null)
                OutlinedButton(
                  onPressed: () =>
                      setState(() => _method = LocationMethod.custom),
                  child: const Text('Pakai Masukkan Manual'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatusSelector() {
    Widget statusCard({
      required Key key,
      required IconData icon,
      required String label,
      required bool selected,
      required Color activeColor,
      required Color activeBg,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: Material(
          color: selected ? activeBg : _softInputBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: selected ? activeColor : kBorder,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: InkWell(
            key: key,
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 22,
                    color: selected ? activeColor : kTextSecondary,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected ? activeColor : kDeepTeal,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        statusCard(
          key: const Key('status_want_card'),
          icon: _status == TravelStatus.wantToVisit
              ? Icons.bookmark_rounded
              : Icons.bookmark_border_rounded,
          label: 'Ingin Dikunjungi',
          selected: _status == TravelStatus.wantToVisit,
          activeColor: kDeepTeal,
          activeBg: _sageActiveBg,
          onTap: () => setState(() => _status = TravelStatus.wantToVisit),
        ),
        const SizedBox(width: 10),
        statusCard(
          key: const Key('status_visited_card'),
          icon: Icons.check_rounded,
          label: 'Sudah Dikunjungi',
          selected: _status == TravelStatus.visited,
          activeColor: kGreen,
          activeBg: kSoftGreen,
          onTap: () => setState(() => _status = TravelStatus.visited),
        ),
      ],
    );
  }

  Widget _buildScheduleSection() {
    final planned = _plannedVisitDate;
    final actual = _actualVisitDate;
    final canOpenCalendar = _canOpenReminderCalendar;
    final isVisited = _status == TravelStatus.visited;

    String? disabledReason;
    Key? disabledReasonKey;
    if (isVisited) {
      disabledReason =
          'Kalender pengingat nonaktif karena status perjalanan Sudah Dikunjungi.';
      disabledReasonKey = const Key('reminder_disabled_visited_info');
    } else if (planned == null) {
      disabledReason =
          'Pilih tanggal rencana perjalanan terlebih dahulu untuk mengatur pengingat.';
      disabledReasonKey = const Key('reminder_disabled_no_planned_info');
    } else if (!canOpenCalendar) {
      disabledReason =
          'Tanggal rencana terlalu dekat atau sudah lewat sehingga tidak ada tanggal pengingat mendatang yang tersedia.';
      disabledReasonKey = const Key('reminder_disabled_too_soon_info');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isVisited) ...[
          InkWell(
            key: const Key('actual_date_field'),
            onTap: _pickActualVisitDate,
            borderRadius: BorderRadius.circular(12),
            child: InputDecorator(
              decoration: _decoration(
                'Tanggal Aktual Kunjungan',
                Icons.event_available_rounded,
                fillColor: kSurface,
                suffix: actual == null
                    ? const Icon(
                        Icons.calendar_today_outlined,
                        size: 19,
                        color: kTextSecondary,
                      )
                    : IconButton(
                        key: const Key('actual_date_clear_button'),
                        tooltip: 'Hapus tanggal aktual',
                        onPressed: () =>
                            setState(() => _actualVisitDate = null),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: kTextSecondary,
                        ),
                      ),
              ),
              child: Text(
                actual == null
                    ? 'Pilih tanggal aktual (opsional)...'
                    : formatIndonesianDate(actual),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: actual == null ? kTextMuted : kDeepTeal,
                  fontWeight: actual == null
                      ? FontWeight.w400
                      : FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],
        InkWell(
          key: const Key('planned_date_field'),
          onTap: _pickPlannedVisitDate,
          borderRadius: BorderRadius.circular(12),
          child: InputDecorator(
            decoration: _decoration(
              'Tanggal Rencana Perjalanan',
              Icons.calendar_today_outlined,
              fillColor: planned == null ? _softInputBg : kSurface,
              suffix: planned == null
                  ? const Icon(
                      Icons.calendar_today_outlined,
                      size: 19,
                      color: kTextSecondary,
                    )
                  : IconButton(
                      key: const Key('planned_date_clear_button'),
                      tooltip: 'Hapus tanggal rencana',
                      onPressed: () => _applyPlannedVisitDate(null),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: kTextSecondary,
                      ),
                    ),
            ),
            child: Text(
              planned == null
                  ? 'Pilih tanggal rencana...'
                  : formatIndonesianDate(planned),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: planned == null ? kTextMuted : kDeepTeal,
                fontWeight: planned == null ? FontWeight.w400 : FontWeight.w700,
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        _buildReminderPanel(
          isVisited: isVisited,
          planned: planned,
          canOpenCalendar: canOpenCalendar,
          disabledReason: disabledReason,
          disabledReasonKey: disabledReasonKey,
        ),
      ],
    );
  }

  Widget _buildReminderPanel({
    required bool isVisited,
    required DateTime? planned,
    required bool canOpenCalendar,
    required String? disabledReason,
    required Key? disabledReasonKey,
  }) {
    final activeDates = <DateTime>[];
    final expiredDates = <DateTime>[];
    if (!isVisited && planned != null) {
      for (final date in _reminderDates) {
        if (_isReminderDayValidForCurrentTime(date)) {
          activeDates.add(date);
        } else {
          expiredDates.add(date);
        }
      }
    }

    final String summaryText;
    if (_reminderDates.isEmpty) {
      summaryText = 'Belum ada tanggal pengingat';
    } else if (isVisited) {
      summaryText = '${_reminderDates.length} tersimpan • nonaktif';
    } else if (expiredDates.isNotEmpty) {
      summaryText =
          '${activeDates.length} aktif • ${expiredDates.length} sudah lewat';
    } else {
      summaryText = '${activeDates.length} aktif';
    }

    return Container(
      key: const Key('reminder_panel_card'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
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
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Tanggal Pengingat',
                      style: TextStyle(
                        color: kDeepTeal,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      summaryText,
                      key: const Key('reminder_summary_subtitle'),
                      style: const TextStyle(
                        color: kTextSecondary,
                        fontSize: 13,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                key: const Key('open_reminder_calendar_button'),
                onPressed: canOpenCalendar ? _openReminderCalendar : null,
                style: TextButton.styleFrom(
                  foregroundColor: kDeepTeal,
                  disabledForegroundColor: kTextMuted,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.edit_outlined, size: 17),
                label: Text(
                  _reminderDates.isEmpty ? 'Pilih' : 'Ubah',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (_reminderWarning != null) ...[
            const SizedBox(height: 12),
            _buildSubtleNotice(
              key: const Key('reminder_adjustment_warning'),
              accentColor: const Color(0xFFD69A3F),
              text: _reminderWarning!,
            ),
          ],
          if (disabledReason != null) ...[
            const SizedBox(height: 10),
            Text(
              disabledReason,
              key: disabledReasonKey,
              style: const TextStyle(
                color: kTextSecondary,
                fontSize: 12.5,
                height: 1.35,
              ),
            ),
          ] else if (_reminderDates.isEmpty) ...[
            const SizedBox(height: 10),
            const Text(
              'Ketuk Pilih untuk menentukan satu atau beberapa tanggal pengingat sebelum tanggal rencana.',
              style: TextStyle(
                color: kTextSecondary,
                fontSize: 12.5,
                height: 1.35,
              ),
            ),
          ],
          if (_reminderDates.isNotEmpty) ...[
            const SizedBox(height: 14),
            _buildReminderDateGrid(isVisited: isVisited),
          ],
          if (expiredDates.isNotEmpty) ...[
            const SizedBox(height: 14),
            _buildSubtleNotice(
              key: const Key('reminder_time_past_warning'),
              accentColor: const Color(0xFFD69A3F),
              text: _formatExpiredDatesMessage(expiredDates),
            ),
          ],
          const SizedBox(height: 16),
          Divider(
            height: 1,
            thickness: 1,
            color: kBorder.withValues(alpha: 0.7),
          ),
          const SizedBox(height: 14),
          _buildReminderTimeRow(enabled: !isVisited),
        ],
      ),
    );
  }

  Widget _buildSubtleNotice({
    required Key key,
    required Color accentColor,
    required String text,
  }) {
    return IntrinsicHeight(
      key: key,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: 3.5,
            decoration: BoxDecoration(
              color: accentColor,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: kTextSecondary,
                fontSize: 12.5,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReminderDateGrid({required bool isVisited}) {
    return Column(
      key: const Key('reminder_dates_grid'),
      children: [
        for (var i = 0; i < _reminderDates.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildReminderDateChip(
                  _reminderDates[i],
                  isVisited: isVisited,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: i + 1 < _reminderDates.length
                    ? _buildReminderDateChip(
                        _reminderDates[i + 1],
                        isVisited: isVisited,
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildReminderDateChip(DateTime date, {required bool isVisited}) {
    final isActive = !isVisited && _isReminderDayValidForCurrentTime(date);
    final dateKey = TravelNote.formatDateKey(date);
    return Container(
      key: Key('reminder_date_chip_$dateKey'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isActive ? kSurface : const Color(0xFFF1F1EE),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: isActive ? kBorder : const Color(0xFFE7E6E1)),
      ),
      child: Row(
        children: [
          if (isActive) ...[
            Container(
              key: Key('reminder_date_active_dot_$dateKey'),
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: Color(0xFF7FB18D),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              formatIndonesianShortDate(date),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isActive ? kDeepTeal : kTextMuted,
                fontSize: 13.5,
                fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                decoration: isActive ? null : TextDecoration.lineThrough,
                decorationColor: kTextMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReminderTimeRow({required bool enabled}) {
    final pill = Material(
      color: enabled ? _softCardBg : const Color(0xFFF1F1EE),
      shape: StadiumBorder(
        side: BorderSide(color: enabled ? kBorder : const Color(0xFFE5E4DF)),
      ),
      child: InkWell(
        key: const Key('reminder_time_picker_button'),
        customBorder: const StadiumBorder(),
        onTap: enabled ? _openReminderTimeWheelSheet : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _compactReminderTimeLabel,
                  key: const Key('reminder_time_value'),
                  style: TextStyle(
                    color: enabled ? kDeepTeal : kTextMuted,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 19,
                  color: enabled ? kDeepTeal : kTextMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    const labelColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Waktu Pengingat',
          style: TextStyle(
            color: kDeepTeal,
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
        ),
        SizedBox(height: 2),
        Text(
          'Berlaku untuk semua tanggal',
          style: TextStyle(color: kTextSecondary, fontSize: 12.5, height: 1.3),
        ),
      ],
    );

    return LayoutBuilder(
      key: const Key('reminder_time_section'),
      builder: (context, constraints) {
        final scaledFont = MediaQuery.textScalerOf(context).scale(15);
        final estimatedPillWidth =
            _compactReminderTimeLabel.length * scaledFont + 56;
        final shouldStack = constraints.maxWidth < estimatedPillWidth + 96;
        if (shouldStack) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              labelColumn,
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                child: pill,
              ),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const Expanded(child: labelColumn),
            const SizedBox(width: 10),
            pill,
          ],
        );
      },
    );
  }

  // ----------------------------------------------------- TAB 2: ALBUM FOTO
  Widget _buildAlbumTab() {
    final full = _photos.length >= _maxPhotos;
    final remaining = _maxPhotos - _photos.length;
    final emptySlotCount = _photos.isEmpty ? 3 : math.min(remaining, 2);
    final totalGridItems = _photos.length + emptySlotCount;

    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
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
              const Text(
                'Unggah Foto Perjalanan',
                style: TextStyle(
                  color: kDeepTeal,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
              const Text(
                'Maksimal $_maxPhotos foto • Format JPG, PNG',
                style: TextStyle(color: kTextSecondary, fontSize: 12.5),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('album_gallery_button'),
                      onPressed: (_pickingPhoto || full)
                          ? null
                          : () => _addPhotos(ImageSource.gallery),
                      style: FilledButton.styleFrom(
                        backgroundColor: kDeepTeal,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(46),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                      icon: _pickingPhoto
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.photo_library_outlined, size: 18),
                      label: const Text(
                        'Pilih dari Galeri',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                  if (!kIsWeb) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('album_camera_button'),
                        onPressed: (_pickingPhoto || full)
                            ? null
                            : () => _addPhotos(ImageSource.camera),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: kDeepTeal,
                          backgroundColor: _softInputBg,
                          minimumSize: const Size.fromHeight(46),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          side: const BorderSide(color: kDeepTeal, width: 1.1),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                        icon: const Icon(Icons.photo_camera_outlined, size: 18),
                        label: const Text(
                          'Ambil Foto',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 20),
              Text(
                'Foto Terunggah (${_photos.length} dari $_maxPhotos)',
                key: const Key('album_photo_count'),
                style: const TextStyle(
                  color: kDeepTeal,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _photos.isEmpty
                    ? 'Ketuk slot + atau tombol di atas untuk menambahkan foto perjalanan.'
                    : 'Ketuk foto untuk melihat ukuran penuh • Ketuk tanda silang untuk menghapus.',
                style: const TextStyle(
                  color: kTextSecondary,
                  fontSize: 12.5,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 14),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: totalGridItems,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1,
                ),
                itemBuilder: (context, index) {
                  if (index < _photos.length) {
                    return _photoTile(index);
                  }
                  return _emptyPhotoSlot(index - _photos.length);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _photoTile(int index) {
    return GestureDetector(
      key: Key('album_photo_tile_$index'),
      onTap: () => showPhotoViewer(context, [
        for (final photo in _photos) photo.bytes,
      ], index),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.memory(
              _photos[index].bytes,
              fit: BoxFit.cover,
              cacheWidth: 320,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => Container(
                color: kSoftSeafoam,
                alignment: Alignment.center,
                child: const Icon(Icons.broken_image_outlined, color: kOcean),
              ),
            ),
          ),
          Positioned(
            top: 6,
            right: 6,
            child: Tooltip(
              message: 'Hapus foto',
              child: Material(
                color: Colors.white.withValues(alpha: 0.9),
                shape: const CircleBorder(),
                elevation: 1,
                child: InkWell(
                  key: Key('album_delete_photo_$index'),
                  customBorder: const CircleBorder(),
                  onTap: () => setState(() => _photos.removeAt(index)),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(
                      Icons.close_rounded,
                      color: kDeepTeal,
                      size: 15,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyPhotoSlot(int slotIndex) {
    return Tooltip(
      message: 'Tambah foto',
      child: CustomPaint(
        foregroundPainter: _DashedRoundedRectPainter(
          color: kTextMuted.withValues(alpha: 0.45),
          radius: 12,
        ),
        child: Material(
          color: _softCardBg,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            key: Key('album_add_slot_$slotIndex'),
            borderRadius: BorderRadius.circular(12),
            onTap: _pickingPhoto ? null : () => _addPhotos(ImageSource.gallery),
            child: const Center(
              child: Icon(Icons.add_rounded, color: kTextMuted, size: 28),
            ),
          ),
        ),
      ),
    );
  }
}

class _PhotoEntry {
  final Uint8List bytes;
  final String base64;

  const _PhotoEntry({required this.bytes, required this.base64});
}

/// Bottom bar terpisah agar pembacaan [MediaQuery.viewInsetsOf] saat keyboard
/// muncul/tutup hanya me-rebuild bar ini, bukan seluruh pohon [NoteFormPage].
class _KeyboardAwareBottomBar extends StatelessWidget {
  final bool isEdit;
  final bool disabled;
  final VoidCallback onCancel;
  final VoidCallback onSubmit;

  const _KeyboardAwareBottomBar({
    required this.isEdit,
    required this.disabled,
    required this.onCancel,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: Container(
        decoration: const BoxDecoration(
          color: kSurface,
          border: Border(top: BorderSide(color: kBorder)),
        ),
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      flex: 4,
                      child: OutlinedButton(
                        key: const Key('note_cancel_button'),
                        onPressed: disabled ? null : onCancel,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: kDeepTeal,
                          minimumSize: const Size.fromHeight(48),
                          side: const BorderSide(color: kDeepTeal, width: 1.1),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                        child: const Text(
                          'Batal',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 7,
                      child: FilledButton(
                        key: const Key('note_submit_button'),
                        onPressed: disabled ? null : onSubmit,
                        style: FilledButton.styleFrom(
                          backgroundColor: kDeepTeal,
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                        child: Text(
                          isEdit ? 'Perbarui' : 'Simpan',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800),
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

/// Preview peta mini non-interaktif dengan marker dark teal untuk koordinat GPS.
class _GpsMiniMapPreview extends StatelessWidget {
  final double latitude;
  final double longitude;

  const _GpsMiniMapPreview({
    super.key,
    required this.latitude,
    required this.longitude,
  });

  @override
  Widget build(BuildContext context) {
    final point = LatLng(latitude, longitude);
    return Container(
      height: 112,
      width: double.infinity,
      decoration: BoxDecoration(
        color: kSoftSeafoam.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kBorder),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: IgnorePointer(
          child: FlutterMap(
            options: MapOptions(
              initialCenter: point,
              initialZoom: 15,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.none,
              ),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.flutter_application_1',
                errorTileCallback: (_, _, _) {},
              ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: point,
                    width: 40,
                    height: 40,
                    alignment: Alignment.topCenter,
                    child: const Icon(
                      Icons.location_on_rounded,
                      color: kDeepTeal,
                      size: 34,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Border putus-putus untuk slot `+` kosong pada grid Album Foto.
class _DashedRoundedRectPainter extends CustomPainter {
  final Color color;
  final double radius;

  const _DashedRoundedRectPainter({required this.color, required this.radius});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);
    const dashWidth = 5.0;
    const dashSpace = 4.0;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + dashWidth, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRoundedRectPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

/// Bottom sheet wheel picker untuk memilih jam (00–23), menit (00–59), dan
/// detik (00–59) secara cepat dengan tampilan Coastal Journey.
class _ReminderTimeWheelSheet extends StatefulWidget {
  final int initialHour;
  final int initialMinute;
  final int initialSecond;

  const _ReminderTimeWheelSheet({
    required this.initialHour,
    required this.initialMinute,
    required this.initialSecond,
  });

  @override
  State<_ReminderTimeWheelSheet> createState() =>
      _ReminderTimeWheelSheetState();
}

class _ReminderTimeWheelSheetState extends State<_ReminderTimeWheelSheet> {
  late int _hour;
  late int _minute;
  late int _second;
  late final FixedExtentScrollController _hourCtrl;
  late final FixedExtentScrollController _minuteCtrl;
  late final FixedExtentScrollController _secondCtrl;

  @override
  void initState() {
    super.initState();
    _hour = widget.initialHour;
    _minute = widget.initialMinute;
    _second = widget.initialSecond;
    _hourCtrl = FixedExtentScrollController(initialItem: _hour);
    _minuteCtrl = FixedExtentScrollController(initialItem: _minute);
    _secondCtrl = FixedExtentScrollController(initialItem: _second);
  }

  @override
  void dispose() {
    _hourCtrl.dispose();
    _minuteCtrl.dispose();
    _secondCtrl.dispose();
    super.dispose();
  }

  Widget _wheel({
    required Key wheelKey,
    required String label,
    required int count,
    required int selected,
    required FixedExtentScrollController controller,
    required ValueChanged<int> onChanged,
  }) {
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: kTextSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 168,
            child: ListWheelScrollView.useDelegate(
              key: wheelKey,
              controller: controller,
              itemExtent: 42,
              physics: const FixedExtentScrollPhysics(),
              overAndUnderCenterOpacity: 0.45,
              onSelectedItemChanged: onChanged,
              childDelegate: ListWheelChildBuilderDelegate(
                childCount: count,
                builder: (context, index) {
                  final active = index == selected;
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => controller.animateToItem(
                      index,
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOut,
                    ),
                    child: Center(
                      child: Container(
                        width: 60,
                        height: 36,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: active
                            ? BoxDecoration(
                                color: kSoftSeafoam,
                                borderRadius: BorderRadius.circular(10),
                              )
                            : null,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            index.toString().padLeft(2, '0'),
                            style: TextStyle(
                              color: active ? kDeepTeal : kTextSecondary,
                              fontSize: active ? 19 : 15,
                              fontWeight: active
                                  ? FontWeight.w800
                                  : FontWeight.w500,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final preview = TravelNote.formatReminderTimeFull(_hour, _minute, _second);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.85;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 12),
      child: ConstrainedBox(
        key: const Key('time_wheel_sheet'),
        constraints: BoxConstraints(maxHeight: maxHeight, maxWidth: 640),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Atur Waktu Pengingat',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: kDeepTeal,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: kSoftSeafoam,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        preview,
                        key: const Key('time_wheel_preview'),
                        style: const TextStyle(
                          color: kDeepTeal,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _wheel(
                    wheelKey: const Key('time_wheel_hour'),
                    label: 'Jam',
                    count: 24,
                    selected: _hour,
                    controller: _hourCtrl,
                    onChanged: (v) => setState(() => _hour = v),
                  ),
                  _wheel(
                    wheelKey: const Key('time_wheel_minute'),
                    label: 'Menit',
                    count: 60,
                    selected: _minute,
                    controller: _minuteCtrl,
                    onChanged: (v) => setState(() => _minute = v),
                  ),
                  _wheel(
                    wheelKey: const Key('time_wheel_second'),
                    label: 'Detik',
                    count: 60,
                    selected: _second,
                    controller: _secondCtrl,
                    onChanged: (v) => setState(() => _second = v),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('time_wheel_cancel'),
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: kDeepTeal,
                        minimumSize: const Size.fromHeight(48),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        side: const BorderSide(color: kBorder),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Batal',
                          maxLines: 1,
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      key: const Key('time_wheel_save'),
                      onPressed: () => Navigator.pop(context, (
                        h: _hour,
                        m: _minute,
                        s: _second,
                      )),
                      style: FilledButton.styleFrom(
                        backgroundColor: kDeepTeal,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(48),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Terapkan Waktu',
                          maxLines: 1,
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
