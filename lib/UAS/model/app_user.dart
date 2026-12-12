/// Model akun pengguna lokal untuk sistem autentikasi Country Explorer (UAS).
///
/// Properti [id] bertipe `int` (auto-increment mulai dari 1) agar langsung
/// kompatibel dengan `TravelNote.userId` dan pemisahan penyimpanan per akun.
class AppUser {
  final int id;
  final String name;
  final String email;

  /// Hash kata sandi (HMAC-SHA256 ber-salt). Plaintext tidak pernah disimpan.
  final String passwordHash;

  /// Salt acak per pengguna (hex) untuk hashing kata sandi.
  final String passwordSalt;
  final DateTime createdAt;

  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.passwordHash,
    required this.passwordSalt,
    required this.createdAt,
  });

  /// True bila data akun memiliki field inti yang valid untuk autentikasi.
  bool get isValid =>
      id > 0 &&
      name.trim().isNotEmpty &&
      email.trim().isNotEmpty &&
      passwordHash.isNotEmpty &&
      passwordSalt.isNotEmpty;

  /// Inisial 1-2 huruf untuk avatar profil.
  String get initials {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return email.isEmpty ? '?' : email[0].toUpperCase();
    }
    if (parts.length == 1) {
      return parts.first[0].toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  /// Membaca data pengguna dari JSON penyimpanan lokal secara aman terhadap null.
  factory AppUser.fromJson(Map<String, dynamic> json) {
    int parseInt(dynamic value) {
      if (value is num) return value.toInt();
      return int.tryParse('$value') ?? 0;
    }

    String parseText(dynamic value) => value?.toString().trim() ?? '';

    DateTime parseDate(dynamic value) {
      if (value is String && value.isNotEmpty) {
        return DateTime.tryParse(value) ?? DateTime.fromMillisecondsSinceEpoch(0);
      }
      return DateTime.fromMillisecondsSinceEpoch(0);
    }

    return AppUser(
      id: parseInt(json['id']),
      name: parseText(json['name']),
      email: parseText(json['email']).toLowerCase(),
      passwordHash: parseText(json['passwordHash']),
      passwordSalt: parseText(json['passwordSalt']),
      createdAt: parseDate(json['createdAt']),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'email': email,
    'passwordHash': passwordHash,
    'passwordSalt': passwordSalt,
    'createdAt': createdAt.toIso8601String(),
  };

  AppUser copyWith({
    int? id,
    String? name,
    String? email,
    String? passwordHash,
    String? passwordSalt,
    DateTime? createdAt,
  }) {
    return AppUser(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      passwordHash: passwordHash ?? this.passwordHash,
      passwordSalt: passwordSalt ?? this.passwordSalt,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  String toString() => 'AppUser(id: $id, name: $name, email: $email)';
}
