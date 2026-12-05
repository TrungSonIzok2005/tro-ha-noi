import 'package:flutter/material.dart';
import 'api.dart';
import 'ui_helpers.dart';

const communityPolicy =
    'Chỉ tính vi phạm đã được quản trị viên xác nhận. Một nội dung gốc chỉ tính một lần, kể cả sửa hoặc quét lại. Lần 1: cảnh báo; lần 3: hạn chế đăng 24 giờ; lần 5: 7 ngày; lần 7: 30 ngày. Sau đó mỗi 3 lần thêm: 30 ngày. Vẫn xem phòng, hóa đơn và thanh toán. Có thể đề nghị xem lại.';
const sourceNames = {
  'room': 'Tin phòng',
  'building': 'Tên tòa nhà',
  'review': 'Đánh giá',
  'reply': 'Phản hồi chủ trọ',
};
const moderationStates = {
  'flagged': 'Chờ xác nhận',
  'confirmed': 'Đã xác nhận',
  'dismissed': 'Đã bác bỏ',
  'revoked': 'Đã thu hồi',
};
String communityTime(dynamic value) => value is num && value > 0
    ? localDate(
        DateTime.fromMillisecondsSinceEpoch(
          (value * 1000).round(),
        ).toIso8601String(),
      )
    : 'Không có';

class CommunityInboxScreen extends StatefulWidget {
  final Session session;
  const CommunityInboxScreen({super.key, required this.session});
  @override
  State<CommunityInboxScreen> createState() => _CommunityInboxScreenState();
}

