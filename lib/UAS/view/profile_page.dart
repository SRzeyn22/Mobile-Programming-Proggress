import 'package:flutter/material.dart';

import '../model/app_user.dart';
import '../viewmodel/auth_service.dart';
import '../viewmodel/favorite_service.dart';
import '../viewmodel/travel_viewmodel.dart';
import '../widgets/app_colors.dart';
import '../widgets/state_message.dart';
import '../widgets/travel_stats_card.dart';
import '../widgets/ui_parts.dart';

/// Halaman profil pengguna aktif: identitas, ringkasan favorit, statistik
/// My Travel List pribadi, serta tombol logout dengan dialog konfirmasi.
class ProfilePage extends StatefulWidget {
  final AuthService? authService;
  final FavoriteService? favoriteService;
  final TravelViewModel? travelViewModel;
  final VoidCallback? onLoggedOut;

  const ProfilePage({
    super.key,
    this.authService,
    this.favoriteService,
    this.travelViewModel,
    this.onLoggedOut,
  });

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  bool _loggingOut = false;

  AuthService get _auth => widget.authService ?? AuthService.instance;
  FavoriteService get _favorites =>
      widget.favoriteService ?? FavoriteService.instance;
  TravelViewModel get _travel =>
      widget.travelViewModel ?? TravelViewModel.instance;

  @override
  void initState() {
    super.initState();
    if (_auth.isLoggedIn) {
      _favorites.load();
      _travel.init();
    }
  }

  Future<void> _confirmLogout() async {
    if (_loggingOut) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Keluar dari akun?'),
        content: const Text(
          'Sesi Anda akan diakhiri. Data favorit dan catatan perjalanan tetap '
          'tersimpan aman di perangkat untuk akun ini.',
        ),
        actions: [
          TextButton(
            key: const Key('logout_cancel_button'),
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            key: const Key('logout_confirm_button'),
            style: FilledButton.styleFrom(backgroundColor: kRed),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final navigator = Navigator.of(context);
    setState(() => _loggingOut = true);
    // AuthService.logout() memicu hook onLoggedOut untuk membersihkan state
    // memori FavoriteService dan TravelViewModel tanpa menghapus data permanen.
    await _auth.logout();
    if (mounted) {
      setState(() => _loggingOut = false);
    }

    if (widget.onLoggedOut != null) {
      widget.onLoggedOut!();
      return;
    }
    if (navigator.mounted) {
      navigator.pushNamedAndRemoveUntil('/', (_) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kCream,
      appBar: AppBar(
        title: const Text(
          'Profil Pengguna',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([_auth, _favorites, _travel]),
          builder: (context, _) {
            final user = _auth.currentUser;
            if (user == null) {
              return const StateMessage(
                icon: Icons.person_off_outlined,
                title: 'Belum masuk akun',
                message:
                    'Silakan masuk terlebih dahulu untuk melihat informasi '
                    'profil dan statistik perjalanan Anda.',
              );
            }
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  children: [
                    _IdentityCard(user: user),
                    const SizedBox(height: 14),
                    _FavoritesSummaryCard(count: _favorites.count),
                    const SizedBox(height: 14),
                    TravelStatsCard(stats: _travel.stats),
                    const SizedBox(height: 22),
                    OutlinedButton.icon(
                      key: const Key('profile_logout_button'),
                      onPressed: _loggingOut ? null : _confirmLogout,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: kRed,
                        backgroundColor: kSoftRed,
                        side: BorderSide(color: kRed.withValues(alpha: 0.35)),
                        minimumSize: const Size.fromHeight(50),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: _loggingOut
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: kRed,
                              ),
                            )
                          : const Icon(Icons.logout_rounded),
                      label: const Text(
                        'Keluar dari Akun',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _IdentityCard extends StatelessWidget {
  final AppUser user;
  const _IdentityCard({required this.user});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: cardDecoration(radius: 20),
      child: Row(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: kDeepTeal,
              shape: BoxShape.circle,
              border: Border.all(color: kSoftSeafoam, width: 3),
            ),
            alignment: Alignment.center,
            child: Text(
              user.initials,
              key: const Key('profile_avatar_initials'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: kDeepTeal,
                    fontSize: 19,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  user.email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: kTextSecondary, fontSize: 13.5),
                ),
                const SizedBox(height: 10),
                SoftChip(
                  icon: Icons.verified_user_outlined,
                  label: 'Akun #${user.id}',
                  background: kSoftSeafoam,
                  foreground: kDeepTeal,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FavoritesSummaryCard extends StatelessWidget {
  final int count;
  const _FavoritesSummaryCard({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: cardDecoration(radius: 20),
      child: Row(
        children: [
          const IconTile(
            icon: Icons.favorite_rounded,
            size: 48,
            radius: 14,
            background: kSoftRed,
            color: kCoral,
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Negara Favorit',
                  style: TextStyle(
                    color: kDeepTeal,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Tersimpan khusus untuk akun ini',
                  style: TextStyle(color: kTextSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$count',
                key: const Key('profile_favorites_count'),
                style: const TextStyle(
                  color: kDeepTeal,
                  fontSize: 24,
                  height: 1.05,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Text(
                'negara',
                style: TextStyle(color: kTextSecondary, fontSize: 11.5),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
