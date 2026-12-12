abstract final class AppConfig {
  static const title = 'QB Suite Company Admin';
  static const loginEndpoint = '/auth/admin/login';
  static const allowedRoles = {
    'SUPER_ADMIN',
    'TENANT_ADMIN',
    'CUSTOMER_ADMIN',
    'COMPANY_ADMIN',
    'ADMIN',
  };
}
