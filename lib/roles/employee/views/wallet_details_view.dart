import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:remixicon/remixicon.dart';
import 'package:uuid/uuid.dart';
import 'package:quickboom_company_admin/core/theme/app_colors.dart';
import 'package:quickboom_company_admin/core/utils/app_toast.dart';
import 'package:quickboom_company_admin/shared/widgets/app_app_bar.dart';
import 'package:quickboom_company_admin/shared/widgets/skeleton_loader.dart';
import '../models/wallet_model.dart';
import '../viewmodels/wallet_viewmodel.dart';
import '../services/employee_api_service.dart';
import 'commission_view.dart';

class WalletDetailsView extends ConsumerStatefulWidget {
  const WalletDetailsView({super.key});

  @override
  ConsumerState<WalletDetailsView> createState() => _WalletDetailsViewState();
}

class _WalletDetailsViewState extends ConsumerState<WalletDetailsView> {
  static const List<String> _periodLabels = [
    'This Month',
    'Last Month',
    'This Week',
    'Today',
  ];
  static const List<String> _periodValues = [
    'this_month',
    'last_month',
    'this_week',
    'today',
  ];

  int _selectedPeriodIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(walletTransactionsProvider.notifier).loadTransactions();
    });
  }

  String _formatCurrency(double amount) {
    if (amount == 0) return '₹0';
    final isWhole = amount == amount.roundToDouble();
    final raw = isWhole ? amount.toInt().toString() : amount.toStringAsFixed(2);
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
      final groups = buffer.toString().split(',').reversed.join(',');
      grouped = '$groups,$last3';
    }
    final prefix = negative ? '-₹' : '₹';
    return parts.length > 1 ? '$prefix$grouped.${parts[1]}' : '$prefix$grouped';
  }

  String _formatDate(String raw) {
    try {
      final dt = DateTime.parse(raw);
      const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.year}';
    } catch (_) {
      return raw;
    }
  }

  @override
  Widget build(BuildContext context) {
    final balanceAsync = ref.watch(walletBalanceProvider);
    final earningsAsync = ref.watch(walletEarningsProvider);
    final txState = ref.watch(walletTransactionsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppAppBar(
        title: 'Commission Wallet',
        showBackButton: true,
        actions: [
          IconButton(
            icon: const Icon(Remix.history_line, color: AppColors.textPrimary),
            tooltip: 'Commission History',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const EmployeeCommissionView()),
            ),
          ),
          IconButton(
            icon: const Icon(Remix.refresh_line, color: AppColors.textPrimary),
            tooltip: 'Refresh',
            onPressed: () {
              ref.invalidate(walletBalanceProvider);
              ref.invalidate(walletEarningsProvider);
              ref.read(walletTransactionsProvider.notifier).refresh();
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(walletBalanceProvider);
          ref.invalidate(walletEarningsProvider);
          await ref.read(walletTransactionsProvider.notifier).refresh();
        },
        color: const Color(0xFF16A34A),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Wallet Hero Card
              balanceAsync.when(
                data: (balance) => _buildWalletHero(balance),
                loading: () => const SkeletonBox(height: 200, borderRadius: 20),
                error: (e, _) => _buildHeroError(e.toString()),
              ),
              const SizedBox(height: 20),

              // 2. Earnings Period Selector
              _buildPeriodSelector(),
              const SizedBox(height: 16),

              // 3. Earnings Overview Cards
              earningsAsync.when(
                data: (earnings) => _buildEarningsCards(earnings),
                loading: () => _buildEarningsCardsSkeleton(),
                error: (e, _) => _buildSectionError('earnings', e.toString()),
              ),
              const SizedBox(height: 24),

              // 4. Commission Slab Table
              _buildSlabSection(),
              const SizedBox(height: 24),

              // 5. Transaction Filter Chips
              _buildTransactionHeader(),
              const SizedBox(height: 12),

              // 6. Recent Transactions
              _buildTransactionsList(txState),
              const SizedBox(height: 24),

              // 7. Commission Rules
              _buildRulesSection(),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  // ─── 1. Wallet Hero Card ──────────────────────────────────────────────────

  Widget _buildWalletHero(WalletBalance balance) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF16A34A), Color(0xFF087A3E)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF16A34A).withValues(alpha: 0.3),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Remix.wallet_3_fill, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'AVAILABLE BALANCE',
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                        color: Colors.white.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
              // Withdraw Button
              GestureDetector(
                onTap: () => _showWithdrawSheet(balance),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Remix.bank_card_line, size: 14, color: Color(0xFF16A34A)),
                      const SizedBox(width: 5),
                      Text(
                        'Withdraw',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF16A34A),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Available Balance
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              _formatCurrency(balance.availableBalance),
              style: GoogleFonts.inter(
                fontSize: 34,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                letterSpacing: -0.5,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${balance.leadsClosed} leads closed · Avg ${balance.averageCommissionRate}% rate',
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: Colors.white.withValues(alpha: 0.7),
            ),
          ),
          const SizedBox(height: 18),

          // Stats Row
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                _heroStat('Total Earned', _formatCurrency(balance.totalEarned)),
                _heroVerticalDivider(),
                _heroStat('Withdrawn', _formatCurrency(balance.totalWithdrawn)),
                _heroVerticalDivider(),
                _heroStat('Pending', _formatCurrency(balance.pendingWithdrawal)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _heroStat(String label, String value) {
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
            value,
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

  Widget _heroVerticalDivider() {
    return Container(
      width: 1,
      height: 28,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      color: Colors.white.withValues(alpha: 0.2),
    );
  }

  Widget _buildHeroError(String error) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          const Icon(Remix.error_warning_line, size: 32, color: Colors.red),
          const SizedBox(height: 8),
          Text('Unable to load wallet', style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(error.replaceFirst('Exception: ', ''), style: GoogleFonts.inter(fontSize: 12, color: Colors.grey)),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => ref.invalidate(walletBalanceProvider),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  // ─── 2. Period Selector ───────────────────────────────────────────────────

  Widget _buildPeriodSelector() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: List.generate(_periodLabels.length, (i) {
          final isSelected = _selectedPeriodIndex == i;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(
                _periodLabels[i],
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? Colors.white : AppColors.textSecondary,
                ),
              ),
              selected: isSelected,
              selectedColor: const Color(0xFF16A34A),
              backgroundColor: Colors.white,
              elevation: 0,
              pressElevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(
                  color: isSelected ? const Color(0xFF16A34A) : AppColors.borderLight,
                ),
              ),
              onSelected: (_) {
                setState(() => _selectedPeriodIndex = i);
                ref.read(walletEarningsProvider.notifier).changePeriod(_periodValues[i]);
              },
            ),
          );
        }),
      ),
    );
  }

  // ─── 3. Earnings Cards ────────────────────────────────────────────────────

  Widget _buildEarningsCards(WalletEarnings earnings) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _earningsCard(
                title: 'Period Earned',
                amount: earnings.totalEarned,
                icon: Remix.arrow_up_circle_line,
                color: const Color(0xFF16A34A),
                bg: const Color(0xFFE8F7EE),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _earningsCard(
                title: 'Leads Closed',
                amount: earnings.leadsClosed.toDouble(),
                icon: Remix.user_heart_line,
                color: const Color(0xFF3B82F6),
                bg: const Color(0xFFEFF6FF),
                isCount: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _earningsCard(
                title: 'Total Sales',
                amount: earnings.totalSalesValue,
                icon: Remix.shopping_cart_line,
                color: const Color(0xFF8B5CF6),
                bg: const Color(0xFFF5F3FF),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _earningsCard(
                title: 'Avg Rate',
                amount: earnings.averageCommissionRate,
                icon: Remix.percent_line,
                color: const Color(0xFFF59E0B),
                bg: const Color(0xFFFFFBEB),
                isPercent: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _earningsCard({
    required String title,
    required double amount,
    required IconData icon,
    required Color color,
    required Color bg,
    bool isCount = false,
    bool isPercent = false,
  }) {
    String display;
    if (isCount) {
      display = amount.toInt().toString();
    } else if (isPercent) {
      display = '${amount.toStringAsFixed(1)}%';
    } else {
      display = _formatCurrency(amount);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              display,
              style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w800, color: const Color(0xFF1E293B)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEarningsCardsSkeleton() {
    return Column(
      children: [
        Row(
          children: const [
            Expanded(child: SkeletonStatCard()),
            SizedBox(width: 10),
            Expanded(child: SkeletonStatCard()),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: const [
            Expanded(child: SkeletonStatCard()),
            SizedBox(width: 10),
            Expanded(child: SkeletonStatCard()),
          ],
        ),
      ],
    );
  }

  Widget _buildSectionError(String section, String error) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        'Unable to load $section',
        style: GoogleFonts.inter(fontSize: 12, color: Colors.red.shade700),
      ),
    );
  }

  // ─── 4. Commission Slab Section ───────────────────────────────────────────

  Widget _buildSlabSection() {
    final rulesAsync = ref.watch(walletRulesProvider);

    return rulesAsync.when(
      data: (rules) => _buildSlabCard(rules),
      loading: () => const SkeletonBox(height: 120, borderRadius: 14),
      error: (_, _) => const SizedBox.shrink(),
    );
  }

  Widget _buildSlabCard(WalletRules rules) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F7EE),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF16A34A).withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Remix.bar_chart_box_line, size: 18, color: Color(0xFF16A34A)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Commission Structure',
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF1E293B),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Employee Rate
          if (rules.employeeRate != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(Remix.user_star_line, size: 16, color: Color(0xFF16A34A)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Your Rate: ${rules.employeeRate!.type == 'PERCENTAGE' ? '${rules.employeeRate!.value}%' : '₹${rules.employeeRate!.value}'} per conversion',
                      style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: const Color(0xFF1E293B)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],

          // Slabs Table
          if (rules.slabs.isNotEmpty) ...[
            Text(
              'Slab Tiers',
              style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey.shade700),
            ),
            const SizedBox(height: 6),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  headingRowHeight: 36,
                  dataRowMinHeight: 32,
                  dataRowMaxHeight: 36,
                  columnSpacing: 16,
                  horizontalMargin: 12,
                  headingTextStyle: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.grey.shade600,
                  ),
                  dataTextStyle: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF1E293B),
                  ),
                  columns: const [
                    DataColumn(label: Text('Tier')),
                    DataColumn(label: Text('Min')),
                    DataColumn(label: Text('Max')),
                    DataColumn(label: Text('Rate')),
                  ],
                  rows: rules.slabs
                      .where((s) => s.isActive)
                      .map((slab) => DataRow(cells: [
                            DataCell(Text(slab.name)),
                            DataCell(Text(_formatCurrency(slab.minAmount))),
                            DataCell(Text(slab.maxAmount != null ? _formatCurrency(slab.maxAmount!) : '∞')),
                            DataCell(Text('${slab.ratePercent}%',
                                style: GoogleFonts.inter(fontWeight: FontWeight.w700, color: const Color(0xFF16A34A)))),
                          ]))
                      .toList(),
                ),
              ),
            ),
          ],

          // Calculation Method
          if (rules.calculationMethod != null) ...[
            const SizedBox(height: 10),
            Text(
              rules.calculationMethod!,
              style: GoogleFonts.inter(fontSize: 11, color: Colors.grey.shade600, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }

  // ─── 5. Transaction Header & Filters ──────────────────────────────────────

  Widget _buildTransactionHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          'Recent Transactions',
          style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const EmployeeCommissionView()),
          ),
          child: Text(
            'View All',
            style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF16A34A)),
          ),
        ),
      ],
    );
  }

  // ─── 6. Transactions List ─────────────────────────────────────────────────

  Widget _buildTransactionsList(WalletTransactionsState state) {
    if (state.isLoading && state.items.isEmpty) {
      return Column(
        children: const [SkeletonCard(), SkeletonCard(), SkeletonCard()],
      );
    }

    if (state.errorMessage != null && state.items.isEmpty) {
      return _buildSectionError('transactions', state.errorMessage!);
    }

    if (state.items.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.borderLight),
        ),
        child: Column(
          children: [
            Icon(Remix.exchange_line, size: 36, color: Colors.grey.shade400),
            const SizedBox(height: 10),
            Text(
              'No transactions yet',
              style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
            ),
            const SizedBox(height: 4),
            Text(
              'Your commission earnings and withdrawals will appear here.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary),
            ),
          ],
        ),
      );
    }

    // Show max 10 recent transactions
    final displayItems = state.items.take(10).toList();

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: displayItems.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (_, index) => _buildTransactionTile(displayItems[index]),
    );
  }

  Widget _buildTransactionTile(WalletTransaction tx) {
    final isCredit = tx.isCredit;
    final typeLabel = switch (tx.type) {
      'COMMISSION_EARNED' => 'Commission Earned',
      'WITHDRAWAL' => 'Withdrawal',
      'REVERSAL' => 'Reversal',
      _ => tx.type,
    };

    final Color indicatorColor;
    final IconData txIcon;
    if (tx.type == 'COMMISSION_EARNED') {
      indicatorColor = const Color(0xFF16A34A);
      txIcon = Remix.add_circle_line;
    } else if (tx.type == 'WITHDRAWAL') {
      indicatorColor = const Color(0xFF3B82F6);
      txIcon = Remix.bank_card_line;
    } else {
      indicatorColor = const Color(0xFFEF4444);
      txIcon = Remix.arrow_go_back_line;
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            // Left color indicator
            Container(
              width: 4,
              decoration: BoxDecoration(
                color: indicatorColor,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(12),
                  bottomLeft: Radius.circular(12),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: indicatorColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(txIcon, size: 18, color: indicatorColor),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            typeLabel,
                            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: const Color(0xFF1E293B)),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _formatDate(tx.createdAt),
                            style: GoogleFonts.inter(fontSize: 11, color: Colors.grey.shade500),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '${isCredit ? '+' : '-'}${_formatCurrency(tx.amount)}',
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: isCredit ? const Color(0xFF16A34A) : const Color(0xFFEF4444),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: indicatorColor.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            tx.status,
                            style: GoogleFonts.inter(fontSize: 9, fontWeight: FontWeight.w600, color: indicatorColor),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── 7. Rules Section ─────────────────────────────────────────────────────

  Widget _buildRulesSection() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Row(
              children: [
                const Icon(Remix.question_line, size: 18, color: Color(0xFF16A34A)),
                const SizedBox(width: 8),
                Text(
                  'How Commission Works',
                  style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w700, color: const Color(0xFF1E293B)),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              'You earn commission on each successful lead conversion. Commission is calculated based on the plan purchase amount and your designated rate.',
              style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary, height: 1.5),
            ),
          ),
          const SizedBox(height: 4),
          _faqTile(
            'When do I receive my commission?',
            'Commission is approved after the customer\'s payment is verified and confirmed.',
          ),
          _faqTile(
            'How is commission calculated?',
            'Based on the purchase amount multiplied by your commission rate percentage.',
          ),
          _faqTile(
            'When is commission paid?',
            'Approved commissions are included in your next payroll cycle.',
          ),
          _faqTile(
            'How do I withdraw?',
            'Tap the Withdraw button on the wallet card. Choose your payment method (UPI or Bank) and enter the amount. Withdrawals require admin approval.',
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _faqTile(String question, String answer) {
    return Theme(
      data: ThemeData(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 16),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        title: Text(
          question,
          style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: const Color(0xFF1E293B)),
        ),
        iconColor: const Color(0xFF16A34A),
        collapsedIconColor: Colors.grey,
        children: [
          Text(answer, style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary, height: 1.5)),
        ],
      ),
    );
  }

  // ─── Withdrawal Bottom Sheet ──────────────────────────────────────────────

  void _showWithdrawSheet(WalletBalance balance) {
    if (balance.availableBalance <= 0) {
      AppToast.show(context, message: 'No available balance to withdraw.', type: ToastType.error);
      return;
    }

    if (balance.paymentAccounts.isEmpty) {
      AppToast.show(context, message: 'No payment account found. Please add UPI or bank details in your profile.', type: ToastType.error);
      return;
    }

    final amountController = TextEditingController();
    String selectedAccountId = balance.paymentAccounts.first.id;
    String selectedMethod = balance.paymentAccounts.first.paymentMethod;
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Container(
            padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Handle bar
                Center(
                  child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2))),
                ),
                const SizedBox(height: 16),

                Text(
                  'Withdraw Commission',
                  style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.bold, color: const Color(0xFF1E293B)),
                ),
                const SizedBox(height: 4),
                Text(
                  'Available: ${_formatCurrency(balance.availableBalance)}',
                  style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF16A34A), fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 20),

                // Amount Field
                TextField(
                  controller: amountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: GoogleFonts.inter(fontSize: 24, fontWeight: FontWeight.w700),
                  decoration: InputDecoration(
                    labelText: 'Amount (₹)',
                    labelStyle: GoogleFonts.inter(fontSize: 14, color: Colors.grey),
                    prefixText: '₹ ',
                    prefixStyle: GoogleFonts.inter(fontSize: 24, fontWeight: FontWeight.w700, color: const Color(0xFF16A34A)),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFF16A34A), width: 2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Payment Method Selection
                Text('Payment Method', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                ...balance.paymentAccounts.map((account) {
                  final isSelected = selectedAccountId == account.id;
                  return GestureDetector(
                    onTap: () => setSheetState(() {
                      selectedAccountId = account.id;
                      selectedMethod = account.paymentMethod;
                    }),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: isSelected ? const Color(0xFFE8F7EE) : Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSelected ? const Color(0xFF16A34A) : Colors.grey.shade200,
                          width: isSelected ? 2 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            account.paymentMethod == 'UPI' ? Remix.smartphone_line : Remix.bank_line,
                            size: 20,
                            color: isSelected ? const Color(0xFF16A34A) : Colors.grey,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              account.label,
                              style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                          ),
                          if (isSelected) const Icon(Remix.check_line, size: 18, color: Color(0xFF16A34A)),
                        ],
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 16),

                // Submit Button
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: isSubmitting
                        ? null
                        : () async {
                            final amount = double.tryParse(amountController.text.trim());
                            if (amount == null || amount <= 0) {
                              AppToast.show(ctx, message: 'Please enter a valid amount.', type: ToastType.error);
                              return;
                            }
                            if (amount > balance.availableBalance) {
                              AppToast.show(ctx, message: 'Amount exceeds available balance.', type: ToastType.error);
                              return;
                            }

                            setSheetState(() => isSubmitting = true);
                            try {
                              await ref.read(employeeApiServiceProvider).requestWithdrawal(
                                    amount: amount,
                                    paymentMethod: selectedMethod,
                                    paymentAccountId: selectedAccountId,
                                    idempotencyKey: const Uuid().v4(),
                                  );
                              if (ctx.mounted) {
                                Navigator.of(ctx).pop();
                                AppToast.show(ctx, message: 'Withdrawal of ${_formatCurrency(amount)} requested successfully!');
                                ref.invalidate(walletBalanceProvider);
                                ref.read(walletTransactionsProvider.notifier).refresh();
                              }
                            } catch (e) {
                              setSheetState(() => isSubmitting = false);
                              if (ctx.mounted) {
                                AppToast.show(ctx, message: e.toString().replaceFirst('Exception: ', ''), type: ToastType.error);
                              }
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF16A34A),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 0,
                    ),
                    child: isSubmitting
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Text('Request Withdrawal', style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
