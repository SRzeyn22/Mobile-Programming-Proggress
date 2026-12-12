import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../model/travel_note.dart';

/// Ringkasan hasil sinkronisasi notifikasi untuk satu catatan atau satu akun.
class NotificationSyncResult {
  final int scheduledCount;
  final int skippedPastCount;
  final int skippedInvalidDateCount;
  final int cancelledCount;
  final bool permissionGranted;
  final bool usedInexactFallback;

  const NotificationSyncResult({
    this.scheduledCount = 0,
    this.skippedPastCount = 0,
    this.skippedInvalidDateCount = 0,
    this.cancelledCount = 0,
    this.permissionGranted = true,
    this.usedInexactFallback = false,
  });
}

/// Abstraksi lapisan native notifikasi agar [TravelNotificationService] dapat
/// diuji secara terisolasi tanpa memanggil platform channel Android.
abstract class TravelNotificationAdapter {
  Future<bool> initialize();
  Future<bool> areNotificationsEnabled();
  Future<bool> requestNotificationsPermission();
  Future<bool> canScheduleExactNotifications();
  Future<bool> requestExactAlarmsPermission();
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required AndroidScheduleMode scheduleMode,
    String? payload,
  });
  Future<void> cancel(int id);
  Future<void> cancelAll();
}

/// Implementasi adapter resmi memakai `flutter_local_notifications` 22.3.3.
class FlutterLocalTravelNotificationAdapter
    implements TravelNotificationAdapter {
  FlutterLocalTravelNotificationAdapter({
    FlutterLocalNotificationsPlugin? plugin,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String channelId = 'travel_reminders_v1';
  static const String channelName = 'Pengingat Perjalanan';
  static const String channelDescription =
      'Notifikasi pengingat tanggal rencana perjalanan dari My Travel List.';
  static const String defaultAndroidIcon = 'ic_stat_notification';

  final FlutterLocalNotificationsPlugin _plugin;
  bool _pluginInitialized = false;
  bool _pluginAvailable = true;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  AndroidFlutterLocalNotificationsPlugin? get _androidPlugin {
    if (!_isAndroid || !_pluginAvailable) return null;
    try {
      return _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
    } catch (_) {
      // Di lingkungan `flutter test` tanpa registrant native,
      // `FlutterLocalNotificationsPlatform.instance` belum diinisialisasi.
      _pluginAvailable = false;
      return null;
    }
  }

  NotificationDetails get _notificationDetails => const NotificationDetails(
    android: AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDescription,
      importance: Importance.high,
      priority: Priority.high,
      icon: defaultAndroidIcon,
    ),
  );

  @override
  Future<bool> initialize() async {
    if (_pluginInitialized) return true;
    if (!_isAndroid) {
      _pluginInitialized = true;
      return true;
    }
    final android = _androidPlugin;
    if (android == null) return false;
    try {
      final result = await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings(defaultAndroidIcon),
        ),
      );
      await android.createNotificationChannel(
        const AndroidNotificationChannel(
          channelId,
          channelName,
          description: channelDescription,
          importance: Importance.high,
        ),
      );
      _pluginInitialized = result ?? true;
      return _pluginInitialized;
    } on MissingPluginException {
      _pluginAvailable = false;
      return false;
    } on PlatformException {
      return false;
    } on UnimplementedError {
      _pluginAvailable = false;
      return false;
    }
  }

  @override
  Future<bool> areNotificationsEnabled() async {
    final android = _androidPlugin;
    if (android == null) return false;
    try {
      return await android.areNotificationsEnabled() ?? false;
    } on MissingPluginException {
      _pluginAvailable = false;
      return false;
    } on PlatformException {
      return false;
    } on UnimplementedError {
      return false;
    }
  }

  @override
  Future<bool> requestNotificationsPermission() async {
    final android = _androidPlugin;
    if (android == null) return false;
    try {
      return await android.requestNotificationsPermission() ?? false;
    } on MissingPluginException {
      _pluginAvailable = false;
      return false;
    } on PlatformException {
      return false;
    } on UnimplementedError {
      return false;
    }
  }

  @override
  Future<bool> canScheduleExactNotifications() async {
    final android = _androidPlugin;
    if (android == null) return false;
    try {
      return await android.canScheduleExactNotifications() ?? false;
    } on MissingPluginException {
      _pluginAvailable = false;
      return false;
    } on PlatformException {
      return false;
    } on UnimplementedError {
      return false;
    }
  }

  @override
  Future<bool> requestExactAlarmsPermission() async {
    final android = _androidPlugin;
    if (android == null) return false;
    try {
      return await android.requestExactAlarmsPermission() ?? false;
    } on MissingPluginException {
      _pluginAvailable = false;
      return false;
    } on PlatformException {
      return false;
    } on UnimplementedError {
      return false;
    }
  }

  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required AndroidScheduleMode scheduleMode,
    String? payload,
  }) async {
    if (_androidPlugin == null) return;
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduledDate,
      notificationDetails: _notificationDetails,
      androidScheduleMode: scheduleMode,
      payload: payload,
    );
  }

  @override
  Future<void> cancel(int id) async {
    if (_androidPlugin == null) return;
    try {
      await _plugin.cancel(id: id);
    } on MissingPluginException {
      _pluginAvailable = false;
    } on PlatformException {
      // Abaikan kegagalan pembatalan platform agar alur UI tetap stabil.
    } on UnimplementedError {
      // Platform tidak mendukung pembatalan.
    }
  }

  @override
  Future<void> cancelAll() async {
    if (_androidPlugin == null) return;
    try {
      await _plugin.cancelAll();
    } on MissingPluginException {
      _pluginAvailable = false;
    } on PlatformException {
      // Abaikan kegagalan platform agar logout tetap selesai.
    } on UnimplementedError {
      // Platform tidak mendukung cancelAll.
    }
  }
}

