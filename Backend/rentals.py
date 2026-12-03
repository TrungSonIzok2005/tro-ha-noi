"""Owner-scoped occupancy, rental periods and a manual payment ledger in MySQL."""
from calendar import monthrange
from datetime import date, datetime, timedelta, timezone
import re

from flask import jsonify


def today():
    return datetime.now(timezone(timedelta(hours=7))).date()


def register_rentals(app, db, user, data, text, uid, now, error):
    lease_select = ('SELECT l.*,r.title,r.owner_id,tl.user_id AS tenant_user_id,tu.email AS tenant_email '
        'FROM rental_leases l JOIN rooms r ON r.id=l.room_id '
        'LEFT JOIN rental_tenant_links tl ON tl.lease_id=l.id LEFT JOIN users tu ON tu.id=tl.user_id ')

    def optional_text(payload, key, maximum):
        return text({key: payload.get(key, '')}, key, 0, maximum)

    def number(payload, key, minimum=0, maximum=100_000_000, default=None):
        value = payload.get(key, default)
        if type(value) is not int or not minimum <= value <= maximum:
            raise error(f'{key} cần là số nguyên từ {minimum:,} đến {maximum:,}.')
        return value

    def day(payload, key):
        value = payload.get(key)
        try:
            if not isinstance(value, str) or not re.fullmatch(r'\d{4}-\d{2}-\d{2}', value):
                raise ValueError()
            result = date.fromisoformat(value)
            if not 2000 <= result.year <= 2100:
                raise ValueError()
            return result
        except ValueError:
            raise error(f'Ngày {key} không hợp lệ (định dạng YYYY-MM-DD, năm 2000–2100).')

    def phone(payload, key, required=True):
        value = text({key: payload.get(key, '')}, key, 10 if required else 0, 12)
        if value and not re.fullmatch(r'(0\d{9}|\+84\d{9})', value):
            raise error('Số điện thoại không hợp lệ.')
        return value

    def lease_row(identity, actor):
        row = db().execute(lease_select + 'WHERE l.id=%s AND r.owner_id=%s', (identity, actor['id'])).fetchone()
        if not row:
            raise error('Không tìm thấy lượt thuê thuộc phòng của bạn.', 404)
        return row

    def invoice_row(identity, actor, lock=False):
        # Every access checks the room owner; supplying another owner's ID cannot grant access.
        row = db().execute('SELECT i.*,l.room_id,l.tenant_name,l.tenant_phone,r.title FROM rental_invoices i JOIN rental_leases l ON l.id=i.lease_id JOIN rooms r ON r.id=l.room_id WHERE i.id=%s AND r.owner_id=%s', (identity, actor['id'])).fetchone()
        if not row:
            raise error('Không tìm thấy hóa đơn thuộc phòng của bạn.', 404)
        if lock:
            # Lock just the invoice, not every joined table: checkout locks room then lease.
            row.update(db().execute('SELECT * FROM rental_invoices WHERE id=%s FOR UPDATE', (identity,)).fetchone())
        return row

    def encode(row):
        return {k: v.isoformat() if isinstance(v, date) else v for k, v in row.items()}

    def residents(identity):
        return db().execute('SELECT * FROM rental_residents WHERE lease_id=%s ORDER BY move_in,id', (identity,)).fetchall()

    def lease_json(row, people=None):
        result = encode(row)
        current = today()
        people = residents(row['id']) if people is None else people
        result['residents'] = [{**encode(p), 'is_current': row['status'] != 'ended' and p['move_in'] <= current and (p['move_out'] is None or p['move_out'] > current)} for p in people]
        result['occupant_count'] = sum(p['is_current'] for p in result['residents'])
        result['days_stayed'] = max(0, ((row['actual_end_date'] or current) - row['start_date']).days)
        result['days_remaining'] = (row['end_date'] - current).days
        result['stay_status'] = 'ended' if row['status'] == 'ended' else 'upcoming' if row['start_date'] > current else 'expired' if row['end_date'] < current else 'expiring' if result['days_remaining'] <= 30 else 'staying'
        return result

    def invoice_json(row, payments=None, tenant=False, summary=False):
        result = encode(row)
        payments = db().execute('SELECT * FROM rental_payments WHERE invoice_id=%s ORDER BY paid_on,created,id', (row['id'],)).fetchall() if payments is None else payments
        if not summary:
            result['payments'] = [{k: v for k, v in encode(p).items() if not tenant or k in ('id', 'amount', 'paid_on', 'method', 'created')} for p in payments]
        result['payment_count'] = len(payments)
        result['paid'] = sum(p['amount'] for p in payments)
        result['remaining'] = row['total'] - result['paid']
        result['status'] = 'paid' if result['remaining'] == 0 else 'overdue' if row['due_date'] < today() else 'partial' if result['paid'] else 'unpaid'
        return result

    def group_children(table, foreign_key, identities, order):
        if not identities:
            return {}
        # Bounded chunks avoid huge IN clauses; no per-invoice/resident query loop.
        grouped = {}
        for start in range(0, len(identities), 500):
            chunk = identities[start:start + 500]
            rows = db().execute(f'SELECT * FROM {table} WHERE {foreign_key} IN ({",".join(["%s"] * len(chunk))}) ORDER BY {order}', tuple(chunk)).fetchall()
            for row in rows:
                grouped.setdefault(row[foreign_key], []).append(row)
        return grouped

    def tenant_target(payload):
        email = optional_text(payload, 'tenant_email', 254).lower()
        if not email:
            return None
        target = db().execute("SELECT id FROM users WHERE email=%s AND role='tenant' AND blocked=0", (email,)).fetchone()
        if not target:
            raise error('Email cần thuộc tài khoản người tìm trọ đang hoạt động. Có thể để trống và liên kết sau.')
        return target['id']

    def log(actor, action, target):
        db().execute('INSERT INTO audit(actor,action,target,created) VALUES (%s,%s,%s,%s)', (actor['id'], action, target, now()))

    @app.get('/landlord/leases')
    def list_leases():
        actor = user('landlord')
        rows = db().execute(lease_select + 'WHERE r.owner_id=%s ORDER BY l.created DESC,l.id', (actor['id'],)).fetchall()
        people = group_children('rental_residents', 'lease_id', [r['id'] for r in rows], 'move_in,id')
        return jsonify([lease_json(row, people.get(row['id'], [])) for row in rows])

    @app.put('/landlord/leases/<identity>/tenant-account')
    def link_tenant(identity):
        actor, payload = user('landlord'), data()
        lease_row(identity, actor)
        target = tenant_target(payload)
        db().begin()
        db().execute('SELECT id FROM rental_leases WHERE id=%s FOR UPDATE', (identity,))
        if target:
            db().execute('INSERT INTO rental_tenant_links(lease_id,user_id,created) VALUES (%s,%s,%s) ON DUPLICATE KEY UPDATE user_id=VALUES(user_id),created=VALUES(created)', (identity, target, now()))
        else:
            db().execute('DELETE FROM rental_tenant_links WHERE lease_id=%s', (identity,))
        log(actor, 'lease-link-account' if target else 'lease-unlink-account', identity)
        db().commit()
        return jsonify(lease_json(lease_row(identity, actor)))

    @app.post('/landlord/leases')
    def create_lease():
        actor, payload = user('landlord'), data()
        room_id = text(payload, 'room_id')
        start, end = day(payload, 'start_date'), day(payload, 'end_date')
        if end < start:
            raise error('Ngày kết thúc phải từ ngày bắt đầu trở đi.')
        name, contact = text(payload, 'tenant_name', 2, 80), phone(payload, 'tenant_phone')
        rent = number(payload, 'monthly_rent', 0)
        deposit = number(payload, 'deposit', default=0)
        capacity = number(payload, 'max_occupants', 1, 50, 4)
        notes = optional_text(payload, 'notes', 1500)
        tenant_id = tenant_target(payload)
        db().begin()
        room = db().execute('SELECT * FROM rooms WHERE id=%s AND owner_id=%s FOR UPDATE', (room_id, actor['id'])).fetchone()
        if not room:
            raise error('Bạn chỉ được tạo lượt thuê cho phòng của mình.', 404)
        if db().execute("SELECT id FROM rental_leases WHERE room_id=%s AND status='active'", (room_id,)).fetchone():
            raise error('Phòng đã có lượt thuê chưa kết thúc. Hãy trả phòng trước khi tạo lượt thuê mới.', 409)
        previous_end = db().execute("SELECT MAX(actual_end_date) FROM rental_leases WHERE room_id=%s AND status='ended'", (room_id,)).fetchone()[0]
        if previous_end and start < previous_end:
            raise error('Ngày vào của lượt thuê mới không được trước ngày trả phòng của lượt thuê trước.', 409)
        identity = uid()
        db().execute('INSERT INTO rental_leases(id,room_id,tenant_name,tenant_phone,start_date,end_date,monthly_rent,deposit,max_occupants,notes,created) VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)', (identity, room_id, name, contact, start, end, rent, deposit, capacity, notes, now()))
        db().execute('INSERT INTO rental_residents(id,lease_id,name,phone,move_in) VALUES (%s,%s,%s,%s,%s)', (uid(), identity, name, contact, start))
        if tenant_id:
            db().execute('INSERT INTO rental_tenant_links(lease_id,user_id,created) VALUES (%s,%s,%s)', (identity, tenant_id, now()))
        db().execute('UPDATE rooms SET available=0 WHERE id=%s', (room_id,))
        log(actor, 'lease-create', identity)
        db().commit()
        return jsonify(lease_json(lease_row(identity, actor))), 201

    @app.put('/landlord/leases/<identity>')
    def update_lease(identity):
        actor, payload = user('landlord'), data()
        lease_row(identity, actor)
        db().begin()
        row = db().execute('SELECT * FROM rental_leases WHERE id=%s FOR UPDATE', (identity,)).fetchone()
        if row['status'] == 'ended':
            raise error('Lượt thuê đã kết thúc, không thể chỉnh sửa.', 409)
        end = day(payload, 'end_date')
        if end < row['end_date']:
            raise error('Ngày gia hạn không được trước ngày kết thúc hiện tại. Dùng Trả phòng nếu kết thúc sớm.')
        capacity = number(payload, 'max_occupants', 1, 50)
        registered = db().execute('SELECT COUNT(*) FROM rental_residents WHERE lease_id=%s AND move_out IS NULL', (identity,)).fetchone()[0]
        if capacity < registered:
            raise error('Sức chứa không được nhỏ hơn số người đã đăng ký chưa rời phòng.')
        db().execute('UPDATE rental_leases SET end_date=%s,monthly_rent=%s,max_occupants=%s,notes=%s WHERE id=%s', (end, number(payload, 'monthly_rent'), capacity, optional_text(payload, 'notes', 1500), identity))
        log(actor, 'lease-update', identity)
        db().commit()
        return jsonify(lease_json(lease_row(identity, actor)))

    @app.post('/landlord/leases/<identity>/end')
    def end_lease(identity):
        actor, payload = user('landlord'), data()
        row = lease_row(identity, actor)
        ended = day(payload, 'actual_end_date')
        db().begin()
        db().execute('SELECT id FROM rooms WHERE id=%s FOR UPDATE', (row['room_id'],))
        row = db().execute('SELECT * FROM rental_leases WHERE id=%s FOR UPDATE', (identity,)).fetchone()
        if row['status'] == 'ended':
            raise error('Lượt thuê đã kết thúc.', 409)
        latest_move = db().execute('SELECT MAX(move_in) FROM rental_residents WHERE lease_id=%s', (identity,)).fetchone()[0]
        if ended < row['start_date'] or ended > today() or (latest_move and ended < latest_move):
            raise error('Ngày trả phòng phải từ ngày vào ở gần nhất đến hôm nay.')
        db().execute("UPDATE rental_leases SET status='ended',actual_end_date=%s WHERE id=%s", (ended, identity))
        db().execute('UPDATE rental_residents SET move_out=%s WHERE lease_id=%s AND (move_out IS NULL OR move_out>%s)', (ended, identity, ended))
        db().execute('UPDATE rooms SET available=1 WHERE id=%s', (row['room_id'],))
        log(actor, 'lease-end', identity)
        db().commit()
        return jsonify(lease_json(lease_row(identity, actor)))

    @app.post('/landlord/leases/<identity>/residents')
    def add_resident(identity):
        actor, payload = user('landlord'), data()
        lease_row(identity, actor)
        name, contact = text(payload, 'name', 2, 80), phone(payload, 'phone', required=False)
        moved = day(payload, 'move_in')
        notes = optional_text(payload, 'notes', 500)
        db().begin()
        row = db().execute('SELECT * FROM rental_leases WHERE id=%s FOR UPDATE', (identity,)).fetchone()
        if row['status'] == 'ended':
            raise error('Không thêm người vào lượt thuê đã kết thúc.', 409)
        if not row['start_date'] <= moved <= min(row['end_date'], today()):
            raise error('Ngày vào phải nằm trong thời hạn thuê và không sau hôm nay.')
        # Count overlapping residence intervals on the move-in day and later entry dates.
        people = residents(identity)
        checkpoints = {moved, *(p['move_in'] for p in people if p['move_in'] >= moved)}
        if any(sum(p['move_in'] <= point and (p['move_out'] is None or p['move_out'] > point) for p in people) >= row['max_occupants'] for point in checkpoints):
            raise error('Số người ở vượt sức chứa đã đăng ký cho lượt thuê.', 409)
        db().execute('INSERT INTO rental_residents(id,lease_id,name,phone,move_in,notes) VALUES (%s,%s,%s,%s,%s,%s)', (uid(), identity, name, contact, moved, notes))
        log(actor, 'resident-add', identity)
        db().commit()
        return jsonify(lease_json(lease_row(identity, actor))), 201

    @app.post('/landlord/residents/<identity>/leave')
    def leave_resident(identity):
        actor, payload = user('landlord'), data()
        person = db().execute('SELECT p.* FROM rental_residents p JOIN rental_leases l ON l.id=p.lease_id JOIN rooms r ON r.id=l.room_id WHERE p.id=%s AND r.owner_id=%s', (identity, actor['id'])).fetchone()
        if not person:
            raise error('Không tìm thấy người ở thuộc phòng của bạn.', 404)
        moved = day(payload, 'move_out')
        if not person['move_in'] <= moved <= today():
            raise error('Ngày rời phòng phải từ ngày vào ở đến hôm nay.')
        db().begin()
        lease = db().execute('SELECT * FROM rental_leases WHERE id=%s FOR UPDATE', (person['lease_id'],)).fetchone()
        if lease['status'] == 'ended':
            raise error('Lượt thuê đã kết thúc.', 409)
        changed = db().execute('UPDATE rental_residents SET move_out=%s WHERE id=%s AND move_out IS NULL', (moved, identity))
        if changed.rowcount != 1:
            raise error('Người này đã được ghi nhận rời phòng.', 409)
        log(actor, 'resident-leave', identity)
        db().commit()
        return jsonify(lease_json(lease_row(person['lease_id'], actor)))

    def invoice_fields(payload, lease):
        period = text(payload, 'period', 7, 7)
        if not re.fullmatch(r'\d{4}-(0[1-9]|1[0-2])', period):
            raise error('Kỳ thu cần có định dạng YYYY-MM.')
        first = day({'first': period + '-01'}, 'first')
        last = first.replace(day=monthrange(first.year, first.month)[1])
        effective_end = lease['actual_end_date'] or lease['end_date']
        if last < lease['start_date'] or first > effective_end:
            raise error('Kỳ thu phải nằm trong khoảng thời gian thuê.')
        due = day(payload, 'due_date')
        if due < first:
            raise error('Hạn thanh toán không được trước tháng lập hóa đơn.')
        rent = number(payload, 'rent', default=lease['monthly_rent'])
        eu, er = number(payload, 'electricity_units', 0, 100000, 0), number(payload, 'electricity_rate', 0, 100000, 0)
        wu, wr = number(payload, 'water_units', 0, 100000, 0), number(payload, 'water_rate', 0, 100000, 0)
        fee, discount = number(payload, 'service_fee', default=0), number(payload, 'discount', default=0)
        total = rent + eu * er + wu * wr + fee - discount
        if not 0 < total <= 1_000_000_000:
            raise error('Tổng hóa đơn cần lớn hơn 0 và không quá 1 tỷ đồng.')
        return period, due, rent, eu, er, wu, wr, fee, discount, total, optional_text(payload, 'notes', 1500)

    @app.get('/landlord/invoices')
    def list_invoices():
        actor = user('landlord')
        rows = db().execute('SELECT i.*,l.room_id,l.tenant_name,l.tenant_phone,r.title FROM rental_invoices i JOIN rental_leases l ON l.id=i.lease_id JOIN rooms r ON r.id=l.room_id WHERE r.owner_id=%s ORDER BY i.period DESC,i.created DESC', (actor['id'],)).fetchall()
        payments = group_children('rental_payments', 'invoice_id', [r['id'] for r in rows], 'paid_on,created,id')
        return jsonify([invoice_json(row, payments.get(row['id'], [])) for row in rows])

    tenant_invoice_select = ('SELECT i.*,l.room_id,l.tenant_name,r.title,r.district '
        'FROM rental_invoices i JOIN rental_leases l ON l.id=i.lease_id '
        'JOIN rooms r ON r.id=l.room_id JOIN rental_tenant_links tl ON tl.lease_id=l.id ')

    @app.get('/tenant/invoices')
    def tenant_invoices():
        actor = user('tenant')
        rows = db().execute(tenant_invoice_select + 'WHERE tl.user_id=%s ORDER BY i.period DESC,i.created DESC', (actor['id'],)).fetchall()
        payments = group_children('rental_payments', 'invoice_id', [r['id'] for r in rows], 'paid_on,created,id')
        return jsonify([invoice_json(row, payments.get(row['id'], []), tenant=True, summary=True) for row in rows])

    @app.get('/tenant/invoices/<identity>')
    def tenant_invoice_detail(identity):
        actor = user('tenant')
        row = db().execute(tenant_invoice_select + 'WHERE tl.user_id=%s AND i.id=%s', (actor['id'], identity)).fetchone()
        if not row:
            raise error('Không tìm thấy hóa đơn thuộc tài khoản của bạn.', 404)
        return jsonify(invoice_json(row, tenant=True))

    @app.post('/landlord/invoices')
    def create_invoice():
        actor, payload = user('landlord'), data()
        lease = lease_row(text(payload, 'lease_id'), actor)
        db().begin()
        # Lock lease before validating dates, so checkout/extension cannot race the invoice.
        lease = db().execute('SELECT * FROM rental_leases WHERE id=%s FOR UPDATE', (lease['id'],)).fetchone()
        fields = invoice_fields(payload, lease)
        if db().execute('SELECT id FROM rental_invoices WHERE lease_id=%s AND period=%s', (lease['id'], fields[0])).fetchone():
            raise error('Lượt thuê đã có hóa đơn cho tháng này. Hãy mở hóa đơn hiện có.', 409)
        identity = uid()
        db().execute('INSERT INTO rental_invoices(id,lease_id,period,due_date,rent,electricity_units,electricity_rate,water_units,water_rate,service_fee,discount,total,notes,created) VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)', (identity, lease['id'], *fields, now()))
        log(actor, 'invoice-create', identity)
        db().commit()
        return jsonify(invoice_json(invoice_row(identity, actor))), 201

    @app.put('/landlord/invoices/<identity>')
    def update_invoice(identity):
        actor, payload = user('landlord'), data()
        before = invoice_row(identity, actor)
        db().begin()
        lease = db().execute('SELECT * FROM rental_leases WHERE id=%s FOR UPDATE', (before['lease_id'],)).fetchone()
        row = invoice_row(identity, actor, lock=True)
        if db().execute('SELECT id FROM rental_payments WHERE invoice_id=%s LIMIT 1', (identity,)).fetchone():
            raise error('Hóa đơn đã có phiếu thu, không được sửa số tiền hoặc kỳ thu.', 409)
        if db().execute("SELECT id FROM rental_transfer_requests WHERE invoice_id=%s AND status='pending' LIMIT 1", (identity,)).fetchone():
            raise error('Hóa đơn có yêu cầu chuyển khoản chờ xác nhận. Hãy xử lý yêu cầu trước khi sửa.', 409)
        fields = invoice_fields(payload, lease)
        if fields[0] != row['period']:
            raise error('Không được thay đổi kỳ thu của hóa đơn đã lập.')
        db().execute('UPDATE rental_invoices SET period=%s,due_date=%s,rent=%s,electricity_units=%s,electricity_rate=%s,water_units=%s,water_rate=%s,service_fee=%s,discount=%s,total=%s,notes=%s WHERE id=%s', (*fields, identity))
        log(actor, 'invoice-update', identity)
        db().commit()
        return jsonify(invoice_json(invoice_row(identity, actor)))

    @app.post('/landlord/invoices/<identity>/payments')
    def record_payment(identity):
        actor, payload = user('landlord'), data()
        amount = number(payload, 'amount', 1, 1_000_000_000)
        paid = day(payload, 'paid_on')
        if paid > today():
            raise error('Ngày thu tiền không được sau hôm nay.')
        method = payload.get('method')
        if method not in ('cash', 'transfer'):
            raise error('Chọn tiền mặt hoặc chuyển khoản đã nhận.')
        reference = optional_text(payload, 'reference', 200)
        key = text(payload, 'request_key', 16, 80)
        if not re.fullmatch(r'[A-Za-z0-9_-]+', key):
            raise error('Mã yêu cầu thanh toán không hợp lệ.')
        db().begin()
        row = invoice_row(identity, actor, lock=True)
        existing = db().execute('SELECT * FROM rental_payments WHERE invoice_id=%s AND request_key=%s', (identity, key)).fetchone()
        if existing:
            if (existing['amount'], existing['paid_on'], existing['method'], existing['reference']) != (amount, paid, method, reference):
                raise error('Yêu cầu đã được ghi nhận với nội dung khác. Hãy tải lại hóa đơn.', 409)
            return jsonify(invoice_json(row))
        if db().execute("SELECT id FROM rental_transfer_requests WHERE invoice_id=%s AND status='pending' LIMIT 1", (identity,)).fetchone():
            raise error('Có yêu cầu chuyển khoản chờ xác nhận. Mở Thanh toán QR để đối chiếu trước khi thu thủ công.', 409)
        paid_total = db().execute('SELECT COALESCE(SUM(amount),0) FROM rental_payments WHERE invoice_id=%s', (identity,)).fetchone()[0]
        if amount > row['total'] - paid_total:
            raise error('Số tiền thu vượt số tiền còn nợ của hóa đơn.', 409)
        db().execute('INSERT INTO rental_payments(id,invoice_id,amount,paid_on,method,reference,request_key,created) VALUES (%s,%s,%s,%s,%s,%s,%s,%s)', (uid(), identity, amount, paid, method, reference, key, now()))
        log(actor, 'payment-record', identity)
        db().commit()
        return jsonify(invoice_json(invoice_row(identity, actor))), 201

    from rental_qr import register_payment_qr
    register_payment_qr(app, db, user, data, text, uid, now, error, number, day, invoice_row, log)
