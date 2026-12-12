import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Negara favorit. Disimpan di penyimpanan lokal (`shared_preferences`)
/// sehingga tetap ada setelah aplikasi ditutup.
///
/// Mendukung isolasi per akun lewat [setUser] dengan key
/// `favorite_country_codes_u_<userId>` dan [clearSession] untuk membersihkan
/// state di memori saat logout tanpa menghapus data permanen akun.
class FavoriteService extends ChangeNotifier {
  FavoriteService({int? userId})
    : _activeUserId = userId,
      _sessionScoped = userId != null;

  static final FavoriteService instance = FavoriteService();

  static const String _legacyStorageKey = 'favorite_country_codes';

  /// Key `SharedPreferences` khusus untuk akun dengan [userId].
  static String storageKeyForUser(int userId) =>
      'favorite_country_codes_u_$userId';

  final Set<String> _codes = <String>{};
  int? _activeUserId;
  bool _sessionScoped;
  int _generation = 0;
  Future<void>? _loading;
  Future<void>? _writeQueue;

  int? get activeUserId => _activeUserId;
  bool get isSessionScoped => _sessionScoped;

  /// Key penyimpanan aktif saat ini; null bila sedang logout pada mode akun.
  String? get activeStorageKey {
    final userId = _activeUserId;
    if (userId != null) return storageKeyForUser(userId);
    return _sessionScoped ? null : _legacyStorageKey;
  }

  Set<String> get codes => Set<String>.unmodifiable(_codes);
  int get count => _codes.length;

  bool isFavorite(String code) => _codes.contains(code.toUpperCase());

  /// Mengganti akun aktif: membersihkan state lama di memori terlebih dahulu,
  /// lalu memuat daftar favorit milik [userId].
  Future<void> setUser(int userId) async {
    final gen = ++_generation;
    _sessionScoped = true;
    _activeUserId = userId;
    _codes.clear();
    _loading = null;
    notifyListeners();

    // Tunggu penulisan akun sebelumnya selesai ke key miliknya sendiri agar
    // tidak terjadi race condition saat pergantian akun.
    final pendingWrite = _writeQueue;
    if (pendingWrite != null) {
      await pendingWrite;
    }
    if (gen != _generation) return;

    final future = _readFor(storageKeyForUser(userId), gen);
    _loading = future;
    await future;
  }

  /// Membersihkan state favorit di memori saat logout tanpa menghapus data
  /// permanen pengguna di `SharedPreferences`.
  Future<void> clearSession() async {
    ++_generation;
    _sessionScoped = true;
    _activeUserId = null;
    _loading = null;
    _codes.clear();
    notifyListeners();

    final pendingWrite = _writeQueue;
    if (pendingWrite != null) {
      await pendingWrite;
    }
  }

  Future<void> load() {
    final key = activeStorageKey;
    if (key == null) return Future<void>.value();
    final gen = _generation;
    return _loading ??= _readFor(key, gen);
  }

  Future<void> _readFor(String key, int gen) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (gen != _generation) return;
      final stored = prefs.getStringList(key) ?? const <String>[];
      _codes
        ..clear()
        ..addAll(stored.map((c) => c.toUpperCase()).where((c) => c.isNotEmpty));
    } catch (_) {
      if (gen != _generation) return;
      // Penyimpanan tidak terbaca: mulai dari daftar kosong.
      _codes.clear();
    }
    if (gen != _generation) return;
    notifyListeners();
  }

  /// Menambahkan kode negara ke favorit akun aktif.
  /// Mengembalikan true bila berhasil ditambahkan.
  Future<bool> add(String code) async {
    final upper = code.trim().toUpperCase();
    final key = activeStorageKey;
    if (upper.isEmpty || key == null) return false;

    final gen = _generation;
    await load();
    if (gen != _generation || activeStorageKey != key) return false;

    final added = _codes.add(upper);
    if (!added) return false;
    final snapshot = _codes.toList()..sort();
    notifyListeners();
    await _enqueueSave(key, snapshot);
    return true;
  }

  /// Menghapus kode negara dari favorit akun aktif.
  /// Mengembalikan true bila sebelumnya ada dan berhasil dihapus.
  Future<bool> remove(String code) async {
    final upper = code.trim().toUpperCase();
    final key = activeStorageKey;
    if (upper.isEmpty || key == null) return false;

    final gen = _generation;
    await load();
    if (gen != _generation || activeStorageKey != key) return false;

    final removed = _codes.remove(upper);
    if (!removed) return false;
    final snapshot = _codes.toList()..sort();
    notifyListeners();
    await _enqueueSave(key, snapshot);
    return true;
  }

  /// Menambah/menghapus favorit akun aktif. Mengembalikan true bila kini
  /// menjadi favorit.
  Future<bool> toggle(String code) async {
    final upper = code.trim().toUpperCase();
    final key = activeStorageKey;
    if (upper.isEmpty || key == null) return false;

    final gen = _generation;
    await load();
    if (gen != _generation || activeStorageKey != key) return false;

    final added = _codes.add(upper);
    if (!added) _codes.remove(upper);
    final snapshot = _codes.toList()..sort();
    notifyListeners();
    await _enqueueSave(key, snapshot);
    return added;
  }

  Future<void> _enqueueSave(String key, List<String> snapshot) {
    Future<void> write() async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setStringList(key, snapshot);
      } catch (_) {
        // Gagal menyimpan: perubahan tetap berlaku selama aplikasi terbuka.
      }
    }

    final previous = _writeQueue;
    late final Future<void> task;
    task = (previous == null ? write() : previous.then((_) => write()))
        .whenComplete(() {
          if (identical(_writeQueue, task)) _writeQueue = null;
        });
    _writeQueue = task;
    return task;
  }
}
