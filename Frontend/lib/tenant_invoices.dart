import 'package:flutter/material.dart';
import 'api.dart';
import 'design.dart';
import 'tenant_qr_payment.dart';

String invoiceMoney(Object? value) =>
    '${(value as num? ?? 0).toInt().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.')} ₫';
String invoiceDate(Object? value) =>
    value == null ? '—' : value.toString().split('-').reversed.join('/');
const invoiceStatuses = {
  'unpaid': 'Chưa thu',
  'partial': 'Thu một phần',
  'overdue': 'Quá hạn',
  'paid': 'Đã thu đủ',
};

class InvoiceStatus extends StatelessWidget {
  final String status;
  const InvoiceStatus(this.status, {super.key});
  @override
  Widget build(BuildContext context) {
    final color = status == 'paid'
        ? forest
        : status == 'overdue'
        ? const Color(0xFFAE4646)
        : status == 'partial'
        ? const Color(0xFF4773A1)
        : const Color(0xFF9A722A);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: .09),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Text(
          invoiceStatuses[status] ?? status,
          style: TextStyle(color: color, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

class TenantInvoicesScreen extends StatefulWidget {
  final Session session;
  final bool active;
  const TenantInvoicesScreen({
    super.key,
    required this.session,
    this.active = true,
  });
  @override
  State<TenantInvoicesScreen> createState() => TenantInvoicesScreenState();
}

class TenantInvoicesScreenState extends State<TenantInvoicesScreen> {
  List<Json> invoices = [];
  String filter = '', period = '';
  String? error;
  bool loading = false, loaded = false;
  DateTime? refreshedAt;
  Future<void>? pending;

  @override
  void initState() {
    super.initState();
    if (widget.active) reload();
  }

  @override
  void didUpdateWidget(covariant TenantInvoicesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active &&
        !oldWidget.active &&
        (refreshedAt == null ||
            DateTime.now().difference(refreshedAt!) >
                const Duration(seconds: 30))) {
      reload();
    }
  }

  Future<void> reload() =>
      pending ??= fetch().whenComplete(() => pending = null);

  Future<void> fetch() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await widget.session.api.list('/tenant/invoices');
      if (!mounted) return;
      setState(() {
        invoices = result;
        loaded = true;
        refreshedAt = DateTime.now();
        if (period.isNotEmpty && !invoices.any((i) => i['period'] == period)) {
          period = '';
        }
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> openInvoice(Json invoice) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => TenantInvoiceDetail(
          session: widget.session,
          identity: invoice['id'] as String,
          onLoaded: (updated) {
            if (!mounted) return;
            setState(() {
              invoices = invoices
                  .map((i) => i['id'] == updated['id'] ? updated : i)
                  .toList();
            });
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!loaded && loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final visible = invoices
        .where(
          (i) =>
              (filter.isEmpty || i['status'] == filter) &&
              (period.isEmpty || i['period'] == period),
        )
        .toList();
    final periods = invoices.map((i) => i['period'] as String).toSet().toList()
      ..sort((a, b) => b.compareTo(a));
    final outstanding = invoices.fold<num>(
      0,
      (sum, i) => sum + (i['remaining'] as num),
    );
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView.builder(
        key: const PageStorageKey('tenant-invoices'),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: 1 + (visible.isEmpty ? 1 : visible.length),
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const WorkspaceIntro(
                  title: 'Hóa đơn của bạn',
                  subtitle:
                      'Đối chiếu tiền phòng, điện nước và các khoản đã được chủ trọ ghi nhận.',
                  icon: Icons.receipt_long_outlined,
                ),
                if (loading) const LinearProgressIndicator(),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: reload,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Thử lại'),
                        ),
                        if (loaded)
                          const Text('Đang hiển thị dữ liệu lần tải trước.'),
                      ],
                    ),
                  ),
                if (invoices.isNotEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Tổng còn phải thanh toán'),
                          const SizedBox(height: 8),
                          Text(
                            invoiceMoney(outstanding),
                            style: const TextStyle(
                              fontSize: 26,
                              color: forest,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${invoices.where((i) => i['remaining'] > 0).length} hóa đơn chưa thu đủ · ${invoices.length} hóa đơn',
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: filter,
                        decoration: const InputDecoration(
                          labelText: 'Trạng thái',
                          isDense: true,
                        ),
                        isExpanded: true,
                        items: [
                          const DropdownMenuItem(
                            value: '',
                            child: Text('Tất cả'),
                          ),
                          ...invoiceStatuses.entries.map(
                            (e) => DropdownMenuItem(
                              value: e.key,
                              child: Text(e.value),
                            ),
                          ),
                        ],
                        onChanged: (value) =>
                            setState(() => filter = value ?? ''),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: ValueKey('period:$period:${periods.join(',')}'),
                        initialValue: period,
                        decoration: const InputDecoration(
                          labelText: 'Kỳ thu',
                          isDense: true,
                        ),
                        isExpanded: true,
                        items: [
                          const DropdownMenuItem(
                            value: '',
                            child: Text('Tất cả tháng'),
                          ),
                          ...periods.map(
                            (p) => DropdownMenuItem(value: p, child: Text(p)),
                          ),
                        ],
                        onChanged: (value) =>
                            setState(() => period = value ?? ''),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
              ],
            );
          }
          if (visible.isEmpty) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Column(
                children: [
                  const Icon(
                    Icons.receipt_long_outlined,
                    size: 54,
                    color: forest,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    invoices.isEmpty
                        ? 'Chưa có hóa đơn được liên kết.'
                        : 'Không có hóa đơn phù hợp.',
                  ),
                  const SizedBox(height: 10),
                  if (invoices.isEmpty)
                    const Text(
                      'Nhờ chủ trọ liên kết email tài khoản của bạn với lượt thuê trên web.',
                      textAlign: TextAlign.center,
                    ),
                ],
              ),
            );
          }
          final invoice = visible[index - 1];
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => openInvoice(invoice),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Tháng ${invoice['period']}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 17,
                              ),
                            ),
                          ),
                          InvoiceStatus(invoice['status'] as String),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        invoice['title'] as String,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Hạn thanh toán: ${invoiceDate(invoice['due_date'])}',
                      ),
                      const Divider(height: 26),
                      invoiceLine('Tổng hóa đơn', invoice['total']),
                      invoiceLine('Đã thu', invoice['paid']),
                      invoiceLine(
                        'Còn phải thu',
                        invoice['remaining'],
                        strong: true,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Xem chi tiết & lịch sử thu tiền',
                        style: TextStyle(
                          color: forest,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

Widget invoiceLine(String label, Object? amount, {bool strong = false}) =>
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 12),
          Text(
            invoiceMoney(amount),
            style: TextStyle(
              fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
              color: strong ? forest : null,
            ),
          ),
        ],
      ),
    );

