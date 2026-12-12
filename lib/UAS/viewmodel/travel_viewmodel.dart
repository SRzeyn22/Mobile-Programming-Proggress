import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../model/travel_note.dart';
import 'auth_service.dart';
import 'travel_notification_service.dart';
import 'travel_service.dart';

/// Hasil sebuah operasi, siap ditampilkan sebagai SnackBar.
class TravelResult {
  final bool ok;
  final String message;
  const TravelResult(this.ok, this.message);
}

/// Statistik perjalanan, dihitung dari data Travel List.
///
/// - [visitedCountries]: negara berbeda yang punya catatan "Sudah Dikunjungi".
/// - [wantCountries]: negara berbeda berstatus "Ingin Dikunjungi" yang belum
///   pernah ditandai dikunjungi.
class TravelStats {
  final int totalNotes;
  final int wantCountries;
  final int visitedCountries;

  const TravelStats({
    required this.totalNotes,
    required this.wantCountries,
    required this.visitedCountries,
  });

  int get totalCountries => wantCountries + visitedCountries;

  factory TravelStats.fromNotes(List<TravelNote> notes) {
    final visited = <String>{};
    final want = <String>{};
    for (final note in notes) {
      if (!note.hasCountry) continue;
      if (note.status == TravelStatus.visited) {
        visited.add(note.countryCode);
      } else {
        want.add(note.countryCode);
      }
    }
    want.removeAll(visited);
    return TravelStats(
      totalNotes: notes.length,
      wantCountries: want.length,
      visitedCountries: visited.length,
    );
  }
}

/// ViewModel My Travel List.
///
/// - Penyimpanan data: `shared_preferences` (di perangkat, bertahan setelah
///   aplikasi ditutup).
/// - Isolasi akun: lewat [setUser] setiap pengguna memakai key sendiri
///   `travel_notes_v1_u_<userId>` dan memulai dengan daftar kosong (tanpa contoh
///   Holiday). [clearSession] membersihkan memori saat logout tanpa menghapus
///   data permanen akun.
/// - REST (Modul XIII): setiap tambah/ubah/hapus mengirim POST/PUT/DELETE ke
///   JSONPlaceholder dan memeriksa responsnya; refresh mengirim GET.
class TravelViewModel extends ChangeNotifier {
  TravelViewModel({
    TravelService? service,
    TravelNotificationService? notificationService,
    DateTime Function()? clock,
    int? userId,
  }) : _service = service ?? TravelService(),
       _notifications =
           notificationService ?? TravelNotificationService.instance,
       _clock = clock ?? DateTime.now,
       _activeUserId = userId,
       _sessionScoped = userId != null;

  static final TravelViewModel instance = TravelViewModel();

  static const String storageKey = 'travel_notes_v1';

  /// Key `SharedPreferences` khusus untuk akun dengan [userId].
  static String storageKeyForUser(int userId) => 'travel_notes_v1_u_$userId';

  /// Contoh data awal (hanya untuk mode legacy tanpa akun atau restore manual).
  static TravelNote sampleHoliday({int userId = TravelService.demoUserId}) =>
      TravelNote(
        id: 1,
        title: 'Holiday',
        destination: 'Japan',
        countryCode: 'JP',
        description: 'Ingin mengunjungi Tokyo dan Kyoto.',
        status: TravelStatus.wantToVisit,
        userId: userId,
      );

  final TravelService _service;
  final TravelNotificationService _notifications;
  final DateTime Function() _clock;

  int? _activeUserId;
  bool _sessionScoped;
  int _generation = 0;
  int? _notificationSwitchToken;
  Future<void>? _writeQueue;

  List<TravelNote> _notes = const [];
  bool _isLoading = true;
  bool _isSaving = false;
  String? _storageWarning;
  Future<void>? _initFuture;

  int? get activeUserId => _activeUserId;
  bool get isSessionScoped => _sessionScoped;

  /// Key penyimpanan aktif; null bila sedang logout pada mode akun.
  String? get activeStorageKey {
    final userId = _activeUserId;
    if (userId != null) return storageKeyForUser(userId);
    return _sessionScoped ? null : storageKey;
  }

  int get _effectiveUserId =>
      _activeUserId ??
      AuthService.instance.currentUserId ??
      TravelService.demoUserId;

  List<TravelNote> get notes => List<TravelNote>.unmodifiable(_notes);
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get storageWarning => _storageWarning;
  TravelStats get stats => TravelStats.fromNotes(_notes);

