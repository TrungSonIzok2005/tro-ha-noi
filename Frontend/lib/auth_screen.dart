import 'package:flutter/material.dart';
import 'api.dart';
import 'ui_helpers.dart';
import 'design.dart';
import 'development_credits.dart';

class AuthScreen extends StatefulWidget {
  final Session session;
  const AuthScreen({super.key, required this.session});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final form = GlobalKey<FormState>();
  final email = TextEditingController(),
      password = TextEditingController(),
      name = TextEditingController(),
      phone = TextEditingController(),
      repeat = TextEditingController();
  bool register = false, busy = false, obscure = true;
  String role = 'tenant';
  String? error;
  @override
  void dispose() {
    for (final c in [email, password, name, phone, repeat]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.session.authenticate(register, {
        'email': email.text.trim(),
        'password': password.text,
        'name': name.text.trim(),
        'phone': phone.text.trim(),
        'role': role,
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget input(
    String label,
    TextEditingController c, {
    bool secret = false,
    TextInputType? keyboard,
    String? Function(String?)? validator,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      controller: c,
      enabled: !busy,
      obscureText: secret && obscure,
      keyboardType: keyboard,
      autocorrect: false,
      enableSuggestions: !secret,
      hintLocales: c == name ? vietnameseInputLocales : const [],
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(
          secret
              ? Icons.lock_outline_rounded
              : c == email
              ? Icons.alternate_email_rounded
              : c == phone
              ? Icons.phone_outlined
              : Icons.person_outline_rounded,
        ),
        suffixIcon: secret
            ? IconButton(
                tooltip: obscure ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                onPressed: () => setState(() => obscure = !obscure),
                icon: Icon(
                  obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              )
            : null,
      ),
      validator:
          validator ??
          (v) => (v?.trim().length ?? 0) < 2 ? 'Vui lòng nhập thông tin' : null,
    ),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: form,
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(child: BrandMark()),
                        IconButton(
                          tooltip: 'Đội ngũ phát triển',
                          onPressed: () => showDevelopmentCredits(context),
                          icon: const Icon(Icons.info_outline_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    if (!register) ...[
                      const WelcomeArt(),
                      const SizedBox(height: 22),
                    ],
                    Text(
                      register
                          ? 'Bắt đầu hành trình mới.'
                          : 'Chào bạn, về nhà thôi.',
                      style: const TextStyle(
                        fontSize: 27,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -.8,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      register
                          ? 'Tạo tài khoản để bắt đầu'
                          : 'Chào mừng bạn trở lại',
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF66766D),
                      ),
                    ),
                    const SizedBox(height: 22),
                    if (register) ...[
                      input('Họ và tên', name),
                      DropdownButtonFormField<String>(
                        initialValue: role,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Bạn là'),
                        items: ['tenant', 'landlord']
                            .map(
                              (r) => DropdownMenuItem(
                                value: r,
                                child: Text(roleName(r)),
                              ),
                            )
                            .toList(),
                        onChanged: busy
                            ? null
                            : (v) => setState(() => role = v!),
                      ),
                      const SizedBox(height: 14),
                      input(
                        'Số điện thoại',
                        phone,
                        keyboard: TextInputType.phone,
                        validator: (v) =>
                            RegExp(
                              r'^(0\d{9}|\+84\d{9})$',
                            ).hasMatch(v?.trim() ?? '')
                            ? null
                            : 'Nhập số điện thoại hợp lệ',
                      ),
                    ],
                    input(
                      'Email',
                      email,
                      keyboard: TextInputType.emailAddress,
                      validator: (v) =>
                          RegExp(
                            r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                          ).hasMatch(v?.trim() ?? '')
                          ? null
                          : 'Email không hợp lệ',
                    ),
                    input(
                      'Mật khẩu',
                      password,
                      secret: true,
                      validator: (v) =>
                          (v?.length ?? 0) < (register ? 10 : 1) ||
                              (v?.length ?? 0) > 128
                          ? 'Mật khẩu cần ${register ? '10–128' : '1–128'} ký tự'
                          : null,
                    ),
                    if (register)
                      input(
                        'Nhập lại mật khẩu',
                        repeat,
                        secret: true,
                        validator: (v) =>
                            v != password.text ? 'Mật khẩu chưa khớp' : null,
                      ),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Text(
                          error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    FilledButton(
                      onPressed: busy ? null : submit,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(register ? 'Đăng ký' : 'Đăng nhập'),
                      ),
                    ),
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => setState(() {
                              register = !register;
                              error = null;
                              form.currentState?.reset();
                            }),
                      child: Text(
                        register
                            ? 'Đã có tài khoản? Đăng nhập'
                            : 'Chưa có tài khoản? Đăng ký',
                      ),
                    ),
                    const Text(
                      'Quản trị viên đăng nhập bằng tài khoản được cấp riêng.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                    const SizedBox(height: 18),
                    TextButton.icon(
                      onPressed: busy
                          ? null
                          : () async {
                              final value = await askText(
                                context,
                                'Địa chỉ máy chủ API',
                                initial: widget.session.api.baseUrl,
                                maximum: 300,
                              );
                              if (value != null) {
                                try {
                                  await widget.session.configure(value);
                                  if (context.mounted) {
                                    message(context, 'Đã cập nhật máy chủ.');
                                  }
                                } catch (e) {
                                  if (context.mounted) message(context, e);
                                }
                              }
                            },
                      icon: const Icon(Icons.dns_outlined),
                      label: const Text('Cấu hình kết nối'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
