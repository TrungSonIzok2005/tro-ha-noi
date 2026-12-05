import {ROLE_LABEL, NAV, STATUS, DISTRICTS, AMENITIES, escapeHtml as e, money, dateTime, canAccess, bookingActions, filterRows, csv} from './core.mjs';
import {createRentalUI} from './rentals.mjs';
import {createQrPaymentUI} from './qr-payments.mjs';
import {createBuildingUI} from './buildings.mjs';
import {createCommunityUI} from './community.mjs';

const $ = selector => document.querySelector(selector);
const root = $('#app');
const modal = $('#modal');
const TOKEN_KEY = 'tro-hanoi:web-token';
const state = {token: null, user: null, loginRole: location.pathname.includes('/admin/') ? 'admin' : 'landlord', page: 'overview', data: {}, query: '', status: '', district: '', available: '', role: '', pageNumber: 1, loading: false, busy: false, error: '', loadedAt: null};
state.period = '';
state.resourceTimes = {};
const resourceRequests = new Map();
let searchTimer;
let loadVersion = 0;
let toastTimer;
const paths = {
  home: '<path d="m3 10 9-7 9 7M5 9v12h14V9M9 21v-8h6v8"/>',
  dashboard: '<rect x="3" y="3" width="7" height="7" rx="2"/><rect x="14" y="3" width="7" height="11" rx="2"/><rect x="3" y="14" width="7" height="7" rx="2"/><rect x="14" y="18" width="7" height="3" rx="1"/>',
  building: '<rect x="4" y="3" width="16" height="18" rx="2"/><path d="M8 7h2m4 0h2M8 11h2m4 0h2M10 21v-5h4v5"/>',
  users: '<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2m20 0v-2a4 4 0 0 0-3-3.9M16 3a4 4 0 0 1 0 8"/><circle cx="9" cy="7" r="4"/>',
  star: '<path d="m12 3 2.8 5.7 6.2.9-4.5 4.4 1 6.2-5.5-2.9-5.5 2.9 1-6.2L3 9.6l6.2-.9Z"/>',
  flag: '<path d="M5 21V3m0 1c5-4 9 4 14 0v10c-5 4-9-4-14 0"/>',
  calendar: '<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M16 3v4M8 3v4M3 11h18m-13 5h2m4 0h2"/>',
  settings: '<path d="M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8Zm-8 4L2 10l2-3 3 .2L8 4h4l1 3 3-.2 2 3-2 2 .2 3-3 2-2-2-3 .2-2-3Z"/>',
  search: '<circle cx="10.5" cy="10.5" r="6.5"/><path d="m16 16 5 5"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  refresh: '<path d="M20 7v5h-5M4 17v-5h5M5 7a8 8 0 0 1 13-2l2 3M4 16l2 3a8 8 0 0 0 13-2"/>',
  logout: '<path d="M9 21H4V3h5m6 4 5 5-5 5m-7-5h12"/>',
  shield: '<path d="m12 3 8 3v6c0 5-8 9-8 9s-8-4-8-9V6Z"/><path d="m8 12 3 3 5-6"/>',
  eye: '<path d="M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12Z"/><circle cx="12" cy="12" r="3"/>',
  close: '<path d="m6 6 12 12M6 18 18 6"/>',
  edit: '<path d="m15 4 5 5M4 20l5-1L21 7l-5-5L4 14Z"/>',
  trash: '<path d="M3 6h18M9 6V3h6v3M5 6l1 15h12l1-15M10 10v7m4-7v7"/>',
  download: '<path d="M12 3v12m-5-5 5 5 5-5M4 16v5h16v-5"/>',
  menu: '<path d="M4 6h16M4 12h16M4 18h16"/>',
  check: '<path d="m5 12 4 4L19 6"/>',
  chevron: '<path d="m9 6 6 6-6 6"/>',
  clock: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
};
const icon = name => `<svg class="icon" viewBox="0 0 24 24" aria-hidden="true">${paths[name] || paths.building}</svg>`;
const brand = `<div class="brand"><img src="/web/assets/brand.svg" alt=""><span>trọ hà nội<small>Không gian quản lý</small></span></div>`;
const creditsFooter = `<footer class="development-credits" aria-label="Đội ngũ phát triển"><div class="credits-team">Team Jutipier424</div><p>Phần mềm được nghiên cứu và phát triển bởi <strong>Team Jutipier424</strong> và <strong>Suport Hoàng</strong>.</p><div class="credits-people"><span><b>Leader Dev:</b> Trung Sơn</span><span><b>Dev:</b> Thành Tài</span><span><b>Suport Dev:</b> Hoàng</span></div></footer>`;
const badge = (status, label) => `<span class="badge ${STATUS[status]?.[1] || 'gray'}">${e(label || STATUS[status]?.[0] || status)}</span>`;
const initials = name => (name || 'TH').trim().split(/\s+/).slice(-2).map(x => [...x][0]).join('').toUpperCase();
const button = (action, label, {id = '', value = '', cls = '', symbol = ''} = {}) => `<button type="button" class="btn ${cls}" data-action="${action}" data-id="${e(id)}" data-value="${e(value)}">${symbol ? icon(symbol) : ''}${e(label)}</button>`;
const select = (id, label, options, value = '') => `<select id="${id}" class="filter-select" aria-label="${e(label)}"><option value="">${e(label)}</option>${options.map(([v, text]) => `<option value="${e(v)}" ${value === v ? 'selected' : ''}>${e(text)}</option>`).join('')}</select>`;
const field = (label, name, value = '', attrs = '') => `<label class="field">${e(label)}<input name="${name}" value="${e(value)}" ${attrs}></label>`;
const roomName = room => `${room.demo ? '<span class="demo-mark">DEMO</span>' : ''}${e(room.title)}`;
const thumb = (index = 0) => `<span class="room-thumb variant-${index % 3}" aria-hidden="true">${icon('building')}</span>`;

const rentalUI = createRentalUI({state, button, badge, field, heading, empty, table, select, openDialog, api, mutate, renderContent, icon, toast});
const qrUI = createQrPaymentUI({state, button, field, heading, empty, table, openDialog, api, mutate, renderContent});

const buildingUI = createBuildingUI({state, button, field, heading, empty, openDialog, api, mutate, renderContent, roomEditor, icon, scheduleSearch});

const communityUI = createCommunityUI({state, api, mutate, heading, button, field, table, empty, openDialog, renderContent});

function toast(message, error = false) {
  clearTimeout(toastTimer);
  const element = $('#toast');
  element.textContent = message;
  element.className = `toast${error ? ' error' : ''}`;
  element.hidden = false;
  toastTimer = setTimeout(() => { element.hidden = true; }, 5500);
}
function clearSession() {
  buildingUI.reset();
  state.token = null; state.user = null; state.data = {}; state.resourceTimes = {}; state.refreshing = false; loadVersion++;
  clearTimeout(searchTimer); resourceRequests.clear();
  try { sessionStorage.removeItem(TOKEN_KEY); } catch { /* No stored token to clear. */ }
  modal.close();
}
async function api(method, path, payload, token = state.token) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), location.hostname.endsWith('.onrender.com') ? 90000 : 20000);
  try {
    const response = await fetch(path, {method, headers: {'Content-Type': 'application/json', ...(token ? {Authorization: `Bearer ${token}`} : {})}, body: payload === undefined ? undefined : JSON.stringify(payload), signal: controller.signal, credentials: 'omit', cache: 'no-store'});
    const result = await response.json().catch(() => { throw new Error('Máy chủ trả dữ liệu không hợp lệ. Vui lòng thử lại.'); });
    if (!response.ok) {
      if (response.status === 401 && token && token === state.token) {
        clearSession(); renderLogin('Phiên đăng nhập đã hết hạn hoặc tài khoản đã bị khóa. Vui lòng đăng nhập lại.');
      }
      throw new Error(result.error || 'Yêu cầu chưa thực hiện được.');
    }
    if (method !== 'GET') invalidateResources(path);
    return result;
  } catch (error) {
    if (error.name === 'AbortError') throw new Error('Máy chủ phản hồi quá lâu. Vui lòng thử lại.');
    if (error instanceof TypeError) throw new Error('Không kết nối được máy chủ. Kiểm tra mạng và thử lại.');
    throw error;
  } finally { clearTimeout(timer); }
}

