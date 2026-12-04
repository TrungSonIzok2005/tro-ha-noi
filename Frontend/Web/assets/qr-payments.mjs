import {escapeHtml as e, money, dateOnly, dateTime} from './core.mjs';

const labels = {pending: 'Chờ xác nhận', approved: 'Đã nhận tiền', rejected: 'Đã từ chối', cancelled: 'Người thuê đã hủy'};
export function createQrPaymentUI({state, button, field, heading, empty, table, openDialog, api, mutate, renderContent}) {
  const profile = () => state.data.paymentProfile || {};
  const transfers = () => state.data.transfers || [];
  const allowed = () => state.user?.role === 'landlord';
  const status = t => `<span class="badge ${t.status === 'approved' ? 'green' : t.status === 'pending' ? 'amber' : 'gray'}">${e(labels[t.status])}</span>`;
  function renderPage() {
    if (!allowed()) return '';
    const p = profile(), filter = state.qrStatus ?? 'pending';
    const rows = transfers().filter(t => !filter || t.status === filter);
    return heading('Thanh toán QR', 'Nhận chuyển khoản theo hóa đơn và đối chiếu tiền vào tài khoản.', button('qr-settings', p.configured ? 'Cập nhật QR nhận tiền' : 'Thêm QR nhận tiền', {cls: 'primary'}))
      + `<div class="qr-payment-grid"><section class="panel qr-account"><div class="panel-head"><h2>Tài khoản nhận tiền</h2></div><div class="panel-form">${p.configured ? `<span class="badge ${p.enabled ? 'green' : 'gray'}">${p.enabled ? 'Đang nhận thanh toán QR' : 'Đã tạm tắt QR'}</span><img class="bank-qr" src="${e(p.qr_image)}" alt="Mã QR nhận tiền của chủ trọ"><strong>${e(p.bank_name)}</strong><div class="bank-number">${e(p.account_number)}</div><p>${e(p.account_name)}</p>${p.instructions ? `<p class="small">${e(p.instructions)}</p>` : ''}<p class="small muted">Cập nhật: ${dateTime(p.updated)}</p>` : '<p>Chưa có mã QR nhận tiền.</p><p class="small muted">Tải ảnh QR từ ứng dụng ngân hàng của bạn. Người thuê sẽ thấy mã này khi mở hóa đơn trên app.</p>'}</div></section><section class="panel qr-requests"><div class="panel-head"><h2>Yêu cầu chuyển khoản</h2><span>${transfers().filter(t => t.status === 'pending').length} chờ xác nhận</span></div><div class="qr-filter">${[['pending', 'Chờ xác nhận'], ['', 'Tất cả'], ['approved', 'Đã nhận'], ['rejected', 'Từ chối'], ['cancelled', 'Đã hủy']].map(([value, label]) => button('qr-filter', label, {value, cls: filter === value ? 'soft sm' : 'ghost sm'})).join('')}</div>${rows.length ? table(['Hóa đơn / người gửi', 'Số tiền báo chuyển', 'Trạng thái', 'Thao tác'], rows.slice(0, 50).map(t => `<tr><td><strong>${e(t.title)}</strong><div class="cell-sub">${e(t.period)} · ${e(t.tenant_email)}</div><div class="cell-sub">${dateOnly(t.paid_on)}</div></td><td class="price">${money(t.amount)}</td><td>${status(t)}</td><td>${button('qr-request', t.status === 'pending' ? 'Đối chiếu' : 'Chi tiết', {id: t.id, cls: 'sm'})}</td></tr>`).join('')) : empty('Chưa có yêu cầu trong nhóm này', 'Người thuê gửi thông báo sau khi chuyển khoản từ ứng dụng ngân hàng.')}<p class="qr-footnote small muted">${rows.length > 50 ? 'Đang hiển thị 50 yêu cầu mới nhất. ' : ''}Chỉ xác nhận sau khi kiểm tra tiền vào ngân hàng. Thông báo từ người thuê chưa phải phiếu thu.</p></section></div>`;
  }
  function settings() {
    const p = profile();
    openDialog('Cấu hình QR nhận tiền', `<p>Dùng QR nhận tiền có sẵn từ ứng dụng ngân hàng. Ảnh sẽ được hiển thị cho người thuê có hóa đơn thuộc phòng của bạn.</p><div class="form-grid">${field('Ngân hàng', 'bank_name', p.bank_name || '', 'minlength="2" maxlength="100" required')}${field('Số tài khoản', 'account_number', p.account_number || '', 'minlength="6" maxlength="40" pattern="[A-Za-z0-9]+" required')}${field('Tên chủ tài khoản', 'account_name', p.account_name || '', 'minlength="2" maxlength="100" required')}<label class="field">Ảnh QR ngân hàng<input type="file" name="qr_image" accept=".png,.jpg,.jpeg,.webp,image/png,image/jpeg,image/webp" ${p.configured ? '' : 'required'}><small>PNG, JPG/JPEG hoặc WebP, tối đa 10 MB và 16 triệu điểm ảnh; mỗi cạnh tối thiểu 100 px. Ảnh lớn sẽ tự thu nhỏ khi lưu.</small></label><label class="field span-all">Hướng dẫn thêm<textarea name="instructions" maxlength="500" rows="2">${e(p.instructions || '')}</textarea></label><label class="span-all"><input type="checkbox" name="enabled" ${p.enabled !== false ? 'checked' : ''}> Cho phép người thuê thanh toán bằng QR</label></div>${p.configured ? `<img class="bank-qr qr-editor-preview" src="${e(p.qr_image)}" alt="QR hiện tại"><p class="small muted">Không chọn ảnh mới để giữ QR hiện tại. Khi thay đổi tài khoản, cần tải lại QR tương ứng.</p>` : ''}<div class="inline-alert">Kiểm tra QR thuộc đúng ngân hàng, số tài khoản và tên người nhận phía trên trước khi lưu. Nên dùng QR nhận tiền không cố định số tiền hoặc nội dung.</div>`, {form: 'qr-settings-form', submit: 'Lưu QR nhận tiền'});
  }
  function detail(t) {
    if (!t) throw new Error('Không tìm thấy yêu cầu. Hãy làm mới trang.');
    openDialog('Đối chiếu chuyển khoản', `<h3>${e(t.title)} · ${e(t.period)}</h3>${status(t)}<dl class="detail-facts"><div><dt>Người gửi thông báo</dt><dd>${e(t.tenant_email)}</dd></div><div><dt>Số tiền báo chuyển</dt><dd>${money(t.amount)}</dd></div><div><dt>Ngày chuyển</dt><dd>${dateOnly(t.paid_on)}</dd></div><div><dt>Nội dung cần đối chiếu</dt><dd>${e(t.memo)}</dd></div><div><dt>Ngân hàng nhận</dt><dd>${e(t.bank_name)} · ${e(t.account_number)}</dd></div><div><dt>Chủ tài khoản nhận</dt><dd>${e(t.account_name)}</dd></div><div class="span-all"><dt>Mã giao dịch / ghi chú người gửi</dt><dd>${e(t.reference || 'Không cung cấp')}</dd></div>${t.review_note ? `<div class="span-all"><dt>Kết quả đối chiếu</dt><dd>${e(t.review_note)}</dd></div>` : ''}</dl>${t.status === 'pending' ? `<div class="inline-alert">Mở ứng dụng ngân hàng và kiểm tra khoản tiền thực nhận, số tiền và nội dung trước khi xác nhận. Xác nhận sẽ tạo phiếu thu và giảm công nợ đúng một lần.</div><label class="field">Ghi chú đối chiếu<textarea name="review_note" rows="2" maxlength="500"></textarea></label><div class="form-grid"><button class="btn primary" type="submit" name="decision" value="approved">Đã nhận tiền</button><button class="btn danger" type="submit" name="decision" value="rejected">Từ chối yêu cầu</button></div><p class="small muted">Nếu từ chối, hãy nhập lý do để người thuê biết cách xử lý.</p>` : `<p class="small muted">Xử lý lúc ${dateTime(t.resolved)}</p>`}`, t.status === 'pending' ? {form: 'qr-review-form', id: t.id, submit: ''} : {});
  }
  async function action(name, id, value) {
    if (!name.startsWith('qr-') || !allowed()) return false;
    if (name === 'qr-settings') settings();
    else if (name === 'qr-filter') { state.qrStatus = value; renderContent(); }
    else if (name === 'qr-request') detail(transfers().find(t => t.id === id));
    return true;
  }
  async function submit(form, body) {
    if (!form.id.startsWith('qr-') || !allowed()) return false;
    if (form.id === 'qr-settings-form') {
      await mutate(async () => {
        const file = form.elements.qr_image.files[0];
        delete body.qr_image;
        body.enabled = form.elements.enabled.checked;
        if (file) {
          const mimeTypes = ['image/png', 'image/jpeg', 'image/jpg', 'image/pjpeg', 'image/webp'];
          const extension = file.name.toLowerCase().split('.').pop();
          const mimeByExtension = {png: 'image/png', jpg: 'image/jpeg', jpeg: 'image/jpeg', webp: 'image/webp'};
          if (!mimeTypes.includes(file.type.toLowerCase()) && !mimeByExtension[extension]) throw new Error('Chọn ảnh PNG, JPG/JPEG hoặc WebP. Với HEIC/HEIF, hãy xuất lại ảnh JPG/PNG.');
          if (!file.size) throw new Error('File ảnh QR trống. Hãy chọn lại ảnh gốc.');
          if (file.size > 10 * 1024 * 1024) throw new Error('Ảnh QR vượt 10 MB. Hãy chọn ảnh nhỏ hơn hoặc cắt vùng QR.');
          const mime = mimeByExtension[extension] || file.type.toLowerCase();
          body.qr_image = await new Promise((resolve, reject) => { const reader = new FileReader(); reader.onload = () => resolve(`data:${mime};base64,${String(reader.result).split(',')[1]}`); reader.onerror = () => reject(new Error('Không đọc được ảnh QR.')); reader.readAsDataURL(file); });
        }
        await api('PUT', '/landlord/payment-profile', body);
      }, form.elements.enabled.checked ? 'Đã lưu QR nhận tiền. Người thuê có thể mở trên app.' : 'Đã lưu QR. Chức năng nhận thanh toán QR hiện đang tắt.');
    } else if (form.id === 'qr-review-form') {
      await mutate(() => api('POST', `/landlord/transfer-requests/${encodeURIComponent(form.dataset.id)}/review`, body), body.decision === 'approved' ? 'Đã xác nhận nhận tiền và cập nhật hóa đơn.' : 'Đã từ chối và thông báo lý do cho người thuê.');
    }
    return true;
  }
  return {renderPage, action, submit};
}