  // ------------------------------------------------------------- SESSION
  /// Mengganti akun aktif: membersihkan state lama di memori terlebih dahulu,
  /// lalu memuat daftar catatan milik [userId] dari key khusus akun tersebut.
  Future<void> setUser(int userId) async {
    final gen = ++_generation;
    _notificationSwitchToken = _notifications.beginAccountSwitch(userId);
    _sessionScoped = true;
    _activeUserId = userId;
    _notes = const [];
    _storageWarning = null;
    _isLoading = true;
    _isSaving = false;
    _initFuture = null;
    notifyListeners();

    // Tunggu antrean tulis akun sebelumnya selesai agar tidak menimpa/tercampur.
    final pendingWrite = _writeQueue;
    if (pendingWrite != null) {
      await pendingWrite;
    }
    if (gen != _generation) return;

    final future = _init(gen);
    _initFuture = future;
    await future;
  }

  /// Membersihkan seluruh catatan di memori saat logout tanpa menghapus data
  /// permanen pengguna di `SharedPreferences`, serta membatalkan seluruh
  /// notifikasi perangkat agar pengingat akun lama tidak muncul saat logout
  /// atau ketika akun lain masuk.
  Future<void> clearSession() async {
    ++_generation;
    _notificationSwitchToken = null;
    _sessionScoped = true;
    _activeUserId = null;
    _notes = const [];
    _storageWarning = null;
    _isLoading = false;
    _isSaving = false;
    _initFuture = null;
    notifyListeners();

    await _notifications.clearSession();

    final pendingWrite = _writeQueue;
    if (pendingWrite != null) {
      await pendingWrite;
    }
  }

  // ------------------------------------------------------------- LOAD
  Future<void> init() {
    final gen = _generation;
    return _initFuture ??= _init(gen);
  }

  Future<void> _init(int gen) async {
    final key = activeStorageKey;
    final ownerId = _activeUserId;
    if (key == null) {
      if (gen != _generation) return;
      _notes = const [];
      _storageWarning = null;
      _isLoading = false;
      notifyListeners();
      return;
    }

    try {
      final stored = await _readStore(key);
      if (gen != _generation) return;
      if (stored == null) {
        if (_sessionScoped) {
          // Akun baru selalu dimulai kosong (tanpa contoh Holiday).
          _notes = const [];
        } else {
          // Mode legacy tanpa autentikasi (kompatibel dengan test & perilaku lama).
          _notes = [sampleHoliday()];
          await _enqueueWrite(key, List<TravelNote>.of(_notes));
        }
      } else {
        _notes = ownerId != null
            ? stored.where((note) => note.userId == ownerId).toList()
            : stored;
      }
      _storageWarning = null;
    } catch (_) {
      if (gen != _generation) return;
      _notes = _sessionScoped ? const [] : [sampleHoliday()];
      _storageWarning =
          'Penyimpanan perangkat tidak dapat dibaca. Data hanya berlaku selama aplikasi terbuka.';
    }
    if (gen != _generation) return;
    if (ownerId != null) {
      await _notifications.resyncForUser(
        ownerId,
        _notes,
        switchToken: _notificationSwitchToken,
      );
    }
    if (gen != _generation) return;
    _isLoading = false;
    notifyListeners();
  }

