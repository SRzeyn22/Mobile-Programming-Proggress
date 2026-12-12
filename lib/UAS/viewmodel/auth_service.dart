import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../model/app_user.dart';

/// Hasil operasi autentikasi (register / login / logout), siap ditampilkan di UI.
class AuthResult {
  final bool ok;
  final String message;
  final AppUser? user;

  const AuthResult({required this.ok, required this.message, this.user});
}

typedef AuthUserHook = Future<void> Function(int userId);
typedef AuthLogoutHook = Future<void> Function();

/// Layanan autentikasi pengguna lokal berbasis `SharedPreferences`.
///
/// Mengikuti pola `ChangeNotifier` + singleton seperti `FavoriteService` dan
/// `TravelViewModel`:
/// - Daftar akun disimpan pada key [usersStorageKey] (dengan hash + salt, tanpa
///   password plaintext).
/// - Session aktif disimpan pada key [sessionStorageKey] berupa `int` userId
///   sehingga tetap bertahan setelah aplikasi ditutup dan dibuka kembali.
class AuthService extends ChangeNotifier {
  AuthService({
    DateTime Function()? clock,
    Random? random,
    this._onAuthenticated,
    this._onLoggedOut,
  }) : _clock = clock ?? DateTime.now,
       _random = random ?? Random.secure();

  static final AuthService instance = AuthService();

  static const String usersStorageKey = 'auth_users_v1';
  static const String sessionStorageKey = 'auth_session_user_id_v1';
  static const int minNameLength = 2;
  static const int minPasswordLength = 6;
  static const int _saltBytes = 16;
  static const int _hashRounds = 1000;

  static final RegExp _emailPattern = RegExp(
    r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$',
  );

  final DateTime Function() _clock;
  final Random _random;
  AuthUserHook? _onAuthenticated;
  AuthLogoutHook? _onLoggedOut;

  final List<AppUser> _users = [];
  AppUser? _currentUser;
  bool _loaded = false;
  Future<void>? _loadingFuture;

  AppUser? get currentUser => _currentUser;
  int? get currentUserId => _currentUser?.id;
  bool get isLoggedIn => _currentUser != null;
  bool get isLoaded => _loaded;
  List<AppUser> get users => List<AppUser>.unmodifiable(_users);

  /// Mendaftarkan callback sinkronisasi data saat login/restore/logout
  /// (dipakai untuk menghubungkan layanan per-akun seperti Favorites & Travel).
  void configureSessionHooks({
    AuthUserHook? onAuthenticated,
    AuthLogoutHook? onLoggedOut,
  }) {
    _onAuthenticated = onAuthenticated;
    _onLoggedOut = onLoggedOut;
  }

  // ------------------------------------------------------------- VALIDASI
  static String normalizeEmail(String email) => email.trim().toLowerCase();

  static String? validateName(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Nama lengkap wajib diisi.';
    if (trimmed.length < minNameLength) {
      return 'Nama minimal $minNameLength karakter.';
    }
    return null;
  }

  static String? validateEmail(String? value) {
    final normalized = normalizeEmail(value ?? '');
    if (normalized.isEmpty) return 'Email wajib diisi.';
    if (!_emailPattern.hasMatch(normalized)) {
      return 'Format email tidak valid.';
    }
    return null;
  }

  static String? validatePassword(String? value) {
    final raw = value ?? '';
    if (raw.trim().isEmpty) return 'Kata sandi wajib diisi.';
    if (raw.length < minPasswordLength) {
      return 'Kata sandi minimal $minPasswordLength karakter.';
    }
    return null;
  }

  // --------------------------------------------------------- HASH PASSWORD
  String _generateSalt() {
    final bytes = List<int>.generate(_saltBytes, (_) => _random.nextInt(256));
    return _toHex(bytes);
  }

  /// Menghasilkan hash HMAC-SHA256 ber-salt dengan iterasi key stretching.
  static String hashPassword(String password, String salt) {
    final key = utf8.encode(salt);
    List<int> digest = utf8.encode('$salt:$password');
    for (var i = 0; i < _hashRounds; i++) {
      digest = Hmac(sha256, key).convert(digest).bytes;
    }
    return _toHex(digest);
  }

  static String _toHex(List<int> bytes) {
    final buffer = StringBuffer();
    for (final byte in bytes) {
      buffer.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  // ----------------------------------------------------------- SESSION LOAD
  /// Memuat daftar akun tersimpan dan memulihkan session aktif bila ada.
  Future<void> loadSession({bool forceReload = false}) {
    if (forceReload) {
      _loadingFuture = null;
    }
    return _loadingFuture ??= _loadSessionInternal();
  }

  Future<void> _loadSessionInternal() async {
    _users.clear();
    _currentUser = null;

    try {
      final prefs = await SharedPreferences.getInstance();
      final rawUsers = prefs.getString(usersStorageKey);
      if (rawUsers != null && rawUsers.isNotEmpty) {
        final decoded = jsonDecode(rawUsers);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              final user = AppUser.fromJson(item);
              if (user.isValid) _users.add(user);
            } else if (item is Map) {
              final user = AppUser.fromJson(Map<String, dynamic>.from(item));
              if (user.isValid) _users.add(user);
            }
          }
        }
      }

      final sessionId = prefs.getInt(sessionStorageKey);
      if (sessionId != null) {
        final matched = _findById(sessionId);
        if (matched != null) {
          _currentUser = matched;
        } else {
          await prefs.remove(sessionStorageKey);
        }
      }
    } catch (_) {
      // Data tersimpan rusak: mulai tanpa session agar aplikasi tetap stabil.
      _users.clear();
      _currentUser = null;
    }

