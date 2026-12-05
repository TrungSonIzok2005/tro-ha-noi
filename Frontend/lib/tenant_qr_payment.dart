import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'api.dart';
import 'design.dart';
import 'ui_helpers.dart' show vietnameseInputLocales;
import 'tenant_invoices.dart' show invoiceMoney, invoiceDate;

const transferStatuses = {
  'pending': 'Chờ chủ trọ xác nhận',
  'approved': 'Chủ trọ đã nhận tiền',
  'rejected': 'Chủ trọ đã từ chối',
  'cancelled': 'Đã hủy thông báo',
};

class TenantQrPayment extends StatefulWidget {
  final Session session;
  final String identity;
  const TenantQrPayment({
    super.key,
    required this.session,
    required this.identity,
  });
  @override
  State<TenantQrPayment> createState() => _TenantQrPaymentState();
}

class _TenantQrPaymentState extends State<TenantQrPayment> {
  Json? details;
  String? error;
  bool loading = false, busy = false;
  Timer? timer;
  String get path => '/tenant/invoices/${Uri.encodeComponent(widget.identity)}';
  List<Map> get transfers => (details?['transfers'] as List? ?? []).cast<Map>();
  bool get hasPending =>
      details?['has_pending'] == true ||
      transfers.any((t) => t['status'] == 'pending');
  @override
  void initState() {
    super.initState();
    reload();
    timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (hasPending &&
          !busy &&
          ModalRoute.of(context)?.isCurrent == true &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        reload();
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> reload() async {
    if (loading) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final value = Map<String, dynamic>.from(
        await widget.session.api.call('GET', '$path/transfer') as Map,
      );
      if (mounted) setState(() => details = value);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString();
          if (e is ApiException && [401, 403, 404].contains(e.status)) {
            details = null;
          }
        });
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void message(String value) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(value)));
    }
  }

  Future<void> copy(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    message('Đã sao chép.');
  }

  Widget copyLine(String label, String value) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label, style: const TextStyle(fontSize: 13)),
    subtitle: SelectableText(
      value,
      style: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w700,
        color: forest,
      ),
    ),
    trailing: IconButton(
      tooltip: 'Sao chép $label',
      icon: const Icon(Icons.copy_outlined, size: 20),
      onPressed: () => copy(value),
    ),
  );
  Future<void> shareQr(BuildContext source, Map profile) async {
    try {
      final box = source.findRenderObject() as RenderBox?;
      final bytes = base64Decode(
        (profile['qr_image'] as String).split(',').last,
      );
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: 'image/png')],
          fileNameOverrides: ['QR-chu-tro.png'],
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      message('Không chia sẻ được QR. Bạn có thể chụp màn hình mã để sử dụng.');
    }
  }

  Future<void> declareTransfer() async {
    final current = details!;
    final profile = current['profile'] as Map;
    final amount = TextEditingController(text: current['remaining'].toString());
    final reference = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final requestKey = base64UrlEncode(
      List.generate(24, (_) => Random.secure().nextInt(256)),
    ).replaceAll('=', '');
    var paidOn = DateUtils.dateOnly(DateTime.now());
    var agreed = false, submitting = false;
    String? formError;
    setState(() => busy = true);
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, update) => PopScope(
          canPop: !submitting,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              22,
              22,
              22,
              MediaQuery.viewInsetsOf(sheet).bottom + 24,
            ),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Thông báo đã chuyển khoản',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '${profile['bank_name']} · ${profile['account_number']}\n${profile['account_name']}',
                      ),
                      const SizedBox(height: 18),
                      TextFormField(
                        controller: amount,
                        enabled: !submitting,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Số tiền đã chuyển (VNĐ)',
                        ),
                        validator: (value) {
                          final n = int.tryParse(value ?? '');
                          return n == null ||
                                  n <= 0 ||
                                  n > (current['remaining'] as num)
                              ? 'Nhập số tiền từ 1 đến ${current['remaining']}.'
                              : null;
                        },
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Ngày chuyển tiền'),
                        subtitle: Text(
                          invoiceDate(
                            paidOn.toIso8601String().substring(0, 10),
                          ),
                        ),
                        trailing: const Icon(Icons.calendar_today_outlined),
                        onTap: submitting
                            ? null
                            : () async {
                                final picked = await showDatePicker(
                                  context: sheet,
                                  initialDate: paidOn,
                                  firstDate: DateTime(2000),
                                  lastDate: DateUtils.dateOnly(DateTime.now()),
                                );
                                if (picked != null && sheet.mounted) {
                                  update(() => paidOn = picked);
                                }
                              },
                      ),
                      TextFormField(
                        controller: reference,
                        autocorrect: false,
                        hintLocales: vietnameseInputLocales,
                        enabled: !submitting,
                        maxLength: 200,
                        decoration: const InputDecoration(
                          labelText: 'Mã giao dịch / ghi chú (nếu có)',
                        ),
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: agreed,
                        onChanged: submitting
                            ? null
                            : (value) => update(() => agreed = value ?? false),
                        title: const Text(
                          'Tôi đã chuyển tiền thành công từ ứng dụng ngân hàng.',
                          style: TextStyle(fontSize: 14),
                        ),
                      ),
                      if (formError != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Text(
                            formError!,
                            style: TextStyle(
                              color: Theme.of(sheet).colorScheme.error,
                            ),
                          ),
                        ),
                      const Text(
                        'Chủ trọ cần đối chiếu và xác nhận. Việc gửi thông báo chưa làm giảm công nợ.',
                        style: TextStyle(fontSize: 13),
                      ),
                      const SizedBox(height: 18),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextButton(
                            onPressed: submitting
                                ? null
                                : () => Navigator.pop(sheet, false),
                            child: const Text('Đóng'),
                          ),
                          FilledButton(
                            onPressed: submitting || !agreed
                                ? null
                                : () async {
                                    if (!formKey.currentState!.validate()) {
                                      return;
                                    }
                                    update(() {
                                      submitting = true;
                                      formError = null;
                                    });
                                    try {
                                      await widget.session.api.call(
                                        'POST',
                                        '$path/transfer-requests',
                                        {
                                          'amount': int.parse(amount.text),
                                          'paid_on': paidOn
                                              .toIso8601String()
                                              .substring(0, 10),
                                          'reference': reference.text.trim(),
                                          'request_key': requestKey,
                                          'profile_revision':
                                              profile['revision'],
                                        },
                                      );
                                      if (sheet.mounted) {
                                        Navigator.pop(sheet, true);
                                      }
                                    } catch (e) {
                                      if (sheet.mounted) {
                                        update(() {
                                          formError = e.toString();
                                          submitting = false;
                                        });
                                      }
                                    }
                                  },
                            child: Text(
                              submitting ? 'Đang gửi…' : 'Gửi chủ trọ xác nhận',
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
        ),
      ),
    );
    // Dispose after the sheet's closing animation releases its text fields.
    await Future<void>.delayed(const Duration(milliseconds: 350));
    amount.dispose();
    reference.dispose();
    if (!mounted) return;
    setState(() => busy = false);
    if (sent == true) {
      message('Đã gửi thông báo. Vui lòng chờ chủ trọ xác nhận.');
    }
    await reload();
  }

  Future<void> cancel(Map transfer) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hủy thông báo chuyển khoản?'),
        content: const Text(
          'Chỉ hủy thông báo đã gửi chủ trọ. Thao tác này không hủy giao dịch ngân hàng hoặc hoàn tiền.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Giữ thông báo'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hủy thông báo'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => busy = true);
    try {
      await widget.session.api.call(
        'POST',
        '/tenant/transfer-requests/${transfer['id']}/cancel',
      );
    } catch (e) {
      message(e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (mounted) await reload();
  }

  @override
  Widget build(BuildContext context) {
    final d = details;
    final p = (d?['profile'] as Map?) ?? {};
    final canPay =
        d != null &&
        (d['remaining'] as num) > 0 &&
        p['configured'] == true &&
        !hasPending;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Thanh toán QR'),
        actions: [
          IconButton(
            tooltip: 'Tải lại thanh toán',
            onPressed: loading || busy ? null : reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: d == null
          ? Center(
              child: loading
                  ? const CircularProgressIndicator()
                  : Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(error ?? 'Không tải được thanh toán.'),
                          TextButton(
                            onPressed: reload,
                            child: const Text('Thử lại'),
                          ),
                        ],
                      ),
                    ),
            )
          : RefreshIndicator(
              onRefresh: reload,
              child: ListView(
                padding: const EdgeInsets.all(20),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  if (loading) const LinearProgressIndicator(),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  Text(
                    d['title'] as String,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text('Hóa đơn tháng ${d['period']}'),
                  const SizedBox(height: 16),
                  Text(
                    'Còn cần thanh toán',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  Text(
                    invoiceMoney(d['remaining']),
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      color: forest,
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (hasPending)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(18),
                        child: Text(
                          'Đã gửi thông báo, đang chờ chủ trọ xác nhận. Không chuyển lại khoản này. Trạng thái sẽ tự cập nhật khi bạn mở màn hình.',
                        ),
                      ),
                    )
                  else if ((d['remaining'] as num) == 0)
                    const Card(
                      child: ListTile(
                        leading: Icon(Icons.check_circle, color: forest),
                        title: Text('Hóa đơn đã được thanh toán đủ.'),
                      ),
                    )
                  else if (!canPay)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(18),
                        child: Text(
                          'Chủ trọ chưa cấu hình hoặc đang tạm tắt QR nhận tiền. Vui lòng liên hệ chủ trọ.',
                        ),
                      ),
                    ),
                  if (canPay)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Center(
                              child: Image.memory(
                                base64Decode(
                                  (p['qr_image'] as String).split(',').last,
                                ),
                                width: 280,
                                fit: BoxFit.contain,
                                filterQuality: FilterQuality.none,
                                semanticLabel: 'Mã QR ngân hàng của chủ trọ',
                                errorBuilder: (_, _, _) => const Padding(
                                  padding: EdgeInsets.all(20),
                                  child: Text(
                                    'Không hiển thị được QR. Hãy tải lại.',
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              p['bank_name'] as String,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            copyLine(
                              'Số tài khoản',
                              p['account_number'] as String,
                            ),
                            copyLine(
                              'Chủ tài khoản',
                              p['account_name'] as String,
                            ),
                            copyLine(
                              'Số tiền (VNĐ)',
                              d['remaining'].toString(),
                            ),
                            copyLine(
                              'Nội dung chuyển khoản',
                              d['memo'] as String,
                            ),
                            if ((p['instructions'] as String? ?? '').isNotEmpty)
                              Text(p['instructions'] as String),
                            const SizedBox(height: 12),
                            const Text(
                              'Chụp màn hình QR hoặc chia sẻ ảnh. Mở ứng dụng ngân hàng → Quét QR từ ảnh. Kiểm tra người nhận, nhập đúng số tiền và nội dung ở trên rồi xác nhận chuyển khoản.',
                              style: TextStyle(fontSize: 13),
                            ),
                            const SizedBox(height: 14),
                            Builder(
                              builder: (source) => OutlinedButton.icon(
                                onPressed: () => shareQr(source, p),
                                icon: const Icon(Icons.share_outlined),
                                label: const Text('Chia sẻ QR'),
                              ),
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: busy || loading || error != null
                                    ? null
                                    : declareTransfer,
                                icon: const Icon(Icons.task_alt),
                                label: const Text('Tôi đã chuyển khoản'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                  Text(
                    'Thông báo chuyển khoản (${transfers.length})',
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (transfers.isEmpty)
                    const Text('Chưa gửi thông báo chuyển khoản.'),
                  for (final t in transfers)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              transferStatuses[t['status']] ??
                                  t['status'].toString(),
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: t['status'] == 'approved'
                                    ? forest
                                    : null,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '${invoiceMoney(t['amount'])} · ${invoiceDate(t['paid_on'])}',
                            ),
                            if ((t['reference'] as String? ?? '').isNotEmpty)
                              Text(t['reference'] as String),
                            if ((t['review_note'] as String? ?? '').isNotEmpty)
                              Text('Chủ trọ: ${t['review_note']}'),
                            if (t['status'] == 'pending')
                              TextButton(
                                onPressed: busy || loading
                                    ? null
                                    : () => cancel(t),
                                child: const Text('Hủy thông báo'),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