function renderLogin(message = '') {
  document.title = 'Đăng nhập quản lý · Trọ Hà Nội';
  const admin = state.loginRole === 'admin';
  root.innerHTML = `<main class="login"><section class="login-visual">${brand}<div class="login-story"><div class="eyebrow">Một nơi ở tốt. Một khởi đầu mới.</div><h1>Quản lý nhẹ nhàng.<br>Kết nối an tâm.</h1><p>Mọi phòng trọ, lịch hẹn và phản hồi — trong một không gian làm việc rõ ràng, dễ sử dụng.</p><div class="building-art" aria-hidden="true"><div class="art-sun"></div><div class="art-tree"></div>${[1, 2, 3].map(() => `<div class="building">${'<i></i>'.repeat(8)}</div>`).join('')}<div class="art-tree"></div></div></div><div class="login-note">Trọ Hà Nội · Đồng hành cùng mỗi chỗ ở</div></section><section class="login-form-side"><div class="login-form-wrap"><div class="eyebrow">Chào mừng bạn trở lại</div><h1>Đăng nhập quản lý</h1><p>Chọn vai trò của bạn để tiếp tục công việc.</p><div class="role-picker" role="group" aria-label="Khu vực đăng nhập"><button type="button" data-action="login-role" data-value="landlord" class="${!admin ? 'selected' : ''}" aria-pressed="${!admin}">Quản lý trọ</button><button type="button" data-action="login-role" data-value="admin" class="${admin ? 'selected' : ''}" aria-pressed="${admin}">Quản trị viên</button></div><div class="role-info">${icon('shield')}<span>${admin ? 'Dành cho tài khoản quản trị được cấp riêng.' : 'Sử dụng tài khoản chủ trọ trên ứng dụng của bạn.'}</span></div><form id="login-form">${field('Email', 'email', '', 'type="email" autocomplete="username" placeholder="Nhập email của bạn" maxlength="254" required')}<label class="field">Mật khẩu<div class="password-wrap"><input id="login-password" name="password" type="password" autocomplete="current-password" placeholder="Nhập mật khẩu" maxlength="128" required><button class="password-toggle" type="button" data-action="password-toggle" aria-label="Hiện mật khẩu">${icon('eye')}</button></div></label><div id="login-error" class="error-box" role="alert" ${message ? '' : 'hidden'}>${e(message)}</div><button class="btn primary login-submit" type="submit">Đăng nhập</button></form><div class="login-support">Trang quản lý dành cho chủ trọ và quản trị viên.<br>Người tìm phòng vui lòng sử dụng ứng dụng Trọ Hà Nội.</div></div></section></main>`;
  root.insertAdjacentHTML('beforeend', creditsFooter);
}
function route() {
  const requested = location.hash.slice(1).split('?')[0] || 'overview';
  state.page = canAccess(state.user.role, requested) ? requested : 'denied';
  state.error = '';
  clearTimeout(searchTimer);
  state.query = ''; state.status = ''; state.district = ''; state.available = ''; state.role = ''; state.sort = ''; state.period = ''; state.pageNumber = 1;
}
function portalMismatch() {
  return (location.pathname.includes('/admin/') && state.user.role !== 'admin') || (location.pathname.includes('/landlord/') && state.user.role !== 'landlord');
}
function goHome() {
  history.replaceState(null, '', `/web/${state.user.role}/#overview`);
  route(); state.loading = !hasPageData(); renderShell();
}
function renderShell() {
  if (!state.user) return renderLogin();
  if (portalMismatch()) {
    root.innerHTML = `<main class="denied">${icon('shield')}<h1>Bạn đang ở khu vực khác</h1><p>Tài khoản của bạn có vai trò ${e(ROLE_LABEL[state.user.role])}. Hãy mở đúng không gian làm việc được cấp quyền.</p>${button('go-home', 'Vào không gian của tôi', {cls: 'primary'})} ${button('logout', 'Đăng xuất')}</main>`;
    return;
  }
  const admin = state.user.role === 'admin';
  const current = NAV[state.user.role].find(([id]) => id === state.page);
  document.title = `${current?.[1] || 'Không có quyền truy cập'} · Trọ Hà Nội`;
  root.innerHTML = `<div class="shell"><button class="nav-overlay" type="button" data-action="menu" aria-label="Đóng menu"></button><aside class="sidebar">${brand}<div class="space-label">${admin ? 'Quản trị hệ thống' : 'Không gian chủ trọ'}</div><nav aria-label="Chức năng quản lý">${NAV[state.user.role].map(([id, label, symbol]) => `<a href="#${id}" class="nav-item ${id === state.page ? 'active' : ''}" ${id === state.page ? 'aria-current="page"' : ''}>${icon(symbol)}<span>${label}</span>${id === 'reports' && admin && state.data.reports?.some(r => r.status === 'open') ? `<span class="nav-count" aria-hidden="true">${state.data.reports.filter(r => r.status === 'open').length}</span>` : ''}</a>`).join('')}</nav><div class="sidebar-help">${icon('shield')}<strong>${admin ? 'Một cộng đồng đáng tin cậy' : 'Phòng tốt, kết nối bền lâu'}</strong><p>${admin ? 'Kiểm duyệt minh bạch để người tìm trọ an tâm lựa chọn.' : 'Cập nhật phòng và phản hồi lịch hẹn để không bỏ lỡ người thuê phù hợp.'}</p></div><div class="sidebar-user"><div class="avatar">${e(initials(state.user.name))}</div><div><div class="user-name">${e(state.user.name)}</div><div class="user-role">${e(ROLE_LABEL[state.user.role])}</div></div></div></aside><div class="main"><header class="topbar"><button class="btn ghost icon-only mobile-menu" type="button" data-action="menu" aria-label="Mở menu">${icon('menu')}</button><div class="breadcrumb">Không gian quản lý ${icon('chevron')} <b>${e(current?.[1] || 'Truy cập bị giới hạn')}</b></div><div class="topbar-right"><span class="today">${e(new Date().toLocaleDateString('vi-VN', {weekday: 'long', day: '2-digit', month: '2-digit', year: 'numeric'}))}</span><button type="button" class="btn ghost" data-action="open-notifications" aria-label="Thông báo">${icon('flag')}<span id="web-notification-count" class="notification-badge" ${!state.data.notifications?.unread_count ? 'hidden' : ''}>${state.data.notifications?.unread_count || ''}</span></button><span class="role-tag">${e(ROLE_LABEL[state.user.role])}</span><button class="btn ghost icon-only" type="button" data-action="logout" aria-label="Đăng xuất" title="Đăng xuất">${icon('logout')}</button></div></header><main class="content" id="content"></main></div></div>`;
  $('#content').insertAdjacentHTML('afterend', creditsFooter);
  renderContent();
  if (state.busy) root.querySelectorAll('button').forEach(button => { button.disabled = true; });
}
function endpoints() {
  return state.user.role === 'admin'
    ? {moderation: '/admin/moderation', notifications: '/notifications', communityAccount: '/community/me', rooms: '/rooms?scope=all', users: '/admin/users', reviews: '/reviews', reports: '/reports', bookings: '/bookings', stats: '/admin/stats'}
    : {notifications: '/notifications', communityAccount: '/community/me', buildings: '/landlord/buildings', rooms: '/rooms?scope=mine', bookings: '/bookings', reviews: '/reviews?scope=mine', reports: '/reports', leases: '/landlord/leases', invoices: '/landlord/invoices', paymentProfile: '/landlord/payment-profile', transfers: '/landlord/transfer-requests'};
}
function pageResources() {
  if (!state.user) return [];
  const admin = state.user.role === 'admin';
  return ({moderation: ['moderation'], notifications: ['notifications', 'communityAccount'], overview: admin ? ['rooms', 'reports', 'stats'] : ['rooms', 'bookings', 'leases', 'invoices', 'buildings'], buildings: ['buildings', 'rooms', 'leases'], rooms: admin ? ['rooms', 'users'] : ['rooms', 'leases', 'buildings'], users: ['users'], reviews: ['reviews'], reports: ['reports'], bookings: ['bookings'], leases: ['leases', 'invoices', 'rooms'], invoices: ['invoices', 'leases'], payments: ['paymentProfile', 'transfers'], profile: [], denied: []})[state.page] || [];
}
function hasPageData() { return pageResources().every(key => Object.hasOwn(state.data, key)); }
function invalidateResources(path) {
  const keys = path.startsWith('/admin/moderation') || path.startsWith('/community/items') ? ['moderation', 'notifications', 'communityAccount']
    : path.startsWith('/notifications') ? ['notifications']
    : path.startsWith('/landlord/buildings') || path.startsWith('/landlord/rooms') ? ['buildings', 'rooms']
    : path.startsWith('/landlord/transfer-requests') ? ['transfers', 'invoices']
    : path.startsWith('/landlord/payment-profile') ? ['paymentProfile']
    : path.startsWith('/landlord/invoices') ? ['invoices']
    : path.startsWith('/landlord/leases') || path.startsWith('/landlord/residents') ? ['leases', 'rooms', 'invoices', 'buildings']
    : path.startsWith('/admin/users') ? ['users', 'rooms', 'reviews', 'stats']
    : path.includes('/reviews') ? ['reviews', 'rooms']
    : path.includes('/reports') ? ['reports', 'stats']
    : path.startsWith('/rooms') || path.startsWith('/admin/rooms') ? ['rooms', 'stats', 'bookings', 'reviews', 'reports', 'buildings']
    : path.startsWith('/bookings') ? ['bookings'] : path === '/me' ? ['users'] : [];
  for (const key of keys) state.resourceTimes[key] = 0;
}
async function readResource(path) {
  const key = `${state.token}:${path}`;
  if (resourceRequests.has(key)) return resourceRequests.get(key);
  const request = api('GET', path);
  resourceRequests.set(key, request);
  try { return await request; }
  finally { if (resourceRequests.get(key) === request) resourceRequests.delete(key); }
}
async function reload({force = true} = {}) {
  if (!state.user) return;
  const version = ++loadVersion;
  const wanted = pageResources();
  const paths = endpoints();
  const resources = wanted.filter(key => force || !Object.hasOwn(state.data, key) || Date.now() - (state.resourceTimes[key] || 0) >= 30000);
  // A tab switch while refresh is in flight must await that refresh, not reuse the old snapshot.
  if (force) for (const key of resources) state.resourceTimes[key] = 0;
  state.loading = !hasPageData(); state.refreshing = resources.length > 0; state.error = '';
  renderContent();
  try {
    const entries = await Promise.all(resources.map(async key => [key, await readResource(paths[key])]));
    if (version !== loadVersion || !state.user) return;
    for (const [key, data] of entries) { state.data[key] = data; state.resourceTimes[key] = Date.now(); }
    if (resources.length) state.loadedAt = new Date();
  } catch (error) {
    if (version === loadVersion) state.error = error.message;
  } finally {
    if (version === loadVersion && state.user) { state.loading = false; state.refreshing = false; renderShell(); }
  }
}

