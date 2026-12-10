/// Models for the Mobile Commission Wallet API (`/mobile/commission/*`).
library;

class WalletBalance {
  final String currency;
  final double totalEarned;
  final double totalWithdrawn;
  final double pendingWithdrawal;
  final double availableBalance;
  final int leadsClosed;
  final double totalSalesValue;
  final double averageCommissionRate;
  final List<PaymentAccount> paymentAccounts;

  WalletBalance({
    required this.currency,
    required this.totalEarned,
    required this.totalWithdrawn,
    required this.pendingWithdrawal,
    required this.availableBalance,
    required this.leadsClosed,
    required this.totalSalesValue,
    required this.averageCommissionRate,
    required this.paymentAccounts,
  });

  factory WalletBalance.fromJson(Map<String, dynamic> json) {
    final accounts = (json['paymentAccounts'] as List<dynamic>?)
            ?.map((e) => PaymentAccount.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];
    return WalletBalance(
      currency: (json['currency'] ?? 'INR').toString(),
      totalEarned: _toDouble(json['totalEarned']),
      totalWithdrawn: _toDouble(json['totalWithdrawn']),
      pendingWithdrawal: _toDouble(json['pendingWithdrawal']),
      availableBalance: _toDouble(json['availableBalance']),
      leadsClosed: _toInt(json['leadsClosed']),
      totalSalesValue: _toDouble(json['totalSalesValue']),
      averageCommissionRate: _toDouble(json['averageCommissionRate']),
      paymentAccounts: accounts,
    );
  }

  factory WalletBalance.empty() => WalletBalance(
        currency: 'INR',
        totalEarned: 0,
        totalWithdrawn: 0,
        pendingWithdrawal: 0,
        availableBalance: 0,
        leadsClosed: 0,
        totalSalesValue: 0,
        averageCommissionRate: 0,
        paymentAccounts: [],
      );
}

class PaymentAccount {
  final String id;
  final String paymentMethod; // 'UPI' | 'BANK'
  final String label;

  PaymentAccount({
    required this.id,
    required this.paymentMethod,
    required this.label,
  });

  factory PaymentAccount.fromJson(Map<String, dynamic> json) {
    return PaymentAccount(
      id: (json['id'] ?? '').toString(),
      paymentMethod: (json['paymentMethod'] ?? 'UPI').toString(),
      label: (json['label'] ?? '').toString(),
    );
  }
}

class WalletEarnings {
  final String currency;
  final double totalEarned;
  final double totalWithdrawn;
  final double pendingWithdrawal;
  final double availableBalance;
  final int leadsClosed;
  final double totalSalesValue;
  final double averageCommissionRate;
  final String period;
  final List<DailyEarning> daily;

  WalletEarnings({
    required this.currency,
    required this.totalEarned,
    required this.totalWithdrawn,
    required this.pendingWithdrawal,
    required this.availableBalance,
    required this.leadsClosed,
    required this.totalSalesValue,
    required this.averageCommissionRate,
    required this.period,
    required this.daily,
  });

  factory WalletEarnings.fromJson(Map<String, dynamic> json) {
    final dailyList = (json['daily'] as List<dynamic>?)
            ?.map((e) => DailyEarning.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];
    return WalletEarnings(
      currency: (json['currency'] ?? 'INR').toString(),
      totalEarned: _toDouble(json['totalEarned']),
      totalWithdrawn: _toDouble(json['totalWithdrawn']),
      pendingWithdrawal: _toDouble(json['pendingWithdrawal']),
      availableBalance: _toDouble(json['availableBalance']),
      leadsClosed: _toInt(json['leadsClosed']),
      totalSalesValue: _toDouble(json['totalSalesValue']),
      averageCommissionRate: _toDouble(json['averageCommissionRate']),
      period: (json['period'] ?? 'this_month').toString(),
      daily: dailyList,
    );
  }
}

class DailyEarning {
  final String date;
  final double amount;

  DailyEarning({required this.date, required this.amount});

  factory DailyEarning.fromJson(Map<String, dynamic> json) {
    return DailyEarning(
      date: (json['date'] ?? '').toString(),
      amount: _toDouble(json['amount']),
    );
  }
}

class WalletRules {
  final String source;
  final bool eligible;
  final String? note;
  final List<CommissionSlabInfo> slabs;
  final EmployeeRateInfo? employeeRate;
  final String? calculationMethod;
  final List<String> conditions;
  final String? withdrawalRules;

  WalletRules({
    required this.source,
    required this.eligible,
    this.note,
    required this.slabs,
    this.employeeRate,
    this.calculationMethod,
    required this.conditions,
    this.withdrawalRules,
  });

