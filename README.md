# Company Admin App (`quickboom_company_admin`)

Company admin role code moved from `App-crm/lib/roles/company_admin/` (58 Dart files).

## Layout

- `lib/roles/company_admin/` — admin UI, viewmodels, services
- `lib/core/`, `lib/shared/`, `lib/screens/` — shared CRM runtime
- `lib/roles/employee/` — supporting employee modules used by admin/calendar

## Package imports

```dart
import 'package:quickboom_company_admin/roles/company_admin/...';
```

## Dependencies

- `quickboom_crm_customer` (path: `../customer-app`) — customer calendar providers / scopes

## Other apps

**App-crm** and **customer-app** depend on this package via:

```yaml
quickboom_company_admin:
  path: ../company_admin_app
```

## Run

```bash
cd company_admin_app
flutter pub get
flutter run
```
# qbsuite-company-admin