    _loaded = true;
    final active = _currentUser;
    if (active != null) {
      await _onAuthenticated?.call(active.id);
    } else {
      await _onLoggedOut?.call();
    }
    notifyListeners();
  }

  // ------------------------------------------------------------- REGISTRASI
  /// Mendaftarkan akun baru, menyimpannya secara lokal, dan langsung memulai
  /// session untuk akun tersebut.
  Future<AuthResult> register({
    required String name,
    required String email,
    required String password,
  }) async {
    await loadSession();

    final nameError = validateName(name);
    if (nameError != null) {
      return AuthResult(ok: false, message: nameError);
    }
    final emailError = validateEmail(email);
    if (emailError != null) {
      return AuthResult(ok: false, message: emailError);
    }
    final passwordError = validatePassword(password);
    if (passwordError != null) {
      return AuthResult(ok: false, message: passwordError);
    }

    final normalizedEmail = normalizeEmail(email);
    if (_findByEmail(normalizedEmail) != null) {
      return const AuthResult(
        ok: false,
        message:
            'Email sudah terdaftar. Silakan masuk atau gunakan email lain.',
      );
    }

    final salt = _generateSalt();
    final newUser = AppUser(
      id: _nextUserId(),
      name: name.trim(),
      email: normalizedEmail,
      passwordHash: hashPassword(password, salt),
      passwordSalt: salt,
      createdAt: _clock(),
    );

    final updatedUsers = [..._users, newUser];
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUsers = await prefs.setString(
        usersStorageKey,
        jsonEncode(updatedUsers.map((u) => u.toJson()).toList()),
      );
      final savedSession = await prefs.setInt(sessionStorageKey, newUser.id);
      if (!savedUsers || !savedSession) {
        return const AuthResult(
          ok: false,
          message: 'Gagal menyimpan data akun di perangkat.',
        );
      }
    } catch (_) {
      return const AuthResult(
        ok: false,
        message: 'Terjadi kesalahan saat menyimpan data akun.',
      );
    }

    _users
      ..clear()
      ..addAll(updatedUsers);
    _currentUser = newUser;
    await _onAuthenticated?.call(newUser.id);
    notifyListeners();

    return AuthResult(
      ok: true,
      message: 'Registrasi berhasil. Selamat datang, ${newUser.name}!',
      user: newUser,
    );
  }

  // ------------------------------------------------------------------ LOGIN
  /// Memverifikasi kredensial email & kata sandi lalu menyimpan session aktif.
  Future<AuthResult> login({
    required String email,
    required String password,
  }) async {
    await loadSession();

    final emailError = validateEmail(email);
    if (emailError != null) {
      return AuthResult(ok: false, message: emailError);
    }
    if (password.trim().isEmpty) {
      return const AuthResult(ok: false, message: 'Kata sandi wajib diisi.');
    }

    final normalizedEmail = normalizeEmail(email);
    final user = _findByEmail(normalizedEmail);
    if (user == null) {
      return const AuthResult(
        ok: false,
        message: 'Email atau kata sandi salah.',
      );
    }

    final candidateHash = hashPassword(password, user.passwordSalt);
    if (!_constantTimeEquals(candidateHash, user.passwordHash)) {
      return const AuthResult(
        ok: false,
        message: 'Email atau kata sandi salah.',
      );
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = await prefs.setInt(sessionStorageKey, user.id);
      if (!saved) {
        return const AuthResult(
          ok: false,
          message: 'Gagal menyimpan sesi login di perangkat.',
        );
      }
    } catch (_) {
      return const AuthResult(
        ok: false,
        message: 'Terjadi kesalahan saat memulai sesi login.',
      );
    }

    _currentUser = user;
    await _onAuthenticated?.call(user.id);
    notifyListeners();

    return AuthResult(
      ok: true,
      message: 'Berhasil masuk sebagai ${user.name}.',
      user: user,
    );
  }

  // ----------------------------------------------------------------- LOGOUT
  /// Mengakhiri session aktif tanpa menghapus akun terdaftar atau data tersimpan.
  Future<void> logout() async {
    await loadSession();
    _currentUser = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(sessionStorageKey);
    } catch (_) {
      // Tetap lanjut mengosongkan state memori meskipun storage gagal ditulis.
    }
    await _onLoggedOut?.call();
    notifyListeners();
  }

  // ---------------------------------------------------------------- HELPERS
  int _nextUserId() {
    var maxId = 0;
    for (final user in _users) {
      if (user.id > maxId) maxId = user.id;
    }
    return maxId + 1;
  }

  AppUser? _findByEmail(String normalizedEmail) {
    for (final user in _users) {
      if (user.email == normalizedEmail) return user;
    }
    return null;
  }

  AppUser? _findById(int id) {
    for (final user in _users) {
      if (user.id == id) return user;
    }
    return null;
  }
}
