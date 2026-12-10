import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/commission_model.dart';
import '../services/employee_api_service.dart';

/// Lightweight provider that fetches only the [CommissionSummary] for the home
/// dashboard wallet card.  We request page 1, limit 1 so the payload is tiny.
final walletSummaryProvider = FutureProvider<CommissionSummary>((ref) async {
  final response = await ref
      .read(employeeApiServiceProvider)
      .getMyCommissions(page: 1, limit: 1);
  return response.summary;
});
