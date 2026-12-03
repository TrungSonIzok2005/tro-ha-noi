import {escapeHtml as e, normalize, money, dateOnly, todayVN, csv, STATUS} from './core.mjs';

// The portal passes shared rendering/API helpers so the rental workflow stays in one module.
export function createRentalUI(ui) {
  const {state, button, badge, field, heading, empty, table, select, openDialog, api, mutate, renderContent} = ui;
  const own = () => state.user?.role === 'landlord';
  const leases = () => state.data.leases || [];
  const invoices = () => state.data.invoices || [];
  const hasActiveLease = roomId => leases().some(l => l.room_id === roomId && l.status === 'active');
  const getLease = id => { const row = leases().find(l => l.id === id); if (!row) throw new Error('Không tìm thấy lượt thuê. Hãy làm mới dữ liệu.'); return row; };
  const getInvoice = id => { const row = invoices().find(i => i.id === id); if (!row) throw new Error('Không tìm thấy hóa đơn. Hãy làm mới dữ liệu.'); return row; };
  const notes = (name, value = '', max = 1500) => `<label class="field">Ghi chú<textarea name="${name}" rows="3" maxlength="${max}">${e(value)}</textarea></label>`;
  const paged = () => ['leases', 'invoices'].includes(state.page);
  const headingName = () => state.page === 'leases' ? 'Người ở & thời hạn thuê' : 'Hóa đơn & thu tiền';

  function filtered() {
    const rows = state.page === 'leases' ? leases() : invoices();
    const needle = normalize(state.query.trim());
    return rows.filter(r => (!needle || normalize([r.title, r.tenant_name, r.tenant_phone, ...(r.residents || []).map(p => `${p.name} ${p.phone}`), r.period, r.notes].join(' ')).includes(needle))
      && (!state.status || (state.page === 'leases' ? r.stay_status : r.status) === state.status)
      && (!state.period || state.page !== 'invoices' || r.period === state.period));
  }

  function overview() {
    if (!own()) return '';
    const active = leases().filter(l => l.status === 'active');
    const current = active.reduce((n, l) => n + l.occupant_count, 0);
    const alerts = active.filter(l => ['expiring', 'expired'].includes(l.stay_status));
    const owed = invoices().reduce((n, i) => n + i.remaining, 0);
    return `<section class="panel rental-overview"><div class="panel-head"><div><h2>Thuê phòng & công nợ</h2><p>Người ở được tính theo ngày vào/rời phòng, theo giờ Việt Nam.</p></div><a class="btn sm" href="#invoices">Xem hóa đơn</a></div><div class="rental-metrics"><div><span>Người đang ở</span><strong>${current} <small>người</small></strong></div><div><span>Lượt thuê chưa kết thúc</span><strong>${active.length}</strong></div><div><span>Sắp hết hạn / quá hạn thuê</span><strong class="${alerts.length ? 'warning-text' : ''}">${alerts.length}</strong></div><div><span>Tổng còn phải thu</span><strong class="${owed ? 'warning-text' : ''}">${money(owed)}</strong></div></div>${alerts.length ? `<div class="rental-alert">Có ${alerts.length} lượt thuê sắp hết hạn trong 30 ngày hoặc đã quá hạn. <a href="#leases">Kiểm tra thời hạn thuê</a></div>` : ''}</section>`;
  }

  function roomCount(roomId) {
    const lease = leases().find(l => l.room_id === roomId && l.status === 'active');
    return lease ? `<button class="text-btn" type="button" data-action="rental-lease-detail" data-id="${e(lease.id)}">${lease.occupant_count}/${lease.max_occupants} người</button>` : '<span class="muted small">Chưa ghi nhận</span>';
  }
  function roomSummary(roomId) {
    if (!own()) return '';
    const lease = leases().find(l => l.room_id === roomId && l.status === 'active');
    return `<section class="permission-note"><h3>Quản lý người ở</h3>${lease ? `<p>${e(lease.tenant_name)} · ${lease.occupant_count}/${lease.max_occupants} người · đến ${dateOnly(lease.end_date)}</p>${button('rental-lease-detail', 'Xem lượt thuê', {id: lease.id, cls: 'soft sm'})}` : `<p>Chưa có lượt thuê đang mở cho phòng này.</p>${button('rental-new-for-room', 'Ghi nhận người thuê', {id: roomId, cls: 'soft sm'})}`}</section>`;
  }

  function leaseTable(rows) {
    if (!rows.length) return empty('Chưa có lượt thuê phù hợp', 'Ghi nhận người thuê để theo dõi thời hạn, số người ở và lập hóa đơn.', button('rental-new', 'Tạo lượt thuê', {cls: 'primary'}));
    return table(['Phòng & người đại diện', 'Thời gian thuê', 'Người đang ở', 'Thời hạn', 'Thao tác'], rows.map(l => `<tr><td><div class="cell-title">${e(l.title)}</div><div class="cell-sub">${e(l.tenant_name)} · ${e(l.tenant_phone)}</div><div class="cell-sub">${money(l.monthly_rent)}/tháng</div></td><td>${dateOnly(l.start_date)} – ${dateOnly(l.end_date)}<div class="cell-sub">${l.stay_status === 'upcoming' ? 'Chưa bắt đầu ở' : `Đã ở ${l.days_stayed} ngày`}${l.actual_end_date ? ` · Trả ${dateOnly(l.actual_end_date)}` : ''}</div></td><td><b>${l.occupant_count}/${l.max_occupants}</b> người</td><td>${badge(l.stay_status)}${l.status !== 'ended' && l.stay_status !== 'upcoming' ? `<div class="cell-sub">${l.days_remaining < 0 ? `Quá hạn ${-l.days_remaining} ngày` : `Còn ${l.days_remaining} ngày`}</div>` : ''}</td><td><div class="table-actions">${button('rental-lease-detail', 'Chi tiết', {id: l.id, cls: 'sm'})}${l.status === 'active' ? button('rental-new-invoice', 'Lập hóa đơn', {id: l.id, cls: 'soft sm'}) : ''}</div></td></tr>`).join(''));
  }
  function invoiceTable(rows) {
    if (!rows.length) return empty('Chưa có hóa đơn phù hợp', 'Lập hóa đơn cho từng lượt thuê, sau đó ghi nhận số tiền thực tế đã nhận.', button('rental-new-invoice', 'Lập hóa đơn', {cls: 'primary'}));
    return table(['Phòng & kỳ thu', 'Phải thu', 'Đã thu / còn nợ', 'Hạn thanh toán', 'Thao tác'], rows.map(i => `<tr><td><div class="cell-title">${e(i.title)}</div><div class="cell-sub">${e(i.tenant_name)} · Tháng ${e(i.period)}</div></td><td class="price">${money(i.total)}</td><td><span>${money(i.paid)} đã thu</span><div class="cell-sub ${i.remaining ? 'warning-text' : ''}">Còn ${money(i.remaining)}</div></td><td>${dateOnly(i.due_date)}<div class="cell-sub">${badge(i.status)}</div></td><td><div class="table-actions">${button('rental-invoice-detail', 'Chi tiết', {id: i.id, cls: 'sm'})}${i.remaining > 0 ? button('rental-payment', 'Thu tiền', {id: i.id, cls: 'soft sm'}) : ''}</div></td></tr>`).join(''));
  }
  function renderPage() {
    const leasePage = state.page === 'leases';
    const rows = filtered();
    const pages = Math.max(1, Math.ceil(rows.length / 8));
    state.pageNumber = Math.min(state.pageNumber, pages);
    const start = (state.pageNumber - 1) * 8;
    const statuses = leasePage ? ['staying', 'expiring', 'expired', 'upcoming', 'ended'] : ['unpaid', 'partial', 'overdue', 'paid'];
    const actions = button(leasePage ? 'rental-new' : 'rental-new-invoice', leasePage ? 'Tạo lượt thuê' : 'Lập hóa đơn', {cls: 'primary', symbol: 'plus'}) + button('export', 'Xuất CSV', {symbol: 'download'});
    return heading(headingName(), leasePage ? 'Theo dõi ngày vào, ngày trả phòng, sức chứa và lịch sử người ở.' : 'Hóa đơn hàng tháng và phiếu thu tiền mặt/chuyển khoản thực tế.', actions)
      + overview()
      + `<section class="panel"><div class="filterbar"><div class="search-wrap">${ui.icon('search')}<input type="search" id="search-filter" class="filter-input" value="${e(state.query)}" placeholder="Tìm phòng, tên người thuê, số điện thoại…" aria-label="Tìm kiếm"></div>${select('status-filter', 'Tất cả trạng thái', statuses.map(s => [s, STATUS[s][0]]), state.status)}${leasePage ? '' : `<label class="month-filter">Kỳ thu<input id="rental-period" type="month" value="${e(state.period || '')}" aria-label="Lọc kỳ thu"></label>`}${state.query || state.status || state.period ? button('clear-filters', 'Xóa lọc', {cls: 'ghost sm'}) : ''}</div>${leasePage ? leaseTable(rows.slice(start, start + 8)) : invoiceTable(rows.slice(start, start + 8))}<div class="pagination"><span>${rows.length ? `${start + 1}–${Math.min(start + 8, rows.length)} trong ${rows.length}` : 0} kết quả</span><div class="actions">${button('page', 'Trước', {value: String(state.pageNumber - 1), cls: 'sm'})}<span>Trang ${state.pageNumber}/${pages}</span>${button('page', 'Sau', {value: String(state.pageNumber + 1), cls: 'sm'})}</div></div></section>`;
  }

  function leaseEditor(lease = null, roomId = '') {
    const rooms = (state.data.rooms || []).filter(r => !hasActiveLease(r.id));
    if (!lease && !rooms.length) { openDialog('Chưa có phòng sẵn sàng', '<p>Tất cả phòng của bạn đã có lượt thuê đang mở, hoặc chưa có tin phòng. Hãy tạo phòng hoặc thực hiện trả phòng trước.</p>'); return; }
    const current = todayVN();
    const defaultEnd = `${Number(current.slice(0, 4)) + 1}-${current.slice(5)}`;
    openDialog(lease ? 'Gia hạn / cập nhật lượt thuê' : 'Ghi nhận lượt thuê mới', `<div class="inline-alert">${lease ? 'Tiền thuê mới chỉ áp dụng khi lập hóa đơn tiếp theo, không thay đổi hóa đơn đã có.' : 'Khi lưu, người đại diện được thêm vào danh sách người ở và phòng ngừng nhận lịch xem mới.'}</div><div class="form-grid">${lease ? `<div class="span-all permission-note">${e(lease.title)} · ${e(lease.tenant_name)}</div>` : `<label class="field span-all">Phòng trọ<select name="room_id" aria-label="Phòng trọ" required><option value="">Chọn phòng thuộc quyền quản lý</option>${rooms.map(r => `<option value="${e(r.id)}" ${r.id === roomId ? 'selected' : ''}>${e(r.title)}</option>`).join('')}</select></label><div>${field('Người thuê đại diện', 'tenant_name', '', 'minlength="2" maxlength="80" autocomplete="name" required')}</div><div>${field('Điện thoại người thuê', 'tenant_phone', '', 'type="tel" pattern="(0[0-9]{9}|\\+84[0-9]{9})" required')}</div><div class="span-all">${field('Email tài khoản người thuê (không bắt buộc)', 'tenant_email', '', 'type="email" maxlength="254" placeholder="Email đăng nhập app của người thuê"')}<small class="muted">Tài khoản được liên kết có thể xem hóa đơn lượt thuê này trên app.</small></div>${field('Ngày vào ở', 'start_date', current, 'type="date" min="2000-01-01" max="2100-12-31" required')}`}${field(lease ? 'Ngày kết thúc sau gia hạn' : 'Ngày kết thúc dự kiến', 'end_date', lease?.end_date || defaultEnd, `type="date" min="${lease?.end_date || current}" max="2100-12-31" required`)}${field('Tiền thuê mỗi tháng (VNĐ)', 'monthly_rent', lease?.monthly_rent ?? (state.data.rooms || []).find(r => r.id === roomId)?.price ?? '', 'type="number" min="0" max="100000000" step="1" required')}${lease ? '' : field('Tiền đặt cọc (VNĐ)', 'deposit', 0, 'type="number" min="0" max="100000000" step="1" required')}${field('Số người tối đa', 'max_occupants', lease?.max_occupants || 4, 'type="number" min="1" max="50" step="1" required')}<div class="span-all">${notes('notes', lease?.notes)}</div></div><p class="small muted">Tiền cọc theo dõi riêng, không tự trừ vào hóa đơn. Cần chủ trọ quyết toán riêng khi trả phòng.</p>`, {form: lease ? 'rental-lease-update-form' : 'rental-lease-form', id: lease?.id || '', submit: lease ? 'Lưu thay đổi' : 'Tạo lượt thuê'});
  }
  function leaseDetail(l) {
    const people = l.residents.map(p => `<tr><td><div class="cell-title">${e(p.name)}</div><div class="cell-sub">${e(p.phone || 'Chưa có số điện thoại')}</div>${p.notes ? `<div class="cell-sub">${e(p.notes)}</div>` : ''}</td><td>${dateOnly(p.move_in)}<div class="cell-sub">${p.move_out ? `Rời ${dateOnly(p.move_out)}` : p.is_current ? 'Đang ở' : 'Chưa đến ngày vào'}</div></td><td>${l.status === 'active' && !p.move_out && p.move_in <= todayVN() ? button('rental-leave', 'Rời phòng', {id: p.id, value: l.id, cls: 'sm'}) : ''}</td></tr>`).join('');
    openDialog('Chi tiết lượt thuê', `<div><h3>${e(l.title)}</h3>${badge(l.stay_status)}</div><dl class="detail-facts"><div><dt>Người đại diện</dt><dd>${e(l.tenant_name)}</dd></div><div><dt>Liên hệ</dt><dd>${e(l.tenant_phone)}</dd></div><div class="span-all"><dt>Tài khoản xem hóa đơn trên app</dt><dd>${e(l.tenant_email || 'Chưa liên kết')}</dd>${button('rental-link-account', 'Liên kết tài khoản', {id: l.id, cls: 'sm'})}</div><div><dt>Ngày vào ở</dt><dd>${dateOnly(l.start_date)}</dd></div><div><dt>Ngày kết thúc dự kiến</dt><dd>${dateOnly(l.end_date)}</dd></div><div><dt>Thời gian đã ở</dt><dd>${l.days_stayed} ngày</dd></div><div><dt>Người hiện tại / sức chứa</dt><dd>${l.occupant_count}/${l.max_occupants} người</dd></div><div><dt>Tiền thuê mỗi tháng</dt><dd>${money(l.monthly_rent)}</dd></div><div><dt>Tiền đặt cọc</dt><dd>${money(l.deposit)}</dd></div>${l.actual_end_date ? `<div><dt>Ngày trả phòng thực tế</dt><dd>${dateOnly(l.actual_end_date)}</dd></div>` : ''}</dl>${l.notes ? `<p class="detail-description">${e(l.notes)}</p>` : ''}<div class="section-heading"><h3>Danh sách người ở (${l.residents.length})</h3>${l.status === 'active' && l.start_date <= todayVN() ? button('rental-add-person', 'Thêm người ở', {id: l.id, cls: 'soft sm'}) : ''}</div>${table(['Người ở', 'Ngày vào / rời', 'Thao tác'], people)}<p class="small muted">Rời phòng của một người chỉ cập nhật danh sách. Dùng Trả phòng để kết thúc toàn bộ lượt thuê.</p>`, {footer: l.status === 'active' ? button('rental-end', 'Trả phòng', {id: l.id, cls: 'danger'}) + button('rental-edit', 'Gia hạn / cập nhật', {id: l.id, cls: 'primary'}) : ''});
  }

  function invoiceEditor(leaseId = '', invoice = null) {
    const list = leases();
    if (!list.length) { openDialog('Cần có lượt thuê', '<p>Hãy ghi nhận người thuê trong mục Người ở & thời hạn thuê trước khi lập hóa đơn.</p>', {footer: button('rental-new', 'Tạo lượt thuê', {cls: 'primary'})}); return; }
    const lease = list.find(l => l.id === (invoice?.lease_id || leaseId));
    const period = invoice?.period || (lease && todayVN() < lease.start_date ? lease.start_date.slice(0, 7) : lease?.actual_end_date && todayVN() > lease.actual_end_date ? lease.actual_end_date.slice(0, 7) : todayVN().slice(0, 7));
    const due = invoice?.due_date || `${period}-10`;
    openDialog(invoice ? 'Sửa hóa đơn chưa thu tiền' : 'Lập hóa đơn tiền trọ', `<div class="permission-note">Tiền phòng mặc định theo lượt thuê; có thể điều chỉnh cho tháng lẻ. Điện, nước tính theo số lượng × đơn giá, không tự chia theo ngày ở. Tiền cọc không tính vào tổng hóa đơn.</div><div class="form-grid">${invoice ? `<div class="span-all"><b>${e(invoice.title)} · ${e(invoice.tenant_name)}</b><p class="muted small">Kỳ thu ${e(invoice.period)}</p><input type="hidden" name="lease_id" value="${e(invoice.lease_id)}"><input type="hidden" name="period" value="${e(invoice.period)}"></div>` : `<label class="field span-all">Lượt thuê<select name="lease_id" aria-label="Lượt thuê" required><option value="">Chọn phòng và người thuê</option>${list.map(l => `<option value="${e(l.id)}" ${l.id === leaseId ? 'selected' : ''}>${e(l.title)} · ${e(l.tenant_name)}${l.status === 'ended' ? ' (đã trả)' : ''}</option>`).join('')}</select></label>${field('Kỳ thu', 'period', period, 'type="month" min="2000-01" max="2100-12" required')}`}${field('Hạn thanh toán', 'due_date', due, 'type="date" min="2000-01-01" max="2100-12-31" required')}${field('Tiền phòng (VNĐ)', 'rent', invoice?.rent ?? lease?.monthly_rent ?? '', 'type="number" min="0" max="100000000" step="1" required')}${field('Số điện sử dụng (kWh)', 'electricity_units', invoice?.electricity_units || 0, 'type="number" min="0" max="100000" step="1" required')}${field('Giá điện / kWh (VNĐ)', 'electricity_rate', invoice?.electricity_rate || 0, 'type="number" min="0" max="100000" step="1" required')}${field('Số nước sử dụng (m³)', 'water_units', invoice?.water_units || 0, 'type="number" min="0" max="100000" step="1" required')}${field('Giá nước / m³ (VNĐ)', 'water_rate', invoice?.water_rate || 0, 'type="number" min="0" max="100000" step="1" required')}${field('Phí khác (VNĐ)', 'service_fee', invoice?.service_fee || 0, 'type="number" min="0" max="100000000" step="1" required')}${field('Giảm trừ (VNĐ)', 'discount', invoice?.discount || 0, 'type="number" min="0" max="100000000" step="1" required')}<div class="span-all">${notes('notes', invoice?.notes)}</div><div class="invoice-total span-all" aria-live="polite">Tổng phải thu <strong id="rental-total">${money(invoice?.total || lease?.monthly_rent || 0)}</strong></div></div>`, {form: invoice ? 'rental-invoice-update-form' : 'rental-invoice-form', id: invoice?.id || '', submit: invoice ? 'Lưu hóa đơn' : 'Tạo hóa đơn'});
  }
  function invoiceDetail(i) {
    const line = (label, value) => `<div class="invoice-line"><span>${e(label)}</span><b>${money(value)}</b></div>`;
    const payments = i.payments.length ? table(['Ngày nhận', 'Số tiền', 'Hình thức / tham chiếu'], i.payments.map(p => `<tr><td>${dateOnly(p.paid_on)}</td><td class="price">${money(p.amount)}</td><td>${p.method === 'cash' ? 'Tiền mặt' : 'Chuyển khoản'}<div class="cell-sub">${e(p.reference)}</div></td></tr>`).join('')) : '<p class="muted small">Chưa ghi nhận phiếu thu.</p>';
    openDialog(`Hóa đơn tháng ${i.period}`, `<div><h3>${e(i.title)}</h3><p>${e(i.tenant_name)} · ${e(i.tenant_phone)}</p>${badge(i.status)}<p class="cell-sub">Mã hóa đơn: ${e(i.id)} · Hạn ${dateOnly(i.due_date)}</p></div><div class="invoice-breakdown">${line('Tiền phòng', i.rent)}${line(`Điện: ${i.electricity_units} kWh × ${money(i.electricity_rate)}`, i.electricity_units * i.electricity_rate)}${line(`Nước: ${i.water_units} m³ × ${money(i.water_rate)}`, i.water_units * i.water_rate)}${line('Phí khác', i.service_fee)}${line('Giảm trừ', -i.discount)}<div class="invoice-total">Tổng phải thu <strong>${money(i.total)}</strong></div>${line('Đã thu', i.paid)}${line('Còn phải thu', i.remaining)}</div>${i.notes ? `<p class="detail-description">${e(i.notes)}</p>` : ''}<h3>Lịch sử thu tiền (${i.payments.length})</h3>${payments}<p class="small muted">Phiếu thu được chủ trọ ghi nhận sau khi nhận tiền thực tế; không phải giao dịch qua cổng thanh toán trực tuyến.</p>`, {footer: (!i.paid ? button('rental-edit-invoice', 'Sửa hóa đơn', {id: i.id, cls: 'sm'}) : '') + button('rental-print', 'In hóa đơn', {cls: 'sm'}) + (i.remaining ? button('rental-payment', 'Ghi nhận thu tiền', {id: i.id, cls: 'primary'}) : '')});
  }
  function paymentEditor(i) {
    if (i.remaining <= 0) throw new Error('Hóa đơn đã được thu đủ. Hãy làm mới để xem kết quả.');
    const key = crypto.randomUUID ? crypto.randomUUID() : `${Date.now()}-${Math.random().toString(36).slice(2)}-${Math.random().toString(36).slice(2)}`;
    openDialog('Ghi nhận tiền đã nhận', `<div class="permission-note"><b>${e(i.title)} · ${e(i.period)}</b><p>Còn phải thu: <strong>${money(i.remaining)}</strong></p>Chỉ xác nhận khi bạn đã nhận tiền mặt hoặc đã kiểm tra chuyển khoản vào tài khoản của mình.</div><input type="hidden" name="request_key" value="${e(key)}"><div class="form-grid">${field('Số tiền thực nhận (VNĐ)', 'amount', i.remaining, `type="number" min="1" max="${i.remaining}" step="1" required`)}${field('Ngày nhận tiền', 'paid_on', todayVN(), `type="date" min="2000-01-01" max="${todayVN()}" required`)}<label class="field span-all">Hình thức nhận<select name="method" aria-label="Hình thức nhận"><option value="cash">Tiền mặt</option><option value="transfer">Chuyển khoản đã nhận</option></select></label><div class="span-all">${field('Ghi chú / mã tham chiếu', 'reference', '', 'maxlength="200" placeholder="Ví dụ: Thu đợt 1, mã chuyển khoản…"')}</div></div><p class="small muted">Có thể thu nhiều đợt, tổng số tiền không vượt hóa đơn. Phiếu thu đã ghi nhận được giữ trong lịch sử.</p>`, {form: 'rental-payment-form', id: i.id, submit: 'Xác nhận đã nhận tiền'});
  }

  function exportData() {
    const rows = filtered();
    const output = state.page === 'leases' ? [['Phòng', 'Người đại diện', 'Điện thoại', 'Ngày vào', 'Ngày hết hạn', 'Ngày trả thực tế', 'Ngày đã ở', 'Người hiện tại', 'Sức chứa', 'Tiền thuê', 'Tiền cọc', 'Trạng thái'], ...rows.map(l => [l.title, l.tenant_name, l.tenant_phone, l.start_date, l.end_date, l.actual_end_date, l.days_stayed, l.occupant_count, l.max_occupants, l.monthly_rent, l.deposit, STATUS[l.stay_status][0]])] : [['Phòng', 'Người thuê', 'Kỳ thu', 'Hạn', 'Tổng tiền', 'Đã thu', 'Còn nợ', 'Trạng thái'], ...rows.map(i => [i.title, i.tenant_name, i.period, i.due_date, i.total, i.paid, i.remaining, STATUS[i.status][0]])];
    const url = URL.createObjectURL(new Blob([csv(output)], {type: 'text/csv;charset=utf-8'}));
    const link = document.createElement('a'); link.href = url; link.download = `tro-ha-noi-${state.page}-${todayVN()}.csv`; link.click();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
    ui.toast(`Đã xuất ${rows.length} kết quả.`);
  }

  async function action(actionName, id, value) {
    if (!own()) return false;
    if (paged() && actionName === 'page') { const n = Number(value); if (n >= 1 && n <= Math.max(1, Math.ceil(filtered().length / 8))) { state.pageNumber = n; renderContent(); } return true; }
    if (paged() && actionName === 'export') { exportData(); return true; }
    if (!actionName.startsWith('rental-')) return false;
    if (actionName === 'rental-new') leaseEditor();
    else if (actionName === 'rental-new-for-room') leaseEditor(null, id);
    else if (actionName === 'rental-edit') leaseEditor(getLease(id));
    else if (actionName === 'rental-lease-detail') leaseDetail(getLease(id));
    else if (actionName === 'rental-new-invoice') invoiceEditor(id);
    else if (actionName === 'rental-invoice-detail') invoiceDetail(getInvoice(id));
    else if (actionName === 'rental-edit-invoice') invoiceEditor('', getInvoice(id));
    else if (actionName === 'rental-payment') paymentEditor(getInvoice(id));
    else if (actionName === 'rental-link-account') {
      const l = getLease(id);
      openDialog('Liên kết tài khoản người thuê', `<p><b>${e(l.title)}</b> · ${e(l.tenant_name)}</p>${field('Email đăng nhập app', 'tenant_email', l.tenant_email || '', 'type="email" maxlength="254"')}<div class="inline-alert">Xác nhận đúng email người thuê. Tài khoản này sẽ xem được toàn bộ hóa đơn của lượt thuê. Để trống nếu muốn gỡ liên kết.</div>`, {form: 'rental-link-form', id, submit: 'Lưu liên kết'});
    }
    else if (actionName === 'rental-print') window.print();
    else if (actionName === 'rental-end') {
      const l = getLease(id);
      openDialog('Kết thúc lượt thuê / trả phòng', `<p><b>${e(l.title)} · ${e(l.tenant_name)}</b></p>${field('Ngày trả phòng thực tế', 'actual_end_date', todayVN(), `type="date" min="${l.start_date}" max="${todayVN()}" required`)}<div class="inline-alert">Tất cả người chưa rời phòng sẽ được ghi nhận đã rời và phòng được mở lại. Hóa đơn, công nợ và phiếu thu vẫn được giữ để tiếp tục thu nợ. Tiền cọc cần được quyết toán riêng.</div>`, {form: 'rental-end-form', id, submit: 'Xác nhận trả phòng', danger: true});
    } else if (actionName === 'rental-add-person') {
      const l = getLease(id);
      openDialog('Thêm người ở cùng', `<p><b>${e(l.title)}</b> · ${l.occupant_count}/${l.max_occupants} người đang ở</p>${field('Họ và tên người ở', 'name', '', 'minlength="2" maxlength="80" required')}${field('Điện thoại (không bắt buộc)', 'phone', '', 'type="tel" pattern="(0[0-9]{9}|\\+84[0-9]{9})"')}${field('Ngày vào ở', 'move_in', todayVN(), `type="date" min="${l.start_date}" max="${l.end_date < todayVN() ? l.end_date : todayVN()}" required`)}${notes('notes', '', 500)}`, {form: 'rental-person-form', id, submit: 'Thêm người ở'});
    } else if (actionName === 'rental-leave') {
      const l = getLease(value); const p = l.residents.find(r => r.id === id);
      if (!p) throw new Error('Không tìm thấy người ở.');
      openDialog('Ghi nhận người ở rời phòng', `<p><b>${e(p.name)}</b> · ${e(l.title)}</p>${field('Ngày rời phòng', 'move_out', todayVN(), `type="date" min="${p.move_in}" max="${todayVN()}" required`)}<p class="muted small">Giữ lại lịch sử người ở; không kết thúc toàn bộ lượt thuê.</p>`, {form: 'rental-leave-form', id, submit: 'Ghi nhận rời phòng'});
    }
    return true;
  }

  async function submit(form, body) {
    if (!form.id.startsWith('rental-') || !own()) return false;
    const id = encodeURIComponent(form.dataset.id || '');
    const integerKeys = ['monthly_rent', 'deposit', 'max_occupants', 'rent', 'electricity_units', 'electricity_rate', 'water_units', 'water_rate', 'service_fee', 'discount', 'amount'];
    for (const key of integerKeys) if (key in body) body[key] = Number(body[key]);
    if (form.id === 'rental-link-form') await mutate(() => api('PUT', `/landlord/leases/${id}/tenant-account`, body), 'Đã cập nhật tài khoản xem hóa đơn.');
    else if (form.id === 'rental-lease-form') await mutate(() => api('POST', '/landlord/leases', body), 'Đã ghi nhận lượt thuê và người đại diện.');
    else if (form.id === 'rental-lease-update-form') await mutate(() => api('PUT', `/landlord/leases/${id}`, body), 'Đã cập nhật thời hạn và thông tin thuê.');
    else if (form.id === 'rental-person-form') await mutate(() => api('POST', `/landlord/leases/${id}/residents`, body), 'Đã thêm người ở.');
    else if (form.id === 'rental-leave-form') await mutate(() => api('POST', `/landlord/residents/${id}/leave`, body), 'Đã ghi nhận ngày rời phòng.');
    else if (form.id === 'rental-end-form') await mutate(() => api('POST', `/landlord/leases/${id}/end`, body), 'Đã trả phòng. Lịch sử và công nợ được giữ lại.');
    else if (form.id === 'rental-invoice-form') await mutate(() => api('POST', '/landlord/invoices', body), 'Đã tạo hóa đơn.');
    else if (form.id === 'rental-invoice-update-form') await mutate(() => api('PUT', `/landlord/invoices/${id}`, body), 'Đã cập nhật hóa đơn chưa thu tiền.');
    else if (form.id === 'rental-payment-form') await mutate(() => api('POST', `/landlord/invoices/${id}/payments`, body), 'Đã ghi nhận phiếu thu và cập nhật công nợ.');
    return true;
  }

  function input(event) {
    const form = event.target.closest('form');
    if (!form || !['rental-invoice-form', 'rental-invoice-update-form', 'rental-lease-form'].includes(form.id)) return;
    if (event.target.name === 'room_id') {
      const room = (state.data.rooms || []).find(r => r.id === event.target.value);
      if (room) form.elements.monthly_rent.value = room.price;
    }
    if (event.target.name === 'start_date' && form.elements.end_date) form.elements.end_date.min = event.target.value;
    if (event.target.name === 'lease_id') {
      const lease = leases().find(l => l.id === event.target.value);
      if (lease) {
        form.elements.rent.value = lease.monthly_rent;
        if (form.elements.period.value < lease.start_date.slice(0, 7)) form.elements.period.value = lease.start_date.slice(0, 7);
        const end = lease.actual_end_date || lease.end_date;
        if (form.elements.period.value > end.slice(0, 7)) form.elements.period.value = end.slice(0, 7);
        form.elements.due_date.value = form.elements.period.value + '-10';
      }
    }
    if (form.id.includes('invoice')) {
      const n = key => Number(form.elements[key]?.value || 0);
      const total = n('rent') + n('electricity_units') * n('electricity_rate') + n('water_units') * n('water_rate') + n('service_fee') - n('discount');
      const output = document.getElementById('rental-total'); if (output) output.textContent = money(total);
    }
  }
  return {renderPage, overview, roomCount, roomSummary, hasActiveLease, action, submit, input};
}