/// Layanan penjadwalan dan isolasi notifikasi lokal My Travel List.
///
/// Prinsip utama:
/// - Pengingat hanya dijadwalkan bila status `wantToVisit`, `plannedVisitDate`
///   terisi, dan setiap tanggal pengingat berada **lebih awal daripada**
///   `plannedVisitDate` serta masih di masa mendatang (pukul **09:00** waktu
///   lokal perangkat).
/// - Tanggal yang sudah lewat (termasuk hari ini bila pukul 09:00 sudah lewat)
///   atau tidak lebih awal dari `plannedVisitDate` tidak pernah dijadwalkan.
/// - Notifikasi Android bersifat device-wide, sehingga layanan ini membatalkan
///   seluruh notifikasi sistem saat logout/ganti akun dan menjadwalkan ulang
///   hanya pengingat milik akun yang sedang aktif tanpa menghapus data
///   `reminderDates` di `SharedPreferences`.
class TravelNotificationService {
  TravelNotificationService({
    TravelNotificationAdapter? adapter,
    DateTime Function()? clock,
    this.locationOverride,
    int Function(String ownerKey)? idHasher,
  }) : _adapter = adapter ?? FlutterLocalTravelNotificationAdapter(),
       _clock = clock ?? DateTime.now,
       _idHasher = idHasher ?? _fnv1aPositiveId;

  static final TravelNotificationService instance = TravelNotificationService();

  static const String notificationTitle = 'Pengingat Perjalanan';
  static const int defaultReminderHour = TravelNote.defaultReminderHour;
  static const int defaultReminderMinute = TravelNote.defaultReminderMinute;
  static const int defaultReminderSecond = TravelNote.defaultReminderSecond;

  static bool _timeZonesInitialized = false;

  final TravelNotificationAdapter _adapter;
  final DateTime Function() _clock;
  final tz.Location? locationOverride;
  final int Function(String ownerKey) _idHasher;

  bool _initialized = false;
  tz.Location? _localLocation;
  Duration? _cachedOffset;
  String? _cachedTzName;
  int? _activeUserId;
  int _generation = 0;
  int _accountSwitchToken = 0;
  Future<void>? _opQueue;

