import 'dart:convert';
import 'dart:typed_data';

/// Status sebuah catatan perjalanan.
enum TravelStatus {
  wantToVisit,
  visited;

  String get label => switch (this) {
    TravelStatus.wantToVisit => 'Ingin Dikunjungi',
    TravelStatus.visited => 'Sudah Dikunjungi',
  };

  static TravelStatus fromStorage(dynamic value) =>
      value == TravelStatus.visited.name
      ? TravelStatus.visited
      : TravelStatus.wantToVisit;
}

/// Cara lokasi catatan ditentukan.
enum LocationMethod {
  /// Dari GPS perangkat + reverse geocoding.
  detect,

  /// Dipilih manual oleh pengguna (pencarian lokasi).
  custom;

  String get label => switch (this) {
    LocationMethod.detect => 'Lokasi Saya (GPS)',
    LocationMethod.custom => 'Custom Location',
  };

  static LocationMethod fromStorage(dynamic value) =>
      value == LocationMethod.detect.name
      ? LocationMethod.detect
      : LocationMethod.custom;
}

/// Detail lokasi sebuah catatan. Semua field selain [method], [country] dan
/// [countryCode] boleh null; null berarti datanya memang tidak tersedia.
class NoteLocation {
  final LocationMethod method;
  final String country;
  final String countryCode;

  /// Nama lokasi yang dipilih (khusus Custom Location).
  final String? placeName;
  final String? province;
  final String? city;
  final String? address;
  final double? latitude;
  final double? longitude;

  const NoteLocation({
    required this.method,
    required this.country,
    required this.countryCode,
    this.placeName,
    this.province,
    this.city,
    this.address,
    this.latitude,
    this.longitude,
  });

  bool get hasCoordinates => latitude != null && longitude != null;

  factory NoteLocation.fromJson(Map<String, dynamic> json) {
    String? text(dynamic value) {
      final result = value?.toString().trim() ?? '';
      return result.isEmpty ? null : result;
    }

    double? number(dynamic value) {
      if (value is num) return value.toDouble();
      return double.tryParse('$value');
    }

    return NoteLocation(
      method: LocationMethod.fromStorage(json['method']),
      country: text(json['country']) ?? '',
      countryCode: (text(json['countryCode']) ?? '').toUpperCase(),
      placeName: text(json['placeName']),
      province: text(json['province']),
      city: text(json['city']),
      address: text(json['address']),
      latitude: number(json['latitude']),
      longitude: number(json['longitude']),
    );
  }

  Map<String, dynamic> toJson() => {
    'method': method.name,
    'country': country,
    'countryCode': countryCode,
    'placeName': placeName,
    'province': province,
    'city': city,
    'address': address,
    'latitude': latitude,
    'longitude': longitude,
  };
}

/// Sentinel internal untuk membedakan argumen yang tidak dikirim dengan
/// argumen eksplisit `null` pada [TravelNote.copyWith].
const Object _unset = Object();

/// Model catatan perjalanan untuk fitur My Travel List (Modul XIII).
///
/// Field `title`, `description` (dikirim sebagai `body`) dan `userId`
/// sesuai resource /posts JSONPlaceholder. Field `destination`,
/// `countryCode`, `status` dikirim sebagai field tambahan (JSONPlaceholder
/// membalasnya tetapi tidak menyimpannya). Foto, lokasi, dan tanggal perjalanan
/// TIDAK dikirim ke server; semuanya hanya disimpan di perangkat.
class TravelNote {
  final int id;
  final String title;

  /// Nama negara (dari data API Country Explorer).
  final String destination;

  /// Kode negara ISO alpha-2 (mis. "JP").
  final String countryCode;
  final String description;
  final TravelStatus status;

  /// Foto-foto perjalanan dalam Base64 (disimpan di perangkat, tidak dikirim
  /// ke server). Kosong bila belum ada foto.
  final List<String> photos;
  final int userId;

