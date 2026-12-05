import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'models.dart';
import 'room_widgets.dart';
import 'ui_helpers.dart';

class RoomDetail extends StatefulWidget {
  final Session session;
  final Room room;
  final VoidCallback? onChanged;
  const RoomDetail({
    super.key,
    required this.session,
    required this.room,
    this.onChanged,
  });
  @override
  State<RoomDetail> createState() => _RoomDetailState();
}

class _RoomDetailState extends State<RoomDetail> {
  late Room room = widget.room;
  List<Json> reviews = [];
  bool loading = true, busy = false;
  String? error;
  Session get s => widget.session;
  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    try {
      final result = await Future.wait<dynamic>([
        s.api.call('GET', '/rooms/${room.id}'),
        s.api.list('/reviews?room=${room.id}'),
      ]);
      if (mounted) {
        setState(() {
          room = Room.fromJson(Map<String, dynamic>.from(result[0] as Map));
          reviews = result[1] as List<Json>;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> act(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
      widget.onChanged?.call();
      await reload();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> open(Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    if (mounted) {
      message(context, 'Không mở được ứng dụng tương ứng trên thiết bị.');
    }
  }

  Future<void> writeReview([Json? old]) async {
    final result = await showDialog<Json>(
      context: context,
      builder: (_) => ReviewDialog(review: old),
    );
    if (result != null) {
      await act(() async {
        await s.api.call('PUT', '/rooms/${room.id}/review', result);
      });
    }
  }

  Future<void> book() async {
    final result = await showModalBottomSheet<Json>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => BookingForm(phone: s.user?['phone'] as String? ?? ''),
    );
    if (result != null) {
      await act(() async {
        await s.api.call('POST', '/bookings', {'roomId': room.id, ...result});
        if (mounted) {
          message(context, 'Đã gửi lịch hẹn. Theo dõi kết quả ở mục Lịch hẹn.');
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ownReviews = reviews.where((r) => r['user_id'] == s.userId);
    final mine = ownReviews.isEmpty ? null : ownReviews.first;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chi tiết phòng'),
        actions: [
          IconButton(
            onPressed: busy ? null : reload,
            icon: const Icon(Icons.refresh),
            tooltip: 'Tải lại',
          ),
        ],
      ),
      body: SafeArea(
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(error!, textAlign: TextAlign.center),
                      FilledButton(
                        onPressed: reload,
                        child: const Text('Thử lại'),
                      ),
                    ],
                  ),
                ),
              )
            : AbsorbPointer(
                absorbing: busy,
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (busy) const LinearProgressIndicator(),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: RoomArt(room: room),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      room.title,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '${(room.price / 1000000).toStringAsFixed(2)} triệu / tháng',
                      style: const TextStyle(
                        fontSize: 23,
                        color: green,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SelectableText(room.address),
                    if (room.buildingName.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          '${room.buildingName} · Phòng ${room.roomNumber} · Tầng ${room.floor}',
                        ),
                      ),
                    const SizedBox(height: 10),
                    Text(
                      '${room.area} m² • ${room.available ? 'Còn phòng' : 'Đã cho thuê'}',
                    ),
                    if (s.role != 'tenant')
                      Text(
                        '${stateName(room.status)}${room.reason.isEmpty ? '' : ' • ${room.reason}'}',
                      ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      children: room.features
                          .map((f) => Chip(label: Text(f)))
                          .toList(),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Về không gian này',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(room.description, style: const TextStyle(height: 1.6)),
                    const SizedBox(height: 18),
                    const Text(
                      'Giá trên là tiền thuê phòng. Hãy trao đổi riêng về điện, nước, dịch vụ và tiền cọc.',
                      style: TextStyle(color: Colors.black54),
                    ),
                    const SizedBox(height: 20),
                    OutlinedButton.icon(
                      onPressed: () => open(
                        Uri.https('www.google.com', '/maps/search/', {
                          'api': '1',
                          'query': room.address,
                        }),
                      ),
                      icon: const Icon(Icons.map_outlined),
                      label: const Text('Xem khu vực trên bản đồ'),
                    ),
                    if (room.phone.isNotEmpty) ...[
                      SelectableText('Liên hệ: ${room.phone}'),
                      OutlinedButton.icon(
                        onPressed: () =>
                            open(Uri(scheme: 'tel', path: room.phone)),
                        icon: const Icon(Icons.phone_outlined),
                        label: const Text('Gọi chủ trọ'),
                      ),
                    ],
                    if (s.role == 'tenant' && room.available && !room.sample)
                      FilledButton.icon(
                        onPressed: book,
                        icon: const Icon(Icons.calendar_month),
                        label: const Text('Đặt lịch xem phòng'),
                      ),
                    if (s.role != 'admin' && room.ownerId != s.userId)
                      TextButton.icon(
                        onPressed: () async {
                          final reason = await askText(
                            context,
                            'Báo cáo tin vi phạm',
                            minimum: 10,
                          );
                          if (reason != null) {
                            await act(() async {
                              await s.api.call('POST', '/reports', {
                                'roomId': room.id,
                                'reason': reason,
                              });
                              if (context.mounted) {
                                message(
                                  context,
                                  'Đã gửi báo cáo tới quản trị viên.',
                                );
                              }
                            });
                          }
                        },
                        icon: const Icon(Icons.flag_outlined),
                        label: const Text('Báo cáo tin'),
                      ),
                    const Divider(height: 32),
                    Text(
                      'Đánh giá phòng • ${room.reviewCount == 0 ? 'Chưa có' : '${room.rating.toStringAsFixed(1)}/5 (${room.reviewCount})'}',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Nhận xét từ người dùng; chưa xác minh việc thuê phòng.',
                      style: TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                    if (s.role == 'tenant' && !room.sample)
                      TextButton.icon(
                        onPressed: () => writeReview(mine),
                        icon: const Icon(Icons.rate_review_outlined),
                        label: Text(
                          mine == null
                              ? 'Viết đánh giá'
                              : 'Sửa đánh giá của tôi',
                        ),
                      ),
                    if (reviews.isEmpty)
                      empty('Chưa có đánh giá cho phòng này.'),
                    for (final r in reviews)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${r['name']} • ${r['stars']} ★',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                localDate(r['created'] as String),
                                style: const TextStyle(
                                  color: Colors.black54,
                                  fontSize: 12,
                                ),
                              ),
                              if (r['hidden'] == 1)
                                const Text(
                                  'Đánh giá đã bị quản trị viên ẩn',
                                  style: TextStyle(color: Colors.red),
                                ),
                              const SizedBox(height: 8),
                              Text(r['comment'] as String),
                              if ((r['reply'] as String).isNotEmpty)
                                Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.only(top: 10),
                                  padding: const EdgeInsets.all(10),
                                  color: const Color(0xFFE9EEE5),
                                  child: Text(
                                    'Chủ trọ phản hồi:\n${r['reply']}',
                                  ),
                                ),
                              if (r['user_id'] == s.userId)
                                TextButton(
                                  onPressed: () async {
                                    if (await confirm(
                                      context,
                                      'Xóa đánh giá?',
                                      'Đánh giá của bạn sẽ được xóa.',
                                    )) {
                                      await act(() async {
                                        await s.api.call(
                                          'DELETE',
                                          '/reviews/${r['id']}',
                                        );
                                      });
                                    }
                                  },
                                  child: const Text('Xóa đánh giá'),
                                ),
                              if (s.role == 'landlord' &&
                                  room.ownerId == s.userId)
                                TextButton(
                                  onPressed: () async {
                                    final reply = await askText(
                                      context,
                                      'Trả lời đánh giá',
                                      initial: r['reply'] as String,
                                      minimum: 1,
                                    );
                                    if (reply != null) {
                                      await act(() async {
                                        await s.api.call(
                                          'PUT',
                                          '/reviews/${r['id']}/reply',
                                          {'reply': reply},
                                        );
                                      });
                                    }
                                  },
                                  child: Text(
                                    r['reply'] == ''
                                        ? 'Trả lời'
                                        : 'Sửa phản hồi',
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
      ),
    );
  }
}

class ReviewDialog extends StatefulWidget {
  final Json? review;
  const ReviewDialog({super.key, this.review});
  @override
  State<ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<ReviewDialog> {
  late int stars = widget.review?['stars'] as int? ?? 5;
  late final comment = TextEditingController(
    text: widget.review?['comment'] as String?,
  );
  final form = GlobalKey<FormState>();
  @override
  void dispose() {
    comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Đánh giá phòng'),
    content: SingleChildScrollView(
      child: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              children: List.generate(
                5,
                (i) => IconButton(
                  tooltip: '${i + 1} sao',
                  onPressed: () => setState(() => stars = i + 1),
                  icon: Icon(
                    i < stars ? Icons.star : Icons.star_border,
                    color: Colors.amber,
                  ),
                ),
              ),
            ),
            Text('$stars / 5 sao'),
            const SizedBox(height: 12),
            TextFormField(
              controller: comment,
              autocorrect: false,
              hintLocales: vietnameseInputLocales,
              maxLength: 1500,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Chia sẻ trải nghiệm',
              ),
              validator: (v) =>
                  (v?.trim().length ?? 0) < 10 ? 'Nhập ít nhất 10 ký tự' : null,
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: () {
          if (form.currentState!.validate()) {
            Navigator.pop(context, {
              'stars': stars,
              'comment': comment.text.trim(),
            });
          }
        },
        child: const Text('Gửi đánh giá'),
      ),
    ],
  );
}

class BookingForm extends StatefulWidget {
  final String phone;
  const BookingForm({super.key, required this.phone});
  @override
  State<BookingForm> createState() => _BookingFormState();
}

class _BookingFormState extends State<BookingForm> {
  late final phone = TextEditingController(text: widget.phone);
  final note = TextEditingController(), form = GlobalKey<FormState>();
  DateTime? scheduled;
  @override
  void dispose() {
    phone.dispose();
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        8,
        24,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Hẹn xem phòng',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Số điện thoại liên hệ',
              ),
              validator: (v) =>
                  RegExp(r'^(0\d{9}|\+84\d{9})$').hasMatch(v?.trim() ?? '')
                  ? null
                  : 'Số điện thoại không hợp lệ',
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                final now = DateTime.now();
                final date = await showDatePicker(
                  context: context,
                  initialDate: now.add(const Duration(days: 1)),
                  firstDate: now,
                  lastDate: now.add(const Duration(days: 179)),
                );
                if (date == null || !context.mounted) return;
                final time = await showTimePicker(
                  context: context,
                  initialTime: const TimeOfDay(hour: 9, minute: 0),
                );
                if (time != null && mounted) {
                  setState(
                    () => scheduled = DateTime(
                      date.year,
                      date.month,
                      date.day,
                      time.hour,
                      time.minute,
                    ),
                  );
                }
              },
              icon: const Icon(Icons.calendar_month),
              label: Text(
                scheduled == null
                    ? 'Chọn ngày và giờ'
                    : localDate(scheduled!.toIso8601String()),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: note,
              autocorrect: false,
              hintLocales: vietnameseInputLocales,
              maxLength: 1000,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Lời nhắn (không bắt buộc)',
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () {
                if (!form.currentState!.validate()) return;
                if (scheduled == null || !scheduled!.isAfter(DateTime.now())) {
                  message(context, 'Vui lòng chọn ngày giờ trong tương lai.');
                  return;
                }
                Navigator.pop(context, {
                  'phone': phone.text.trim(),
                  'message': note.text.trim(),
                  'scheduled': scheduled!.toUtc().toIso8601String(),
                });
              },
              child: const Text('Gửi lịch hẹn'),
            ),
          ],
        ),
      ),
    ),
  );
}