class _CommunityInboxScreenState extends State<CommunityInboxScreen> {
  Json? inbox, account;
  bool loading = true, busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final result = await Future.wait([
        widget.session.api.call('GET', '/notifications'),
        widget.session.api.call('GET', '/community/me'),
      ]);
      if (mounted) {
        setState(() {
          inbox = Json.from(result[0] as Map);
          account = Json.from(result[1] as Map);
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
      await load();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> appeal(Map c) async {
    final note = await askText(
      context,
      'Giải trình để quản trị viên xem lại',
      minimum: 10,
      maximum: 1000,
    );
    if (note == null) return;
    await run(() async {
      await widget.session.api.call(
        'POST',
        '/community/items/${c['id']}/appeal',
        {'message': note},
      );
      if (mounted) message(context, 'Đã gửi đề nghị xem lại.');
    });
  }

  Future<void> openModeration([String? itemId]) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => AdminModerationScreen(
          session: widget.session,
          initialItemId: itemId,
        ),
      ),
    );
    if (mounted) await load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Thông báo & cộng đồng'),
      actions: [
        IconButton(
          tooltip: 'Làm mới',
          onPressed: loading || busy ? null : load,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: AbsorbPointer(
            absorbing: busy,
            child: RefreshIndicator(
              onRefresh: load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (loading || busy) const LinearProgressIndicator(),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  if (widget.session.role == 'admin')
                    FilledButton.icon(
                      onPressed: () => openModeration(),
                      icon: const Icon(Icons.shield_outlined),
                      label: const Text('An toàn cộng đồng · Xử lý vi phạm'),
                    ),
                  if (account?['restricted'] == true)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'Đang hạn chế đăng nội dung đến ${communityTime(account!['restricted_until'])}. ${account!['reason']}',
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    '${inbox?['unread_count'] ?? 0} thông báo chưa đọc',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  if (inbox != null && (inbox!['items'] as List).isEmpty)
                    empty('Chưa có thông báo.'),
                  for (final n in (inbox?['items'] as List? ?? []).cast<Map>())
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                if (n['read_at'] == 0)
                                  const Padding(
                                    padding: EdgeInsets.only(right: 8),
                                    child: Icon(
                                      Icons.circle,
                                      size: 10,
                                      color: Colors.teal,
                                    ),
                                  ),
                                Expanded(
                                  child: Text(
                                    n['title'] as String,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(n['body'] as String),
                            Text(
                              communityTime(n['created']),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            Wrap(
                              spacing: 8,
                              children: [
                                if (n['read_at'] == 0)
                                  TextButton(
                                    onPressed: () => run(() async {
                                      await widget.session.api.call(
                                        'PUT',
                                        '/notifications/${n['id']}/read',
                                      );
                                    }),
                                    child: const Text('Đánh dấu đã đọc'),
                                  ),
                                if (widget.session.role == 'admin' &&
                                    n['item_id'] != '')
                                  TextButton(
                                    onPressed: () =>
                                        openModeration(n['item_id'] as String),
                                    child: const Text('Xem bằng chứng'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),
                  Text(
                    'Vi phạm đã xác nhận: ${account?['confirmed_count'] ?? 0}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  for (final c
                      in (account?['violations'] as List? ?? []).cast<Map>())
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              sourceNames[c['source_type']] ?? '',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SelectableText(c['content'] as String),
                            const SizedBox(height: 8),
                            Text('Lý do: ${c['review_note']}'),
                            if (c['appeal_state'] == 'none' &&
                                widget.session.role != 'admin')
                              TextButton(
                                onPressed: () => appeal(c),
                                child: const Text('Đề nghị xem lại'),
                              )
                            else
                              Text(
                                c['appeal_state'] == 'open'
                                    ? 'Đang chờ xem lại.'
                                    : 'Đã xử lý đề nghị xem lại.',
                              ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),
                  const Text(
                    'Tiêu chuẩn cộng đồng',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(communityPolicy),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class AdminModerationScreen extends StatefulWidget {
  final Session session;
  final String? initialItemId;
  const AdminModerationScreen({
    super.key,
    required this.session,
    this.initialItemId,
  });
  @override
  State<AdminModerationScreen> createState() => _AdminModerationScreenState();
}

class _AdminModerationScreenState extends State<AdminModerationScreen> {
  Json? data;
  String filter = 'flagged';
  String? error;
  bool loading = true, busy = false, openedInitial = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final result = Json.from(
        await widget.session.api.call('GET', '/admin/moderation') as Map,
      );
      if (!mounted) return;
      setState(() {
        data = result;
        error = null;
      });
      if (!openedInitial && widget.initialItemId != null) {
        openedInitial = true;
        final matches = (data!['items'] as List).cast<Map>().where(
          (c) => c['id'] == widget.initialItemId,
        );
        if (matches.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) detail(matches.first);
          });
        }
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> perform(String path, [Json? body]) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await widget.session.api.call('POST', path, body);
      await load();
      if (mounted) message(context, 'Đã cập nhật.');
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> decide(Map c, String action) async {
    final note = await askText(
      context,
      action == 'confirm'
          ? 'Lý do xác nhận vi phạm'
          : action == 'revoke'
          ? 'Lý do thu hồi xác nhận'
          : action == 'uphold'
          ? 'Kết quả xem lại giải trình'
          : 'Lý do bác bỏ gợi ý',
      maximum: 1000,
    );
    if (note == null || !mounted) return;
    if (!await confirm(
      context,
      'Lưu quyết định?',
      'Bạn đã đọc bằng chứng và ngữ cảnh. Xác nhận vi phạm có thể áp dụng hạn chế đăng khi đủ ngưỡng; thu hồi có thể gỡ hạn chế tự động.',
    )) {
      return;
    }
    await perform('/admin/moderation/${c['id']}/decision', {
      'action': action,
      'note': note,
    });
  }

  Future<void> detail(Map c) async {
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          '${sourceNames[c['source_type']]} · ${moderationStates[c['state']]}',
        ),
        content: SizedBox(
          width: 600,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${c['name']} · ${c['email']}'),
                const SizedBox(height: 12),
                const Text(
                  'Bằng chứng tại thời điểm quét',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                SelectableText(c['content'] as String),
                const Divider(),
                Text(
                  '${(data?['categories'] as Map?)?[c['category']] ?? c['category']}',
                ),
                Text(c['reason'] as String),
                const SizedBox(height: 8),
                Text(
                  ['groq', 'gemini'].contains(c['engine'])
                      ? 'Gợi ý từ ${c['engine'] == 'groq' ? 'Groq' : 'Gemini'}; cần người kiểm duyệt xác nhận.'
                      : 'Phát hiện theo quy tắc; chưa phải kết luận vi phạm.',
                ),
                Text(
                  '${c['confirmed_count']} nội dung vi phạm đã xác nhận. Hạn chế đến: ${communityTime(c['restricted_until'])}',
                ),
                if (c['review_note'] != '')
                  Text('Ghi chú xử lý: ${c['review_note']}'),
                if (c['appeal_text'] != '')
                  Text(
                    'Đề nghị xem lại (${c['appeal_state']}): ${c['appeal_text']}',
                  ),
                const SizedBox(height: 12),
                const Text(
                  'Có thể ẩn tin hoặc đánh giá tại mục kiểm duyệt tương ứng. Quyết định ở đây dùng để tính vi phạm tài khoản.',
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Đóng'),
          ),
          if ((c['restricted_until'] as num) * 1000 >
              DateTime.now().millisecondsSinceEpoch)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'release'),
              child: const Text('Gỡ hạn chế'),
            ),
          if (c['state'] == 'flagged') ...[
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'dismiss'),
              child: const Text('Bác bỏ'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'confirm'),
              child: const Text('Xác nhận vi phạm'),
            ),
          ],
          if (c['state'] == 'confirmed') ...[
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'revoke'),
              child: const Text('Thu hồi xác nhận'),
            ),
            if (c['appeal_state'] == 'open')
              FilledButton(
                onPressed: () => Navigator.pop(ctx, 'uphold'),
                child: const Text('Giữ nguyên sau xem lại'),
              ),
          ],
        ],
      ),
    );
    if (action == null || !mounted) return;
    if (action == 'release') {
      final note = await askText(
        context,
        'Lý do gỡ hạn chế đăng nội dung',
        maximum: 1000,
      );
      if (note != null) {
        await perform('/admin/moderation/accounts/${c['subject_id']}/release', {
          'note': note,
        });
      }
    } else {
      await decide(c, action);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = (data?['items'] as List? ?? [])
        .cast<Map>()
        .where(
          (c) =>
              filter == 'all' ||
              (filter == 'appeal'
                  ? c['appeal_state'] == 'open'
                  : c['state'] == filter),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('An toàn cộng đồng'),
        actions: [
          IconButton(
            tooltip: 'Làm mới',
            onPressed: loading || busy ? null : load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: AbsorbPointer(
              absorbing: busy,
              child: RefreshIndicator(
                onRefresh: load,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (loading || busy) const LinearProgressIndicator(),
                    if (error != null)
                      Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    Text(
                      ['groq', 'gemini'].contains(data?['engine'])
                          ? 'Quét bằng ${data?['engine'] == 'groq' ? 'Groq' : 'Gemini'} · quản trị viên xác nhận'
                          : 'Đang phát hiện theo quy tắc · chưa bật mô hình AI',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    const Text(communityPolicy),
                    Text(
                      'Chờ quét: ${(data?['counts'] as Map?)?['queued'] ?? 0} · Đang quét: ${(data?['counts'] as Map?)?['processing'] ?? 0}',
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: busy
                          ? null
                          : () => perform('/admin/moderation/scan'),
                      icon: const Icon(Icons.manage_search),
                      label: const Text('Quét dữ liệu hiện có'),
                    ),
                    const Text(
                      'Quét chạy nền; bấm làm mới để lấy kết quả. Hiển thị tối đa 300 trường hợp gần nhất.',
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: filter,
                      decoration: const InputDecoration(
                        labelText: 'Lọc kiểm duyệt',
                      ),
                      items:
                          {
                                ...moderationStates,
                                'appeal': 'Đề nghị xem lại',
                                'all': 'Tất cả kết quả',
                              }.entries
                              .map(
                                (e) => DropdownMenuItem(
                                  value: e.key,
                                  child: Text(e.value),
                                ),
                              )
                              .toList(),
                      onChanged: (v) => setState(() => filter = v!),
                    ),
                    const SizedBox(height: 16),
                    if (!loading && items.isEmpty)
                      empty(
                        'Chưa có nội dung theo bộ lọc. Gắn cờ chưa làm tăng số vi phạm.',
                      ),
                    for (final c in items)
                      Card(
                        child: ListTile(
                          isThreeLine: true,
                          leading: Icon(
                            c['appeal_state'] == 'open'
                                ? Icons.help_outline
                                : Icons.flag_outlined,
                          ),
                          title: Text(
                            '${c['name']} · ${sourceNames[c['source_type']]}',
                          ),
                          subtitle: Text(
                            '${moderationStates[c['state']]} · ${c['confirmed_count']} vi phạm đã xác nhận\n${c['content']}',
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => detail(c),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
