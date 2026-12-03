"""Fictional fixtures. IDs are stable; reruns never reset passwords or user edits."""
from contextlib import closing
from datetime import datetime, timedelta, timezone
import hashlib
import json

from app import password_hash
from database import connect, initialize

DEMO_PASSWORD = 'DemoTro@2026!'
ACCOUNTS = [
    ('admin', 'admin@demo.trohanoi.test', 'Quản trị Demo', 'admin'),
    ('owner1', 'chutro1@demo.trohanoi.test', 'Chủ trọ Minh • Demo', 'landlord'),
    ('owner2', 'chutro2@demo.trohanoi.test', 'Chủ trọ Lan • Demo', 'landlord'),
    ('student', 'sinhvien@demo.trohanoi.test', 'Sinh viên An • Demo', 'tenant'),
    ('worker', 'nguoilaodong@demo.trohanoi.test', 'Người lao động Bình • Demo', 'tenant'),
]
ROOMS = [
    ('r1', 'owner1', 'Studio có ban công tại Dịch Vọng', 'Cầu Giấy', 'Khu vực Dịch Vọng, Cầu Giấy, Hà Nội', 3800000, 28, ['Điều hòa', 'Nóng lạnh', 'Ban công', 'Giờ tự do'], 'approved', True),
    ('r2', 'owner1', 'Phòng khép kín gần Bách Khoa', 'Hai Bà Trưng', 'Khu vực Bách Khoa, Hai Bà Trưng, Hà Nội', 2600000, 22, ['Nóng lạnh', 'Chỗ để xe'], 'approved', True),
    ('r3', 'owner1', 'Căn hộ mini đầy đủ nội thất', 'Thanh Xuân', 'Khu vực Nhân Chính, Thanh Xuân, Hà Nội', 4500000, 35, ['Điều hòa', 'Nóng lạnh', 'Nội thất', 'Chỗ để xe'], 'approved', True),
    ('r4', 'owner2', 'Phòng sáng thoáng tại Mộ Lao', 'Hà Đông', 'Khu vực Mộ Lao, Hà Đông, Hà Nội', 2300000, 24, ['Chỗ để xe', 'Giờ tự do', 'Ban công'], 'approved', True),
    ('r5', 'owner2', 'Studio gần khu vực Hồ Tây', 'Tây Hồ', 'Khu vực Xuân La, Tây Hồ, Hà Nội', 5200000, 32, ['Điều hòa', 'Nội thất', 'Ban công'], 'approved', True),
    ('r6', 'owner1', 'Phòng giá tốt tại Mỹ Đình', 'Nam Từ Liêm', 'Khu vực Mỹ Đình, Nam Từ Liêm, Hà Nội', 2800000, 25, ['Nóng lạnh', 'Chỗ để xe', 'Giờ tự do'], 'approved', True),
    ('r7', 'owner2', 'Phòng riêng có bếp tại Long Biên', 'Long Biên', 'Khu vực Ngọc Lâm, Long Biên, Hà Nội', 3100000, 30, ['Điều hòa', 'Nóng lạnh', 'Chỗ để xe'], 'approved', True),
    ('r8', 'owner2', 'Phòng hai người tại Đống Đa', 'Đống Đa', 'Khu vực Láng Hạ, Đống Đa, Hà Nội', 3400000, 27, ['Điều hòa', 'Giờ tự do'], 'approved', False),
    ('r9', 'owner1', 'Phòng mới đang chờ duyệt', 'Bắc Từ Liêm', 'Khu vực Cổ Nhuế, Bắc Từ Liêm, Hà Nội', 2700000, 23, ['Nóng lạnh', 'Chỗ để xe'], 'pending', True),
    ('r10', 'owner2', 'Studio mới gửi duyệt', 'Hoàng Mai', 'Khu vực Định Công, Hoàng Mai, Hà Nội', 3600000, 29, ['Điều hòa', 'Nội thất'], 'pending', True),
    ('r11', 'owner1', 'Tin cần bổ sung mô tả chi phí', 'Ba Đình', 'Khu vực Kim Mã, Ba Đình, Hà Nội', 4000000, 26, ['Điều hòa', 'Nóng lạnh'], 'rejected', True),
    ('r12', 'owner2', 'Tin đang được kiểm tra thông tin', 'Hoàn Kiếm', 'Khu vực ngoài đê, Hoàn Kiếm, Hà Nội', 3200000, 20, ['Nóng lạnh'], 'hidden', True),
]


def demo_id(key):
    return hashlib.md5(f'tro-hanoi-demo-v1:{key}'.encode()).hexdigest()


