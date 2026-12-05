"""Additional opt-in fictional buildings. Reruns preserve all edits and passwords."""
from contextlib import closing
from datetime import timedelta
import json

from app import now
from database import connect, initialize
from demo_data import demo_id
from demo_rentals import month_before
from rentals import today

BUILDINGS = [
    ('owner1', 'An Phú · Dịch Vọng', 'Cầu Giấy', 'Khu Dịch Vọng, Cầu Giấy, Hà Nội', 3200000),
    ('owner1', 'Bình Minh · Mỹ Đình', 'Nam Từ Liêm', 'Khu Mỹ Đình, Nam Từ Liêm, Hà Nội', 2800000),
    ('owner1', 'Hoa Nắng · Bách Khoa', 'Hai Bà Trưng', 'Khu Bách Khoa, Hai Bà Trưng, Hà Nội', 2600000),
    ('owner1', 'Mộc An · Nhân Chính', 'Thanh Xuân', 'Khu Nhân Chính, Thanh Xuân, Hà Nội', 3500000),
    ('owner2', 'Sen Xanh · Mộ Lao', 'Hà Đông', 'Khu Mộ Lao, Hà Đông, Hà Nội', 2400000),
    ('owner2', 'Gió Tây · Xuân La', 'Tây Hồ', 'Khu Xuân La, Tây Hồ, Hà Nội', 4200000),
]


def seed_buildings(database=None):
    initialize(database)
    added = dict(buildings=0, rooms=0, leases=0, residents=0, invoices=0, payments=0, reviews=0, bookings=0)
    stamp, current = now(), today()
    with closing(connect(database)) as conn, conn:
        inserted = conn.execute("INSERT INTO migrations(name,applied_at) VALUES ('building-demo-v1',%s) ON DUPLICATE KEY UPDATE name=name", (stamp,))
        conn.execute("SELECT name FROM migrations WHERE name='building-demo-v1' FOR UPDATE")
        if not inserted.rowcount:
            return added
        for key in ('owner1', 'owner2', 'student', 'worker'):
            row = conn.execute('SELECT id,email,role FROM users WHERE id=%s', (demo_id(key),)).fetchone()
            expected = {'owner1': 'chutro1', 'owner2': 'chutro2', 'student': 'sinhvien', 'worker': 'nguoilaodong'}[key]
            if not row or row['email'] != expected + '@demo.trohanoi.test' or row['role'] != ('landlord' if key.startswith('owner') else 'tenant'):
                raise ValueError('Expected demo accounts missing. Run demo_data.seed first. No accounts were changed.')

        def insert(table, key, **values):
            identity = demo_id('building-v1-' + key)
            columns = ['id', *values]
            conn.execute(f'INSERT INTO `{table}` ({",".join(f"`{c}`" for c in columns)}) VALUES ({",".join(["%s"] * len(columns))})', (identity, *values.values()))
            added[table.removeprefix('rental_')] += 1
            return identity

        for n, (owner, name, district, address, base_price) in enumerate(BUILDINGS):
            bid = insert('buildings', f'b{n}', owner_id=demo_id(owner), name='[DEMO] ' + name, district=district, address=address, floors=4, notes='DỮ LIỆU DEMO: tòa nhà giả lập, không phải địa chỉ cho thuê thực tế. Có chỗ để xe và khu sinh hoạt chung.', demo=1, created=stamp)
            for index in range(8):
                floor = index // 2 + 1
                number = str(floor * 100 + index % 2 + 1)
                price = base_price + floor * 100000
                rid = insert('rooms', f'b{n}-r{index}', owner_id=demo_id(owner), title=f'[DEMO] Phòng {number} · {name}', district=district, address=address, price=price, area=22 + floor * 2, description='DỮ LIỆU DEMO, không phải tin thuê thực tế. Phòng khép kín có cửa sổ, bếp riêng, điện nước tính theo đồng hồ. Dùng để thử quản lý tòa nhà và tìm phòng.', phone='', features=json.dumps(['Nóng lạnh', 'Chỗ để xe', 'Giờ tự do'] + (['Điều hòa', 'Ban công'] if floor > 2 else []), ensure_ascii=False), available=int(3 <= index < 7), status='pending' if index == 6 else 'approved', sample=0, demo=1, created=stamp)
                conn.execute('INSERT INTO building_rooms(room_id,building_id,room_number,floor) VALUES (%s,%s,%s,%s)', (rid, bid, number, floor))
                if index < 3:
                    who = 'student' if index % 2 == 0 else 'worker'
                    tenant = f'Người thuê {number} · {name} · Demo'
                    start = current - timedelta(days=65 + index * 15)
                    lid = insert('rental_leases', f'b{n}-lease{index}', room_id=rid, tenant_name=tenant, tenant_phone='', start_date=start, end_date=current + timedelta(days=[15, 90, -3][index]), monthly_rent=price, deposit=price, max_occupants=3, notes='DEMO: hồ sơ giả lập để thử thời hạn, người ở và hóa đơn.', created=stamp)
                    conn.execute('INSERT INTO rental_tenant_links(lease_id,user_id,created) VALUES (%s,%s,%s)', (lid, demo_id(who), stamp))
                    for person in range(2):
                        insert('rental_residents', f'b{n}-r{index}-person{person}', lease_id=lid, name=tenant if person == 0 else 'Bạn cùng phòng · Demo', phone='', move_in=start, notes='DEMO, không phải thông tin người thật.')
                    for offset in (1, 0):
                        period = month_before(current, offset).strftime('%Y-%m')
                        due = current + timedelta(days=7) if not offset else current - timedelta(days=20)
                        total = price + 40 * 3500 + 3 * 20000 + 80000
                        iid = insert('rental_invoices', f'b{n}-r{index}-invoice{offset}', lease_id=lid, period=period, due_date=due, rent=price, electricity_units=40, electricity_rate=3500, water_units=3, water_rate=20000, service_fee=80000, total=total, notes='DEMO: hóa đơn minh họa. Không chuyển tiền thật.', created=stamp)
                        if offset:
                            insert('rental_payments', f'b{n}-r{index}-payment', invoice_id=iid, amount=total if index != 1 else total // 2, paid_on=current - timedelta(days=21), method='cash', reference='DEMO: phiếu thu giả lập.', request_key=f'building-demo-b{n}-r{index}', created=stamp)
                elif index in (3, 4):
                    insert('reviews', f'b{n}-r{index}-review', user_id=demo_id('student' if index == 3 else 'worker'), room_id=rid, stars=4 + n % 2, comment='DEMO: phòng thoáng, khu vực đi lại thuận tiện, chỗ để xe rộng.', created=stamp)
                    if index == 3:
                        insert('bookings', f'b{n}-booking', user_id=demo_id('worker'), room_id=rid, scheduled=(current + timedelta(days=3)).isoformat() + 'T09:00:00+07:00', message='DEMO: lịch hẹn xem phòng trong tòa nhà.', phone='', created=stamp)
    return added


if __name__ == '__main__':
    print('Added fictional building data:', seed_buildings())