  /// Detail lokasi (Lokasi Saya / Custom Location). Null pada catatan lama
  /// yang dibuat sebelum fitur ini ada.
  final NoteLocation? location;

  /// Tanggal rencana kunjungan untuk status [TravelStatus.wantToVisit].
  /// Disimpan sebagai tanggal kalender (tanpa jam) dengan format `yyyy-MM-dd`.
  final DateTime? plannedVisitDate;

  /// Tanggal kunjungan aktual untuk status [TravelStatus.visited].
  /// Disimpan sebagai tanggal kalender (tanpa jam) dengan format `yyyy-MM-dd`.
  final DateTime? actualVisitDate;

  /// Daftar tanggal pengingat yang dipilih pengguna, selalu terurut kronologis
  /// tanpa duplikat dan tanpa komponen jam.
  final List<DateTime> reminderDates;

  /// Waktu pengingat bersama (jam 0–23, menit 0–59, detik 0–59) yang berlaku
  /// untuk seluruh [reminderDates] pada catatan ini. Default: `09:00:00`.
  final int reminderHour;
  final int reminderMinute;
  final int reminderSecond;

  static const int defaultReminderHour = 9;
  static const int defaultReminderMinute = 0;
  static const int defaultReminderSecond = 0;

  TravelNote({
    required this.id,
    required this.title,
    required this.destination,
    required this.countryCode,
    required this.description,
    required this.status,
    required this.userId,
    List<String> photos = const [],
    this.location,
    DateTime? plannedVisitDate,
    DateTime? actualVisitDate,
    List<DateTime> reminderDates = const [],
    int reminderHour = defaultReminderHour,
    int reminderMinute = defaultReminderMinute,
    int reminderSecond = defaultReminderSecond,
  }) : photos = photos.isEmpty ? const [] : List<String>.unmodifiable(photos),
       plannedVisitDate = plannedVisitDate == null
           ? null
           : normalizeDate(plannedVisitDate),
       actualVisitDate = actualVisitDate == null
           ? null
           : normalizeDate(actualVisitDate),
       reminderDates = reminderDates.isEmpty
           ? const []
           : normalizeReminderDates(reminderDates),
       reminderHour = clampReminderHour(reminderHour),
       reminderMinute = clampReminderMinute(reminderMinute),
       reminderSecond = clampReminderSecond(reminderSecond);

  static int clampReminderHour(int value) => value.clamp(0, 23);
  static int clampReminderMinute(int value) => value.clamp(0, 59);
  static int clampReminderSecond(int value) => value.clamp(0, 59);

  /// Format waktu pengingat lengkap `HH:mm:ss` (mis. `08:30:15`, `09:00:00`).
  static String formatReminderTimeFull(int hour, int minute, int second) {
    final hh = clampReminderHour(hour).toString().padLeft(2, '0');
    final mm = clampReminderMinute(minute).toString().padLeft(2, '0');
    final ss = clampReminderSecond(second).toString().padLeft(2, '0');
    return '$hh:$mm:$ss';
  }

  /// Format ringkas untuk tampilan status: `HH.mm` bila detik 0 (kompatibel
  /// dengan format `09.00`), atau `HH:mm:ss` bila detik tidak 0.
  static String formatReminderTimeDisplay(int hour, int minute, int second) {
    final h = clampReminderHour(hour);
    final m = clampReminderMinute(minute);
    final s = clampReminderSecond(second);
    final hh = h.toString().padLeft(2, '0');
    final mm = m.toString().padLeft(2, '0');
    if (s == 0) return '$hh.$mm';
    final ss = s.toString().padLeft(2, '0');
    return '$hh:$mm:$ss';
  }

  String get formattedReminderTime =>
      formatReminderTimeFull(reminderHour, reminderMinute, reminderSecond);

  String get formattedReminderTimeDisplay =>
      formatReminderTimeDisplay(reminderHour, reminderMinute, reminderSecond);

