import 'package:flutter/material.dart';
import 'api.dart';
import 'models.dart';
import 'room_detail.dart';
import 'ui_helpers.dart';

class TenantAssistantScreen extends StatefulWidget {
  final Session session;
  final VoidCallback? onChanged;
  const TenantAssistantScreen({
    super.key,
    required this.session,
    this.onChanged,
  });
  @override
  State<TenantAssistantScreen> createState() => _TenantAssistantScreenState();
}

class _TenantAssistantScreenState extends State<TenantAssistantScreen> {
  final input = TextEditingController(), scroll = ScrollController();
  final List<Json> messages = [];
  Json? status;
  String? error;
  bool busy = false, allowAi = false, opening = false;
  @override
  void initState() {
    super.initState();
    loadStatus();
  }

  Future<void> loadStatus() async {
    try {
      final result = await widget.session.api.call(
        'GET',
        '/tenant/assistant/status',
      );
      if (mounted) {
        setState(() {
          status = Json.from(result as Map);
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  @override
  void dispose() {
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  void toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && scroll.hasClients) {
        scroll.animateTo(
          scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> send([String? suggestion]) async {
    final question = (suggestion ?? input.text).trim();
    if (busy || status == null || question.isEmpty) return;
    final history = messages
        .skip(messages.length > 6 ? messages.length - 6 : 0)
        .map((m) => {'role': m['role'], 'content': m['content']})
        .toList();
    setState(() {
      busy = true;
      error = null;
      messages.add({'role': 'user', 'content': question});
      input.clear();
    });
    toBottom();
    try {
      final result = Json.from(
        await widget.session.api.call('POST', '/tenant/assistant/messages', {
              'message': question,
              'history': history,
              'allowAi': allowAi,
              'aiProvider': status!['mode'] ?? 'gemini',
            })
            as Map,
      );
      if (!mounted) return;
      setState(() {
        messages.add({
          'role': 'assistant',
          'content': result['answer'],
          'rooms': result['rooms'],
          'mode': result['mode'],
          'notice': result['notice'],
        });
        // Conversation stays in memory; keep the view bounded on long sessions.
        if (messages.length > 40) messages.removeRange(0, messages.length - 40);
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString();
          messages.removeLast();
          input.text = question;
        });
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        toBottom();
      }
    }
  }

  Future<void> openRoom(String id) async {
    if (opening) return;
    setState(() => opening = true);
    try {
      final room = Room.fromJson(
        Json.from(await widget.session.api.call('GET', '/rooms/$id') as Map),
      );
      if (!mounted) return;
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => RoomDetail(
            session: widget.session,
            room: room,
            onChanged: widget.onChanged,
          ),
        ),
      );
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

  Widget bubble(Json m) {
    final mine = m['role'] == 'user';
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 620),
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: mine
              ? Theme.of(context).colorScheme.primaryContainer
              : Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              mine
                  ? 'Bạn'
                  : m['mode'] == 'groq'
                  ? 'Tư vấn · Groq AI'
                  : m['mode'] == 'gemini'
                  ? 'Tư vấn · Gemini AI'
                  : 'Tư vấn · Dữ liệu ứng dụng',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            SelectableText(m['content'] as String),
            if (!mine) ...[
              for (final r in (m['rooms'] as List? ?? []).cast<Map>())
                Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(12),
                    leading: const Icon(Icons.apartment_rounded),
                    title: Text(
                      '${r['buildingName'] == '' ? r['district'] : r['buildingName']} · ${r['title']}',
                    ),
                    subtitle: Text(
                      '${(r['price'] as num).toInt().toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.')} đ/tháng · ${r['area']} m²${r['demo'] == 1 || r['demo'] == true ? ' · DEMO' : ''}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: opening ? null : () => openRoom(r['id'] as String),
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                m['notice'] as String? ?? '',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (m['mode'] == 'local-fallback')
                const Text(
                  'AI chưa phản hồi; đã dùng dữ liệu và hướng dẫn có sẵn.',
                ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Tư vấn cho người thuê'),
      actions: [
        IconButton(
          tooltip: 'Xóa hội thoại',
          onPressed: busy
              ? null
              : () => setState(() {
                  messages.clear();
                  error = null;
                }),
          icon: const Icon(Icons.delete_outline),
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  controller: scroll,
                  padding: const EdgeInsets.all(16),
                  children: [
                    const Text(
                      'Tìm chỗ ở phù hợp, hỏi điều bạn cần',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 23,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Tìm phòng theo khu vực, giá, diện tích và tiện ích. Hướng dẫn hóa đơn, QR, lịch hẹn. Hội thoại chỉ giữ trong phiên này; trợ lý không thực hiện thanh toán.',
                    ),
                    if (status == null && error == null)
                      const LinearProgressIndicator(),
                    if (status != null) ...[
                      if (status!['ai_configured'] == true)
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            'Cho phép tư vấn bằng ${status!['provider_label'] ?? 'Gemini'} AI',
                          ),
                          subtitle: Text(status!['disclosure'] as String),
                          value: allowAi,
                          onChanged: busy
                              ? null
                              : (v) => setState(() => allowAi = v),
                        )
                      else
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            'Chưa cấu hình khóa AI. Hiện dùng tìm kiếm dữ liệu và câu trả lời có sẵn.',
                          ),
                        ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: (status!['suggestions'] as List)
                            .map(
                              (q) => ActionChip(
                                label: Text(q as String),
                                onPressed: busy ? null : () => send(q),
                              ),
                            )
                            .toList(),
                      ),
                    ],
                    const SizedBox(height: 20),
                    ...messages.map(bubble),
                    if (busy)
                      const Row(
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 12),
                          Text('Đang tìm thông tin…'),
                        ],
                      ),
                    if (error != null)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                error!,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                              if (status == null)
                                TextButton(
                                  onPressed: loadStatus,
                                  child: const Text('Thử lại'),
                                ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: input,
                        autocorrect: false,
                        hintLocales: vietnameseInputLocales,
                        maxLength: 1000,
                        minLines: 1,
                        maxLines: 4,
                        enabled: !busy,
                        decoration: const InputDecoration(
                          hintText: 'Ví dụ: phòng Hà Đông dưới 3 triệu…',
                          counterText: '',
                        ),
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => send(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      tooltip: 'Gửi câu hỏi',
                      onPressed: busy || status == null ? null : send,
                      icon: const Icon(Icons.send_rounded),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