  /// Peta `noteId -> set notificationId` yang sedang terjadwal untuk akun aktif.
  final Map<int, Set<int>> _scheduledIdsByNote = <int, Set<int>>{};

  /// Peta `notificationId -> ownerKey` (`u:<uid>|n:<nid>|d:<yyyy-MM-dd>`) untuk
  /// mendeteksi & menyelesaikan potensi benturan hash 31-bit dan mencegah
  /// pembatalan notifikasi milik catatan lain.
  final Map<int, String> _idOwnerById = <int, String>{};

  /// Peta balik `ownerKey -> notificationId` agar ID yang sudah dialokasikan
  /// (termasuk hasil linear probing) selalu konsisten saat dibatalkan.
  final Map<String, int> _idByOwnerKey = <String, int>{};

  bool get isInitialized => _initialized;
  int? get activeUserId => _activeUserId;
  int get currentSwitchToken => _accountSwitchToken;
  tz.Location get localLocation => _ensureLocalLocation();

  // ------------------------------------------------------ VALIDASI TANGGAL
  /// Mengembalikan `true` jika [note] memiliki minimal satu tanggal pengingat
  /// yang memenuhi syarat struktur (`wantToVisit`, `plannedVisitDate != null`,
  /// dan lebih awal dari `plannedVisitDate`).
  static bool hasSchedulableReminders(TravelNote note) {
    if (note.status != TravelStatus.wantToVisit) return false;
    final planned = note.plannedVisitDate;
    if (planned == null || note.reminderDates.isEmpty) return false;
    final plannedDay = TravelNote.normalizeDate(planned);
    return note.reminderDates.any(
      (d) => TravelNote.normalizeDate(d).isBefore(plannedDay),
    );
  }

  /// Mengembalikan `true` jika [reminderDate] secara kalender lebih awal
  /// daripada [TravelNote.plannedVisitDate] pada catatan berstatus
  /// [TravelStatus.wantToVisit].
  static bool isReminderBeforePlannedVisit(
    TravelNote note,
    DateTime reminderDate,
  ) {
    if (note.status != TravelStatus.wantToVisit) return false;
    final planned = note.plannedVisitDate;
    if (planned == null) return false;
    return TravelNote.normalizeDate(
      reminderDate,
    ).isBefore(TravelNote.normalizeDate(planned));
  }

  // --------------------------------------------------------- ID & KONTEN
  static String _ownerKeyFor({
    required int userId,
    required int noteId,
    required DateTime reminderDate,
  }) {
    final dateKey = TravelNote.formatDateKey(
      TravelNote.normalizeDate(reminderDate),
    );
    return 'u:$userId|n:$noteId|d:$dateKey';
  }

