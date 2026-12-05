import {DISTRICTS, escapeHtml as e, money, normalize} from './core.mjs';

export function createBuildingUI(ui) {
  const {state, button, field, heading, empty, openDialog, api, mutate, renderContent, roomEditor} = ui;
  let selected = '', query = '', availability = '';
  const buildings = () => state.data.buildings || [];
  const rooms = () => state.data.rooms || [];
  const building = id => buildings().find(b => b.id === id);
  let indexedLeases, activeRoomIds = new Set();
  const roomOrder = new Intl.Collator('vi', {numeric: true});
  const active = r => {
    const leases = state.data.leases;
    if (leases !== indexedLeases) { indexedLeases = leases; activeRoomIds = new Set((leases || []).filter(l => l.status === 'active').map(l => l.room_id)); }
    return activeRoomIds.has(r.id);
  };
  const roomState = r => active(r) ? 'occupied' : r.available ? 'vacant' : 'unavailable';
  const labels = {vacant: 'Phòng trống', occupied: 'Đang thuê / giữ chỗ', unavailable: 'Tạm ngừng nhận khách'};
  function locationFields(room = {}) {
    const chosen = building(room.buildingId);
    return `<label class="field span-all">Tòa nhà<select name="buildingId" aria-label="Tòa nhà"><option value="">Chưa gắn tòa nhà</option>${buildings().map(b => `<option value="${e(b.id)}" ${b.id === room.buildingId ? 'selected' : ''}>${e(b.name)}</option>`).join('')}</select></label>${field('Số phòng', 'roomNumber', room.roomNumber || '', `maxlength="20" ${chosen ? 'required' : 'disabled'} placeholder="Ví dụ: 201 hoặc A201"`)}${field('Tầng', 'floor', room.floor || 1, `type="number" min="1" max="${chosen?.floors || 99}" step="1" ${chosen ? 'required' : 'disabled'}`)}`;
  }
  function editor(b = {}) {
    openDialog(b.id ? 'Chỉnh sửa tòa nhà' : 'Thêm tòa nhà', `<div class="form-grid"><div class="span-all">${field('Tên tòa nhà', 'name', b.name || '', 'minlength="2" maxlength="100" required placeholder="Ví dụ: Nhà trọ An Phú"')}</div><label class="field">Khu vực<select name="district" aria-label="Khu vực" required>${DISTRICTS.map(d => `<option ${d === b.district ? 'selected' : ''}>${e(d)}</option>`).join('')}</select></label>${field('Số tầng', 'floors', b.floors || 3, 'type="number" min="1" max="99" step="1" required')}<div class="span-all">${field('Địa chỉ tòa nhà', 'address', b.address || '', 'minlength="5" maxlength="200" required')}</div><label class="field span-all">Ghi chú<textarea name="notes" maxlength="1500" rows="3">${e(b.notes || '')}</textarea></label></div><p class="small muted">Địa chỉ trên tin đăng phòng được giữ riêng. Chỉnh sửa tòa nhà không thay đổi nội dung tin đã duyệt.</p>`, {form: 'building-form', id: b.id || '', submit: 'Lưu tòa nhà'});
  }
  function assignment(room = null) {
    const unassigned = rooms().filter(r => !r.buildingId);
    if (!room && !unassigned.length) throw new Error('Không có phòng chưa gắn tòa nhà. Bạn có thể thêm phòng mới hoặc sửa vị trí của phòng hiện có.');
    const b = building(selected);
    openDialog(room ? 'Đổi vị trí phòng' : 'Gắn phòng đã có vào tòa nhà', `<div class="form-grid">${room ? `<p class="span-all"><b>${e(room.title)}</b></p>` : `<label class="field span-all">Phòng đã có<select name="room_id" aria-label="Phòng đã có" required>${unassigned.map(r => `<option value="${e(r.id)}">${e(r.title)}</option>`).join('')}</select></label>`}${locationFields(room || {buildingId: b?.id, floor: 1})}</div><p class="small muted">Thay đổi vị trí giữ nguyên lịch sử thuê, hóa đơn và trạng thái duyệt tin.</p>`, {form: 'building-location-form', id: room?.id || '', submit: 'Lưu vị trí'});
  }
  function roomCard(r) {
    const status = roomState(r);
    return `<article class="building-room ${status}" data-room-id="${e(r.id)}"><div class="building-room-top"><strong>Phòng ${e(r.roomNumber || '—')}</strong><span class="badge ${status === 'vacant' ? 'green' : status === 'occupied' ? 'blue' : 'gray'}">${labels[status]}</span></div><p class="building-room-title">${e(r.title)}</p><p>${money(r.price)} / tháng · ${r.area} m²</p><p class="small muted">${r.status === 'approved' ? 'Tin đã duyệt' : r.status === 'pending' ? 'Tin đang chờ duyệt' : 'Tin chưa hiển thị'}${r.demo ? ' · Dữ liệu demo' : ''}</p><div class="table-actions">${button('room-detail', 'Chi tiết', {id: r.id, cls: 'sm'})}${button('building-locate', 'Vị trí', {id: r.id, cls: 'sm'})}${status === 'vacant' ? button('rental-new-for-room', 'Nhận khách thuê', {id: r.id, cls: 'soft sm'}) : ''}</div></article>`;
  }
  function renderPage() {
    const all = buildings();
    const q = normalize(query.trim());
    const found = all.filter(b => !q || normalize(`${b.name} ${b.address} ${b.district}`).includes(q));
    const b = building(selected);
    const totals = all.reduce((a, b) => ({rooms: a.rooms + b.total_rooms, vacant: a.vacant + b.vacant_rooms}), {rooms: 0, vacant: 0});
    let html = heading('Tòa nhà & phòng', 'Theo dõi từng tòa, từng tầng và phòng còn trống trong một nơi.', button('building-new', 'Thêm tòa nhà', {cls: 'primary', symbol: 'plus'}));
    html += `<section class="building-summary" aria-label="Thống kê tòa nhà"><div><b>${all.length}</b><span>Tòa nhà</span></div><div><b>${totals.rooms}</b><span>Phòng trong các tòa</span></div><div><b>${totals.vacant}</b><span>Phòng trống</span></div><div><b>${rooms().filter(r => !r.buildingId).length}</b><span>Phòng chưa gắn tòa</span></div></section>`;
    if (b) {
      const inBuilding = rooms().filter(r => r.buildingId === b.id);
      const filtered = inBuilding.filter(r => !availability || roomState(r) === availability);
      html += `<section class="panel building-detail"><div class="panel-head"><div><h2>${e(b.name)} ${b.demo ? '<span class="demo-mark">DEMO</span>' : ''}</h2><p class="muted">${e(b.address)} · ${b.floors} tầng</p></div><div class="table-actions">${button('building-list', 'Tất cả tòa nhà', {cls: 'sm'})}${button('building-edit', 'Sửa tòa nhà', {id: b.id, cls: 'sm'})}${button('building-delete', 'Xóa tòa', {id: b.id, cls: 'danger sm'})}</div></div><div class="building-toolbar"><div><b>${b.vacant_rooms}/${b.total_rooms} phòng trống</b><p class="small muted">${b.occupied_rooms} đang thuê / giữ chỗ · ${b.unavailable_rooms} tạm ngừng</p></div><div class="table-actions">${button('building-add-room', 'Thêm phòng trong tòa', {id: b.id, cls: 'primary', symbol: 'plus'})}${button('building-assign', 'Gắn phòng đã có', {id: b.id})}</div></div>${b.notes ? `<p class="building-notes">${e(b.notes)}</p>` : ''}<div class="building-filter"><label>Tình trạng phòng<select id="building-availability" class="filter-select">${[['', 'Tất cả phòng'], ...Object.entries(labels)].map(([v, l]) => `<option value="${v}" ${v === availability ? 'selected' : ''}>${l}</option>`).join('')}</select></label><span class="small muted">Phòng trống có thể đang chờ duyệt tin. Chỉ tin đã duyệt được hiển thị cho người tìm trọ.</span></div>`;
      const floors = new Map();
      for (const room of filtered) { if (!floors.has(room.floor)) floors.set(room.floor, []); floors.get(room.floor).push(room); }
      html += filtered.length ? [...floors].sort(([a], [b]) => a - b).map(([floor, group]) => `<section class="building-floor"><h3>Tầng ${floor}<span>${group.length} phòng</span></h3><div class="building-room-grid">${group.sort((a, b) => roomOrder.compare(a.roomNumber, b.roomNumber)).map(roomCard).join('')}</div></section>`).join('') : empty(inBuilding.length ? 'Không có phòng theo bộ lọc này' : 'Tòa nhà chưa có phòng', inBuilding.length ? 'Chọn trạng thái khác để xem các phòng.' : 'Thêm phòng mới hoặc gắn phòng đã có vào tòa nhà.');
      return html + '</section>';
    }
    html += `<div class="building-search"><label for="building-search">Tìm tòa nhà</label><input id="building-search" class="filter-select" type="search" value="${e(query)}" placeholder="Tên tòa, địa chỉ, khu vực…"></div>`;
    if (!found.length) return html + `<div id="building-results">${empty(all.length ? 'Không tìm thấy tòa nhà' : 'Bắt đầu với tòa nhà đầu tiên', all.length ? 'Thử tên hoặc địa chỉ khác.' : 'Thêm tòa nhà, sau đó tạo phòng hoặc gắn các phòng đang có.')}</div>`;
    return html + `<div id="building-results" class="building-grid">${found.map(b => `<article class="panel building-card"><div class="building-card-icon">${ui.icon('building')}</div><h2>${e(b.name)}</h2><p>${e(b.address)}</p><p class="small muted">${e(b.district)} · ${b.floors} tầng${b.demo ? ' · DEMO' : ''}</p><div class="building-counts"><strong>${b.vacant_rooms}<small>Phòng trống</small></strong><span>${b.total_rooms}<small>Tổng số phòng</small></span></div><div class="table-actions">${button('building-open', 'Xem phòng', {id: b.id, cls: 'primary'})}${button('building-open-vacant', 'Xem phòng trống', {id: b.id, cls: 'soft'})}</div></article>`).join('')}</div>`;
  }
  async function action(name, id) {
    if (!name.startsWith('building-') || state.user?.role !== 'landlord') return false;
    if (name === 'building-new') editor();
    else if (name === 'building-list') { selected = ''; availability = ''; renderContent(); }
    else if (name === 'building-open' || name === 'building-open-vacant') { selected = id; availability = name.endsWith('-vacant') ? 'vacant' : ''; renderContent(); }
    else if (name === 'building-edit') editor(building(id));
    else if (name === 'building-add-room') {
      const b = building(id);
      roomEditor({buildingId: id, district: b.district, address: b.address, floor: 1});
    } else if (name === 'building-assign') { selected = id; assignment(); }
    else if (name === 'building-locate') assignment(rooms().find(r => r.id === id));
    else if (name === 'building-delete') {
      const b = building(id);
      if (b.total_rooms) throw new Error('Tòa nhà còn phòng. Hãy chuyển hoặc gỡ phòng khỏi tòa trước khi xóa.');
      openDialog('Xóa tòa nhà trống?', `<p>Bạn muốn xóa <b>${e(b.name)}</b>?</p>`, {form: 'building-delete-form', id, submit: 'Xóa tòa nhà', danger: true});
    }
    return true;
  }
  async function submit(form, body) {
    if (!form.id.startsWith('building-') || state.user?.role !== 'landlord') return false;
    const id = encodeURIComponent(form.dataset.id || '');
    if (form.id === 'building-form') {
      body.floors = Number(body.floors);
      await mutate(() => api(id ? 'PUT' : 'POST', `/landlord/buildings${id ? '/' + id : ''}`, body), 'Đã lưu tòa nhà.');
    } else if (form.id === 'building-location-form') {
      body.floor = Number(body.floor);
      await mutate(() => api('PUT', `/landlord/rooms/${id || encodeURIComponent(body.room_id)}/location`, body), 'Đã cập nhật vị trí phòng.');
    } else if (form.id === 'building-delete-form') {
      await mutate(() => api('DELETE', `/landlord/buildings/${id}`), 'Đã xóa tòa nhà trống.');
    }
    return true;
  }
  function input(event) {
    if (event.target.id === 'building-search') { query = event.target.value; ui.scheduleSearch(event); }
    if (event.target.id === 'building-availability') { availability = event.target.value; renderContent(); }
    if (event.target.name === 'buildingId') {
      const form = event.target.closest('form');
      const b = building(event.target.value);
      for (const key of ['floor', 'roomNumber']) { form.elements[key].disabled = !b; form.elements[key].required = !!b; }
      form.elements.floor.max = b?.floors || 99;
      if (b && Number(form.elements.floor.value) > b.floors) form.elements.floor.value = 1;
    }
  }
  function reset() { selected = ''; query = ''; availability = ''; }
  return {renderPage, action, submit, input, locationFields, reset};
}
