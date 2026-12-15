import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/env.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/validators.dart';

import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/primary_button.dart';
import '../data/mock_auth_repository.dart';
import 'auth_state_provider.dart';

/// Layar Masuk MotoCare sesuai PRD M2 & Kebijakan Keamanan 13.1
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController;
  late final TextEditingController _passwordController;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController();
    _passwordController = TextEditingController();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (ref.read(authStateProvider).isLoading) return;
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    final success = await ref
        .read(authStateProvider.notifier)
        .signIn(
          email: _emailController.text,
          password: _passwordController.text,
        );

    if (success && mounted) {
      context.go('/home');
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);

    final demo = AppEnv.useMock && AppEnv.showDemoFeatures;
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(22, 28, 22, 24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.all(Radius.circular(14)),
                      ),
                      child: Padding(
                        padding: EdgeInsets.all(9),
                        child: Icon(
                          Icons.two_wheeler_rounded,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                    ),
                    SizedBox(width: 12),
                    Text(
                      'MotoCare',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -.8,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 30),
                Text(
                  'Masuk ke MotoCare',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  demo
                      ? 'Pilih peran untuk mencoba data simulasi.'
                      : 'Kelola servis motor dan temukan bantuan di jalan.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                if (demo) ...[
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _role(
                          'Pelanggan',
                          Icons.person_outline_rounded,
                          MockAuthRepository.demoEmail,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _role(
                          'Mekanik',
                          Icons.build_outlined,
                          MockAuthRepository.mechanicEmail,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _role(
                          'Admin',
                          Icons.shield_outlined,
                          MockAuthRepository.adminEmail,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  const Row(
                    children: [
                      Expanded(child: Divider()),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          'atau gunakan email',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      Expanded(child: Divider()),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                if (authState.errorMessage != null)
                  Semantics(
                    liveRegion: true,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        authState.errorMessage!,
                        key: const Key('login_error_banner'),
                        style: const TextStyle(color: AppColors.error),
                      ),
                    ),
                  ),
                AppTextField(
                  key: const Key('login_email_field'),
                  controller: _emailController,
                  label: 'Alamat Email',
                  hint: 'nama@domain.com',
                  keyboardType: TextInputType.emailAddress,
                  prefixIcon: Icons.email_outlined,
                  validator: AppValidators.validateEmail,
                ),
                const SizedBox(height: 16),
                AppTextField(
                  key: const Key('login_password_field'),
                  controller: _passwordController,
                  label: 'Kata Sandi',
                  hint: 'Masukkan kata sandi',
                  isPassword: true,
                  textInputAction: TextInputAction.done,
                  prefixIcon: Icons.lock_outline_rounded,
                  validator: (val) {
                    if (val == null || val.isEmpty) {
                      return 'Kata sandi wajib diisi';
                    }
                    return null;
                  },
                ),

                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    key: const Key('login_forgot_password_button'),
                    onPressed: () => context.push('/forgot-password'),
                    child: const Text('Lupa Kata Sandi?'),
                  ),
                ),
                const SizedBox(height: 8),
                PrimaryButton(
                  key: const Key('login_submit_button'),
                  label: 'Masuk',
                  isLoading: authState.isLoading,
                  onPressed: _handleLogin,
                ),
                const SizedBox(height: 10),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text('Belum punya akun?'),
                    TextButton(
                      key: const Key('login_register_link'),
                      onPressed: () => context.push('/register'),
                      child: const Text('Daftar Sekarang'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _role(String label, IconData icon, String email) => OutlinedButton(
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(0, 82),
      visualDensity: VisualDensity.standard,
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
      backgroundColor: AppColors.surface,
      side: const BorderSide(color: AppColors.border),
    ),
    onPressed: ref.watch(authStateProvider).isLoading
        ? null
        : () {
            HapticFeedback.selectionClick();
            _emailController.text = email;
            _passwordController.text = MockAuthRepository.demoPassword;
            _handleLogin();
          },
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 26, color: AppColors.primary),
        const SizedBox(height: 7),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    ),
  );
}
