"""Opt-in fictional rental/billing fixtures. Never reset edits or account passwords."""
from contextlib import closing
from datetime import date, timedelta

from database import connect, initialize
from demo_data import demo_id, seed
from rentals import today
from app import now


def month_before(current, offset):
    serial = current.year * 12 + current.month - 1 - offset
    return date(serial // 12, serial % 12 + 1, 1)


def seed_rentals(database=None):
    initialize(database)
    added = dict(rooms=0, leases=0, residents=0, invoices=0, payments=0, links=0, skipped=0)
    stamp = now()
    current = today()
    with closing(connect(database)) as conn:
        with conn:
            inserted = conn.execute("INSERT INTO migrations(name,applied_at) VALUES ('rental-demo-v1',%s) ON DUPLICATE KEY UPDATE name=name", (stamp,))
            conn.execute("SELECT name FROM migrations WHERE name='rental-demo-v1' FOR UPDATE")
            if not inserted.rowcount:
                return added
            for key, email, role in [('student', 'sinhvien@demo.trohanoi.test', 'tenant'), ('worker', 'nguoilaodong@demo.trohanoi.test', 'tenant'), ('owner1', 'chutro1@demo.trohanoi.test', 'landlord'), ('owner2', 'chutro2@demo.trohanoi.test', 'landlord')]:
                user = conn.execute('SELECT * FROM users WHERE id=%s', (demo_id(key),)).fetchone()
                if not user or user['email'] != email or user['role'] != role:
                    raise ValueError('Expected demo accounts not found. Run demo_data.py first; existing accounts were not modified.')
            for room_key, owner, tenant, expires, eu, wu, fee in [('r1', 'owner1', 'student', 20, 45, 3, 80000), ('r4', 'owner2', 'worker', 90, 35, 2, 60000)]:
                base = conn.execute('SELECT * FROM rooms WHERE id=%s', (demo_id(room_key),)).fetchone()
                if not base or not base['demo'] or base['owner_id'] != demo_id(owner):
                    raise ValueError('Demo room identity/ownership mismatch; no records were changed.')
                room_id = demo_id(f'billing-room-v1-{room_key}')
                room = conn.execute('SELECT * FROM rooms WHERE id=%s FOR UPDATE', (room_id,)).fetchone()
                if not room:
                    conn.execute("INSERT INTO rooms(id,owner_id,title,district,address,price,area,description,phone,features,available,status,reason,sample,demo,created) VALUES (%s,%s,%s,%s,%s,%s,%s,%s,'',%s,0,'approved','',0,1,%s)", (room_id, demo_id(owner), '[DEMO] Phòng đối chiếu hóa đơn - ' + ('Sinh viên' if tenant == 'student' else 'Người lao động'), base['district'], base['address'], base['price'], base['area'], 'DEMO: phòng riêng để thử xem hóa đơn trên app, không phải thông tin cho thuê thực tế.', base['features'], stamp))
                    added['rooms'] += 1
                    room = conn.execute('SELECT * FROM rooms WHERE id=%s', (room_id,)).fetchone()
                if not room['demo'] or room['owner_id'] != demo_id(owner):
                    raise ValueError('Billing demo room ownership mismatch; no records were changed.')
                if conn.execute("SELECT id FROM rental_leases WHERE room_id=%s AND status='active'", (room['id'],)).fetchone():
                    added['skipped'] += 1
                    continue
                lease_id = demo_id(f'rental-v1-{room_key}')
                name = 'Sinh viên An • Demo' if tenant == 'student' else 'Người lao động Bình • Demo'
                start = current - timedelta(days=100)
                previous_end = conn.execute('SELECT MAX(actual_end_date) FROM rental_leases WHERE room_id=%s', (room['id'],)).fetchone()[0]
                if previous_end and previous_end > start:
                    added['skipped'] += 1
                    continue
                conn.execute('INSERT INTO rental_leases(id,room_id,tenant_name,tenant_phone,start_date,end_date,monthly_rent,deposit,max_occupants,notes,created) VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)', (lease_id, room['id'], name, '', start, current + timedelta(days=expires), room['price'], room['price'], 3, 'DEMO: hồ sơ thuê giả lập để thử kiểm tra hóa đơn trên app.', stamp))
                conn.execute('INSERT INTO rental_tenant_links(lease_id,user_id,created) VALUES (%s,%s,%s)', (lease_id, demo_id(tenant), stamp))
                added['leases'] += 1
                added['links'] += 1
                people = [name, 'Bạn ở cùng • Demo'] if tenant == 'student' else [name]
                for index, person in enumerate(people):
                    conn.execute('INSERT INTO rental_residents(id,lease_id,name,phone,move_in,notes) VALUES (%s,%s,%s,%s,%s,%s)', (demo_id(f'rental-person-{room_key}-{index}'), lease_id, person, '', start, 'DEMO: không phải thông tin người thật.'))
                    added['residents'] += 1
                conn.execute('UPDATE rooms SET available=0 WHERE id=%s', (room['id'],))
                for offset in (2, 1, 0):
                    period = month_before(current, offset).strftime('%Y-%m')
                    invoice_id = demo_id(f'rental-invoice-{room_key}-{offset}')
                    due = current + timedelta(days=7) if offset == 0 else date.fromisoformat(period + '-10')
                    total = room['price'] + eu * 3500 + wu * 20000 + fee
                    conn.execute('INSERT INTO rental_invoices(id,lease_id,period,due_date,rent,electricity_units,electricity_rate,water_units,water_rate,service_fee,discount,total,notes,created) VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)', (invoice_id, lease_id, period, due, room['price'], eu, 3500, wu, 20000, fee, 0, total, 'DEMO: hóa đơn giả lập. Không chuyển tiền thật theo dữ liệu này.', stamp))
                    added['invoices'] += 1
                    if offset:
                        conn.execute('INSERT INTO rental_payments(id,invoice_id,amount,paid_on,method,reference,request_key,created) VALUES (%s,%s,%s,%s,%s,%s,%s,%s)', (demo_id(f'rental-payment-{room_key}-{offset}'), invoice_id, total if offset == 2 else total // 2, due - timedelta(days=1), 'transfer' if offset == 2 else 'cash', 'DEMO: phiếu thu giả lập, không phải giao dịch thật.', f'demo-payment-{room_key}-{offset}-v1', stamp))
                        added['payments'] += 1
    return added


if __name__ == '__main__':
    print('Base demo added:', seed())
    print('Rental demo added:', seed_rentals())