class TenantInvoiceDetail extends StatefulWidget {
  final Session session;
  final String identity;
  final ValueChanged<Json>? onLoaded;
  const TenantInvoiceDetail({
    super.key,
    required this.session,
    required this.identity,
    this.onLoaded,
  });
  @override
  State<TenantInvoiceDetail> createState() => _TenantInvoiceDetailState();
}

class _TenantInvoiceDetailState extends State<TenantInvoiceDetail> {
  Json? invoice;
  String? error;
  bool loading = true;
  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    if (loading && invoice != null) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = Map<String, dynamic>.from(
        await widget.session.api.call(
              'GET',
              '/tenant/invoices/${Uri.encodeComponent(widget.identity)}',
            )
            as Map,
      );
      if (!mounted) return;
      setState(() => invoice = result);
      widget.onLoaded?.call(result);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString();
          if (e is ApiException && (e.status == 404 || e.status == 401)) {
            invoice = null;
          }
        });
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i = invoice;
    final payments = (i?['payments'] as List? ?? []).cast<Map>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chi tiết hóa đơn'),
        actions: [
          IconButton(
            onPressed: loading ? null : reload,
            tooltip: 'Tải lại hóa đơn',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: i == null
          ? Center(
              child: loading
                  ? const CircularProgressIndicator()
                  : Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            error ?? 'Không tìm thấy hóa đơn.',
                            textAlign: TextAlign.center,
                          ),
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
              child: ListView.builder(
                padding: const EdgeInsets.all(20),
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: payments.length + 2,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (loading) const LinearProgressIndicator(),
                        if (error != null)
                          Text(
                            error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        Text(
                          'Hóa đơn tháng ${i['period']}',
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 12),
                        InvoiceStatus(i['status'] as String),
                        const SizedBox(height: 18),
                        Text(
                          i['title'] as String,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text('Hạn: ${invoiceDate(i['due_date'])}'),
                        const SizedBox(height: 16),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              children: [
                                invoiceLine('Tiền phòng', i['rent']),
                                invoiceLine(
                                  'Điện: ${i['electricity_units']} kWh × ${invoiceMoney(i['electricity_rate'])}',
                                  (i['electricity_units'] as num) *
                                      (i['electricity_rate'] as num),
                                ),
                                invoiceLine(
                                  'Nước: ${i['water_units']} m³ × ${invoiceMoney(i['water_rate'])}',
                                  (i['water_units'] as num) *
                                      (i['water_rate'] as num),
                                ),
                                invoiceLine('Phí khác', i['service_fee']),
                                invoiceLine(
                                  'Giảm trừ',
                                  -(i['discount'] as num),
                                ),
                                const Divider(),
                                invoiceLine(
                                  'Tổng hóa đơn',
                                  i['total'],
                                  strong: true,
                                ),
                                invoiceLine('Đã thu', i['paid']),
                                invoiceLine(
                                  'Còn phải thu',
                                  i['remaining'],
                                  strong: true,
                                ),
                              ],
                            ),
                          ),
                        ),
                        if ((i['notes'] as String? ?? '').isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(i['notes'] as String),
                          ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            icon: const Icon(Icons.qr_code_2),
                            label: Text(
                              (i['remaining'] as num) > 0
                                  ? 'Thanh toán bằng QR'
                                  : 'Lịch sử thanh toán QR',
                            ),
                            onPressed: loading
                                ? null
                                : () async {
                                    await Navigator.push<void>(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => TenantQrPayment(
                                          session: widget.session,
                                          identity: widget.identity,
                                        ),
                                      ),
                                    );
                                    if (mounted) await reload();
                                  },
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'Lịch sử thu tiền (${payments.length})',
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                    );
                  }
                  if (index == payments.length + 1) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 22),
                      child: Text(
                        payments.isEmpty
                            ? 'Chưa có phiếu thu. Chủ trọ sẽ cập nhật sau khi nhận tiền thực tế.'
                            : 'Dữ liệu do chủ trọ ghi nhận. Nếu có chênh lệch, hãy liên hệ chủ trọ để đối chiếu.',
                        style: const TextStyle(color: Color(0xFF71817A)),
                      ),
                    );
                  }
                  final p = payments[index - 1];
                  return Card(
                    child: ListTile(
                      leading: const Icon(
                        Icons.check_circle_outline,
                        color: forest,
                      ),
                      title: Text(invoiceMoney(p['amount'])),
                      subtitle: Text(
                        '${invoiceDate(p['paid_on'])} · ${p['method'] == 'cash' ? 'Tiền mặt' : 'Chuyển khoản'}',
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}