  static int _fnv1aPositiveId(String raw) {
    var hash = 0x811c9dc5;
    for (final unit in raw.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    final positive = hash & 0x7fffffff;
    return positive == 0 ? 1 : positive;
  }

  /// Menghasilkan ID notifikasi Android deterministik yang positif dalam
  /// rentang 31-bit (`1 .. 2147483647`) dan unik per kombinasi
  /// `(userId, noteId, yyyy-MM-dd)`.
  static int notificationIdFor({
    required int userId,
    required int noteId,
    required DateTime reminderDate,
  }) {
    return _fnv1aPositiveId(
      _ownerKeyFor(userId: userId, noteId: noteId, reminderDate: reminderDate),
    );
  }

  /// Mengalokasikan ID 31-bit positif untuk [ownerKey] dengan linear probing
  /// apabila terjadi benturan hash terhadap entri catatan lain yang aktif.
  int _allocateNotificationId(String ownerKey) {
    final existing = _idByOwnerKey[ownerKey];
    if (existing != null) return existing;

    var candidate = _idHasher(ownerKey) & 0x7fffffff;
    if (candidate == 0) candidate = 1;

    while (_idOwnerById.containsKey(candidate) &&
        _idOwnerById[candidate] != ownerKey) {
      candidate = candidate == 0x7fffffff ? 1 : candidate + 1;
    }
    _idOwnerById[candidate] = ownerKey;
    _idByOwnerKey[ownerKey] = candidate;
    return candidate;
  }

  void _releaseNotificationId(int id) {
    final ownerKey = _idOwnerById.remove(id);
    if (ownerKey != null) {
      _idByOwnerKey.remove(ownerKey);
    }
  }

  void _clearTrackedIds() {
    _scheduledIdsByNote.clear();
    _idOwnerById.clear();
    _idByOwnerKey.clear();
  }

  /// Menyusun isi notifikasi sesuai tanggal pengingat aktual relatif terhadap
  /// [TravelNote.plannedVisitDate], tanpa menyebut "Besok" jika bukan H-1.
  static String buildNotificationBody(TravelNote note, DateTime reminderDate) {
    final destination = note.destination.trim().isNotEmpty
        ? note.destination.trim()
        : (note.title.trim().isNotEmpty ? note.title.trim() : 'tujuanmu');
    final reminderDay = TravelNote.normalizeDate(reminderDate);
    final plannedDay = note.plannedVisitDate == null
        ? null
        : TravelNote.normalizeDate(note.plannedVisitDate!);

    if (plannedDay != null) {
      final daysUntilTrip = plannedDay.difference(reminderDay).inDays;
      if (daysUntilTrip == 1) {
        return 'Besok kamu memiliki rencana perjalanan ke $destination.';
      }
      if (daysUntilTrip == 0) {
        return 'Hari ini adalah rencana perjalananmu ke $destination.';
      }
      if (daysUntilTrip > 1) {
        return '$daysUntilTrip hari lagi menuju rencana perjalananmu ke $destination.';
      }
    }

    final dateText = TravelNote.formatDateKey(reminderDay);
    return 'Kamu memiliki rencana perjalanan ke $destination (pengingat $dateText).';
  }

  // ------------------------------------------------------- INISIALISASI
  /// Menginisialisasi database timezone, lokasi zona waktu lokal perangkat,
  /// dan plugin notifikasi lokal.
  Future<bool> initialize() async {
    _ensureLocalLocation();
    if (_initialized) return true;
    final ok = await _adapter.initialize();
    _initialized = true;
    return ok;
  }

  tz.Location _ensureLocalLocation() {
    if (!_timeZonesInitialized) {
      tz_data.initializeTimeZones();
      _timeZonesInitialized = true;
    }
    if (locationOverride != null) {
      _localLocation = locationOverride;
      tz.setLocalLocation(_localLocation!);
      return _localLocation!;
    }

    final now = _clock();
    final offset = now.timeZoneOffset;
    final tzName = now.timeZoneName.trim();

    if (_localLocation == null ||
        _cachedOffset != offset ||
        _cachedTzName != tzName) {
      _localLocation = _resolveLocalLocation(now, offset, tzName);
      _cachedOffset = offset;
      _cachedTzName = tzName;
    }
    tz.setLocalLocation(_localLocation!);
    return _localLocation!;
  }

  /// Menentukan [tz.Location] mengikuti zona waktu lokal perangkat tanpa
  /// mengasumsikan sembarang fixed-offset setara dengan zona IANA ber-DST.
  tz.Location _resolveLocalLocation(
    DateTime now,
    Duration offset,
    String tzName,
  ) {
    final db = tz.timeZoneDatabase.locations;

    // 1. Nama zona waktu perangkat langsung berupa nama IANA yang valid.
    if (db.containsKey(tzName)) {
      final exact = db[tzName]!;
      if (tz.TZDateTime.from(now, exact).timeZoneOffset == offset) {
        return exact;
      }
    }

    // 2. Singkatan eksplisit non-DST yang tidak ambigu (zona waktu Indonesia).
    const explicitIndonesianZones = <String, (int, String)>{
      'WIB': (420, 'Asia/Jakarta'),
      'WITA': (480, 'Asia/Makassar'),
      'WIT': (540, 'Asia/Jayapura'),
    };
    final explicit = explicitIndonesianZones[tzName.toUpperCase()];
    if (explicit != null &&
        explicit.$1 == offset.inMinutes &&
        db.containsKey(explicit.$2)) {
      return db[explicit.$2]!;
    }

    // 3. Jika nama zona dari OS bukan nama IANA dan bukan singkatan eksplisit
    //    di atas, JANGAN menebak sembarang zona IANA lain berdasarkan offset
    //    semata (karena zona IANA dengan offset sama saat ini bisa memiliki
    //    aturan DST berbeda di tanggal mendatang). Gunakan lokasi lokal
    //    berbasis offset aktif perangkat.
    final sign = offset.isNegative ? '-' : '+';
    final absMinutes = offset.inMinutes.abs();
    final hh = (absMinutes ~/ 60).toString().padLeft(2, '0');
    final mm = (absMinutes % 60).toString().padLeft(2, '0');
    final label = tzName.isEmpty ? 'LOCAL($sign$hh:$mm)' : tzName;
    return tz.Location(label, const <int>[], const <int>[], <tz.TimeZone>[
      tz.TimeZone(offset, isDst: false, abbreviation: label),
    ]);
  }

  // --------------------------------------------------------------- IZIN
  Future<bool> hasNotificationPermission() async {
    await initialize();
    return _adapter.areNotificationsEnabled();
  }

  Future<bool> requestNotificationPermission() async {
    await initialize();
    final enabled = await _adapter.areNotificationsEnabled();
    if (enabled) return true;
    return _adapter.requestNotificationsPermission();
  }

  Future<bool> requestExactAlarmPermission() async {
    await initialize();
    final canExact = await _adapter.canScheduleExactNotifications();
    if (canExact) return true;
    return _adapter.requestExactAlarmsPermission();
  }

  // ---------------------------------------------------- ISOLASI AKUN
  /// Dipanggil secara sinkron begitu proses pergantian akun dimulai agar
  /// operasi asinkron milik akun sebelumnya langsung gugur. Mengembalikan token
  /// pergantian akun untuk diteruskan ke [resyncForUser].
  int beginAccountSwitch(int userId) {
    ++_generation;
    final token = ++_accountSwitchToken;
    _activeUserId = userId;
    return token;
  }

  /// Membatalkan seluruh notifikasi terjadwal pada sistem Android ketika
  /// pengguna logout tanpa menghapus data `reminderDates` di penyimpanan lokal.
  Future<void> clearSession() {
    final gen = ++_generation;
    ++_accountSwitchToken;
    _activeUserId = null;
    _clearTrackedIds();
    return _enqueue(() async {
      if (gen != _generation) return;
      await initialize();
      if (gen != _generation) return;
      await _adapter.cancelAll();
    });
  }

  /// Menyelaraskan seluruh notifikasi perangkat agar HANYA berisi pengingat
  /// aktif milik [userId] dari daftar [notes].
  ///
  /// Jika [switchToken] diberikan dan sudah tidak cocok dengan token akun
  /// terkini, operasi dianggap kedaluwarsa (stale) dan langsung diabaikan.
  Future<NotificationSyncResult> resyncForUser(
    int userId,
    List<TravelNote> notes, {
    int? switchToken,
  }) {
    if (switchToken != null && switchToken != _accountSwitchToken) {
      return Future<NotificationSyncResult>.value(
        const NotificationSyncResult(),
      );
    }
    final gen = ++_generation;
    final effectiveToken = switchToken ?? ++_accountSwitchToken;
    _activeUserId = userId;
    return _enqueue(() async {
      if (gen != _generation ||
          effectiveToken != _accountSwitchToken ||
          _activeUserId != userId) {
        return const NotificationSyncResult();
      }
      await initialize();
      if (gen != _generation ||
          effectiveToken != _accountSwitchToken ||
          _activeUserId != userId) {
        return const NotificationSyncResult();
      }

      // Bersihkan seluruh jadwal perangkat terlebih dahulu agar notifikasi
      // akun sebelumnya tidak pernah tersisa.
      await _adapter.cancelAll();
      _clearTrackedIds();
      if (gen != _generation ||
          effectiveToken != _accountSwitchToken ||
          _activeUserId != userId) {
        return const NotificationSyncResult();
      }

      final eligibleNotes = notes
          .where((n) => n.userId == userId && hasSchedulableReminders(n))
          .toList();
      if (eligibleNotes.isEmpty) {
        return const NotificationSyncResult();
      }

      final granted = await _adapter.areNotificationsEnabled();
      if (gen != _generation ||
          effectiveToken != _accountSwitchToken ||
          _activeUserId != userId) {
        return const NotificationSyncResult();
      }
      if (!granted) {
        return const NotificationSyncResult(permissionGranted: false);
      }

      var scheduled = 0;
      var skippedPast = 0;
      var skippedInvalid = 0;
      var usedFallback = false;

      for (final note in eligibleNotes) {
        if (gen != _generation ||
            effectiveToken != _accountSwitchToken ||
            _activeUserId != userId) {
          return NotificationSyncResult(
            scheduledCount: scheduled,
            skippedPastCount: skippedPast,
            skippedInvalidDateCount: skippedInvalid,
            permissionGranted: true,
            usedInexactFallback: usedFallback,
          );
        }
        final result = await _scheduleNoteInternal(
          note: note,
          expectedGeneration: gen,
          expectedUserId: userId,
        );
        scheduled += result.scheduledCount;
        skippedPast += result.skippedPastCount;
        skippedInvalid += result.skippedInvalidDateCount;
        usedFallback = usedFallback || result.usedInexactFallback;
      }

      return NotificationSyncResult(
        scheduledCount: scheduled,
        skippedPastCount: skippedPast,
        skippedInvalidDateCount: skippedInvalid,
        permissionGranted: true,
        usedInexactFallback: usedFallback,
      );
    });
  }

  // ------------------------------------------------ SINKRONISASI CATATAN
  /// Menyelaraskan jadwal notifikasi untuk satu catatan:
  /// - Membatalkan seluruh pengingat lama catatan tersebut.
  /// - Bila status `visited`, `plannedVisitDate == null`, atau tidak ada
  ///   tanggal pengingat valid (`< plannedVisitDate`), berhenti setelah
  ///   membatalkan pengingat aktif.
  /// - Bila status `wantToVisit` dan memiliki `plannedVisitDate` + pengingat
  ///   valid, menjadwalkan ulang tanggal-tanggal mendatang pada pukul 09:00 lokal.
  Future<NotificationSyncResult> syncForNote(
    TravelNote note, {
    TravelNote? previousNote,
    bool requestPermissionIfNeeded = false,
  }) {
    final gen = _generation;
    final expectedUser = _activeUserId;
    if (expectedUser != null && note.userId != expectedUser) {
      return Future<NotificationSyncResult>.value(
        const NotificationSyncResult(),
      );
    }

    return _enqueue(() async {
      if (gen != _generation || _activeUserId != expectedUser) {
        return const NotificationSyncResult();
      }
      await initialize();
      if (gen != _generation || _activeUserId != expectedUser) {
        return const NotificationSyncResult();
      }

      final cancelled = await _cancelNoteIds(
        note: note,
        previousNote: previousNote,
      );
      if (gen != _generation || _activeUserId != expectedUser) {
        return NotificationSyncResult(cancelledCount: cancelled);
      }

      if (note.status != TravelStatus.wantToVisit ||
          note.reminderDates.isEmpty) {
        return NotificationSyncResult(cancelledCount: cancelled);
      }

      if (note.plannedVisitDate == null) {
        return NotificationSyncResult(
          skippedInvalidDateCount: note.reminderDates.length,
          cancelledCount: cancelled,
        );
      }

      if (!hasSchedulableReminders(note)) {
        return NotificationSyncResult(
          skippedInvalidDateCount: note.reminderDates.length,
          cancelledCount: cancelled,
        );
      }

      var granted = await _adapter.areNotificationsEnabled();
      if (!granted && requestPermissionIfNeeded) {
        granted = await _adapter.requestNotificationsPermission();
      }
      if (gen != _generation || _activeUserId != expectedUser) {
        return NotificationSyncResult(cancelledCount: cancelled);
      }
      if (!granted) {
        return NotificationSyncResult(
          cancelledCount: cancelled,
          permissionGranted: false,
        );
      }

      final result = await _scheduleNoteInternal(
        note: note,
        expectedGeneration: gen,
        expectedUserId: expectedUser,
      );
      return NotificationSyncResult(
        scheduledCount: result.scheduledCount,
        skippedPastCount: result.skippedPastCount,
        skippedInvalidDateCount: result.skippedInvalidDateCount,
        cancelledCount: cancelled,
        permissionGranted: true,
        usedInexactFallback: result.usedInexactFallback,
      );
    });
  }

  /// Membatalkan seluruh notifikasi yang terkait dengan [note].
  Future<int> cancelForNote(TravelNote note) {
    final gen = _generation;
    final expectedUser = _activeUserId;
    if (expectedUser != null && note.userId != expectedUser) {
      return Future<int>.value(0);
    }

    return _enqueue(() async {
      if (gen != _generation || _activeUserId != expectedUser) return 0;
      await initialize();
      if (gen != _generation || _activeUserId != expectedUser) return 0;
      return _cancelNoteIds(note: note);
    });
  }

  // ------------------------------------------------------------- INTERNAL
  Future<int> _cancelNoteIds({
    required TravelNote note,
    TravelNote? previousNote,
  }) async {
    final idsToCancel = <int>{};
    final tracked = _scheduledIdsByNote.remove(note.id);
    if (tracked != null) {
      idsToCancel.addAll(tracked);
    }

    void collectIfOwnedBy(TravelNote source) {
      for (final date in source.reminderDates) {
        final ownerKey = _ownerKeyFor(
          userId: source.userId,
          noteId: source.id,
          reminderDate: date,
        );
        final mappedId = _idByOwnerKey[ownerKey];
        if (mappedId != null) {
          idsToCancel.add(mappedId);
          continue;
        }
        // Jika belum pernah terlacak di RAM (mis. setelah restart tanpa
        // resync), pakai ID deterministik HANYA bila tidak dimiliki entri lain.
        var candidate = _idHasher(ownerKey) & 0x7fffffff;
        if (candidate == 0) candidate = 1;
        final currentOwner = _idOwnerById[candidate];
        if (currentOwner == null || currentOwner == ownerKey) {
          idsToCancel.add(candidate);
        }
      }
    }

    collectIfOwnedBy(note);
    if (previousNote != null) {
      collectIfOwnedBy(previousNote);
    }

    for (final id in idsToCancel) {
      _releaseNotificationId(id);
      await _adapter.cancel(id);
    }
    return idsToCancel.length;
  }

  Future<NotificationSyncResult> _scheduleNoteInternal({
    required TravelNote note,
    required int expectedGeneration,
    required int? expectedUserId,
  }) async {
    final planned = note.plannedVisitDate;
    if (note.status != TravelStatus.wantToVisit || planned == null) {
      return NotificationSyncResult(
        skippedInvalidDateCount: note.reminderDates.length,
      );
    }

    final plannedDay = TravelNote.normalizeDate(planned);
    final location = _ensureLocalLocation();
    final now = _clock();
    final nowTz = tz.TZDateTime(
      location,
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
      now.second,
      now.millisecond,
    );

    final canExact = await _adapter.canScheduleExactNotifications();
    if (expectedGeneration != _generation || _activeUserId != expectedUserId) {
      return const NotificationSyncResult();
    }

    var scheduled = 0;
    var skippedPast = 0;
    var skippedInvalid = 0;
    var usedFallback = !canExact;
    final scheduledIds = <int>{};

    Future<void> rollbackScheduled() async {
      for (final id in scheduledIds) {
        _releaseNotificationId(id);
        await _adapter.cancel(id);
      }
      scheduledIds.clear();
    }

    for (final rawDate in note.reminderDates) {
      if (expectedGeneration != _generation ||
          _activeUserId != expectedUserId) {
        await rollbackScheduled();
        return NotificationSyncResult(
          scheduledCount: 0,
          skippedPastCount: skippedPast,
          skippedInvalidDateCount: skippedInvalid,
          usedInexactFallback: usedFallback,
        );
      }

      final reminderDay = TravelNote.normalizeDate(rawDate);

      // Aturan wajib: tanggal pengingat harus lebih awal daripada plannedVisitDate.
      if (!reminderDay.isBefore(plannedDay)) {
        skippedInvalid++;
        continue;
      }

      final scheduledDate = tz.TZDateTime(
        location,
        reminderDay.year,
        reminderDay.month,
        reminderDay.day,
        note.reminderHour,
        note.reminderMinute,
        note.reminderSecond,
      );

      // Lewati tanggal lampau dan hari ini jika waktu pengingat sudah lewat.
      if (!scheduledDate.isAfter(nowTz)) {
        skippedPast++;
        continue;
      }

      final ownerKey = _ownerKeyFor(
        userId: note.userId,
        noteId: note.id,
        reminderDate: reminderDay,
      );
      final id = _allocateNotificationId(ownerKey);
      final body = buildNotificationBody(note, reminderDay);
      final payload =
          'note:${note.id}:user:${note.userId}:date:${TravelNote.formatDateKey(reminderDay)}';

      final mode = canExact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle;

      final ok = await _scheduleWithFallback(
        id: id,
        title: notificationTitle,
        body: body,
        scheduledDate: scheduledDate,
        preferredMode: mode,
        payload: payload,
        onFallbackUsed: () => usedFallback = true,
      );

      // Periksa lagi segera setelah await schedule selesai: bila akun berganti
      // di tengah penjadwalan (termasuk pada catatan 1-tanggal), segera batalkan.
      if (expectedGeneration != _generation ||
          _activeUserId != expectedUserId) {
        if (ok) {
          scheduledIds.add(id);
        } else {
          _releaseNotificationId(id);
        }
        await rollbackScheduled();
        return NotificationSyncResult(
          scheduledCount: 0,
          skippedPastCount: skippedPast,
          skippedInvalidDateCount: skippedInvalid,
          usedInexactFallback: usedFallback,
        );
      }

      if (ok) {
        scheduled++;
        scheduledIds.add(id);
      } else {
        _releaseNotificationId(id);
      }
    }

    if (scheduledIds.isNotEmpty) {
      _scheduledIdsByNote[note.id] = scheduledIds;
    }

    return NotificationSyncResult(
      scheduledCount: scheduled,
      skippedPastCount: skippedPast,
      skippedInvalidDateCount: skippedInvalid,
      permissionGranted: true,
      usedInexactFallback: usedFallback,
    );
  }

  Future<bool> _scheduleWithFallback({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required AndroidScheduleMode preferredMode,
    required String payload,
    required VoidCallback onFallbackUsed,
  }) async {
    try {
      await _adapter.schedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        scheduleMode: preferredMode,
        payload: payload,
      );
      return true;
    } on PlatformException {
      if (preferredMode == AndroidScheduleMode.inexactAllowWhileIdle) {
        return false;
      }
      onFallbackUsed();
      try {
        await _adapter.schedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: scheduledDate,
          scheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: payload,
        );
        return true;
      } on PlatformException {
        return false;
      } on MissingPluginException {
        return false;
      } on UnimplementedError {
        return false;
      }
    } on MissingPluginException {
      return false;
    } on UnimplementedError {
      return false;
    }
  }

  /// Menjalankan operasi notifikasi secara berurutan (FIFO) tanpa menahan
  /// completed Future antar zona pengujian (`FakeAsync`).
  Future<T> _enqueue<T>(Future<T> Function() action) {
    final previous = _opQueue;
    final current = previous == null
        ? action()
        : previous.then((_) => action());
    late final Future<void> tracked;
    tracked = current.then<void>((_) {}, onError: (_) {}).whenComplete(() {
      if (identical(_opQueue, tracked)) _opQueue = null;
    });
    _opQueue = tracked;
    return current;
  }
}