function heading(title, subtitle, actions = '') {
  return `<div class="page-head"><div><div class="eyebrow">${state.user.role === 'admin' ? 'Quản trị hệ thống' : 'Không gian chủ trọ'}</div><h1>${e(title)}</h1><p>${e(subtitle)}</p></div><div class="actions">${actions}${button('refresh', 'Làm mới', {symbol: 'refresh'})}</div></div>`;
}
function empty(title = 'Chưa có dữ liệu phù hợp', description = 'Thử thay đổi bộ lọc hoặc từ khóa tìm kiếm.', action = '') {
  return `<div class="empty"><div class="empty-icon">${icon('building')}</div><strong>${e(title)}</strong><p>${e(description)}</p>${action}</div>`;
}
function scheduleSearch(event) {
  clearTimeout(searchTimer);
  if (event?.isComposing) return;
  const page = state.page;
  searchTimer = setTimeout(() => {
    if (!state.user || state.page !== page) return;
    // Keep the actual input element attached. Recreating it interrupts some
    // IMEs and needlessly rebuilds headings, filters and dashboard metrics.
    const current = $('#content');
    const template = document.createElement('template');
    template.innerHTML = page === 'buildings' ? buildingUI.renderPage()
      : ['leases', 'invoices'].includes(page) ? rentalUI.renderPage() : listPage();
    if (page === 'buildings') {
      const oldResults = current?.querySelector('#building-results');
      const newResults = template.content.querySelector('#building-results');
      if (oldResults && newResults) { oldResults.replaceWith(newResults); return; }
    } else {
      const oldBar = current?.querySelector('.filterbar');
      const newBar = template.content.querySelector('.filterbar');
      if (oldBar && newBar) {
        for (const node of [...oldBar.parentElement.childNodes]) if (node !== oldBar) node.remove();
        for (const node of [...newBar.parentElement.childNodes]) if (node !== newBar) oldBar.parentElement.append(node);
        const clear = oldBar.querySelector('[data-action="clear-filters"]');
        const nextClear = newBar.querySelector('[data-action="clear-filters"]');
        if (!clear && nextClear) oldBar.append(nextClear);
        else if (clear && !nextClear) clear.remove();
        return;
      }
    }
    renderContent();
  }, 160);
}
function renderContent() {
  const content = $('#content');
  if (!content || !state.user) return;
  if (state.page === 'denied') { content.innerHTML = heading('Không có quyền truy cập', 'Chức năng này không thuộc vai trò của bạn.') + button('go-home', 'Về tổng quan', {cls: 'primary'}); return; }
  if (state.loading) { content.innerHTML = '<div class="load-state" role="status"><span class="spinner"></span><p>Đang tải dữ liệu của bạn…</p></div>'; return; }
  if (state.error && !hasPageData()) { content.innerHTML = heading('Chưa tải được dữ liệu', 'Vui lòng kiểm tra kết nối rồi thử lại.') + `<div class="error-box" role="alert">${e(state.error)}</div>`; return; }
  const focus = document.activeElement?.id;
  const caret = document.activeElement?.selectionStart;
  content.innerHTML = ['moderation', 'notifications'].includes(state.page) ? communityUI.renderPage() : state.page === 'overview' ? overview() : state.page === 'profile' ? profile() : state.page === 'buildings' ? buildingUI.renderPage() : state.page === 'payments' ? qrUI.renderPage() : ['leases', 'invoices'].includes(state.page) ? rentalUI.renderPage() : listPage();
  if (state.refreshing) content.insertAdjacentHTML('afterbegin', '<div class="refresh-bar" role="status" aria-label="Đang cập nhật dữ liệu"></div>');
  if (state.error) content.insertAdjacentHTML('afterbegin', `<div class="error-box refresh-error" role="alert">${e(state.error)} Đang giữ dữ liệu lần tải trước.</div>`);
  content.insertAdjacentHTML('beforeend', `<div class="footer-note">Trọ Hà Nội · Không gian quản lý ${state.loadedAt ? `· Cập nhật lúc ${state.loadedAt.toLocaleTimeString('vi-VN', {hour: '2-digit', minute: '2-digit'})}` : ''}</div>`);
  if (focus && document.getElementById(focus)) {
    const target = document.getElementById(focus); target.focus();
    if (typeof caret === 'number' && target.type === 'search') target.setSelectionRange(caret, caret);
  }
  if (state.busy) content.querySelectorAll('button').forEach(button => { button.disabled = true; });
}
function stat(label, count, note, symbol) { return `<article class="stat"><div class="stat-top"><span>${e(label)}</span><span class="stat-icon">${icon(symbol)}</span></div><div class="stat-value">${e(count)}</div><div class="stat-note">${e(note)}</div></article>`; }
function overview() {
  const admin = state.user.role === 'admin';
  const {rooms = [], reports = [], bookings = [], stats = {}} = state.data;
  const pending = rooms.filter(r => r.status === 'pending');
  const upcoming = bookings.filter(b => ['pending', 'confirmed'].includes(b.status)).sort((a, b) => new Date(a.scheduled) - new Date(b.scheduled));
  const counts = ['approved', 'pending', 'rejected', 'hidden'].map(status => rooms.filter(r => r.status === status).length);
  const colors = ['#438969', '#e6b25d', '#d18c7d', '#c4cec7'];
  let offset = 0;
  const arcs = counts.map((count, i) => { const portion = rooms.length ? count / rooms.length * 100 : 0; const arc = `<circle cx="70" cy="70" r="55" fill="none" stroke="${colors[i]}" stroke-width="17" pathLength="100" stroke-dasharray="${portion} ${100 - portion}" stroke-dashoffset="${-offset}"/>`; offset += portion; return arc; }).join('');
  const districts = DISTRICTS.map(d => [d, rooms.filter(r => r.district === d).length]).filter(([, n]) => n).sort((a, b) => b[1] - a[1]).slice(0, 5);
  const maximum = Math.max(1, ...districts.map(([, n]) => n));
  return heading('Tổng quan', admin ? 'Theo dõi hoạt động và giữ chất lượng cho cộng đồng Trọ Hà Nội.' : 'Nắm tình hình phòng trọ và những công việc cần bạn xử lý.', !admin ? button('new-room', 'Thêm phòng trọ', {cls: 'primary', symbol: 'plus'}) : '')
    + `<section class="welcome-banner"><div><h2>Chào ${e(state.user.name)}, một ngày làm việc hiệu quả!</h2><p>${admin ? `Có ${pending.length} tin đăng chờ duyệt và ${reports.filter(r => r.status === 'open').length} báo cáo cần xử lý.` : `Bạn có ${rooms.filter(r => r.available).length} phòng còn trống và ${bookings.filter(b => b.status === 'pending').length} lịch hẹn đang chờ xác nhận.`}</p></div><div class="banner-art" aria-hidden="true"><span></span><span></span><span></span></div></section>`
    + `<section class="stats" aria-label="Thống kê">${admin ? stat('Tổng tin đăng', stats.rooms ?? rooms.length, 'Toàn bộ phòng trong hệ thống', 'building') + stat('Tin chờ duyệt', stats.pending ?? pending.length, 'Cần được kiểm tra nội dung', 'clock') + stat('Tổng tài khoản', stats.users ?? 0, 'Người dùng trên web và ứng dụng', 'users') + stat('Báo cáo chờ xử lý', stats.reports ?? 0, 'Góp ý từ cộng đồng', 'flag') : stat('Phòng của bạn', rooms.length, 'Chỉ các phòng bạn sở hữu', 'building') + stat('Phòng còn trống', rooms.filter(r => r.available).length, 'Tình trạng phòng hiện tại', 'home') + stat('Lịch chờ xác nhận', bookings.filter(b => b.status === 'pending').length, 'Hẹn xem phòng từ người thuê', 'calendar') + stat('Tin chờ duyệt', pending.length, 'Đang được quản trị viên kiểm tra', 'clock')}</section>`
    + rentalUI.overview()
    + `<div class="dashboard-grid"><section class="panel"><div class="panel-head"><div><h2>Phòng trọ theo khu vực</h2><p>Phân bố ${admin ? 'tin đăng trong hệ thống' : 'phòng của bạn'} · tối đa 5 khu vực</p></div>${icon('building')}</div><div class="chart-body">${districts.length ? `<div class="bars">${districts.map(([d, n]) => `<div class="bar-row"><span>${e(d)}</span><div class="bar-track"><div class="bar-fill" style="width:${n / maximum * 100}%"></div></div><b>${n}</b></div>`).join('')}</div>` : empty('Chưa có phòng', 'Dữ liệu sẽ hiển thị khi có tin đăng.')}</div></section><section class="panel"><div class="panel-head"><div><h2>Trạng thái tin đăng</h2><p>Tình hình kiểm duyệt hiện tại</p></div></div><div class="status-summary"><svg class="donut" viewBox="0 0 140 140" role="img" aria-label="Tổng ${rooms.length} tin đăng"><circle cx="70" cy="70" r="55" fill="none" stroke="#eff3f0" stroke-width="17"/>${arcs}<text x="70" y="79" text-anchor="middle">${rooms.length}</text></svg><div class="legend">${['approved', 'pending', 'rejected', 'hidden'].map((s, i) => `<div class="legend-row"><span class="legend-dot" style="background:${colors[i]}"></span>${s === 'pending' ? 'Chờ duyệt' : STATUS[s][0]}<b>${counts[i]}</b></div>`).join('')}</div></div></section></div>`
    + `<section class="panel"><div class="panel-head"><div><h2>${admin ? 'Tin đăng cần duyệt' : 'Lịch hẹn cần theo dõi'}</h2><p>${admin ? 'Kiểm tra nội dung trước khi hiển thị đến người tìm phòng.' : 'Xác nhận lịch để kết nối với người tìm trọ.'}</p></div><a class="btn sm" href="#${admin ? 'rooms' : 'bookings'}">Xem tất cả</a></div>${admin ? roomsTable(pending.slice(0, 5), true) : bookingsTable(upcoming.slice(0, 5))}</section>`;
}
function getRows() {
  let rows = filterRows(state.data[state.page] || [], state);
  if (state.page === 'rooms') {
    const sort = $('#sort-filter')?.value || state.sort || 'default';
    if (sort === 'price-asc') rows = [...rows].sort((a, b) => a.price - b.price);
    if (sort === 'price-desc') rows = [...rows].sort((a, b) => b.price - a.price);
  }
  return rows;
}
function listPage() {
  const admin = state.user.role === 'admin';
  const descriptions = {rooms: admin ? 'Kiểm tra, duyệt và quản lý tin đăng trên toàn hệ thống.' : 'Quản lý thông tin, tình trạng và kết quả duyệt phòng của bạn.', users: 'Quản lý tài khoản người dùng, chủ trọ và trạng thái truy cập.', bookings: admin ? 'Theo dõi lịch hẹn trên toàn hệ thống. Chỉ chủ trọ và người đặt được thay đổi lịch.' : 'Xác nhận và theo dõi lịch xem các phòng bạn đang quản lý.', reviews: admin ? 'Kiểm duyệt nội dung đánh giá để giữ trải nghiệm đáng tin cậy.' : 'Lắng nghe và phản hồi đánh giá của người tìm trọ về phòng của bạn.', reports: admin ? 'Tiếp nhận và ghi nhận kết quả xử lý báo cáo vi phạm.' : 'Theo dõi kết quả các báo cáo bạn đã gửi trên ứng dụng.'};
  const title = NAV[state.user.role].find(([id]) => id === state.page)?.[1] || '';
  const all = getRows();
  const size = 8;
  const pages = Math.max(1, Math.ceil(all.length / size));
  state.pageNumber = Math.min(state.pageNumber, pages);
  const start = (state.pageNumber - 1) * size;
  const rows = all.slice(start, start + size);
  let filters = `<div class="search-wrap">${icon('search')}<input id="search-filter" class="filter-input" type="search" placeholder="Tìm kiếm ${state.page === 'rooms' ? 'tên phòng, địa chỉ…' : state.page === 'users' ? 'tên, email, số điện thoại…' : 'tên phòng, người dùng, nội dung…'}" value="${e(state.query)}" aria-label="Tìm kiếm"></div>`;
  const statuses = state.page === 'rooms' ? ['pending', 'approved', 'rejected', 'hidden'] : state.page === 'bookings' ? ['pending', 'confirmed', 'completed', 'cancelled', 'rejected'] : state.page === 'reports' ? ['open', 'resolved'] : state.page === 'users' ? ['active', 'blocked'] : admin ? ['visible', 'review-hidden'] : [];
  if (statuses.length) filters += select('status-filter', 'Tất cả trạng thái', statuses.map(s => [s, ({pending: state.page === 'rooms' ? 'Chờ duyệt' : 'Chờ xác nhận', active: 'Đang hoạt động', blocked: 'Đã khóa', visible: 'Đang hiển thị', 'review-hidden': 'Đã ẩn'})[s] || STATUS[s]?.[0] || s]), state.status);
  if (state.page === 'rooms') filters += select('district-filter', 'Tất cả khu vực', DISTRICTS.map(d => [d, d]), state.district) + select('available-filter', 'Tình trạng phòng', [['true', 'Còn phòng'], ['false', 'Đã cho thuê']], state.available) + select('sort-filter', 'Sắp xếp mặc định', [['price-asc', 'Giá tăng dần'], ['price-desc', 'Giá giảm dần']], state.sort);
  if (state.page === 'users') filters += select('role-filter', 'Tất cả vai trò', Object.entries(ROLE_LABEL), state.role);
  const table = state.page === 'rooms' ? roomsTable(rows) : state.page === 'users' ? usersTable(rows) : state.page === 'bookings' ? bookingsTable(rows) : state.page === 'reviews' ? reviewsTable(rows) : reportsTable(rows);
  return heading(title, descriptions[state.page], (state.page === 'rooms' && !admin ? button('new-room', 'Thêm phòng trọ', {cls: 'primary', symbol: 'plus'}) : '') + button('export', 'Xuất CSV', {symbol: 'download'}))
    + `<section class="panel"><div class="filterbar">${filters}${state.query || state.status || state.district || state.available || state.role || state.sort ? button('clear-filters', 'Xóa lọc', {cls: 'ghost sm'}) : ''}</div>${table}<div class="pagination"><span>${all.length ? `${start + 1}–${Math.min(start + size, all.length)} trong ${all.length}` : '0'} kết quả</span><div class="actions">${button('page', 'Trước', {value: String(state.pageNumber - 1), cls: 'sm'})}<span>Trang ${state.pageNumber}/${pages}</span>${button('page', 'Sau', {value: String(state.pageNumber + 1), cls: 'sm'})}</div></div></section>`;
}
function table(headers, body) { return `<div class="table-scroll"><table><thead><tr>${headers.map(h => `<th scope="col">${h}</th>`).join('')}</tr></thead><tbody>${body}</tbody></table></div>`; }
function roomsTable(rows, compact = false) {
  if (!rows.length) return empty('Chưa có phòng phù hợp', 'Phòng mới và kết quả kiểm duyệt sẽ xuất hiện tại đây.');
  const admin = state.user.role === 'admin';
  return table(['Thông tin phòng', 'Giá thuê / tháng', 'Trạng thái', ...(compact ? [] : ['Tình trạng']), ...(!admin && !compact ? ['Người ở'] : []), 'Thao tác'], rows.map((r, i) => `<tr><td><div class="room-cell">${thumb(i)}<div><button type="button" class="text-btn cell-title" data-action="room-detail" data-id="${e(r.id)}">${roomName(r)}</button><div class="cell-sub">${e(r.district)} · ${r.area} m²${r.buildingName ? `<br>${e(r.buildingName)} · P.${e(r.roomNumber)} · Tầng ${r.floor}` : ''}</div></div></div></td><td><div class="price">${money(r.price)}</div><div class="cell-sub">${r.reviewCount ? `★ ${r.rating.toFixed(1)} · ${r.reviewCount} đánh giá` : 'Chưa có đánh giá'}</div></td><td>${badge(r.status, r.status === 'pending' ? 'Chờ duyệt' : '')}${r.reason ? `<div class="cell-sub clamp" title="${e(r.reason)}">${e(r.reason)}</div>` : ''}</td>${compact ? '' : `<td>${badge(r.available ? 'approved' : 'hidden', r.available ? 'Còn phòng' : 'Đã cho thuê')}</td>`}${!admin && !compact ? `<td>${rentalUI.roomCount(r.id)}</td>` : ''}<td><div class="table-actions">${admin ? (r.status !== 'approved' ? button('moderate-room', 'Duyệt', {id: r.id, value: 'approved', cls: 'soft sm'}) : '') + (r.status === 'pending' ? button('moderate-room', 'Từ chối', {id: r.id, value: 'rejected', cls: 'sm'}) : r.status !== 'hidden' ? button('moderate-room', 'Ẩn tin', {id: r.id, value: 'hidden', cls: 'sm'}) : '') : button('edit-room', 'Sửa', {id: r.id, cls: 'sm', symbol: 'edit'}) + (rentalUI.hasActiveLease(r.id) ? button('rental-lease-detail', 'Lượt thuê', {id: state.data.leases.find(l => l.room_id === r.id && l.status === 'active').id, cls: 'sm'}) : button('availability', r.available ? 'Đã cho thuê' : 'Mở phòng', {id: r.id, cls: 'sm'}))}${button('room-detail', 'Chi tiết', {id: r.id, cls: 'ghost sm'})}</div></td></tr>`).join(''));
}
function usersTable(rows) {
  if (!rows.length) return empty();
  return table(['Tài khoản', 'Liên hệ', 'Vai trò', 'Trạng thái', 'Thao tác'], rows.map(u => `<tr><td><div class="room-cell"><div class="avatar">${e(initials(u.name))}</div><div><div class="cell-title">${e(u.name)}</div><div class="cell-sub">${e(u.email)}</div></div></div></td><td>${e(u.phone || 'Chưa cập nhật')}</td><td>${badge(u.role === 'admin' ? 'confirmed' : 'hidden', ROLE_LABEL[u.role])}</td><td>${badge(u.blocked ? 'rejected' : 'approved', u.blocked ? 'Đã khóa' : 'Hoạt động')}</td><td>${u.role === 'admin' ? '<span class="muted small">Tài khoản quản trị</span>' : button('block-user', u.blocked ? 'Mở khóa' : 'Khóa tài khoản', {id: u.id, cls: `sm ${u.blocked ? 'soft' : 'danger'}`})}</td></tr>`).join(''));
}
function bookingsTable(rows) {
  if (!rows.length) return empty('Chưa có lịch hẹn phù hợp', 'Lịch xem phòng từ ứng dụng sẽ được cập nhật tại đây.');
  return table(['Phòng & người đặt', 'Thời gian xem phòng', 'Liên hệ', 'Trạng thái', 'Thao tác'], rows.map(b => `<tr><td><div class="cell-title">${e(b.title)}</div><div class="cell-sub">${e(b.name)}</div>${b.message ? `<div class="cell-sub clamp" title="${e(b.message)}">${e(b.message)}</div>` : ''}</td><td>${e(dateTime(b.scheduled))}</td><td>${e(b.phone)}</td><td>${badge(b.status, b.status === 'pending' ? 'Chờ xác nhận' : '')}</td><td><div class="table-actions">${bookingActions(state.user.role, b.status).map(([s, label]) => button('booking', label, {id: b.id, value: s, cls: `sm ${s === 'confirmed' || s === 'completed' ? 'soft' : ''}`})).join('') || '<span class="muted small">Chỉ theo dõi</span>'}</div></td></tr>`).join(''));
}
function reviewsTable(rows) {
  if (!rows.length) return empty('Chưa có đánh giá phù hợp', 'Đánh giá của người tìm trọ sẽ xuất hiện khi được gửi từ ứng dụng.');
  const admin = state.user.role === 'admin';
  return table(['Phòng & người đánh giá', 'Nội dung đánh giá', 'Thời gian', ...(admin ? ['Trạng thái'] : []), 'Thao tác'], rows.map(r => `<tr><td><div class="cell-title">${e(r.title)}</div><div class="cell-sub">${e(r.name)}</div><div class="review-stars" aria-label="${r.stars} trên 5 sao">${'★'.repeat(r.stars)}${'☆'.repeat(5 - r.stars)}</div></td><td class="comment-cell"><div>${e(r.comment)}</div>${r.reply ? `<div class="reply-note"><b>Chủ trọ:</b> ${e(r.reply)}</div>` : ''}</td><td class="small muted">${e(dateTime(r.created))}</td>${admin ? `<td>${badge(r.hidden ? 'hidden' : 'approved', r.hidden ? 'Đã ẩn' : 'Hiển thị')}${r.blocked ? '<div class="cell-sub">Người viết đã bị khóa</div>' : ''}</td>` : ''}<td>${admin ? button('moderate-review', r.hidden ? 'Hiện đánh giá' : 'Ẩn đánh giá', {id: r.id, cls: 'sm'}) : button('reply', r.reply ? 'Sửa phản hồi' : 'Phản hồi', {id: r.id, cls: 'soft sm'})}</td></tr>`).join(''));
}
function reportsTable(rows) {
  if (!rows.length) return empty('Chưa có báo cáo phù hợp', state.user.role === 'admin' ? 'Các báo cáo từ người dùng sẽ xuất hiện tại đây.' : 'Bạn có thể gửi báo cáo về tin đăng từ ứng dụng.');
  return table(['Phòng & người báo cáo', 'Nội dung', 'Trạng thái', 'Thao tác'], rows.map(r => `<tr><td><div class="cell-title">${e(r.title)}</div><div class="cell-sub">${e(r.name)} · ${e(dateTime(r.created))}</div></td><td class="report-reason">${e(r.reason)}${r.resolution ? `<div class="reply-note"><b>Kết quả:</b> ${e(r.resolution)}</div>` : ''}</td><td>${badge(r.status)}</td><td>${state.user.role === 'admin' && r.status === 'open' ? button('resolve-report', 'Xử lý báo cáo', {id: r.id, cls: 'soft sm'}) : '<span class="muted small">Chỉ theo dõi</span>'}</td></tr>`).join(''));
}
function profile() {
  const u = state.user;
  return heading('Tài khoản của tôi', 'Thông tin hồ sơ được dùng chung trên web và ứng dụng.') + `<div class="profile-grid"><section class="panel"><div class="panel-head"><h2>Thông tin cá nhân</h2></div><form id="profile-form" class="panel-form"><div class="profile-avatar"><span class="avatar">${e(initials(u.name))}</span><div><strong>${e(u.name)}</strong><p>${e(ROLE_LABEL[u.role])}</p></div></div>${field('Họ và tên', 'name', u.name, 'autocomplete="name" minlength="2" maxlength="80" required')}${field('Email', 'email', u.email, 'type="email" readonly')}${field('Số điện thoại', 'phone', u.phone, 'type="tel" autocomplete="tel" pattern="(0[0-9]{9}|\\+84[0-9]{9})" placeholder="0912345678" required')}<div class="permission-note">${icon('shield')} ${u.role === 'admin' ? 'Bạn có quyền kiểm duyệt và quản lý toàn hệ thống. Không thể khóa tài khoản quản trị trên giao diện.' : 'Bạn chỉ có quyền sửa phòng, xử lý lịch hẹn và phản hồi đánh giá thuộc các phòng của mình.'}</div><button type="submit" class="btn primary">Lưu thông tin</button></form></section><section class="panel"><div class="panel-head"><h2>Đổi mật khẩu</h2></div><form id="password-form" class="panel-form">${field('Mật khẩu hiện tại', 'currentPassword', '', 'type="password" autocomplete="current-password" minlength="10" maxlength="128" required')}${field('Mật khẩu mới', 'newPassword', '', 'type="password" autocomplete="new-password" minlength="10" maxlength="128" required')}${field('Nhập lại mật khẩu mới', 'confirmPassword', '', 'type="password" autocomplete="new-password" minlength="10" maxlength="128" required')}<div class="permission-note">Mật khẩu cần từ 10 đến 128 ký tự. Sau khi đổi, bạn cần đăng nhập lại trên tất cả thiết bị.</div><button type="submit" class="btn primary">Đổi mật khẩu</button></form></section></div>`;
}

