import {escapeHtml as e} from './core.mjs';

const states = {flagged: 'Chờ xác nhận', confirmed: 'Đã xác nhận', dismissed: 'Đã bác bỏ', revoked: 'Đã thu hồi'};
const sources = {room: 'Tin phòng', building: 'Tên tòa nhà', review: 'Đánh giá', reply: 'Phản hồi chủ trọ'};
const aiLabel = engine => ({groq: 'Groq', gemini: 'Gemini'}[engine]);
const stamp = t => t ? new Date(t * 1000).toLocaleString('vi-VN') : '—';
export function createCommunityUI(ui) {
  const {state, api, mutate, heading, button, field, table, empty, openDialog, renderContent} = ui;
  let filter = 'flagged';
  let polling = false;
  const items = () => state.data.moderation?.items || [];
  const ownItems = () => state.data.communityAccount?.violations || [];
  function policy() {
    return `<section class="permission-note"><b>Chỉ tính vi phạm đã được quản trị viên xác nhận</b><p>Lần 1: cảnh báo · Lần 3: hạn chế đăng 24 giờ · Lần 5: 7 ngày · Lần 7: 30 ngày. Sau đó mỗi 3 lần thêm: 30 ngày. Một nội dung gốc chỉ tính một lần, dù sửa hoặc quét lại.</p><p>Người dùng vẫn xem hóa đơn và thanh toán. Có thể đề nghị xem lại; quản trị viên có thể thu hồi xác nhận hoặc gỡ hạn chế.</p></section>`;
  }
  function detail(c) {
    const category = state.data.moderation?.categories?.[c.category] || c.category;
    const actions = c.state === 'flagged'
      ? button('community-decision', 'Bác bỏ', {id: c.id, value: 'dismiss'}) + button('community-decision', 'Xác nhận vi phạm', {id: c.id, value: 'confirm', cls: 'danger'})
      : c.state === 'confirmed' ? button('community-decision', 'Thu hồi xác nhận', {id: c.id, value: 'revoke'}) + (c.appeal_state === 'open' ? button('community-decision', 'Giữ nguyên sau xem lại', {id: c.id, value: 'uphold'}) : '') : '';
    openDialog('Xem xét tiêu chuẩn cộng đồng', `<p><b>${e(c.name)}</b> · ${e(c.email)}</p><div class="community-tags"><span>${e(sources[c.source_type])}</span><span>${e(states[c.state])}</span><span>${e(category)}</span></div><p><b>Bằng chứng tại thời điểm quét</b></p><pre class="community-evidence">${e(c.content)}</pre><p>${e(c.reason)}</p><p class="muted small">${aiLabel(c.engine) ? 'Gợi ý từ ' + aiLabel(c.engine) : c.engine === 'rules-fallback' ? 'AI chưa phản hồi; dùng quy tắc dự phòng' : 'Phát hiện theo quy tắc, không phải mô hình AI'} · Chưa được xem là vi phạm trước khi quản trị viên xác nhận.</p><p>Đã xác nhận: <b>${c.confirmed_count}</b> nội dung · Hạn chế đến: <b>${c.restricted_until > Date.now() / 1000 ? e(stamp(c.restricted_until)) : 'Không đang hạn chế'}</b></p>${c.review_note ? `<p><b>Ghi chú xử lý:</b> ${e(c.review_note)}</p>` : ''}${c.appeal_text ? `<div class="reply-note"><b>Đề nghị xem lại (${c.appeal_state === 'open' ? 'chờ xử lý' : 'đã xử lý'}):</b><p>${e(c.appeal_text)}</p></div>` : ''}`, {footer: actions + (c.restricted_until > Date.now() / 1000 ? button('community-release', 'Gỡ hạn chế tài khoản', {id: c.subject_id}) : '')});
  }
  function renderPage() {
    if (state.page === 'notifications') {
      const data = state.data.notifications || {items: [], unread_count: 0};
      const account = state.data.communityAccount || {};
      return heading('Thông báo', 'Thông báo riêng và tình trạng tiêu chuẩn cộng đồng của tài khoản.') +
        (account.restricted ? `<div class="error-box">Đang hạn chế đăng nội dung đến ${e(stamp(account.restricted_until))}. ${e(account.reason)}</div>` : '') +
        `<section class="panel community-panel"><h2>${data.unread_count} thông báo chưa đọc</h2>${data.items.length ? data.items.map(n => `<article class="community-notification ${n.read_at ? '' : 'unread'}"><h3>${e(n.title)}</h3><p>${e(n.body)}</p><p class="small muted">${e(stamp(n.created))}</p><div class="table-actions">${!n.read_at ? button('community-read', 'Đánh dấu đã đọc', {id: n.id, cls: 'sm'}) : ''}${state.user.role === 'admin' && n.item_id ? button('community-open-item', 'Mở nội dung', {id: n.item_id, cls: 'soft sm'}) : ''}</div></article>`).join('') : empty('Chưa có thông báo', 'Thông báo kiểm duyệt và xử lý sẽ xuất hiện tại đây.')}</section>` +
        (ownItems().length ? `<section class="panel community-panel"><h2>Vi phạm đã xác nhận (${account.confirmed_count})</h2>${ownItems().map(c => `<article class="community-notification"><b>${e(sources[c.source_type])}</b><pre class="community-evidence">${e(c.content)}</pre><p>${e(c.review_note)}</p>${c.appeal_state === 'none' ? button('community-appeal', 'Đề nghị xem lại', {id: c.id}) : `<p class="muted">${c.appeal_state === 'open' ? 'Đề nghị đang chờ xem xét.' : 'Đề nghị đã được xử lý.'}</p>`}</article>`).join('')}</section>` : '') + policy();
    }
    const data = state.data.moderation || {items: [], counts: {}, categories: {}};
    const counts = data.counts || {};
    const rows = items().filter(c => filter === 'appeal' ? c.appeal_state === 'open' : filter === 'all' ? true : c.state === filter);
    return heading('An toàn cộng đồng', 'Quét nội dung công khai, xem bằng chứng và xử lý theo số vi phạm đã xác nhận.', button('community-scan', 'Quét dữ liệu hiện có', {cls: 'primary', symbol: 'refresh'})) +
      `<section class="permission-note"><b>${aiLabel(data.engine) ? 'Đã cấu hình ' + aiLabel(data.engine) + ' cho quét nội dung' : 'Đang dùng quy tắc phát hiện; chưa bật mô hình AI'}</b><p>${data.ai_configured ? 'Chế độ AI được bật bằng cấu hình máy chủ. Nếu nhà cung cấp lỗi, hệ thống ghi rõ kết quả dự phòng.' : 'Chưa có khóa AI. Hàng đợi, xác nhận vi phạm, xử phạt theo ngưỡng và thông báo vẫn hoạt động.'}</p><p>Chờ quét: ${counts.queued || 0} · Đang quét: ${counts.processing || 0} · Không gắn cờ: ${counts.clear || 0} · Chờ xác nhận: ${counts.flagged || 0}</p></section>` + policy() +
      `<section class="panel"><div class="filterbar"><label>Trạng thái<select id="community-filter" class="filter-select" aria-label="Lọc kiểm duyệt">${[['flagged', 'Chờ xác nhận'], ['appeal', 'Đề nghị xem lại'], ['confirmed', 'Đã xác nhận'], ['dismissed', 'Đã bác bỏ'], ['revoked', 'Đã thu hồi'], ['all', 'Tất cả kết quả']].map(([v, l]) => `<option value="${v}" ${filter === v ? 'selected' : ''}>${l}</option>`).join('')}</select></label><span class="muted small">Tối đa 300 kết quả gần nhất · tự cập nhật khi mở trang</span></div>` +
      (rows.length ? table(['Tài khoản', 'Nội dung & gợi ý', 'Trạng thái', 'Xử lý'], rows.map(c => `<tr><td><b>${e(c.name)}</b><div class="cell-sub">${e(c.email)}</div><div class="cell-sub">${c.confirmed_count} vi phạm đã xác nhận</div></td><td class="comment-cell"><b>${e(sources[c.source_type])} · ${e(data.categories[c.category] || c.category)}</b><div class="cell-sub clamp">${e(c.content)}</div><div class="cell-sub">${aiLabel(c.engine) || 'Quy tắc'}</div></td><td>${e(states[c.state])}${c.appeal_state === 'open' ? '<div class="badge amber">Có đề nghị xem lại</div>' : ''}</td><td>${button('community-open-item', 'Xem bằng chứng', {id: c.id, cls: 'soft sm'})}</td></tr>`).join('')) : empty('Chưa có nội dung theo bộ lọc', 'Nội dung gắn cờ chưa làm tăng số vi phạm hoặc tự khóa tài khoản.')) + '</section>';
  }
  async function action(name, id, value) {
    if (!name.startsWith('community-')) return false;
    if (name === 'community-read') await mutate(() => api('PUT', `/notifications/${encodeURIComponent(id)}/read`), 'Đã đọc thông báo.');
    else if (name === 'community-appeal') openDialog('Đề nghị xem lại vi phạm', `<label class="field">Giải trình<textarea name="message" minlength="10" maxlength="1000" rows="4" required></textarea></label>`, {form: 'community-appeal-form', id, submit: 'Gửi đề nghị'});
    else {
      if (state.user.role !== 'admin') throw new Error('Chỉ quản trị viên được xử lý vi phạm.');
      if (name === 'community-scan') await mutate(() => api('POST', '/admin/moderation/scan'), 'Đã thêm nội dung chưa kiểm tra vào hàng đợi. Trang sẽ tự cập nhật kết quả.');
      else if (name === 'community-open-item') {
        state.data.moderation = await api('GET', '/admin/moderation');
        const c = items().find(c => c.id === id); if (!c) throw new Error('Nội dung không còn trong danh sách gần nhất.'); detail(c);
      } else if (name === 'community-decision') openDialog(value === 'confirm' ? 'Xác nhận vi phạm?' : value === 'dismiss' ? 'Bác bỏ gợi ý?' : value === 'revoke' ? 'Thu hồi xác nhận?' : 'Giữ nguyên xác nhận?', `<div class="inline-alert">Chỉ xác nhận sau khi đọc đầy đủ bằng chứng và ngữ cảnh. Xác nhận có thể tự áp dụng hạn chế đăng nội dung nếu tài khoản đạt ngưỡng. Thu hồi có thể gỡ hạn chế tự động.</div><label class="field">Lý do xử lý<textarea name="note" minlength="5" maxlength="1000" rows="4" required></textarea></label><label class="check-field"><input type="checkbox" required>Tôi đã đọc ngữ cảnh và chịu trách nhiệm về quyết định này</label>`, {form: 'community-decision-form', id, value, submit: 'Lưu quyết định', danger: value === 'confirm'});
      else if (name === 'community-release') openDialog('Gỡ hạn chế đăng nội dung', `${field('Lý do gỡ hạn chế', 'note', '', 'minlength="5" maxlength="1000" required')}<p>Chỉ gỡ hạn chế theo ngưỡng; quyết định khóa thủ công của tài khoản được quản lý riêng.</p>`, {form: 'community-release-form', id, submit: 'Gỡ hạn chế'});
    }
    return true;
  }
  async function submit(form, body) {
    if (!form.id.startsWith('community-')) return false;
    const id = encodeURIComponent(form.dataset.id || '');
    if (form.id === 'community-appeal-form') await mutate(() => api('POST', `/community/items/${id}/appeal`, body), 'Đã gửi đề nghị tới quản trị viên.');
    else if (form.id === 'community-decision-form') await mutate(() => api('POST', `/admin/moderation/${id}/decision`, {...body, action: form.dataset.value}), 'Đã lưu quyết định và cập nhật số vi phạm.');
    else if (form.id === 'community-release-form') await mutate(() => api('POST', `/admin/moderation/accounts/${id}/release`, body), 'Đã gỡ hạn chế đăng nội dung.');
    return true;
  }
  function input(event) { if (event.target.id === 'community-filter') { filter = event.target.value; renderContent(); } }
  async function poll() {
    const token = state.token;
    if (!token || !state.user || document.hidden || state.busy || polling) return;
    polling = true;
    try {
      const data = await api('GET', '/notifications');
      if (token !== state.token) return;
      state.data.notifications = data;
      const badge = document.getElementById('web-notification-count');
      if (badge) { badge.textContent = data.unread_count ? String(data.unread_count) : ''; badge.hidden = !data.unread_count; }
      if (state.page === 'moderation' && !document.querySelector('#modal')?.open) {
        const m = await api('GET', '/admin/moderation');
        if (token !== state.token) return;
        state.data.moderation = m; renderContent();
      } else if (state.page === 'notifications' && !document.querySelector('#modal')?.open) {
        const account = await api('GET', '/community/me');
        if (token !== state.token) return;
        state.data.communityAccount = account; renderContent();
      }
    } catch { /* Current content and unread count survive a transient network failure. */ }
    finally { polling = false; }
  }
  return {renderPage, action, submit, input, poll};
}