  Future<List<TravelNote>?> _readStore(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! List) return null;
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(TravelNote.fromJson)
        .toList();
  }

  Future<void> _enqueueWrite(String key, List<TravelNote> snapshot) {
    final encoded = jsonEncode(snapshot.map((note) => note.toJson()).toList());
    Future<void> write() async {
      final prefs = await SharedPreferences.getInstance();
      final saved = await prefs.setString(key, encoded);
      if (!saved) {
        throw const TravelException('Gagal menyimpan data di perangkat.');
      }
    }

    final previous = _writeQueue;
    final current = previous == null ? write() : previous.then((_) => write());
    late final Future<void> tracked;
    tracked = current.catchError((_) {}).whenComplete(() {
      if (identical(_writeQueue, tracked)) _writeQueue = null;
    });
    _writeQueue = tracked;
    return current;
  }

  // ------------------------------------------------------------- READ
  /// READ: memuat ulang dari penyimpanan perangkat dan mengirim
  /// GET /posts/{id} ke server demo.
  Future<TravelResult> refresh() async {
    final key = activeStorageKey;
    final ownerId = _activeUserId;
    final gen = _generation;
    if (key == null) {
      return const TravelResult(false, 'Silakan masuk terlebih dahulu.');
    }

    try {
      final stored = await _readStore(key);
      if (gen != _generation) {
        return const TravelResult(false, 'Sesi pengguna berubah.');
      }
      if (stored != null) {
        _notes = ownerId != null
            ? stored.where((note) => note.userId == ownerId).toList()
            : stored;
        if (ownerId != null) {
          await _notifications.resyncForUser(
            ownerId,
            _notes,
            switchToken: _notificationSwitchToken,
          );
        }
      }
    } catch (_) {
      // Tetap memakai data di memori.
    }
    if (gen != _generation) {
      return const TravelResult(false, 'Sesi pengguna berubah.');
    }
    notifyListeners();

    final target = _notes.firstWhere(
      (note) => note.existsOnDemoServer,
      orElse: () => sampleHoliday(userId: _effectiveUserId),
    );
    try {
      await _service.fetchPost(target.id);
      return const TravelResult(
        true,
        'Data berhasil dimuat ulang.',
      );
    } on TravelException catch (e) {
      return TravelResult(
        false,
        '${e.message} Data tetap ditampilkan dari penyimpanan perangkat.',
      );
    } catch (_) {
      return const TravelResult(
        false,
        'Gagal menyegarkan data. Menampilkan data tersimpan di perangkat.',
      );
    }
  }

  // ----------------------------------------------------------- CREATE
  Future<TravelResult> create(TravelNote draft) async {
    final key = activeStorageKey;
    final ownerId = _activeUserId;
    final gen = _generation;
    if (key == null) {
      return const TravelResult(false, 'Silakan masuk terlebih dahulu.');
    }

    _setSaving(true);
    try {
      final resolvedUserId = ownerId ?? _effectiveUserId;
      final boundDraft = draft.copyWith(userId: resolvedUserId);

      await _service.createNote(boundDraft); // POST
      if (gen != _generation || activeStorageKey != key) {
        return const TravelResult(
          false,
          'Sesi pengguna berubah. Catatan tidak disimpan.',
        );
      }

      // Server demo selalu membalas id 101, jadi id lokal dibuat unik di sini.
      final note = boundDraft.copyWith(id: _nextLocalId());
      _notes = [note, ..._notes];
      final snapshot = List<TravelNote>.of(_notes);
      notifyListeners();
      await _enqueueWrite(key, snapshot);
      var permissionDenied = false;
      if (gen == _generation && activeStorageKey == key) {
        final hasReminders =
            TravelNotificationService.hasSchedulableReminders(note);
        final syncResult = await _notifications.syncForNote(
          note,
          requestPermissionIfNeeded: hasReminders,
        );
        if (hasReminders && !syncResult.permissionGranted) {
          permissionDenied = true;
        }
      }
      if (permissionDenied) {
        return const TravelResult(
          true,
          'Catatan berhasil disimpan, tetapi pengingat belum aktif karena izin notifikasi belum diberikan.',
        );
      }
      return const TravelResult(
        true,
        'Catatan berhasil ditambahkan.',
      );
    } on TravelException catch (e) {
      return TravelResult(false, e.message);
    } catch (_) {
      return const TravelResult(
        false,
        'Terjadi kesalahan saat menambahkan catatan.',
      );
    } finally {
      if (gen == _generation) _setSaving(false);
    }
  }

  int _nextLocalId() {
    final maxId = _notes.fold<int>(0, (m, n) => n.id > m ? n.id : m);
    return maxId < TravelNote.maxServerId
        ? TravelNote.maxServerId + 1
        : maxId + 1;
  }

  // ----------------------------------------------------------- UPDATE
  Future<TravelResult> update(TravelNote note) async {
    final key = activeStorageKey;
    final ownerId = _activeUserId;
    final gen = _generation;
    if (key == null) {
      return const TravelResult(false, 'Silakan masuk terlebih dahulu.');
    }
    if (ownerId != null && note.userId != ownerId) {
      return const TravelResult(
        false,
        'Catatan ini bukan milik akun yang sedang aktif.',
      );
    }

    _setSaving(true);
    try {
      final existing = _findById(note.id);
      // Pertahankan userId pemilik catatan saat mengedit.
      final preservedNote = existing != null
          ? note.copyWith(userId: existing.userId)
          : note;

      await _service.updateNote(preservedNote); // PUT (id <= 100)
      if (gen != _generation || activeStorageKey != key) {
        return const TravelResult(
          false,
          'Sesi pengguna berubah. Perubahan tidak disimpan.',
        );
      }

      _notes = [
        for (final n in _notes) n.id == preservedNote.id ? preservedNote : n,
      ];
      final snapshot = List<TravelNote>.of(_notes);
      notifyListeners();
      await _enqueueWrite(key, snapshot);
      var permissionDenied = false;
      if (gen == _generation && activeStorageKey == key) {
        final hasReminders =
            TravelNotificationService.hasSchedulableReminders(preservedNote);
        final syncResult = await _notifications.syncForNote(
          preservedNote,
          previousNote: existing,
          requestPermissionIfNeeded: hasReminders,
        );
        if (hasReminders && !syncResult.permissionGranted) {
          permissionDenied = true;
        }
      }
      if (permissionDenied) {
        return const TravelResult(
          true,
          'Catatan berhasil disimpan, tetapi pengingat belum aktif karena izin notifikasi belum diberikan.',
        );
      }
      return const TravelResult(
        true,
        'Catatan berhasil diperbarui.',
      );
    } on TravelException catch (e) {
      return TravelResult(false, e.message);
    } catch (_) {
      return const TravelResult(
        false,
        'Terjadi kesalahan saat memperbarui catatan.',
      );
    } finally {
      if (gen == _generation) _setSaving(false);
    }
  }

  Future<TravelResult> toggleStatus(TravelNote note) {
    if (note.status == TravelStatus.visited) {
      // Kembali ke wantToVisit: kosongkan actualVisitDate, pertahankan
      // plannedVisitDate dan reminderDates (dijadwalkan ulang bila valid).
      return update(
        note.copyWith(
          status: TravelStatus.wantToVisit,
          actualVisitDate: null,
        ),
      );
    }
    // Berubah ke visited: isi actualVisitDate dengan hari ini hanya jika masih
    // null; pertahankan actualVisitDate bila sudah ada, serta pertahankan
    // plannedVisitDate dan reminderDates.
    final resolvedActual =
        note.actualVisitDate ?? TravelNote.normalizeDate(_clock());
    return update(
      note.copyWith(
        status: TravelStatus.visited,
        actualVisitDate: resolvedActual,
      ),
    );
  }

  // ----------------------------------------------------------- DELETE
  Future<TravelResult> delete(TravelNote note) async {
    final key = activeStorageKey;
    final ownerId = _activeUserId;
    final gen = _generation;
    if (key == null) {
      return const TravelResult(false, 'Silakan masuk terlebih dahulu.');
    }
    if (ownerId != null && note.userId != ownerId) {
      return const TravelResult(
        false,
        'Catatan ini bukan milik akun yang sedang aktif.',
      );
    }

    _setSaving(true);
    try {
      await _service.deleteNote(note); // DELETE (bila id <= 100)
      if (gen != _generation || activeStorageKey != key) {
        return const TravelResult(
          false,
          'Sesi pengguna berubah. Penghapusan dibatalkan.',
        );
      }

      _notes = _notes.where((n) => n.id != note.id).toList();
      final snapshot = List<TravelNote>.of(_notes);
      notifyListeners();
      await _enqueueWrite(key, snapshot);
      if (gen == _generation && activeStorageKey == key) {
        await _notifications.cancelForNote(note);
      }
      return const TravelResult(
        true,
        'Catatan berhasil dihapus.',
      );
    } on TravelException catch (e) {
      return TravelResult(false, e.message);
    } catch (_) {
      return const TravelResult(
        false,
        'Terjadi kesalahan saat menghapus catatan.',
      );
    } finally {
      if (gen == _generation) _setSaving(false);
    }
  }

  /// Menambahkan kembali contoh "Holiday" bila diinginkan pengguna.
  Future<TravelResult> restoreSample() async {
    final key = activeStorageKey;
    final gen = _generation;
    if (key == null) {
      return const TravelResult(false, 'Silakan masuk terlebih dahulu.');
    }

    final sample = sampleHoliday(userId: _effectiveUserId);
    if (_notes.any((note) => note.id == sample.id)) {
      return const TravelResult(false, 'Contoh Holiday sudah ada di daftar.');
    }
    try {
      _notes = [sample, ..._notes];
      final snapshot = List<TravelNote>.of(_notes);
      notifyListeners();
      await _enqueueWrite(key, snapshot);
      if (gen != _generation) {
        return const TravelResult(false, 'Sesi pengguna berubah.');
      }
      return const TravelResult(true, 'Contoh daftar Holiday ditambahkan.');
    } catch (_) {
      return const TravelResult(false, 'Gagal menyimpan contoh Holiday.');
    }
  }

  TravelNote? _findById(int id) {
    for (final note in _notes) {
      if (note.id == id) return note;
    }
    return null;
  }

  void _setSaving(bool value) {
    _isSaving = value;
    notifyListeners();
  }
}
