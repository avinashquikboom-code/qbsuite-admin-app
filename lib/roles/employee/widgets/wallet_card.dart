import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:remixicon/remixicon.dart';
import '../models/commission_model.dart';

/// A green-gradient wallet card that displays commission summary amounts.
///
/// Pure presentation widget — all data is passed in via [summary].
class CommissionWalletCard extends StatelessWidget {
  final CommissionSummary? summary;
  final VoidCallback? onTap;

  const CommissionWalletCard({super.key, this.summary, this.onTap});

  @override
  Widget build(BuildContext context) {
    final data = summary ?? CommissionSummary.empty();
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF16A34A), Color(0xFF087A3E)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF16A34A).withValues(alpha: 0.3),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header: icon + title ──
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Remix.wallet_3_line,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'Commission Wallet',
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                ),
                const Spacer(),
                Icon(
                  Remix.arrow_right_s_line,
                  color: Colors.white.withValues(alpha: 0.7),
                  size: 20,
                ),
              ],
            ),
            const SizedBox(height: 16),

            // ── Total commission ──
            Text(
              'Total Commission',
              style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: Colors.white.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _formatCurrency(data.totalCommission),
              style: GoogleFonts.inter(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 18),

            // ── Mini stats row: Earned | Paid | Pending ──
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  _MiniStat(
                    label: 'Earned',
                    amount: _formatCurrency(data.approvedCommission),
                  ),
                  _verticalDivider(),
                  _MiniStat(
                    label: 'Paid',
                    amount: _formatCurrency(data.paidCommission),
                  ),
                  _verticalDivider(),
                  _MiniStat(
                    label: 'Pending',
                    amount: _formatCurrency(data.pendingCommission),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _verticalDivider() {
    return Container(
      width: 1,
      height: 28,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      color: Colors.white.withValues(alpha: 0.2),
    );
  }

  /// Format a double as ₹X,XX,XXX (Indian numbering, no decimals for whole
  /// numbers, two decimals otherwise).
  static String _formatCurrency(double value) {
    if (value == 0) return '₹0';
    final isWhole = value == value.roundToDouble();
    final raw = isWhole ? value.toInt().toString() : value.toStringAsFixed(2);

    // Indian grouping: last 3 digits, then groups of 2.
    final parts = raw.split('.');
    final intPart = parts[0];
    final negative = intPart.startsWith('-');
    final digits = negative ? intPart.substring(1) : intPart;

    String grouped;
    if (digits.length <= 3) {
      grouped = digits;
    } else {
      final last3 = digits.substring(digits.length - 3);
      final rest = digits.substring(0, digits.length - 3);
      final buffer = StringBuffer();
      for (var i = rest.length; i > 0; i -= 2) {
        final start = (i - 2).clamp(0, rest.length);
        if (buffer.isNotEmpty) buffer.write(',');
        buffer.write(rest.substring(start, i));
      }
      // Reverse the comma-separated groups because we built them RTL.
      final groups = buffer.toString().split(',').reversed.join(',');
      grouped = '$groups,$last3';
    }

    final prefix = negative ? '-₹' : '₹';
    return parts.length > 1 ? '$prefix$grouped.${parts[1]}' : '$prefix$grouped';
  }
}

/// A single mini-stat column used inside the bottom row.
class _MiniStat extends StatelessWidget {
  final String label;
  final String amount;

  const _MiniStat({required this.label, required this.amount});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 10,
              fontWeight: FontWeight.w500,
              color: Colors.white.withValues(alpha: 0.65),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            amount,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
