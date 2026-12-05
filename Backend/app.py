"""Multi-user API. Run behind an HTTPS reverse proxy outside local development."""
import argparse
from contextlib import closing
import getpass
import hashlib
import hmac
import json
import os
from pathlib import Path
import re
import secrets
from database import connect, initialize, IntegrityError
import time
from datetime import datetime, timezone, timedelta

from flask import Flask, g, jsonify, request
from werkzeug.exceptions import HTTPException

ROOT = Path(__file__).resolve().parent
DISTRICTS = ['Ba Đình', 'Hoàn Kiếm', 'Tây Hồ', 'Long Biên', 'Cầu Giấy', 'Đống Đa', 'Hai Bà Trưng', 'Hoàng Mai', 'Thanh Xuân', 'Hà Đông', 'Bắc Từ Liêm', 'Nam Từ Liêm']
FEATURES = ['Điều hòa', 'Nóng lạnh', 'Nội thất', 'Chỗ để xe', 'Ban công', 'Giờ tự do']


class ApiError(Exception):
    def __init__(self, message, code=400):
        self.message, self.code = message, code


def now():
    return datetime.now(timezone.utc).isoformat()


def uid():
    return secrets.token_hex(16)


def password_hash(password, salt=None):
    salt = salt or secrets.token_hex(16)
    value = hashlib.scrypt(password.encode(), salt=bytes.fromhex(salt), n=32768, r=8, p=1, maxmem=67108864).hex()
    return f'{salt}:{value}'


def valid_password(value):
    if not isinstance(value, str) or not 10 <= len(value) <= 128:
        raise ApiError('Mật khẩu cần từ 10 đến 128 ký tự.')
    return value


def text(data, key, minimum=1, maximum=200):
    value = data.get(key)
    if not isinstance(value, str) or not minimum <= len(value.strip()) <= maximum:
        raise ApiError(f'Thông tin {key} cần từ {minimum} đến {maximum} ký tự.')
    return value.strip()


def phone_value(data):
    value = text(data, 'phone', 10, 12)
    if not re.fullmatch(r'(0\d{9}|\+84\d{9})', value):
        raise ApiError('Số điện thoại không hợp lệ.')
    return value


def public_user(row):
    return {k: row[k] for k in ('id', 'email', 'name', 'phone', 'role', 'blocked')}