def seed(database=None):
    initialize(database)
    stamp = datetime.now(timezone.utc)
    created = stamp.isoformat()
    added = dict(users=0, rooms=0, reviews=0, bookings=0, favorites=0, reports=0)
    with closing(connect(database)) as conn:
        with conn:
            # Serialize concurrent seed commands; no delete, replace or password reset.
            conn.execute("INSERT INTO migrations(name,applied_at) VALUES ('demo-fixtures-v1',%s) ON DUPLICATE KEY UPDATE name=name", (created,))
            conn.execute("SELECT name FROM migrations WHERE name='demo-fixtures-v1' FOR UPDATE")

            def insert(table, key, values):
                if conn.execute(f'SELECT id FROM `{table}` WHERE id=%s', (demo_id(key),)).fetchone():
                    return
                record = {'id': demo_id(key), **values}
                columns = ','.join(f'`{c}`' for c in record)
                conn.execute(f'INSERT INTO `{table}` ({columns}) VALUES ({",".join(["%s"] * len(record))})', tuple(record.values()))
                added[table] += 1

            for key, email, name, role in ACCOUNTS:
                existing = conn.execute('SELECT id FROM users WHERE email=%s', (email,)).fetchone()
                if existing and existing['id'] != demo_id(key):
                    raise ValueError(f'Demo email collision: {email}. Existing account was not modified.')
                insert('users', key, dict(email=email, name=name, phone='', password=password_hash(DEMO_PASSWORD), role=role, created=created))
            for key, owner, title, district, address, price, area, features, status, available in ROOMS:
                insert('rooms', key, dict(owner_id=demo_id(owner), title=f'[DEMO] {title}', district=district, address=address, price=price, area=area, description='DỮ LIỆU DEMO, không phải tin cho thuê thực tế. Phòng khép kín, có góc bếp riêng. Chi phí điện, nước và tiền cọc chỉ là nội dung minh họa để thử chức năng ứng dụng.', phone='', features=json.dumps(features, ensure_ascii=False), available=int(available), status=status, reason='Demo: cần bổ sung hoặc xác minh thông tin.' if status in ('rejected', 'hidden') else '', sample=0, demo=1, created=created))
            for n, (who, room, stars, comment, reply, hidden) in enumerate([
                ('student', 'r1', 5, 'Demo: phòng sáng, bố trí hợp lý và có ban công.', 'Demo: cảm ơn bạn đã chia sẻ.', 0),
                ('worker', 'r1', 4, 'Demo: không gian ổn, chỗ để xe cần rộng hơn.', '', 0),
                ('student', 'r2', 4, 'Demo: phù hợp sinh viên, khu vực đi lại thuận tiện.', '', 0),
                ('worker', 'r3', 5, 'Demo: nội thất tiện nghi, phòng rộng và sạch.', 'Demo: rất vui vì bạn hài lòng.', 0),
                ('student', 'r4', 3, 'Demo: mức giá hợp lý, cần kiểm tra cách âm.', '', 0),
                ('worker', 'r5', 4, 'Demo: nhiều ánh sáng và không khí thoáng.', '', 0),
                ('student', 'r6', 4, 'Demo: giờ giấc linh hoạt, phù hợp lịch học.', '', 0),
                ('worker', 'r7', 2, 'Demo: đánh giá bị ẩn để thử luồng kiểm duyệt.', '', 1),
            ]):
                insert('reviews', f'review{n}', dict(user_id=demo_id(who), room_id=demo_id(room), stars=stars, comment=comment, reply=reply, hidden=hidden, created=created))
            for n, (who, room, status, days) in enumerate([('student', 'r1', 'pending', 2), ('worker', 'r3', 'confirmed', 3), ('student', 'r4', 'completed', -3), ('worker', 'r6', 'cancelled', -1)]):
                insert('bookings', f'booking{n}', dict(user_id=demo_id(who), room_id=demo_id(room), scheduled=(stamp + timedelta(days=days)).isoformat(), message='DEMO: lịch xem phòng giả lập, không liên hệ người thật.', phone='', status=status, created=created))
            for who, room in [('student', 'r1'), ('student', 'r2'), ('worker', 'r3'), ('worker', 'r5')]:
                if not conn.execute('SELECT user_id FROM favorites WHERE user_id=%s AND room_id=%s', (demo_id(who), demo_id(room))).fetchone():
                    conn.execute('INSERT INTO favorites VALUES (%s,%s)', (demo_id(who), demo_id(room)))
                    added['favorites'] += 1
            for n, (room, state) in enumerate([('r7', 'open'), ('r12', 'resolved')]):
                insert('reports', f'report{n}', dict(user_id=demo_id('student'), room_id=demo_id(room), reason='DEMO: cần kiểm tra thông tin mô tả và chi phí.', status=state, resolution='Demo: đã ẩn tin để kiểm tra.' if state == 'resolved' else '', created=created))
    return added


if __name__ == '__main__':
    print('Added demo records:', seed())
    print('Demo accounts are listed in Backend/README.md. They are for local development only.')
