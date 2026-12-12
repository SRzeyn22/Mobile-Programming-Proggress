import 'package:flutter/material.dart';

import '../viewmodel/travel_viewmodel.dart';
import 'app_colors.dart';

/// Ringkasan Travel Statistics bergaya Coastal Journey: circular progress ring
/// persentase negara yang sudah dikunjungi, tiga kolom statistik, latar krem
/// hangat, dan divider tipis. Kompatibel digunakan di TravelList maupun
/// ProfilePage.
class TravelStatsCard extends StatelessWidget {
  final TravelStats stats;

  /// Menampilkan judul "Travel Statistics" di atas ringkasan (default `true`
  /// agar tetap informatif saat dipakai di ProfilePage).
  final bool showTitle;

  const TravelStatsCard({
    super.key,
    required this.stats,
    this.showTitle = true,
  });

  static const Color _warmCardBg = Color(0xFFF3ECE0);

  @override
  Widget build(BuildContext context) {
    final total = stats.totalCountries;
    final progress = total == 0 ? 0.0 : stats.visitedCountries / total;
    final percent = (progress * 100).round();
    final caption = total == 0
        ? 'Belum ada negara di Travel List.'
        : '${stats.visitedCountries} dari $total negara sudah dikunjungi';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: _warmCardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kBorder),
        boxShadow: const [
          BoxShadow(
            color: kShadow,
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final textScale = MediaQuery.textScalerOf(
            context,
          ).scale(1.0).clamp(1.0, 2.0);
          final stacked = (constraints.maxWidth / textScale) < 250;

          final statColumns = IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _StatColumn(
                  value: stats.wantCountries,
                  label: 'Ingin\nDikunjungi',
                ),
                VerticalDivider(
                  width: 10,
                  thickness: 1,
                  indent: 6,
                  endIndent: 6,
                  color: kBorder.withValues(alpha: 0.9),
                ),
                _StatColumn(
                  value: stats.visitedCountries,
                  label: 'Sudah\nDikunjungi',
                ),
                VerticalDivider(
                  width: 10,
                  thickness: 1,
                  indent: 6,
                  endIndent: 6,
                  color: kBorder.withValues(alpha: 0.9),
                ),
                _StatColumn(
                  value: stats.totalNotes,
                  label: 'Total\nCatatan',
                ),
              ],
            ),
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showTitle) ...[
                const Text(
                  'Travel Statistics',
                  style: TextStyle(
                    color: kDeepTeal,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (stacked) ...[
                Row(
                  children: [
                    _ProgressRing(progress: progress, percent: percent),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        caption,
                        style: const TextStyle(
                          color: kTextSecondary,
                          fontSize: 12,
                          height: 1.35,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Divider(height: 1, color: kBorder),
                ),
                statColumns,
              ] else
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        flex: 34,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _ProgressRing(progress: progress, percent: percent),
                            const SizedBox(height: 8),
                            Text(
                              caption,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: kTextSecondary,
                                fontSize: 10.5,
                                height: 1.3,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const VerticalDivider(
                        width: 18,
                        thickness: 1,
                        indent: 4,
                        endIndent: 4,
                        color: kBorder,
                      ),
                      Expanded(flex: 66, child: statColumns),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ProgressRing extends StatelessWidget {
  final double progress;
  final int percent;

  const _ProgressRing({required this.progress, required this.percent});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Progres kunjungan $percent persen',
      child: SizedBox(
        width: 54,
        height: 54,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.expand(
              child: CircularProgressIndicator(
                value: progress.clamp(0.0, 1.0),
                strokeWidth: 5,
                strokeCap: StrokeCap.round,
                backgroundColor: kBorder,
                valueColor: const AlwaysStoppedAnimation<Color>(kOcean),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$percent%',
                  key: const Key('travel_stats_percent'),
                  style: const TextStyle(
                    color: kDeepTeal,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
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

class _StatColumn extends StatelessWidget {
  final int value;
  final String label;

  const _StatColumn({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$value',
              style: const TextStyle(
                color: kDeepTeal,
                fontSize: 21,
                height: 1.1,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: kTextSecondary,
              fontSize: 11,
              height: 1.25,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