def create_app(database=None):
    app = Flask(__name__)
    app.config.update(DATABASE=database or os.environ.get('MYSQL_DATABASE', 'tro_hanoi'), MAX_CONTENT_LENGTH=65536)

    def db():
        if 'db' not in g:
            g.db = connect(app.config['DATABASE'])
        return g.db

    @app.teardown_appcontext
    def close(_error):
        conn = g.pop('db', None)
        if conn is not None:
            conn.close()

    initialize(app.config['DATABASE'])

    def data():
        value = request.get_json(silent=True)
        if not isinstance(value, dict):
            raise ApiError('Dữ liệu JSON không hợp lệ.')
        return value

    def user(*roles):
        token = request.headers.get('Authorization', '').removeprefix('Bearer ')
        row = db().execute('SELECT u.* FROM users u JOIN sessions s ON s.user_id=u.id WHERE s.token_hash=%s AND s.expires>%s', (hashlib.sha256(token.encode()).hexdigest(), time.time())).fetchone()
        if row is None or row['blocked']:
            raise ApiError('Phiên đăng nhập hết hạn hoặc tài khoản đã bị khóa.', 401)
        if roles and row['role'] not in roles:
            raise ApiError('Bạn không có quyền thực hiện thao tác này.', 403)
        return row

    def room_row(room_id):
        row = db().execute('SELECT r.*,br.building_id,br.room_number,br.floor,b.name AS building_name,b.address AS building_address,b.district AS building_district FROM rooms r LEFT JOIN building_rooms br ON br.room_id=r.id LEFT JOIN buildings b ON b.id=br.building_id WHERE r.id=%s', (room_id,)).fetchone()
        if row is None:
            raise ApiError('Không tìm thấy phòng.', 404)
        return row

    def visible(row):
        owner = db().execute('SELECT blocked FROM users WHERE id=%s', (row['owner_id'],)).fetchone()
        return row['status'] == 'approved' and (owner is None or not owner['blocked'])

    def may_read(row, actor):
        if not visible(row) and actor['role'] != 'admin' and row['owner_id'] != actor['id']:
            raise ApiError('Tin này chưa được duyệt hoặc đã bị ẩn.', 404)

    def room_json(row):
        rating = {'score': row['_rating'], 'total': row['_review_count']} if '_rating' in row else db().execute('SELECT AVG(r.stars * 1.0) score, COUNT(*) total FROM reviews r JOIN users u ON u.id=r.user_id WHERE r.room_id=%s AND r.hidden=0 AND u.blocked=0', (row['id'],)).fetchone()
        return {'buildingAddress': row.get('building_address') or '', 'buildingDistrict': row.get('building_district') or '', 'buildingId': row.get('building_id') or '', 'buildingName': row.get('building_name') or '', 'roomNumber': row.get('room_number') or '', 'floor': row.get('floor'), 'id': row['id'], 'ownerId': row['owner_id'] or '', 'title': row['title'], 'district': row['district'], 'address': row['address'], 'price': row['price'], 'area': row['area'], 'description': row['description'], 'phone': row['phone'], 'features': json.loads(row['features']), 'available': bool(row['available']), 'owned': not bool(row['sample']), 'sample': bool(row['sample']), 'demo': bool(row['demo']), 'status': row['status'], 'reason': row['reason'], 'rating': float(rating['score'] or 0), 'reviewCount': rating['total']}

    def room_fields(payload):
        title = text(payload, 'title', 5, 100)
        district = text(payload, 'district')
        if district not in DISTRICTS:
            raise ApiError('Khu vực không hợp lệ.')
        address = text(payload, 'address', 5, 200)
        description = text(payload, 'description', 10, 3000)
        phone = phone_value(payload)
        price, area = payload.get('price'), payload.get('area')
        if type(price) is not int or not 100000 <= price <= 100000000:
            raise ApiError('Giá phải từ 100.000 đến 100.000.000 đồng.')
        if type(area) is not int or not 5 <= area <= 1000:
            raise ApiError('Diện tích phải từ 5 đến 1.000 m².')
        features = payload.get('features', [])
        if not isinstance(features, list) or len(features) > 6 or any(f not in FEATURES for f in features):
            raise ApiError('Tiện ích không hợp lệ.')
        available = payload.get('available', True)
        if type(available) is not bool:
            raise ApiError('Tình trạng phòng không hợp lệ.')
        return title, district, address, price, area, description, phone, json.dumps(list(dict.fromkeys(features)), ensure_ascii=False), int(available)

    def audit(actor, action, target):
        db().execute('INSERT INTO audit(actor,action,target,created) VALUES (%s,%s,%s,%s)', (actor['id'], action, target, now()))

    from community import register_community
    community = register_community(app, db, user, data, text, uid, audit, ApiError)

    from buildings import register_buildings
    assign_room_location = register_buildings(app, db, user, data, text, uid, now, ApiError, DISTRICTS, audit, community.enqueue)

    def limit_auth():
        # Shared by worker threads via MySQL; no trusting client forwarded-IP headers.
        key = f'{request.remote_addr}:{request.path}'
        stamp = time.time()
        db().execute('DELETE FROM attempts WHERE started<%s', (stamp - 900,))
        db().execute('INSERT INTO attempts(`key`,count,started) VALUES (%s,1,%s) ON DUPLICATE KEY UPDATE count=count+1', (key, stamp))
        count = db().execute('SELECT count FROM attempts WHERE `key`=%s', (key,)).fetchone()['count']
        db().commit()
        if count > 30:
            raise ApiError('Quá nhiều lần thử. Vui lòng thử lại sau 15 phút.', 429)

    def session(actor):
        token = secrets.token_urlsafe(32)
        db().execute('DELETE FROM sessions WHERE expires<%s', (time.time(),))
        db().execute('INSERT INTO sessions VALUES (%s,%s,%s)', (hashlib.sha256(token.encode()).hexdigest(), actor['id'], time.time() + 7 * 86400))
        db().commit()
        return jsonify(token=token, user=public_user(actor))

    @app.errorhandler(ApiError)
    def api_error(error):
        return jsonify(error=error.message), error.code

    @app.errorhandler(HTTPException)
    def http_error(error):
        return jsonify(error='Yêu cầu không hợp lệ hoặc đường dẫn không tồn tại.'), error.code

    @app.errorhandler(Exception)
    def unexpected(error):
        app.logger.exception('Request failed')
        return jsonify(error='Máy chủ gặp lỗi. Vui lòng thử lại.'), 500

    @app.after_request
    def headers(response):
        response.headers['Cache-Control'] = 'no-store'
        response.headers['X-Content-Type-Options'] = 'nosniff'
        return response

    @app.get('/health')
    def health():
        db().execute('SELECT 1')
        return jsonify(status='ok', database=db().engine)

    @app.post('/auth/register')
    def register():
        limit_auth()
        payload = data()
        role = payload.get('role')
        if role not in ('tenant', 'landlord'):
            raise ApiError('Chỉ được đăng ký người tìm trọ hoặc chủ trọ.')
        email = text(payload, 'email', 5, 254).lower()
        if not re.fullmatch(r'[^\s@]+@[^\s@]+\.[^\s@]+', email):
            raise ApiError('Email không hợp lệ.')
        name, phone = text(payload, 'name', 2, 80), phone_value(payload)
        hashed = password_hash(valid_password(payload.get('password')))
        identity = uid()
        try:
            db().execute('INSERT INTO users(id,email,name,phone,password,role,created) VALUES (%s,%s,%s,%s,%s,%s,%s)', (identity, email, name, phone, hashed, role, now()))
            db().commit()
        except IntegrityError:
            raise ApiError('Email này đã được đăng ký.', 409)
        return session(db().execute('SELECT * FROM users WHERE id=%s', (identity,)).fetchone())

    @app.post('/auth/web-login')
    @app.post('/auth/login')
    def login():
        limit_auth()
        payload = data()
        email = text(payload, 'email', 1, 254).lower()
        password = text(payload, 'password', 1, 128) if not isinstance(payload.get('password'), str) else payload['password']
        if len(password) > 128:
            raise ApiError('Email hoặc mật khẩu không đúng.', 401)
        actor = db().execute('SELECT * FROM users WHERE email=%s', (email,)).fetchone()
        expected = actor['password'] if actor else password_hash('invalid-password', '00' * 16)
        matched = hmac.compare_digest(password_hash(password, expected.split(':')[0]), expected)
        if not actor or not matched or actor['blocked']:
            raise ApiError('Email/mật khẩu không đúng hoặc tài khoản đã bị khóa.', 401)
        if request.path == '/auth/web-login' and actor['role'] not in ('admin', 'landlord'):
            raise ApiError('Trang quản lý chỉ dành cho quản trị viên và chủ trọ. Vui lòng dùng ứng dụng để tìm phòng.', 403)
        return session(actor)

    @app.get('/me')
    def me():
        return jsonify(public_user(user()))

    @app.put('/me')
    def update_me():
        actor, payload = user(), data()
        db().execute('UPDATE users SET name=%s,phone=%s WHERE id=%s', (text(payload, 'name', 2, 80), phone_value(payload), actor['id']))
        db().commit()
        return jsonify(public_user(db().execute('SELECT * FROM users WHERE id=%s', (actor['id'],)).fetchone()))

    @app.post('/auth/password')
    def change_password():
        actor, payload = user(), data()
        old = valid_password(payload.get('currentPassword'))
        if not hmac.compare_digest(password_hash(old, actor['password'].split(':')[0]), actor['password']):
            raise ApiError('Mật khẩu hiện tại không đúng.')
        hashed = password_hash(valid_password(payload.get('newPassword')))
        db().execute('UPDATE users SET password=%s WHERE id=%s', (hashed, actor['id']))
        db().execute('DELETE FROM sessions WHERE user_id=%s', (actor['id'],))
        db().commit()
        return jsonify(ok=True)

    @app.post('/auth/logout')
    def logout():
        token = request.headers.get('Authorization', '').removeprefix('Bearer ')
        db().execute('DELETE FROM sessions WHERE token_hash=%s', (hashlib.sha256(token.encode()).hexdigest(),))
        db().commit()
        return jsonify(ok=True)

    @app.get('/rooms')
    def list_rooms():
        actor = user()
        scope = request.args.get('scope', 'public')
        if scope == 'mine':
            user('landlord')
            condition, arguments = 'r.owner_id=%s', (actor['id'],)
        elif scope == 'all':
            user('admin')
            condition, arguments = '1=1', ()
        else:
            condition, arguments = "r.status='approved' AND (o.id IS NULL OR o.blocked=0)", ()
        rows = db().execute('SELECT r.*,br.building_id,br.room_number,br.floor,b.name AS building_name,b.address AS building_address,b.district AS building_district,COALESCE(v.score,0) AS _rating,COALESCE(v.total,0) AS _review_count FROM rooms r LEFT JOIN building_rooms br ON br.room_id=r.id LEFT JOIN buildings b ON b.id=br.building_id LEFT JOIN users o ON o.id=r.owner_id LEFT JOIN (SELECT rv.room_id,AVG(rv.stars * 1.0) AS score,COUNT(*) AS total FROM reviews rv JOIN users ru ON ru.id=rv.user_id WHERE rv.hidden=0 AND ru.blocked=0 GROUP BY rv.room_id) v ON v.room_id=r.id WHERE ' + condition + ' ORDER BY r.created DESC', arguments).fetchall()
        return jsonify([room_json(r) for r in rows])

    @app.get('/rooms/<room_id>')
    def get_room(room_id):
        actor, row = user(), room_row(room_id)
        may_read(row, actor)
        return jsonify(room_json(row))

    @app.post('/rooms')
    def create_room():
        actor = user('landlord')
        payload, identity = data(), uid()
        fields = room_fields(payload)
        db().execute('INSERT INTO rooms(id,owner_id,title,district,address,price,area,description,phone,features,available,created) VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)', (identity, actor['id'], *fields, now()))
        assign_room_location(identity, actor, payload)
        community.enqueue(actor['id'], 'room', identity, fields[0] + '\n' + fields[5])
        db().commit()
        return jsonify(room_json(room_row(identity))), 201

    @app.put('/rooms/<room_id>')
    def update_room(room_id):
        actor, row = user('landlord'), room_row(room_id)
        if row['owner_id'] != actor['id']:
            raise ApiError('Bạn chỉ được sửa tin của mình.', 403)
        payload = data()
        fields = room_fields(payload)
        guard_rental_availability(room_id, fields[-1])
        db().execute("UPDATE rooms SET title=%s,district=%s,address=%s,price=%s,area=%s,description=%s,phone=%s,features=%s,available=%s,status='pending',reason='' WHERE id=%s", (*fields, room_id))
        assign_room_location(room_id, actor, payload)
        community.enqueue(actor['id'], 'room', room_id, fields[0] + '\n' + fields[5])
        db().commit()
        return jsonify(room_json(room_row(room_id)))

    def guard_rental_availability(room_id, available):
        db().execute('SELECT id FROM rooms WHERE id=%s FOR UPDATE', (room_id,))
        if available and db().execute("SELECT id FROM rental_leases WHERE room_id=%s AND status='active' LIMIT 1", (room_id,)).fetchone():
            raise ApiError('Phòng đang có lượt thuê chưa kết thúc. Hãy thực hiện Trả phòng trước khi mở lại.', 409)

    @app.put('/rooms/<room_id>/availability')
    def update_availability(room_id):
        actor, row = user('landlord'), room_row(room_id)
        if row['owner_id'] != actor['id']:
            raise ApiError('Bạn chỉ được cập nhật phòng của mình.', 403)
        available = data().get('available')
        if type(available) is not bool:
            raise ApiError('Tình trạng phòng không hợp lệ.')
        guard_rental_availability(room_id, available)
        db().execute('UPDATE rooms SET available=%s WHERE id=%s', (int(available), room_id))
        db().commit()
        return jsonify(room_json(room_row(room_id)))

    @app.delete('/rooms/<room_id>')
    def delete_room(room_id):
        actor, row = user('landlord', 'admin'), room_row(room_id)
        if actor['role'] != 'admin' and row['owner_id'] != actor['id']:
            raise ApiError('Bạn chỉ được xóa tin của mình.', 403)
        db().execute('SELECT id FROM rooms WHERE id=%s FOR UPDATE', (room_id,))
        if db().execute('SELECT id FROM rental_leases WHERE room_id=%s LIMIT 1', (room_id,)).fetchone():
            raise ApiError('Phòng đã có lịch sử thuê. Không thể xóa để bảo toàn người ở, hóa đơn và phiếu thu.', 409)
        audit(actor, 'delete-room', room_id)
        db().execute('DELETE FROM rooms WHERE id=%s', (room_id,))
        db().commit()
        return jsonify(ok=True)

    @app.get('/favorites')
    def favorites():
        actor = user('tenant')
        return jsonify([r['room_id'] for r in db().execute('SELECT room_id FROM favorites WHERE user_id=%s', (actor['id'],))])

    @app.put('/favorites/<room_id>')
    def favorite(room_id):
        actor, payload = user('tenant'), data()
        row = room_row(room_id)
        if payload.get('saved') is True:
            may_read(row, actor)
            db().execute('INSERT INTO favorites(user_id,room_id) VALUES (%s,%s) ON DUPLICATE KEY UPDATE user_id=user_id', (actor['id'], room_id))
        elif payload.get('saved') is False:
            db().execute('DELETE FROM favorites WHERE user_id=%s AND room_id=%s', (actor['id'], room_id))
        else:
            raise ApiError('Trạng thái lưu phòng không hợp lệ.')
        db().commit()
        return jsonify(ok=True)

    @app.get('/reviews')
    def reviews():
        actor = user()
        room_id = request.args.get('room')
        if request.args.get('scope') == 'mine':
            user('landlord')
            rows = db().execute('SELECT r.*,u.name,u.blocked,ro.title FROM reviews r JOIN users u ON u.id=r.user_id JOIN rooms ro ON ro.id=r.room_id WHERE ro.owner_id=%s ORDER BY r.created DESC', (actor['id'],)).fetchall()
            return jsonify([dict(r) for r in rows if not r['hidden'] and not r['blocked']])
        if room_id:
            may_read(room_row(room_id), actor)
        elif actor['role'] != 'admin':
            raise ApiError('Cần chọn phòng.', 400)
        rows = db().execute('SELECT r.*,u.name,u.blocked,ro.title FROM reviews r JOIN users u ON u.id=r.user_id JOIN rooms ro ON ro.id=r.room_id WHERE (%s IS NULL OR r.room_id=%s) ORDER BY r.created DESC', (room_id, room_id)).fetchall()
        return jsonify([dict(r) for r in rows if actor['role'] == 'admin' or r['user_id'] == actor['id'] or (not r['hidden'] and not r['blocked'])])

    @app.put('/rooms/<room_id>/review')
    def save_review(room_id):
        actor, payload = user('tenant'), data()
        row = room_row(room_id)
        may_read(row, actor)
        if row['sample']:
            raise ApiError('Không đánh giá tin minh họa.')
        stars = payload.get('stars')
        if type(stars) is not int or not 1 <= stars <= 5:
            raise ApiError('Điểm đánh giá phải từ 1 đến 5.')
        comment = text(payload, 'comment', 10, 1500)
        # An edit never overrides an administrator's hidden flag.
        db().execute('INSERT INTO reviews(id,user_id,room_id,stars,comment,created) VALUES (%s,%s,%s,%s,%s,%s) ON DUPLICATE KEY UPDATE stars=VALUES(stars),comment=VALUES(comment),created=VALUES(created)', (uid(), actor['id'], room_id, stars, comment, now()))
        saved = db().execute('SELECT id FROM reviews WHERE user_id=%s AND room_id=%s', (actor['id'], room_id)).fetchone()
        community.enqueue(actor['id'], 'review', saved['id'], comment)
        db().commit()
        return jsonify(ok=True)

    @app.delete('/reviews/<review_id>')
    def delete_review(review_id):
        actor = user('tenant', 'admin')
        row = db().execute('SELECT * FROM reviews WHERE id=%s', (review_id,)).fetchone()
        if not row:
            raise ApiError('Không tìm thấy đánh giá.', 404)
        if actor['role'] != 'admin' and row['user_id'] != actor['id']:
            raise ApiError('Bạn chỉ được xóa đánh giá của mình.', 403)
        db().execute('DELETE FROM reviews WHERE id=%s', (review_id,))
        db().commit()
        return jsonify(ok=True)

    @app.put('/reviews/<review_id>/reply')
    def reply(review_id):
        actor = user('landlord')
        row = db().execute('SELECT r.id,ro.owner_id FROM reviews r JOIN rooms ro ON ro.id=r.room_id WHERE r.id=%s', (review_id,)).fetchone()
        if row is None or row['owner_id'] != actor['id']:
            raise ApiError('Bạn chỉ được trả lời đánh giá phòng của mình.', 403)
        reply_text = text(data(), 'reply', 1, 1500)
        db().execute('UPDATE reviews SET reply=%s WHERE id=%s', (reply_text, review_id))
        community.enqueue(actor['id'], 'reply', review_id, reply_text)
        db().commit()
        return jsonify(ok=True)

    @app.post('/bookings')
    def create_booking():
        actor, payload = user('tenant'), data()
        room = room_row(text(payload, 'roomId'))
        may_read(room, actor)
        if not room['available'] or room['sample']:
            raise ApiError('Phòng này không nhận lịch hẹn.')
        try:
            scheduled = datetime.fromisoformat(payload.get('scheduled', '').replace('Z', '+00:00'))
            if scheduled.tzinfo is None or not datetime.now(timezone.utc) < scheduled <= datetime.now(timezone.utc) + timedelta(days=180):
                raise ValueError()
        except (ValueError, TypeError, AttributeError):
            raise ApiError('Lịch hẹn cần trong tương lai, không quá 180 ngày.')
        message, phone = text(payload, 'message', 0, 1000), phone_value(payload)
        db().begin()
        db().execute('SELECT id FROM rooms WHERE id=%s FOR UPDATE', (room['id'],))
        existing = db().execute("SELECT id FROM bookings WHERE user_id=%s AND room_id=%s AND status IN ('pending','confirmed')", (actor['id'], room['id'])).fetchone()
        if existing:
            raise ApiError('Bạn đã có lịch hẹn đang chờ hoặc đã xác nhận cho phòng này.', 409)
        db().execute('INSERT INTO bookings(id,user_id,room_id,scheduled,message,phone,created) VALUES (%s,%s,%s,%s,%s,%s,%s)', (uid(), actor['id'], room['id'], scheduled.astimezone(timezone.utc).isoformat(), message, phone, now()))
        db().commit()
        return jsonify(ok=True), 201

    @app.get('/bookings')
    def bookings():
        actor = user()
        condition = '1=1' if actor['role'] == 'admin' else 'b.user_id=%s' if actor['role'] == 'tenant' else 'r.owner_id=%s'
        rows = db().execute('SELECT b.*,r.title,r.owner_id,u.name FROM bookings b JOIN rooms r ON r.id=b.room_id JOIN users u ON u.id=b.user_id WHERE ' + condition + ' ORDER BY b.scheduled DESC', () if actor['role'] == 'admin' else (actor['id'],)).fetchall()
        return jsonify([dict(r) for r in rows])

    @app.put('/bookings/<booking_id>')
    def update_booking(booking_id):
        actor, payload = user('tenant', 'landlord'), data()
        row = db().execute('SELECT b.*,r.owner_id FROM bookings b JOIN rooms r ON r.id=b.room_id WHERE b.id=%s', (booking_id,)).fetchone()
        if row is None:
            raise ApiError('Không tìm thấy lịch hẹn.', 404)
        state = payload.get('status')
        allowed = False
        if actor['role'] == 'tenant' and row['user_id'] == actor['id']:
            allowed = state == 'cancelled' and row['status'] in ('pending', 'confirmed')
        if actor['role'] == 'landlord' and row['owner_id'] == actor['id']:
            allowed = (row['status'] == 'pending' and state in ('confirmed', 'rejected')) or (row['status'] == 'confirmed' and state in ('completed', 'cancelled'))
        if not allowed:
            raise ApiError('Không được thay đổi lịch hẹn theo trạng thái này.', 403)
        cursor = db().execute('UPDATE bookings SET status=%s WHERE id=%s AND status=%s', (state, booking_id, row['status']))
        if cursor.rowcount != 1:
            raise ApiError('Lịch hẹn vừa thay đổi. Hãy tải lại.', 409)
        db().commit()
        return jsonify(ok=True)

    @app.post('/reports')
    def report():
        actor, payload = user('tenant', 'landlord'), data()
        row = room_row(text(payload, 'roomId'))
        may_read(row, actor)
        reason = text(payload, 'reason', 10, 1500)
        db().begin()
        db().execute('SELECT id FROM rooms WHERE id=%s FOR UPDATE', (row['id'],))
        if db().execute("SELECT id FROM reports WHERE user_id=%s AND room_id=%s AND status='open'", (actor['id'], row['id'])).fetchone():
            raise ApiError('Báo cáo của bạn về phòng này đang được xử lý.', 409)
        db().execute('INSERT INTO reports(id,user_id,room_id,reason,created) VALUES (%s,%s,%s,%s,%s)', (uid(), actor['id'], row['id'], reason, now()))
        db().commit()
        return jsonify(ok=True), 201

    @app.get('/reports')
    def reports():
        actor = user()
        rows = db().execute('SELECT p.*,r.title,u.name FROM reports p JOIN rooms r ON r.id=p.room_id JOIN users u ON u.id=p.user_id ' + ('' if actor['role'] == 'admin' else 'WHERE p.user_id=%s ') + 'ORDER BY p.created DESC', () if actor['role'] == 'admin' else (actor['id'],)).fetchall()
        return jsonify([dict(r) for r in rows])

    @app.get('/admin/users')
    def users():
        user('admin')
        return jsonify([public_user(r) for r in db().execute('SELECT * FROM users ORDER BY created DESC')])

    @app.put('/admin/users/<user_id>')
    def block_user(user_id):
        actor, payload = user('admin'), data()
        target = db().execute('SELECT * FROM users WHERE id=%s', (user_id,)).fetchone()
        if not target:
            raise ApiError('Không tìm thấy tài khoản.', 404)
        if target['role'] == 'admin':
            raise ApiError('Không được khóa tài khoản quản trị trong ứng dụng.', 403)
        if type(payload.get('blocked')) is not bool:
            raise ApiError('Trạng thái tài khoản không hợp lệ.')
        db().execute('UPDATE users SET blocked=%s WHERE id=%s', (int(payload['blocked']), user_id))
        if payload['blocked']:
            db().execute('DELETE FROM sessions WHERE user_id=%s', (user_id,))
        audit(actor, 'block-user' if payload['blocked'] else 'unblock-user', user_id)
        db().commit()
        return jsonify(ok=True)

    @app.put('/admin/rooms/<room_id>')
    def moderate_room(room_id):
        actor, payload = user('admin'), data()
        room_row(room_id)
        state = payload.get('status')
        if state not in ('approved', 'rejected', 'hidden'):
            raise ApiError('Trạng thái duyệt không hợp lệ.')
        reason = text(payload, 'reason', 0 if state == 'approved' else 5, 500)
        db().execute('UPDATE rooms SET status=%s,reason=%s WHERE id=%s', (state, reason, room_id))
        audit(actor, f'room-{state}', room_id)
        db().commit()
        return jsonify(ok=True)

    @app.put('/admin/reviews/<review_id>')
    def moderate_review(review_id):
        actor, payload = user('admin'), data()
        if type(payload.get('hidden')) is not bool:
            raise ApiError('Trạng thái đánh giá không hợp lệ.')
        cursor = db().execute('UPDATE reviews SET hidden=%s WHERE id=%s', (int(payload['hidden']), review_id))
        if not cursor.rowcount:
            raise ApiError('Không tìm thấy đánh giá.', 404)
        audit(actor, 'hide-review' if payload['hidden'] else 'show-review', review_id)
        db().commit()
        return jsonify(ok=True)

    @app.put('/admin/reports/<report_id>')
    def resolve_report(report_id):
        actor, payload = user('admin'), data()
        resolution = text(payload, 'resolution', 5, 1500)
        cursor = db().execute("UPDATE reports SET status='resolved',resolution=%s WHERE id=%s AND status='open'", (resolution, report_id))
        if not cursor.rowcount:
            raise ApiError('Báo cáo không tồn tại hoặc đã xử lý.', 409)
        audit(actor, 'resolve-report', report_id)
        db().commit()
        return jsonify(ok=True)

    @app.get('/admin/stats')
    def stats():
        user('admin')
        return jsonify(users=db().execute('SELECT COUNT(*) FROM users').fetchone()[0], rooms=db().execute('SELECT COUNT(*) FROM rooms').fetchone()[0], pending=db().execute("SELECT COUNT(*) FROM rooms WHERE status='pending'").fetchone()[0], reports=db().execute("SELECT COUNT(*) FROM reports WHERE status='open'").fetchone()[0])

    from web_portal import register_web
    register_web(app)
    from tenant_assistant import register_assistant
    register_assistant(app, db, user, data, text, ApiError, DISTRICTS, FEATURES)
    from rentals import register_rentals
    register_rentals(app, db, user, data, text, uid, now, ApiError)
    return app


