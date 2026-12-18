import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/employee_push_notifications.dart';
import '../../../../core/network/dio_client.dart';
import '../../data/company_analytics_repository.dart';
import '../../domain/company_analytics.dart';

final companyAnalyticsRepositoryProvider =
    Provider<CompanyAnalyticsRepository>(
  (ref) => CompanyAnalyticsRepository(ref.watch(dioProvider)),
);

class AnalyticsFilterState {
  const AnalyticsFilterState({
    this.growthRange = '6m',
    this.attendanceRange = 'daily',
  });

  final String growthRange;
  final String attendanceRange;

  AnalyticsFilterState copyWith({
    String? growthRange,
    String? attendanceRange,
  }) =>
      AnalyticsFilterState(
        growthRange: growthRange ?? this.growthRange,
        attendanceRange: attendanceRange ?? this.attendanceRange,
      );
}

class AnalyticsFilterNotifier extends Notifier<AnalyticsFilterState> {
  @override
  AnalyticsFilterState build() => const AnalyticsFilterState();

  void setGrowthRange(String range) {
    if (state.growthRange == range) return;
    state = state.copyWith(growthRange: range);
  }

  void setAttendanceRange(String range) {
    if (state.attendanceRange == range) return;
    state = state.copyWith(attendanceRange: range);
  }
}

final analyticsFilterProvider =
    NotifierProvider<AnalyticsFilterNotifier, AnalyticsFilterState>(
  AnalyticsFilterNotifier.new,
);

final companyAnalyticsProvider =
    FutureProvider.autoDispose<CompanyAnalytics>((ref) async {
  final sub = EmployeePushNotifications.instance.onNotificationReceived.listen(
    (_) => ref.invalidateSelf(),
  );
  final timer = Timer.periodic(
    const Duration(seconds: 30),
    (_) => ref.invalidateSelf(),
  );
  ref.onDispose(() {
    sub.cancel();
    timer.cancel();
  });

  final filter = ref.watch(analyticsFilterProvider);
  final repo = ref.watch(companyAnalyticsRepositoryProvider);
  return repo.fetchAnalytics(
    range: filter.growthRange,
    attendanceRange: filter.attendanceRange,
  );
});
