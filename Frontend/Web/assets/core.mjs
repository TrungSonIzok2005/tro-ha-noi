export const ROLE_LABEL = {admin: 'Quản trị viên', landlord: 'Quản lý trọ', tenant: 'Người tìm trọ'};
export const NAV = {
  admin: [['overview', 'Tổng quan', 'dashboard'], ['moderation', 'An toàn cộng đồng', 'shield'], ['notifications', 'Thông báo', 'flag'], ['rooms', 'Kiểm duyệt tin đăng', 'building'], ['users', 'Quản lý tài khoản', 'users'], ['reviews', 'Kiểm duyệt đánh giá', 'star'], ['reports', 'Xử lý báo cáo', 'flag'], ['bookings', 'Theo dõi lịch hẹn', 'calendar'], ['profile', 'Tài khoản của tôi', 'settings']],
  landlord: [['overview', 'Tổng quan', 'dashboard'], ['notifications', 'Thông báo', 'flag'], ['buildings', 'Tòa nhà & phòng', 'building'], ['rooms', 'Phòng trọ của tôi', 'building'], ['leases', 'Người ở & thời hạn thuê', 'users'], ['invoices', 'Hóa đơn & thu tiền', 'calendar'], ['payments', 'Thanh toán QR', 'calendar'], ['bookings', 'Lịch hẹn xem phòng', 'calendar'], ['reviews', 'Đánh giá & phản hồi', 'star'], ['reports', 'Báo cáo đã gửi', 'flag'], ['profile', 'Tài khoản của tôi', 'settings']],
};
export const STATUS = {
  pending: ['Chờ xử lý', 'amber'], approved: ['Đã duyệt', 'green'], rejected: ['Từ chối', 'red'], hidden: ['Đã ẩn', 'gray'],
  confirmed: ['Đã xác nhận', 'blue'], completed: ['Hoàn thành', 'green'], cancelled: ['Đã hủy', 'gray'], open: ['Chờ xử lý', 'amber'], resolved: ['Đã xử lý', 'green'],
  staying: ['Đang ở', 'green'], upcoming: ['Chưa đến ngày vào', 'blue'], expiring: ['Sắp hết hạn', 'amber'], expired: ['Quá hạn thuê', 'red'], ended: ['Đã trả phòng', 'gray'],
  unpaid: ['Chưa thu', 'amber'], partial: ['Thu một phần', 'blue'], paid: ['Đã thu đủ', 'green'], overdue: ['Quá hạn thanh toán', 'red'],
};
export const DISTRICTS = ['Ba Đình', 'Hoàn Kiếm', 'Tây Hồ', 'Long Biên', 'Cầu Giấy', 'Đống Đa', 'Hai Bà Trưng', 'Hoàng Mai', 'Thanh Xuân', 'Hà Đông', 'Bắc Từ Liêm', 'Nam Từ Liêm'];
export const AMENITIES = ['Điều hòa', 'Nóng lạnh', 'Nội thất', 'Chỗ để xe', 'Ban công', 'Giờ tự do'];
export function escapeHtml(value = '') { return String(value ?? '').replace(/[&<>"']/g, c => ({'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'}[c])); }
export function normalize(value = '') { return String(value).normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/đ/g, 'd').replace(/Đ/g, 'D').toLowerCase(); }
const moneyFormat = new Intl.NumberFormat('vi-VN');
const dateTimeFormat = new Intl.DateTimeFormat('vi-VN', {day: '2-digit', month: '2-digit', year: 'numeric', hour: '2-digit', minute: '2-digit'});
const vietnamDateFormat = new Intl.DateTimeFormat('en-CA', {timeZone: 'Asia/Ho_Chi_Minh', year: 'numeric', month: '2-digit', day: '2-digit'});
const searchCache = new WeakMap();
export function money(value) { return moneyFormat.format(value || 0) + ' ₫'; }
export function dateTime(value) { const d = new Date(value); return Number.isNaN(d.valueOf()) ? 'Chưa cập nhật' : dateTimeFormat.format(d); }
export function dateOnly(value) { return value ? String(value).slice(0, 10).split('-').reverse().join('/') : '—'; }
export function todayVN() { const parts = vietnamDateFormat.formatToParts(new Date()); const get = key => parts.find(p => p.type === key).value; return `${get('year')}-${get('month')}-${get('day')}`; }
export function canAccess(role, page) { return !!NAV[role]?.some(([id]) => id === page); }
export function bookingActions(role, status) {
  if (role !== 'landlord') return [];
  return status === 'pending' ? [['confirmed', 'Xác nhận'], ['rejected', 'Từ chối']] : status === 'confirmed' ? [['completed', 'Hoàn thành'], ['cancelled', 'Hủy lịch']] : [];
}
export function filterRows(rows, {query = '', status = '', district = '', available = '', role = ''} = {}) {
  const q = normalize(query.trim());
  const text = row => {
    const source = [row.title, row.name, row.email, row.address, row.district, row.comment, row.reason, row.phone].filter(Boolean).join(' ');
    let entry = searchCache.get(row);
    if (!entry || entry.source !== source) { entry = {source, text: normalize(source)}; searchCache.set(row, entry); }
    return entry.text;
  };
  return rows.filter(row => (!q || text(row).includes(q))
    && (!status || (status === 'visible' ? !row.hidden : status === 'review-hidden' ? !!row.hidden : status === 'blocked' ? !!row.blocked : status === 'active' ? !row.blocked : row.status === status))
    && (!district || row.district === district) && (!available || String(!!row.available) === available) && (!role || row.role === role));
}
export function csv(rows) {
  const cell = value => {
    let s = String(value ?? '');
    if (/^[\s]*[=+\-@\t\r]/.test(s)) s = "'" + s;
    return '"' + s.replace(/"/g, '""') + '"';
  };
  return '\uFEFF' + rows.map(row => row.map(cell).join(',')).join('\r\n');
}
