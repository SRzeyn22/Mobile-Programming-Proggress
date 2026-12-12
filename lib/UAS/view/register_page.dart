import 'package:flutter/material.dart';

import '../viewmodel/auth_service.dart';
import '../widgets/app_colors.dart';
import '../widgets/ui_parts.dart';

/// Halaman pendaftaran akun baru dengan identitas visual Coastal Journey.
class RegisterPage extends StatefulWidget {
  final AuthService? authService;
  final VoidCallback? onRegisterSuccess;

  const RegisterPage({super.key, this.authService, this.onRegisterSuccess});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _submitting = false;
  String? _errorMessage;

  AuthService get _auth => widget.authService ?? AuthService.instance;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  String? _validateConfirmPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Konfirmasi kata sandi wajib diisi.';
    }
    if (value != _passwordController.text) {
      return 'Konfirmasi kata sandi tidak sesuai.';
    }
    return null;
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    final result = await _auth.register(
      name: _nameController.text,
      email: _emailController.text,
      password: _passwordController.text,
    );
    if (!mounted) return;

    if (!result.ok) {
      setState(() {
        _submitting = false;
        _errorMessage = result.message;
      });
      return;
    }

    setState(() => _submitting = false);
    if (widget.onRegisterSuccess != null) {
      widget.onRegisterSuccess!();
      return;
    }
    if (Navigator.canPop(context)) {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kCream,
      appBar: AppBar(
        title: const Text(
          'Daftar Akun',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const IconTile(
                        icon: Icons.person_add_alt_1_rounded,
                        size: 52,
                        radius: 16,
                        background: kSoftSeafoam,
                        color: kDeepTeal,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Buat Akun Baru',
                              style: TextStyle(
                                color: kDeepTeal,
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Setiap akun memiliki daftar favorit dan '
                              'catatan perjalanan sendiri.',
                              style: TextStyle(
                                color: kDeepTeal.withValues(alpha: 0.72),
                                fontSize: 13,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: cardDecoration(radius: 20),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_errorMessage != null) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: kErrorBackground,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(
                                    Icons.error_outline_rounded,
                                    size: 19,
                                    color: kErrorText,
                                  ),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Text(
                                      _errorMessage!,
                                      style: const TextStyle(
                                        color: kErrorTextDark,
                                        fontSize: 12.5,
                                        height: 1.4,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],
                          TextFormField(
                            key: const Key('register_name_field'),
                            controller: _nameController,
                            enabled: !_submitting,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.name],
                            style: const TextStyle(color: kDeepTeal),
                            decoration: const InputDecoration(
                              labelText: 'Nama Lengkap',
                              hintText: 'Contoh: Salman Ramadhan',
                              prefixIcon: Icon(Icons.person_outline_rounded),
                            ),
                            validator: AuthService.validateName,
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            key: const Key('register_email_field'),
                            controller: _emailController,
                            enabled: !_submitting,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.email],
                            style: const TextStyle(color: kDeepTeal),
                            decoration: const InputDecoration(
                              labelText: 'Email',
                              hintText: 'contoh@email.com',
                              prefixIcon: Icon(Icons.email_outlined),
                            ),
                            validator: AuthService.validateEmail,
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            key: const Key('register_password_field'),
                            controller: _passwordController,
                            enabled: !_submitting,
                            obscureText: _obscurePassword,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.newPassword],
                            style: const TextStyle(color: kDeepTeal),
                            decoration: InputDecoration(
                              labelText: 'Kata Sandi',
                              hintText: 'Minimal 6 karakter',
                              prefixIcon: const Icon(
                                Icons.lock_outline_rounded,
                              ),
                              suffixIcon: IconButton(
                                key: const Key('register_toggle_password'),
                                tooltip: _obscurePassword
                                    ? 'Tampilkan kata sandi'
                                    : 'Sembunyikan kata sandi',
                                onPressed: _submitting
                                    ? null
                                    : () => setState(
                                        () => _obscurePassword =
                                            !_obscurePassword,
                                      ),
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                            validator: AuthService.validatePassword,
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            key: const Key('register_confirm_field'),
                            controller: _confirmController,
                            enabled: !_submitting,
                            obscureText: _obscureConfirm,
                            textInputAction: TextInputAction.done,
                            style: const TextStyle(color: kDeepTeal),
                            onFieldSubmitted: (_) => _submit(),
                            decoration: InputDecoration(
                              labelText: 'Konfirmasi Kata Sandi',
                              hintText: 'Ulangi kata sandi',
                              prefixIcon: const Icon(Icons.lock_reset_rounded),
                              suffixIcon: IconButton(
                                key: const Key('register_toggle_confirm'),
                                tooltip: _obscureConfirm
                                    ? 'Tampilkan konfirmasi kata sandi'
                                    : 'Sembunyikan konfirmasi kata sandi',
                                onPressed: _submitting
                                    ? null
                                    : () => setState(
                                        () => _obscureConfirm =
                                            !_obscureConfirm,
                                      ),
                                icon: Icon(
                                  _obscureConfirm
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                            validator: _validateConfirmPassword,
                          ),
                          const SizedBox(height: 20),
                          FilledButton(
                            key: const Key('register_submit_button'),
                            onPressed: _submitting ? null : _submit,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(50),
                            ),
                            child: _submitting
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text(
                                    'Daftar',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        'Sudah punya akun?',
                        style: TextStyle(color: kTextSecondary),
                      ),
                      TextButton(
                        key: const Key('register_to_login_button'),
                        onPressed: _submitting
                            ? null
                            : () => Navigator.maybePop(context),
                        child: const Text(
                          'Masuk',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