function openDialog(title, body, {form = '', action = '', id = '', value = '', submit = 'Lưu', danger = false, footer = ''} = {}) {
  modal.innerHTML = `<div class="dialog-head"><h2 id="dialog-title">${e(title)}</h2><button class="btn ghost icon-only" type="button" data-action="close-dialog" aria-label="Đóng hộp thoại">${icon('close')}</button></div>${form ? `<form id="${form}" data-id="${e(id)}" data-value="${e(value)}">` : ''}<div class="dialog-body">${body}<div id="dialog-error" class="error-box" role="alert" hidden></div></div><div class="dialog-footer">${button('close-dialog', form || action ? 'Hủy' : 'Đóng')}${footer}${form && submit ? `<button type="submit" class="btn ${danger ? 'danger' : 'primary'}">${e(submit)}</button>` : action ? button(action, submit, {id, value, cls: danger ? 'danger' : 'primary'}) : ''}</div>${form ? '</form>' : ''}`;
  if (!modal.open) modal.showModal();
}
function roomEditor(room = {}) {
  const existing = !!room.id;
  openDialog(existing ? 'Chỉnh sửa phòng trọ' : 'Thêm phòng trọ mới', `<div class="inline-alert">${existing ? 'Thay đổi nội dung sẽ đưa tin về trạng thái chờ quản trị viên duyệt lại.' : 'Tin mới sẽ được quản trị viên kiểm tra trước khi hiển thị đến người tìm phòng.'}</div><div class="form-grid">${buildingUI.locationFields(room)}<div class="span-all">${field('Tên phòng / tiêu đề tin', 'title', room.title, 'minlength="5" maxlength="100" required placeholder="Ví dụ: Phòng khép kín có ban công tại Cầu Giấy"')}</div><label class="field">Khu vực<select name="district" aria-label="Khu vực" required><option value="">Chọn khu vực</option>${DISTRICTS.map(d => `<option ${d === room.district ? 'selected' : ''}>${e(d)}</option>`).join('')}</select></label>${field('Số điện thoại liên hệ', 'phone', room.phone, 'type="tel" pattern="(0[0-9]{9}|\\+84[0-9]{9})" required placeholder="0912345678"')}<div class="span-all">${field('Địa chỉ', 'address', room.address, 'minlength="5" maxlength="200" required')}</div>${field('Giá thuê / tháng (VNĐ)', 'price', room.price ?? '', 'type="number" min="100000" max="100000000" step="1" required')}${field('Diện tích (m²)', 'area', room.area ?? '', 'type="number" min="5" max="1000" step="1" required')}<label class="field span-all">Mô tả phòng<textarea name="description" rows="4" minlength="10" maxlength="3000" required>${e(room.description)}</textarea></label><fieldset class="amenities span-all"><legend>Tiện ích</legend>${AMENITIES.map(a => `<label class="check-field"><input type="checkbox" name="features" value="${e(a)}" ${room.features?.includes(a) ? 'checked' : ''}>${e(a)}</label>`).join('')}</fieldset><label class="check-field span-all"><input type="checkbox" name="available" ${room.available !== false ? 'checked' : ''}>Phòng còn trống, đang nhận người thuê</label></div>`, {form: 'room-form', id: room.id || '', submit: existing ? 'Lưu & gửi duyệt lại' : 'Đăng phòng chờ duyệt'});
}
function roomDetail(room) {
  const owner = state.data.users?.find(u => u.id === room.ownerId);
  openDialog('Chi tiết phòng trọ', `<div class="detail-top">${thumb()}<div><h3>${roomName(room)}</h3>${badge(room.status, room.status === 'pending' ? 'Chờ duyệt' : '')} ${badge(room.available ? 'approved' : 'hidden', room.available ? 'Còn phòng' : 'Đã cho thuê')}</div></div><dl class="detail-facts"><div><dt>Giá thuê / tháng</dt><dd>${money(room.price)}</dd></div><div><dt>Diện tích</dt><dd>${room.area} m²</dd></div><div><dt>Khu vực</dt><dd>${e(room.district)}</dd></div><div><dt>Liên hệ</dt><dd>${e(room.phone || 'Chưa cập nhật')}</dd></div><div class="span-all"><dt>Địa chỉ</dt><dd>${e(room.address)}</dd></div>${owner ? `<div class="span-all"><dt>Chủ trọ</dt><dd>${e(owner.name)} · ${e(owner.email)}${owner.blocked ? ' · Đã khóa' : ''}</dd></div>` : ''}</dl>${rentalUI.roomSummary(room.id)}${room.reason ? `<div class="inline-alert">Lý do kiểm duyệt: ${e(room.reason)}</div>` : ''}<div><h3>Mô tả phòng</h3><p class="detail-description">${e(room.description)}</p></div><div><h3>Tiện ích</h3><div class="detail-features">${room.features.map(f => `<span>${e(f)}</span>`).join('') || '<span>Chưa cập nhật</span>'}</div></div><p class="small muted">${room.reviewCount ? `★ ${room.rating.toFixed(1)} từ ${room.reviewCount} đánh giá` : 'Chưa có đánh giá.'}${room.demo ? ' Đây là dữ liệu demo.' : ''}</p>`, {footer: button('delete-room', 'Xóa tin', {id: room.id, cls: 'danger'}) + (state.user.role === 'landlord' ? button('edit-room', 'Chỉnh sửa', {id: room.id, cls: 'primary'}) : '')});
}
function item(collection, id) {
  const row = state.data[collection]?.find(r => r.id === id);
  if (!row) throw new Error('Dữ liệu đã thay đổi. Vui lòng làm mới.');
  return row;
}
function exportRows() {
  const rows = getRows();
  let output;
  if (state.page === 'rooms') output = [['Tên phòng', 'Khu vực', 'Địa chỉ', 'Giá thuê', 'Diện tích', 'Trạng thái', 'Còn phòng'], ...rows.map(r => [r.title, r.district, r.address, r.price, r.area, STATUS[r.status]?.[0], r.available ? 'Có' : 'Không'])];
  else if (state.page === 'users') output = [['Tên', 'Email', 'Điện thoại', 'Vai trò', 'Trạng thái'], ...rows.map(r => [r.name, r.email, r.phone, ROLE_LABEL[r.role], r.blocked ? 'Đã khóa' : 'Hoạt động'])];
  else if (state.page === 'bookings') output = [['Phòng', 'Người đặt', 'Thời gian', 'Điện thoại', 'Trạng thái'], ...rows.map(r => [r.title, r.name, dateTime(r.scheduled), r.phone, STATUS[r.status]?.[0]])];
  else if (state.page === 'reviews') output = [['Phòng', 'Người đánh giá', 'Sao', 'Nội dung', 'Phản hồi', 'Đã ẩn'], ...rows.map(r => [r.title, r.name, r.stars, r.comment, r.reply, r.hidden ? 'Có' : 'Không'])];
  else output = [['Phòng', 'Người báo cáo', 'Nội dung', 'Trạng thái', 'Kết quả'], ...rows.map(r => [r.title, r.name, r.reason, STATUS[r.status]?.[0], r.resolution])];
  const url = URL.createObjectURL(new Blob([csv(output)], {type: 'text/csv;charset=utf-8'}));
  const link = document.createElement('a'); link.href = url; link.download = `tro-ha-noi-${state.page}-${new Date().toISOString().slice(0, 10)}.csv`; link.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
  toast(`Đã xuất ${rows.length} kết quả theo bộ lọc hiện tại.`);
}
async function mutate(action, message = 'Đã cập nhật dữ liệu.') {
  if (state.busy) return;
  state.busy = true;
  document.querySelectorAll('button').forEach(b => { b.disabled = true; });
  try {
    await action();
    modal.close(); toast(message); await reload({force: false});
  } catch (error) {
    if (modal.open && $('#dialog-error')) { $('#dialog-error').textContent = error.message; $('#dialog-error').hidden = false; }
    else toast(error.message, true);
  } finally {
    state.busy = false;
    document.querySelectorAll('button').forEach(b => { b.disabled = false; });
  }
}
async function handleAction(action, id, value) {
  if (state.busy || state.authenticating) return;
  if (action === 'login-role') {
    const email = $('#login-form [name=email]')?.value || '';
    const password = $('#login-password')?.value || '';
    state.loginRole = value; renderLogin();
    $('#login-form [name=email]').value = email; $('#login-password').value = password; return;
  }
  if (action === 'password-toggle') { const input = $('#login-password'); input.type = input.type === 'password' ? 'text' : 'password'; $('.password-toggle').setAttribute('aria-label', input.type === 'password' ? 'Hiện mật khẩu' : 'Ẩn mật khẩu'); return; }
  if (action === 'close-dialog') { modal.close(); return; }
  if (!state.user) return;
  if (action === 'open-notifications') { location.hash = 'notifications'; return; }
  if (await communityUI.action(action, id, value)) return;
  if (await buildingUI.action(action, id, value)) return;
  if (await qrUI.action(action, id, value)) return;
  if (await rentalUI.action(action, id, value)) return;
  if (action === 'menu') { $('.shell')?.classList.toggle('nav-open'); return; }
  if (action === 'go-home') { goHome(); await reload({force: false}); return; }
  if (action === 'refresh') { await reload(); return; }
  if (action === 'logout') {
    await mutate(async () => { await api('POST', '/auth/logout'); clearSession(); renderLogin(); }, 'Đã đăng xuất.'); return;
  }
  if (action === 'clear-filters') { state.query = ''; state.status = ''; state.district = ''; state.available = ''; state.role = ''; state.sort = ''; state.period = ''; state.pageNumber = 1; renderContent(); return; }
  if (action === 'page') { const n = Number(value); if (n >= 1 && n <= Math.max(1, Math.ceil(getRows().length / 8))) { state.pageNumber = n; renderContent(); } return; }
  if (action === 'export') { exportRows(); return; }
  if (action === 'room-detail') { roomDetail(item('rooms', id)); return; }
  const admin = state.user.role === 'admin';
  if (action === 'new-room' || action === 'edit-room') { if (admin) throw new Error('Chỉ chủ trọ được đăng và chỉnh sửa phòng.'); roomEditor(action === 'edit-room' ? item('rooms', id) : {}); return; }
  if (action === 'delete-room') {
    const room = item('rooms', id);
    openDialog('Xóa tin đăng?', `<p>Bạn sắp xóa <b>${e(room.title)}</b>.</p><div class="inline-alert">Đánh giá, lịch hẹn, yêu thích và báo cáo liên quan đến phòng này cũng sẽ bị xóa. Thao tác không thể hoàn tác.</div>`, {form: 'delete-form', id, submit: 'Xóa tin đăng', danger: true}); return;
  }
  if (action === 'availability') {
    if (admin) throw new Error('Chỉ chủ trọ được cập nhật tình trạng phòng.');
    const room = item('rooms', id);
    openDialog(room.available ? 'Đánh dấu đã cho thuê?' : 'Mở lại phòng trống?', `<p>${e(room.title)}</p><p class="muted">${room.available ? 'Phòng sẽ ngừng nhận lịch xem mới. Các lịch hẹn hiện có vẫn được giữ để bạn chủ động xử lý.' : 'Phòng sẽ nhận lịch hẹn mới nếu tin đã được duyệt.'} Trạng thái duyệt tin được giữ nguyên.</p>`, {form: 'availability-form', id, value: String(!room.available), submit: 'Cập nhật tình trạng'}); return;
  }
  if (action === 'moderate-room') {
    if (!admin) throw new Error('Chỉ quản trị viên được duyệt tin.');
    const room = item('rooms', id);
    openDialog(value === 'approved' ? 'Duyệt tin đăng' : value === 'rejected' ? 'Từ chối tin đăng' : 'Ẩn tin đăng', `<p><b>${e(room.title)}</b></p>${value === 'approved' ? '<p class="muted">Tin sẽ hiển thị đến người tìm phòng nếu tài khoản chủ trọ đang hoạt động.</p>' : `<label class="field">Lý do ${value === 'rejected' ? 'từ chối' : 'ẩn tin'}<textarea name="reason" rows="4" minlength="5" maxlength="500" required placeholder="Nhập lý do rõ ràng để chủ trọ có thể cập nhật…"></textarea></label>`}`, {form: 'moderate-room-form', id, value, submit: value === 'approved' ? 'Xác nhận duyệt' : 'Lưu kết quả'}); return;
  }
  if (action === 'block-user') {
    if (!admin) throw new Error('Chức năng dành cho quản trị viên.');
    const user = item('users', id);
    openDialog(user.blocked ? 'Mở khóa tài khoản?' : 'Khóa tài khoản?', `<p><b>${e(user.name)}</b><br><span class="muted">${e(user.email)}</span></p><p class="muted">${user.blocked ? 'Người dùng có thể đăng nhập trở lại bằng mật khẩu hiện tại.' : 'Các phiên đăng nhập sẽ bị thu hồi. Tin đăng của tài khoản sẽ không được hiển thị đến người tìm trọ trong thời gian bị khóa.'}</p>`, {form: 'block-form', id, value: String(!user.blocked), submit: user.blocked ? 'Mở khóa' : 'Khóa tài khoản', danger: !user.blocked}); return;
  }
  if (action === 'booking') {
    const booking = item('bookings', id);
    if (!bookingActions(state.user.role, booking.status).some(([s]) => s === value)) throw new Error('Không thể đổi lịch hẹn theo trạng thái này.');
    openDialog(`${STATUS[value]?.[0]} lịch hẹn?`, `<p><b>${e(booking.title)}</b></p><p class="muted">${e(booking.name)} · ${e(dateTime(booking.scheduled))}</p>`, {form: 'booking-form', id, value, submit: 'Xác nhận'}); return;
  }
  if (action === 'reply') {
    if (admin) throw new Error('Chỉ chủ trọ được phản hồi đánh giá của phòng mình.');
    const review = item('reviews', id);
    openDialog('Phản hồi đánh giá', `<p><b>${e(review.title)}</b><br><span class="muted">${e(review.name)} · ${review.stars}/5 sao</span></p><div class="permission-note">${e(review.comment)}</div><label class="field">Phản hồi của bạn<textarea name="reply" rows="4" maxlength="1500" required>${e(review.reply)}</textarea></label>`, {form: 'reply-form', id, submit: 'Gửi phản hồi'}); return;
  }
  if (action === 'moderate-review') {
    if (!admin) throw new Error('Chức năng dành cho quản trị viên.');
    const review = item('reviews', id);
    openDialog(review.hidden ? 'Hiện lại đánh giá?' : 'Ẩn đánh giá?', `<p>${e(review.comment)}</p><p class="muted">${review.hidden ? 'Đánh giá sẽ được hiển thị lại nếu người viết không bị khóa.' : 'Đánh giá bị ẩn không được tính vào điểm trung bình công khai của phòng.'}</p>`, {form: 'moderate-review-form', id, value: String(!review.hidden), submit: 'Xác nhận'}); return;
  }
  if (action === 'resolve-report') {
    if (!admin) throw new Error('Chức năng dành cho quản trị viên.');
    const report = item('reports', id);
    openDialog('Xử lý báo cáo', `<p><b>${e(report.title)}</b></p><div class="permission-note">${e(report.reason)}</div><label class="field">Kết quả xử lý<textarea name="resolution" rows="4" minlength="5" maxlength="1500" required placeholder="Ghi rõ kết quả kiểm tra và biện pháp đã thực hiện…"></textarea></label><p class="small muted">Việc ghi kết quả sẽ đóng báo cáo. Nếu cần ẩn tin hoặc khóa người dùng, hãy thực hiện thêm tại mục tương ứng.</p>`, {form: 'resolve-form', id, submit: 'Lưu & đóng báo cáo'}); return;
  }
}

