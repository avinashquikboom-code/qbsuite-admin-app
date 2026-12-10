import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/wallet_model.dart';
import '../services/employee_api_service.dart';

// ── Wallet Balance Provider ─────────────────────────────────────────────────

final walletBalanceProvider = FutureProvider.autoDispose<WalletBalance>((ref) async {
  try {
    return await ref.read(employeeApiServiceProvider).getWalletBalance();
  } catch (e) {
    debugPrint('[WALLET] Balance load error: $e');
    rethrow;
  }
});

// ── Wallet Earnings Provider ────────────────────────────────────────────────

class WalletEarningsNotifier extends Notifier<AsyncValue<WalletEarnings>> {
  String _currentPeriod = 'this_month';

  @override
  AsyncValue<WalletEarnings> build() {
    Future.microtask(() {
      if (ref.mounted) _loadEarnings();
    });
    return const AsyncValue.loading();
  }

  String get currentPeriod => _currentPeriod;

  Future<void> _loadEarnings() async {
    state = const AsyncValue.loading();
    try {
      final earnings = await ref
          .read(employeeApiServiceProvider)
          .getWalletEarnings(period: _currentPeriod);
      state = AsyncValue.data(earnings);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> changePeriod(String period) async {
    if (period == _currentPeriod) return;
    _currentPeriod = period;
    await _loadEarnings();
  }

  Future<void> refresh() async {
    await _loadEarnings();
  }
}

final walletEarningsProvider =
    NotifierProvider.autoDispose<WalletEarningsNotifier, AsyncValue<WalletEarnings>>(
  WalletEarningsNotifier.new,
);

// ── Wallet Rules Provider ───────────────────────────────────────────────────

final walletRulesProvider = FutureProvider.autoDispose<WalletRules>((ref) async {
  try {
    return await ref.read(employeeApiServiceProvider).getWalletRules();
  } catch (e) {
    debugPrint('[WALLET] Rules load error: $e');
    rethrow;
  }
});

// ── Wallet Transactions Provider ────────────────────────────────────────────

class WalletTransactionsState {
  final List<WalletTransaction> items;
  final bool isLoading;
  final String? errorMessage;
  final String? typeFilter;
  final int page;
  final int total;

  const WalletTransactionsState({
    this.items = const [],
    this.isLoading = false,
    this.errorMessage,
    this.typeFilter,
    this.page = 1,
    this.total = 0,
  });

  WalletTransactionsState copyWith({
    List<WalletTransaction>? items,
    bool? isLoading,
    String? errorMessage,
    String? typeFilter,
    int? page,
    int? total,
  }) {
    return WalletTransactionsState(
      items: items ?? this.items,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
      typeFilter: typeFilter ?? this.typeFilter,
      page: page ?? this.page,
      total: total ?? this.total,
    );
  }
}

class WalletTransactionsNotifier extends Notifier<WalletTransactionsState> {
  int _generation = 0;

  @override
  WalletTransactionsState build() {
    ref.onDispose(() => _generation++);
    return const WalletTransactionsState();
  }

  EmployeeApiService get _service => ref.read(employeeApiServiceProvider);

  Future<void> loadTransactions({String? type}) async {
    final gen = ++_generation;
    state = state.copyWith(
      isLoading: true,
      errorMessage: null,
      typeFilter: type,
    );
    try {
      final res = await _service.getWalletTransactions(type: type);
      if (gen != _generation) return;
      state = state.copyWith(
        items: res.data,
        isLoading: false,
        page: res.page,
        total: res.total,
      );
    } catch (e) {
      if (gen != _generation) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  Future<void> loadMore() async {
    if (state.isLoading || state.items.length >= state.total) return;
    final gen = _generation;
    state = state.copyWith(isLoading: true);
    try {
      final res = await _service.getWalletTransactions(
        type: state.typeFilter,
        page: state.page + 1,
      );
      if (gen != _generation) return;
      // Deduplicate by id
      final byId = {
        for (final item in [...state.items, ...res.data]) item.id: item,
      };
      state = state.copyWith(
        items: byId.values.toList(),
        page: res.page,
        total: res.total,
        isLoading: false,
      );
    } catch (e) {
      if (gen != _generation) return;
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
    }
  }

  Future<void> refresh() async {
    await loadTransactions(type: state.typeFilter);
  }
}

final walletTransactionsProvider =
    NotifierProvider.autoDispose<WalletTransactionsNotifier, WalletTransactionsState>(
  WalletTransactionsNotifier.new,
);

// ── Withdrawal History Provider ─────────────────────────────────────────────

final withdrawalHistoryProvider =
    FutureProvider.autoDispose<List<WithdrawalRequest>>((ref) async {
  try {
    return await ref.read(employeeApiServiceProvider).getWithdrawalHistory();
  } catch (e) {
    debugPrint('[WALLET] Withdrawal history load error: $e');
    rethrow;
  }
});
