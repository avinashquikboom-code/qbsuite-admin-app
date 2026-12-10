import 'package:material_ui/material_ui.dart';
import '../../shared/views/auth/login_view.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const LoginView(initialRole: MobileUserRole.admin);
  }
}