document.addEventListener('click', event => {
  const target = event.target.closest('[data-action]');
  if (!target) return;
  handleAction(target.dataset.action, target.dataset.id, target.dataset.value).catch(error => toast(error.message, true));
});
document.addEventListener('input', event => {
  buildingUI.input(event);
  rentalUI.input(event);
  if (event.target.id === 'rental-period') { state.period = event.target.value; state.pageNumber = 1; renderContent(); return; }
  if (event.target.id === 'search-filter') { state.query = event.target.value; state.pageNumber = 1; scheduleSearch(event); }
});
document.addEventListener('compositionstart', () => clearTimeout(searchTimer));
document.addEventListener('compositionend', event => {
  if (event.target.id === 'search-filter') { state.query = event.target.value; state.pageNumber = 1; scheduleSearch(); }
  if (event.target.id === 'building-search') buildingUI.input(event);
});
document.addEventListener('change', event => {
  communityUI.input(event);
  buildingUI.input(event);
  rentalUI.input(event);
  const key = {'status-filter': 'status', 'district-filter': 'district', 'available-filter': 'available', 'role-filter': 'role', 'sort-filter': 'sort'}[event.target.id];
  if (key) { state[key] = event.target.value; state.pageNumber = 1; renderContent(); }
});
window.addEventListener('hashchange', () => { if (state.user) { route(); state.loading = !hasPageData(); renderShell(); reload({force: false}); } });
modal.addEventListener('cancel', event => { if (state.busy) event.preventDefault(); });
document.addEventListener('submit', async event => {
  event.preventDefault();
  const form = event.target;
  if (state.busy || !form.reportValidity()) return;
  const body = Object.fromEntries(new FormData(form));
  if (event.submitter?.name) body[event.submitter.name] = event.submitter.value;
  if (form.id === 'login-form') {
    if (state.authenticating) return;
    state.authenticating = true;
    const btn = form.querySelector('[type=submit]'); btn.disabled = true; btn.textContent = 'Đang đăng nhập…';
    const errorBox = $('#login-error'); errorBox.hidden = true;
    try {
      const result = await api('POST', '/auth/web-login', {email: body.email.trim(), password: body.password}, null);
      if (result.user.role !== state.loginRole) {
        await api('POST', '/auth/logout', undefined, result.token);
        throw new Error(`Tài khoản này thuộc vai trò ${ROLE_LABEL[result.user.role]}. Vui lòng chọn đúng khu vực đăng nhập.`);
      }
      try { sessionStorage.setItem(TOKEN_KEY, result.token); }
      catch { await api('POST', '/auth/logout', undefined, result.token); throw new Error('Trình duyệt không cho phép lưu phiên. Hãy bật lưu trữ phiên rồi thử lại.'); }
      state.token = result.token; state.user = result.user;
      goHome(); await reload(); void communityUI.poll();
    } catch (error) { errorBox.textContent = error.message; errorBox.hidden = false; }
    finally { state.authenticating = false; btn.disabled = false; btn.textContent = 'Đăng nhập'; }
    return;
  }
  if (await communityUI.submit(form, body)) return;
  if (await buildingUI.submit(form, body)) return;
  if (await qrUI.submit(form, body)) return;
  if (await rentalUI.submit(form, body)) return;
  const id = encodeURIComponent(form.dataset.id || '');
  const value = form.dataset.value;
  if (form.id === 'room-form') {
    body.floor = Number(body.floor);
    body.price = Number(body.price); body.area = Number(body.area); body.features = new FormData(form).getAll('features'); body.available = new FormData(form).has('available');
    await mutate(() => api(id ? 'PUT' : 'POST', id ? `/rooms/${id}` : '/rooms', body), 'Đã lưu phòng và gửi quản trị viên duyệt.');
  } else if (form.id === 'delete-form') await mutate(() => api('DELETE', `/rooms/${id}`), 'Đã xóa tin đăng.');
  else if (form.id === 'availability-form') await mutate(() => api('PUT', `/rooms/${id}/availability`, {available: value === 'true'}), 'Đã cập nhật tình trạng phòng.');
  else if (form.id === 'moderate-room-form') await mutate(() => api('PUT', `/admin/rooms/${id}`, {status: value, reason: body.reason || ''}), 'Đã cập nhật kết quả kiểm duyệt.');
  else if (form.id === 'block-form') await mutate(() => api('PUT', `/admin/users/${id}`, {blocked: value === 'true'}), 'Đã cập nhật trạng thái tài khoản.');
  else if (form.id === 'booking-form') await mutate(() => api('PUT', `/bookings/${id}`, {status: value}), 'Đã cập nhật lịch hẹn.');
  else if (form.id === 'reply-form') await mutate(() => api('PUT', `/reviews/${id}/reply`, {reply: body.reply}), 'Đã lưu phản hồi.');
  else if (form.id === 'moderate-review-form') await mutate(() => api('PUT', `/admin/reviews/${id}`, {hidden: value === 'true'}), 'Đã cập nhật trạng thái đánh giá.');
  else if (form.id === 'resolve-form') await mutate(() => api('PUT', `/admin/reports/${id}`, {resolution: body.resolution}), 'Đã lưu kết quả và đóng báo cáo.');
  else if (form.id === 'profile-form') await mutate(async () => { state.user = await api('PUT', '/me', {name: body.name, phone: body.phone}); }, 'Đã lưu hồ sơ.');
  else if (form.id === 'password-form') {
    if (body.newPassword !== body.confirmPassword) { toast('Mật khẩu nhập lại chưa khớp.', true); return; }
    await mutate(async () => { await api('POST', '/auth/password', {currentPassword: body.currentPassword, newPassword: body.newPassword}); clearSession(); renderLogin('Đã đổi mật khẩu. Vui lòng đăng nhập lại.'); }, 'Đã đổi mật khẩu và thu hồi các phiên đăng nhập.');
  }
});

async function start() {
  try { state.token = sessionStorage.getItem(TOKEN_KEY); } catch { state.token = null; }
  if (!state.token) { renderLogin(); return; }
  try {
    state.user = await api('GET', '/me');
    if (!NAV[state.user.role]) { clearSession(); renderLogin('Tài khoản này không có quyền truy cập trang quản lý.'); return; }
    if (!location.pathname.includes('/admin/') && !location.pathname.includes('/landlord/')) history.replaceState(null, '', `/web/${state.user.role}/${location.hash || '#overview'}`);
    route(); renderShell(); await reload(); void communityUI.poll();
  } catch (error) {
    if (state.token) {
      root.innerHTML = `<main class="denied"><h1>Chưa thể mở phiên làm việc</h1><p class="error-box">${e(error.message)}</p><button type="button" class="btn primary" id="retry-session">Thử lại</button></main>`;
      $('#retry-session').addEventListener('click', () => { root.innerHTML = '<div class="boot">Đang kiểm tra phiên…</div>'; start(); });
    }
  }
}
start();

setInterval(() => { void communityUI.poll(); }, 20000);