  factory WalletRules.fromJson(Map<String, dynamic> json) {
    final slabList = (json['slabs'] as List<dynamic>?)
            ?.map((e) => CommissionSlabInfo.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];
    final conditionList = (json['conditions'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        [];
    return WalletRules(
      source: (json['source'] ?? '').toString(),
      eligible: json['eligible'] == true,
      note: json['note']?.toString(),
      slabs: slabList,
      employeeRate: json['employeeRate'] != null
          ? EmployeeRateInfo.fromJson(
              json['employeeRate'] as Map<String, dynamic>)
          : null,
      calculationMethod: json['calculationMethod']?.toString(),
      conditions: conditionList,
      withdrawalRules: json['withdrawalRules']?.toString(),
    );
  }
}

class CommissionSlabInfo {
  final int id;
  final String name;
  final double minAmount;
  final double? maxAmount;
  final double ratePercent;
  final bool isActive;

  CommissionSlabInfo({
    required this.id,
    required this.name,
    required this.minAmount,
    this.maxAmount,
    required this.ratePercent,
    required this.isActive,
  });

  factory CommissionSlabInfo.fromJson(Map<String, dynamic> json) {
    return CommissionSlabInfo(
      id: _toInt(json['id']),
      name: (json['name'] ?? '').toString(),
      minAmount: _toDouble(json['minAmount']),
      maxAmount: json['maxAmount'] != null ? _toDouble(json['maxAmount']) : null,
      ratePercent: _toDouble(json['ratePercent']),
      isActive: json['isActive'] == true,
    );
  }
}

class EmployeeRateInfo {
  final String type; // 'PERCENTAGE' | 'FIXED'
  final double value;
  final String status;

  EmployeeRateInfo({
    required this.type,
    required this.value,
    required this.status,
  });

  factory EmployeeRateInfo.fromJson(Map<String, dynamic> json) {
    return EmployeeRateInfo(
      type: (json['type'] ?? 'PERCENTAGE').toString(),
      value: _toDouble(json['value']),
      status: (json['status'] ?? 'ACTIVE').toString(),
    );
  }
}

class WalletTransaction {
  final String id;
  final String type; // 'COMMISSION_EARNED' | 'WITHDRAWAL' | 'REVERSAL'
  final int? leadId;
  final double amount;
  final String status;
  final String direction; // 'CREDIT' | 'DEBIT'
  final String createdAt;
  final String? leadName;
  final String? planName;
  final String? remarks;

  WalletTransaction({
    required this.id,
    required this.type,
    this.leadId,
    required this.amount,
    required this.status,
    required this.direction,
    required this.createdAt,
    this.leadName,
    this.planName,
    this.remarks,
  });

  bool get isCredit => direction == 'CREDIT';
  bool get isDebit => direction == 'DEBIT';

  factory WalletTransaction.fromJson(Map<String, dynamic> json) {
    return WalletTransaction(
      id: (json['id'] ?? '').toString(),
      type: (json['type'] ?? 'COMMISSION_EARNED').toString(),
      leadId: json['leadId'] != null ? _toInt(json['leadId']) : null,
      amount: _toDouble(json['amount']),
      status: (json['status'] ?? 'PENDING').toString(),
      direction: (json['direction'] ?? 'CREDIT').toString(),
      createdAt: (json['createdAt'] ?? '').toString(),
      leadName: json['leadName']?.toString(),
      planName: json['planName']?.toString(),
      remarks: json['remarks']?.toString(),
    );
  }
}

class WalletTransactionResponse {
  final List<WalletTransaction> data;
  final int total;
  final int page;
  final int limit;

  WalletTransactionResponse({
    required this.data,
    required this.total,
    required this.page,
    required this.limit,
  });

  factory WalletTransactionResponse.fromJson(Map<String, dynamic> json) {
    final items = (json['data'] as List<dynamic>?)
            ?.map((e) => WalletTransaction.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];
    final meta = json['meta'] as Map<String, dynamic>? ?? {};
    return WalletTransactionResponse(
      data: items,
      total: _toInt(meta['total']),
      page: _toInt(meta['page'], fallback: 1),
      limit: _toInt(meta['limit'], fallback: 20),
    );
  }
}

class WithdrawalRequest {
  final int id;
  final double amount;
  final String method;
  final String? accountRef;
  final String? accountLabel;
  final String status;
  final String? idempotencyKey;
  final String requestedAt;
  final String? decidedAt;
  final String? paidAt;
  final String? remarks;
  final double? availableBalance;

  WithdrawalRequest({
    required this.id,
    required this.amount,
    required this.method,
    this.accountRef,
    this.accountLabel,
    required this.status,
    this.idempotencyKey,
    required this.requestedAt,
    this.decidedAt,
    this.paidAt,
    this.remarks,
    this.availableBalance,
  });

  factory WithdrawalRequest.fromJson(Map<String, dynamic> json) {
    return WithdrawalRequest(
      id: _toInt(json['id']),
      amount: _toDouble(json['amount']),
      method: (json['method'] ?? 'UPI').toString(),
      accountRef: json['accountRef']?.toString(),
      accountLabel: json['accountLabel']?.toString(),
      status: (json['status'] ?? 'PENDING').toString(),
      idempotencyKey: json['idempotencyKey']?.toString(),
      requestedAt: (json['requestedAt'] ?? '').toString(),
      decidedAt: json['decidedAt']?.toString(),
      paidAt: json['paidAt']?.toString(),
      remarks: json['remarks']?.toString(),
      availableBalance: json['availableBalance'] != null
          ? _toDouble(json['availableBalance'])
          : null,
    );
  }
}

// ── Helpers ──────────────────────────────────────────────────────────────────

double _toDouble(dynamic v, {double fallback = 0}) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? fallback;
  return fallback;
}

int _toInt(dynamic v, {int fallback = 0}) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? fallback;
  return fallback;
}
