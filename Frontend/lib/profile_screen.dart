import 'package:flutter/material.dart';
import 'api.dart';
import 'ui_helpers.dart';
import 'development_credits.dart';
import 'community_screens.dart';
import 'tenant_assistant.dart';

class ProfileScreen extends StatefulWidget {
  final Session session;
  final List<Json> reports;
  final VoidCallback? onChanged;
  const ProfileScreen({
    super.key,
    required this.session,
    required this.reports,
    this.onChanged,
  });
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final name = TextEditingController(
    text: widget.session.user?['name'] as String?,
  );
  late final phone = TextEditingController(
    text: widget.session.user?['phone'] as String?,
  );
  final oldPassword = TextEditingController(),
      newPassword = TextEditingController(),
      repeated = TextEditingController();
  final form = GlobalKey<FormState>(), passwordForm = GlobalKey<FormState>();
  bool busy = false;
  @override
  void dispose() {
    for (final c in [name, phone, oldPassword, newPassword, repeated]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AbsorbPointer(
    absorbing: busy,
    child: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (busy) const LinearProgressIndicator(),
        const Icon(
          Icons.account_circle_outlined,
          size: 64,
          color: Color(0xFF176B51),
        ),
        Text(
          widget.session.user?['email'] as String? ?? '',
          textAlign: TextAlign.center,
        ),
        Text(roleName(widget.session.role), textAlign: TextAlign.center),
        const SizedBox(height: 24),
        ListTile(
          leading: const Icon(Icons.notifications_outlined),
          title: const Text('Thông báo & cộng đồng'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (_) => CommunityInboxScreen(session: widget.session),
            ),
          ),
        ),
        if (widget.session.role == 'admin')
          ListTile(
            leading: const Icon(Icons.shield_outlined),
            title: const Text('An toàn cộng đồng'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) => AdminModerationScreen(session: widget.session),
              ),
            ),
          ),
        if (widget.session.role == 'tenant')
          ListTile(
            leading: const Icon(Icons.chat_bubble_outline),
            title: const Text('Tư vấn tìm trọ'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) => TenantAssistantScreen(
                  session: widget.session,
                  onChanged: widget.onChanged,
                ),
              ),
            ),
          ),
        Form(
          key: form,
          child: Column(
            children: [
              TextFormField(
                controller: name,
                autocorrect: false,
                hintLocales: vietnameseInputLocales,
                decoration: const InputDecoration(labelText: 'Họ và tên'),
                maxLength: 80,
                validator: (v) =>
                    (v?.trim().length ?? 0) < 2 ? 'Nhập ít nhất 2 ký tự' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: phone,
                decoration: const InputDecoration(labelText: 'Điện thoại'),
                keyboardType: TextInputType.phone,
                validator: (v) =>
                    RegExp(r'^(0\d{9}|\+84\d{9})$').hasMatch(v?.trim() ?? '')
                    ? null
                    : 'Số điện thoại không hợp lệ',
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () {
                  if (form.currentState!.validate()) {
                    run(() async {
                      await widget.session.updateProfile({
                        'name': name.text.trim(),
                        'phone': phone.text.trim(),
                      });
                      if (context.mounted) message(context, 'Đã lưu hồ sơ.');
                    });
                  }
                },
                child: const Text('Lưu hồ sơ'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        ExpansionTile(
          title: const Text('Đổi mật khẩu'),
          children: [
            Form(
              key: passwordForm,
              child: Column(
                children: [
                  for (final entry in [
                    (oldPassword, 'Mật khẩu hiện tại'),
                    (newPassword, 'Mật khẩu mới'),
                    (repeated, 'Nhập lại mật khẩu mới'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: TextFormField(
                        controller: entry.$1,
                        obscureText: true,
                        decoration: InputDecoration(labelText: entry.$2),
                        validator: (v) => entry.$1 == repeated
                            ? (v == newPassword.text
                                  ? null
                                  : 'Mật khẩu chưa khớp')
                            : (v?.length ?? 0) < 10 || (v?.length ?? 0) > 128
                            ? 'Nhập từ 10 đến 128 ký tự'
                            : null,
                      ),
                    ),
                  FilledButton(
                    onPressed: () {
                      if (passwordForm.currentState!.validate()) {
                        run(() async {
                          await widget.session.api
                              .call('POST', '/auth/password', {
                                'currentPassword': oldPassword.text,
                                'newPassword': newPassword.text,
                              });
                          widget.session.expire();
                        });
                      }
                    },
                    child: const Text('Đổi mật khẩu và đăng nhập lại'),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (widget.session.role != 'admin') ...[
          const SizedBox(height: 24),
          const Text(
            'Báo cáo của tôi',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          if (widget.reports.isEmpty) const Text('Bạn chưa gửi báo cáo nào.'),
          for (final r in widget.reports)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(r['title'] as String),
              subtitle: Text(
                '${r['reason']}\n${stateName(r['status'] as String)}${r['resolution'] == '' ? '' : '\n${r['resolution']}'}',
              ),
            ),
        ],
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: () => run(widget.session.logout),
          icon: const Icon(Icons.logout),
          label: const Text('Đăng xuất'),
        ),
        const SizedBox(height: 24),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Đội ngũ phát triển',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 16),
                const DevelopmentCredits(),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
      ],
    ),
  );
}