def create_admin(app, email, name, password):
    email = email.strip().lower()
    if not re.fullmatch(r'[^\s@]+@[^\s@]+\.[^\s@]+', email) or not name.strip():
        raise ApiError('Email hoặc tên quản trị không hợp lệ.')
    with closing(connect(app.config['DATABASE'])) as conn:
        with conn:
            conn.execute('INSERT INTO users(id,email,name,password,role,created) VALUES (%s,%s,%s,%s,%s,%s)', (uid(), email, name.strip(), password_hash(valid_password(password)), 'admin', now()))


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('command', choices=['serve', 'create-admin'], nargs='?', default='serve')
    parser.add_argument('--host', default='127.0.0.1')
    parser.add_argument('--port', type=int, default=8000)
    args = parser.parse_args()
    application = create_app()
    if args.command == 'create-admin':
        email = input('Email admin: ')
        name = input('Ten hien thi: ')
        password = getpass.getpass('Mat khau (toi thieu 10 ky tu): ')
        if password != getpass.getpass('Nhap lai mat khau: '):
            raise SystemExit('Mat khau khong khop.')
        try:
            create_admin(application, email, name, password)
        except (ApiError, IntegrityError) as error:
            raise SystemExit(error.message if isinstance(error, ApiError) else 'Email da ton tai. Khong thay doi tai khoan cu.')
        print('Da tao tai khoan quan tri.')
    else:
        from waitress import serve
        application.extensions['community'].start()
        print(f'Tro Ha Noi API: http://{args.host}:{args.port}', flush=True)
        print(f'Web quan ly: http://127.0.0.1:{args.port}/web/', flush=True)
        serve(application, host=args.host, port=args.port, threads=8)