  static final RegExp _dateKeyPattern = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})(?:[T\s].*)?$',
  );

  /// Menghilangkan komponen jam/menit/detik serta zona waktu agar tanggal
  /// kalender tetap konsisten saat disimpan maupun dibaca kembali.
  static DateTime normalizeDate(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  /// Memformat tanggal kalender ke string `yyyy-MM-dd`.
  static String formatDateKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Membaca tanggal kalender dari string `yyyy-MM-dd` (atau `DateTime`) tanpa
  /// pergeseran zona waktu. Mengembalikan `null` bila kosong atau tidak valid.
  static DateTime? parseDateKey(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return normalizeDate(value);
    final raw = value.toString().trim();
    if (raw.isEmpty) return null;
    final match = _dateKeyPattern.firstMatch(raw);
    if (match == null) return null;
    final year = int.tryParse(match.group(1)!);
    final month = int.tryParse(match.group(2)!);
    final day = int.tryParse(match.group(3)!);
    if (year == null || month == null || day == null) return null;
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final parsed = DateTime(year, month, day);
    // Tolak tanggal kalender yang tidak valid seperti 2026-02-30.
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      return null;
    }
    return parsed;
  }

  /// Menormalisasi daftar tanggal pengingat: menghapus jam, menghilangkan
  /// duplikat, dan mengurutkan secara kronologis (menaik).
  static List<DateTime> normalizeReminderDates(Iterable<DateTime> dates) {
    final unique = <DateTime>{};
    for (final date in dates) {
      unique.add(normalizeDate(date));
    }
    final sorted = unique.toList()..sort();
    return List<DateTime>.unmodifiable(sorted);
  }

  /// JSONPlaceholder hanya memiliki resource /posts/1 sampai /posts/100.
  static const int maxServerId = 100;

  /// True jika catatan ini punya padanan resource di server demo.
  /// Catatan yang dibuat lewat POST mendapat id palsu (101) sehingga
  /// PUT/DELETE ke id tersebut tidak valid di server demo.
  bool get existsOnDemoServer => id >= 1 && id <= maxServerId;

  bool get hasCountry => countryCode.isNotEmpty;

  List<Uint8List>? _cachedPhotoBytes;

  /// Byte semua foto (di-memoize per instance imutabel agar tidak men-decode
  /// Base64 berulang saat scrolling/rebuild); foto dengan Base64 rusak dilewati.
  List<Uint8List> get photoBytesList {
    final cached = _cachedPhotoBytes;
    if (cached != null) return cached;
    if (photos.isEmpty) {
      return _cachedPhotoBytes = const <Uint8List>[];
    }
    final result = <Uint8List>[];
    for (final data in photos) {
      if (data.isEmpty) continue;
      try {
        result.add(base64Decode(data));
      } catch (_) {
        // Lewati foto rusak.
      }
    }
    return _cachedPhotoBytes = List<Uint8List>.unmodifiable(result);
  }

  /// Membaca dari penyimpanan lokal / respons server. Tahan terhadap null dan
  /// kompatibel dengan JSON versi lama yang belum memiliki properti tanggal.
  factory TravelNote.fromJson(Map<String, dynamic> json) {
    String text(dynamic value, String fallback) {
      final result = value?.toString().trim() ?? '';
      return result.isEmpty ? fallback : result;
    }

    int number(dynamic value, int fallback) {
      if (value is num) return value.toInt();
      return int.tryParse('$value') ?? fallback;
    }

    // Mendukung data lama yang hanya punya satu foto ("photoBase64").
    final photos = <String>[];
    final rawPhotos = json['photos'];
    if (rawPhotos is List) {
      for (final item in rawPhotos) {
        if (item is String && item.isNotEmpty) photos.add(item);
      }
    }
    final legacy = json['photoBase64'];
    if (photos.isEmpty && legacy is String && legacy.isNotEmpty) {
      photos.add(legacy);
    }

    final rawLocation = json['location'];

    final reminderDates = <DateTime>[];
    final rawReminders = json['reminderDates'];
    if (rawReminders is List) {
      for (final item in rawReminders) {
        final parsed = parseDateKey(item);
        if (parsed != null) reminderDates.add(parsed);
      }
    }

    return TravelNote(
      id: number(json['id'], 0),
      title: text(json['title'], 'Tanpa judul'),
      destination: text(json['destination'], ''),
      countryCode: text(json['countryCode'], '').toUpperCase(),
      description: text(json['description'] ?? json['body'], ''),
      status: TravelStatus.fromStorage(json['status']),
      photos: photos,
      userId: number(json['userId'], 1),
      location: rawLocation is Map<String, dynamic>
          ? NoteLocation.fromJson(rawLocation)
          : null,
      plannedVisitDate: parseDateKey(json['plannedVisitDate']),
      actualVisitDate: parseDateKey(json['actualVisitDate']),
      reminderDates: reminderDates,
      reminderHour: number(json['reminderHour'], defaultReminderHour),
      reminderMinute: number(json['reminderMinute'], defaultReminderMinute),
      reminderSecond: number(json['reminderSecond'], defaultReminderSecond),
    );
  }

  /// Format penyimpanan lokal (lengkap, termasuk foto, lokasi, tanggal, dan
  /// waktu pengingat).
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'destination': destination,
      'countryCode': countryCode,
      'description': description,
      'status': status.name,
      'photos': photos,
      'userId': userId,
      if (location != null) 'location': location?.toJson(),
      if (plannedVisitDate != null)
        'plannedVisitDate': formatDateKey(plannedVisitDate!),
      if (actualVisitDate != null)
        'actualVisitDate': formatDateKey(actualVisitDate!),
      'reminderDates': reminderDates.map(formatDateKey).toList(),
      'reminderHour': reminderHour,
      'reminderMinute': reminderMinute,
      'reminderSecond': reminderSecond,
    };
  }

  /// Format body request ke JSONPlaceholder (tanpa foto).
  Map<String, dynamic> toServerJson({bool includeId = true}) {
    return {
      if (includeId) 'id': id,
      'title': title,
      'body': description,
      'userId': userId,
      'destination': destination,
      'countryCode': countryCode,
      'status': status.name,
    };
  }

  /// Membuat salinan dengan perubahan sebagian field.
  ///
  /// Properti nullable ([location], [plannedVisitDate], [actualVisitDate])
  /// memakai sentinel [_unset] sehingga mengirim nilai eksplisit `null`
  /// mengosongkan properti menjadi `null`, sedangkan tidak mengirim parameter
  /// akan mempertahankan nilai lama.
  TravelNote copyWith({
    int? id,
    String? title,
    String? destination,
    String? countryCode,
    String? description,
    TravelStatus? status,
    List<String>? photos,
    int? userId,
    Object? location = _unset,
    Object? plannedVisitDate = _unset,
    Object? actualVisitDate = _unset,
    List<DateTime>? reminderDates,
    int? reminderHour,
    int? reminderMinute,
    int? reminderSecond,
  }) {
    return TravelNote(
      id: id ?? this.id,
      title: title ?? this.title,
      destination: destination ?? this.destination,
      countryCode: countryCode ?? this.countryCode,
      description: description ?? this.description,
      status: status ?? this.status,
      photos: photos ?? this.photos,
      userId: userId ?? this.userId,
      location: identical(location, _unset)
          ? this.location
          : location as NoteLocation?,
      plannedVisitDate: identical(plannedVisitDate, _unset)
          ? this.plannedVisitDate
          : plannedVisitDate as DateTime?,
      actualVisitDate: identical(actualVisitDate, _unset)
          ? this.actualVisitDate
          : actualVisitDate as DateTime?,
      reminderDates: reminderDates ?? this.reminderDates,
      reminderHour: reminderHour ?? this.reminderHour,
      reminderMinute: reminderMinute ?? this.reminderMinute,
      reminderSecond: reminderSecond ?? this.reminderSecond,
    );
  }
}
