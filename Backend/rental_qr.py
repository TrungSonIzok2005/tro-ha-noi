"""Private owner QR images and tenant transfer declarations. No bank settlement is inferred."""
import base64
import binascii
from io import BytesIO
import re

from flask import jsonify, request
from PIL import Image, ImageOps, UnidentifiedImageError

from rentals import today

MAX_QR_BYTES = 2 * 1024 * 1024
MAX_QR_UPLOAD_BYTES = 10 * 1024 * 1024
MAX_QR_PIXELS = 16_000_000


def normalize_qr_image(value):
    """Accept phone exports, bound decoding work, and store a small private PNG."""
    allowed_headers = {
        'data:image/png;base64', 'data:image/jpeg;base64', 'data:image/jpg;base64',
        'data:image/pjpeg;base64', 'data:image/webp;base64',
    }
    if not isinstance(value, str) or ',' not in value:
        raise ValueError('Tải lên ảnh QR PNG, JPG/JPEG hoặc WebP, tối đa 10 MB.')
    header, encoded = value.split(',', 1)
    if header.lower() not in allowed_headers:
        raise ValueError('Định dạng ảnh chưa được hỗ trợ. Hãy xuất QR thành PNG, JPG/JPEG hoặc WebP từ ứng dụng ngân hàng.')
    if len(encoded) > 4 * ((MAX_QR_UPLOAD_BYTES + 2) // 3):
        raise ValueError('Ảnh QR vượt quá 10 MB. Hãy chọn ảnh nhỏ hơn hoặc cắt vùng chứa QR.')
    try:
        raw = base64.b64decode(encoded, validate=True)
    except (ValueError, binascii.Error):
        raise ValueError('Dữ liệu ảnh QR bị lỗi. Hãy chọn lại file ảnh gốc.') from None
    if not raw:
        raise ValueError('File ảnh QR trống. Hãy chọn lại ảnh từ ứng dụng ngân hàng.')
    if len(raw) > MAX_QR_UPLOAD_BYTES:
        raise ValueError('Ảnh QR vượt quá 10 MB. Hãy chọn ảnh nhỏ hơn hoặc cắt vùng chứa QR.')
    try:
        with Image.open(BytesIO(raw), formats=['PNG', 'JPEG', 'WEBP']) as image:
            if min(image.size) < 100:
                raise ValueError('Ảnh QR quá nhỏ. Mỗi cạnh cần ít nhất 100 px; hãy dùng ảnh gốc rõ nét.')
            if max(image.size) > 10000 or image.width * image.height > MAX_QR_PIXELS:
                raise ValueError('Ảnh QR vượt 16 triệu điểm ảnh hoặc có cạnh dài quá 10000 px. Hãy cắt vùng QR trước khi tải lên.')
            if getattr(image, 'is_animated', False):
                raise ValueError('Hãy dùng ảnh QR tĩnh; ảnh động không được hỗ trợ.')
            # Thumbnail before converting/transposing to avoid several full-size copies.
            # JPEG draft decoding also reduces memory for large camera images.
            image.thumbnail((2048, 2048), Image.Resampling.LANCZOS)
            clean = ImageOps.exif_transpose(image)
            if clean.mode in ('RGBA', 'LA') or 'transparency' in clean.info:
                rgba = clean.convert('RGBA')
                clean = Image.new('RGB', rgba.size, 'white')
                clean.paste(rgba, mask=rgba.getchannel('A'))
            else:
                clean = clean.convert('RGB')
            clean.info.clear()
            for edge in (2048, 1536, 1024, 768):
                clean.thumbnail((edge, edge), Image.Resampling.LANCZOS)
                if min(clean.size) < 100:
                    raise ValueError('Ảnh QR quá dài hoặc quá hẹp. Hãy cắt riêng vùng QR rồi tải lại.')
                output = BytesIO()
                clean.save(output, format='PNG', optimize=True)
                if output.tell() <= MAX_QR_BYTES:
                    return output.getvalue()
            raise ValueError('Không tối ưu được ảnh QR. Hãy cắt vùng QR hoặc xuất lại ảnh PNG/JPG từ ngân hàng.')
    except (OSError, UnidentifiedImageError, Image.DecompressionBombError):
        raise ValueError('Không đọc được nội dung ảnh QR. File có thể bị hỏng hoặc chỉ được đổi đuôi; hãy xuất lại PNG/JPG từ ứng dụng ngân hàng.') from None


def register_payment_qr(app, db, user, data, text, uid, now, error, number, day, invoice_row, log):
    @app.before_request
    def qr_upload_limit():
        # Keep the smaller limit for every other API endpoint.
        if request.path == '/landlord/payment-profile' and request.method == 'PUT':
            request.max_content_length = 15 * 1024 * 1024

    def image_bytes(value):
        try:
            return normalize_qr_image(value)
        except ValueError as exc:
            raise error(str(exc)) from None

    def profile_json(row):
        if not row:
            return {'configured': False}
        return {**{k: row[k] for k in ('bank_name', 'account_number', 'account_name', 'instructions', 'revision', 'updated')},
            'configured': True, 'enabled': bool(row['enabled']),
            'qr_image': 'data:image/png;base64,' + base64.b64encode(row['qr_image']).decode('ascii')}

    @app.get('/landlord/payment-profile')
    def get_profile():
        actor = user('landlord')
        return jsonify(profile_json(db().execute('SELECT * FROM rental_payment_profiles WHERE owner_id=%s', (actor['id'],)).fetchone()))

    @app.put('/landlord/payment-profile')
    def save_profile():
        actor, payload = user('landlord'), data()
        bank = text(payload, 'bank_name', 2, 100)
        account = text(payload, 'account_number', 6, 40)
        if not re.fullmatch(r'[A-Za-z0-9]+', account):
            raise error('Số tài khoản cần từ 6–40 chữ hoặc số, không có khoảng trắng.')
        name = text(payload, 'account_name', 2, 100)
        instructions = text({'instructions': payload.get('instructions', '')}, 'instructions', 0, 500)
        enabled = payload.get('enabled', True)
        if type(enabled) is not bool:
            raise error('Trạng thái nhận thanh toán không hợp lệ.')
        supplied = payload.get('qr_image')
        qr = image_bytes(supplied) if supplied else None
        db().begin()
        db().execute('SELECT id FROM users WHERE id=%s FOR UPDATE', (actor['id'],))
        previous = db().execute('SELECT * FROM rental_payment_profiles WHERE owner_id=%s', (actor['id'],)).fetchone()
        if qr is None:
            if not previous:
                raise error('Vui lòng tải lên mã QR ngân hàng của bạn.')
            if (bank, account, name) != (previous['bank_name'], previous['account_number'], previous['account_name']):
                raise error('Khi đổi tài khoản nhận tiền, cần tải lại QR tương ứng để tránh chuyển nhầm.')
            qr = previous['qr_image']
        revision, updated = uid() + uid(), now()
        db().execute('INSERT INTO rental_payment_profiles(owner_id,bank_name,account_number,account_name,instructions,qr_image,enabled,revision,updated) VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s) ON DUPLICATE KEY UPDATE bank_name=VALUES(bank_name),account_number=VALUES(account_number),account_name=VALUES(account_name),instructions=VALUES(instructions),qr_image=VALUES(qr_image),enabled=VALUES(enabled),revision=VALUES(revision),updated=VALUES(updated)',
            (actor['id'], bank, account, name, instructions, qr, enabled, revision, updated))
        log(actor, 'payment-qr-update', actor['id'])
        db().commit()
        return jsonify(profile_json(db().execute('SELECT * FROM rental_payment_profiles WHERE owner_id=%s', (actor['id'],)).fetchone()))

    tenant_select = ('SELECT i.*,r.owner_id,r.title,u.blocked AS owner_blocked FROM rental_invoices i '
        'JOIN rental_leases l ON l.id=i.lease_id JOIN rooms r ON r.id=l.room_id '
        'JOIN users u ON u.id=r.owner_id JOIN rental_tenant_links tl ON tl.lease_id=l.id ')

    def tenant_invoice(identity, actor, lock=False):
        row = db().execute(tenant_select + 'WHERE i.id=%s AND tl.user_id=%s', (identity, actor['id'])).fetchone()
        if not row:
            raise error('Không tìm thấy hóa đơn thuộc tài khoản của bạn.', 404)
        if lock:
            row.update(db().execute('SELECT * FROM rental_invoices WHERE id=%s FOR UPDATE', (identity,)).fetchone())
            # Linking/unlinking is serialized with transfer creation as well.
            link = db().execute('SELECT user_id FROM rental_tenant_links WHERE lease_id=%s FOR UPDATE', (row['lease_id'],)).fetchone()
            if not link or link['user_id'] != actor['id']:
                raise error('Hóa đơn không còn được liên kết với tài khoản của bạn.', 404)
        return row

    def remaining(row):
        paid = db().execute('SELECT COALESCE(SUM(amount),0) FROM rental_payments WHERE invoice_id=%s', (row['id'],)).fetchone()[0]
        return int(row['total']) - int(paid)

    def memo(identity):
        return 'TRO ' + identity.upper()

    def transfer_json(row, owner=False):
        keys = ('id', 'invoice_id', 'amount', 'paid_on', 'reference', 'bank_name', 'account_number', 'account_name', 'memo', 'status', 'review_note', 'created', 'resolved')
        result = {k: row[k].isoformat() if hasattr(row[k], 'isoformat') else row[k] for k in keys}
        if owner:
            result.update({k: row[k] for k in ('title', 'period', 'tenant_name', 'tenant_email')})
        return result

    def active_profile(row, lock=False):
        if row['owner_blocked']:
            return None
        return db().execute('SELECT * FROM rental_payment_profiles WHERE owner_id=%s AND enabled=1' + (' FOR UPDATE' if lock else ''), (row['owner_id'],)).fetchone()

    @app.get('/tenant/invoices/<identity>/transfer')
    def transfer_details(identity):
        actor = user('tenant')
        row = tenant_invoice(identity, actor)
        due = remaining(row)
        profile = active_profile(row) if due > 0 else None
        requests = db().execute('SELECT * FROM rental_transfer_requests WHERE invoice_id=%s AND tenant_id=%s ORDER BY created DESC,id', (identity, actor['id'])).fetchall()
        pending = db().execute("SELECT id FROM rental_transfer_requests WHERE invoice_id=%s AND status='pending' LIMIT 1", (identity,)).fetchone()
        return jsonify(invoice_id=identity, title=row['title'], period=row['period'], remaining=due,
            has_pending=bool(pending), memo=memo(identity), profile=profile_json(profile), transfers=[transfer_json(r) for r in requests])

    @app.post('/tenant/invoices/<identity>/transfer-requests')
    def create_transfer(identity):
        actor, payload = user('tenant'), data()
        amount, paid_on = number(payload, 'amount', 1, 1_000_000_000), day(payload, 'paid_on')
        if paid_on > today():
            raise error('Ngày chuyển tiền không được sau hôm nay.')
        reference = text({'reference': payload.get('reference', '')}, 'reference', 0, 200)
        key = text(payload, 'request_key', 16, 80)
        revision = text(payload, 'profile_revision', 64, 64)
        if not re.fullmatch(r'[A-Za-z0-9_-]+', key):
            raise error('Mã yêu cầu không hợp lệ.')
        db().begin()
        row = tenant_invoice(identity, actor, lock=True)
        existing = db().execute('SELECT * FROM rental_transfer_requests WHERE invoice_id=%s AND tenant_id=%s AND request_key=%s', (identity, actor['id'], key)).fetchone()
        if existing:
            if (existing['amount'], existing['paid_on'], existing['reference'], existing['profile_revision']) != (amount, paid_on, reference, revision):
                raise error('Mã yêu cầu đã được sử dụng với nội dung khác. Hãy tải lại.', 409)
            return jsonify(transfer_json(existing))
        profile = active_profile(row, lock=True)
        if not profile:
            raise error('Chủ trọ chưa bật thanh toán QR. Vui lòng liên hệ chủ trọ.', 409)
        if profile['revision'] != revision:
            raise error('Thông tin nhận tiền đã thay đổi. Hãy tải lại. Nếu đã chuyển tiền, liên hệ chủ trọ để đối chiếu và không chuyển lại.', 409)
        if amount > remaining(row):
            raise error('Số tiền vượt khoản còn phải thanh toán. Hãy tải lại hóa đơn.', 409)
        if db().execute("SELECT id FROM rental_transfer_requests WHERE invoice_id=%s AND status='pending' LIMIT 1", (identity,)).fetchone():
            raise error('Hóa đơn đã có yêu cầu chờ xác nhận. Không cần chuyển tiền hoặc gửi lại.', 409)
        request_id = uid()
        db().execute('INSERT INTO rental_transfer_requests(id,invoice_id,tenant_id,amount,paid_on,reference,bank_name,account_number,account_name,profile_revision,memo,request_key,created) VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)',
            (request_id, identity, actor['id'], amount, paid_on, reference, profile['bank_name'], profile['account_number'], profile['account_name'], revision, memo(identity), key, now()))
        log(actor, 'transfer-submit', request_id)
        db().commit()
        return jsonify(transfer_json(db().execute('SELECT * FROM rental_transfer_requests WHERE id=%s', (request_id,)).fetchone())), 201

    @app.get('/landlord/transfer-requests')
    def owner_transfers():
        actor = user('landlord')
        rows = db().execute('SELECT t.*,r.title,i.period,l.tenant_name,u.email AS tenant_email FROM rental_transfer_requests t JOIN rental_invoices i ON i.id=t.invoice_id JOIN rental_leases l ON l.id=i.lease_id JOIN rooms r ON r.id=l.room_id JOIN users u ON u.id=t.tenant_id WHERE r.owner_id=%s ORDER BY t.created DESC,t.id', (actor['id'],)).fetchall()
        return jsonify([transfer_json(row, owner=True) for row in rows])

    @app.post('/landlord/transfer-requests/<identity>/review')
    def review_transfer(identity):
        actor, payload = user('landlord'), data()
        decision = payload.get('decision')
        if decision not in ('approved', 'rejected'):
            raise error('Chọn xác nhận đã nhận hoặc từ chối.')
        note = text({'review_note': payload.get('review_note', '')}, 'review_note', 2 if decision == 'rejected' else 0, 500)
        before = db().execute('SELECT invoice_id FROM rental_transfer_requests WHERE id=%s', (identity,)).fetchone()
        if not before:
            raise error('Không tìm thấy yêu cầu.', 404)
        db().begin()
        invoice = invoice_row(before['invoice_id'], actor, lock=True)
        transfer = db().execute('SELECT * FROM rental_transfer_requests WHERE id=%s FOR UPDATE', (identity,)).fetchone()
        if transfer['status'] == decision:
            return jsonify(transfer_json(transfer))
        if transfer['status'] != 'pending':
            raise error('Yêu cầu đã được xử lý. Hãy làm mới danh sách.', 409)
        if decision == 'approved':
            if transfer['amount'] > remaining(invoice):
                raise error('Khoản còn nợ đã thay đổi. Kiểm tra phiếu thu hiện có và từ chối yêu cầu trùng nếu cần.', 409)
            db().execute('INSERT INTO rental_payments(id,invoice_id,amount,paid_on,method,reference,request_key,created) VALUES (%s,%s,%s,%s,%s,%s,%s,%s)',
                (uid(), invoice['id'], transfer['amount'], transfer['paid_on'], 'transfer', transfer['reference'], 'qr_' + identity, now()))
        db().execute('UPDATE rental_transfer_requests SET status=%s,review_note=%s,resolved=%s WHERE id=%s', (decision, note, now(), identity))
        log(actor, 'transfer-' + decision, identity)
        db().commit()
        return jsonify(transfer_json(db().execute('SELECT * FROM rental_transfer_requests WHERE id=%s', (identity,)).fetchone()))

    @app.post('/tenant/transfer-requests/<identity>/cancel')
    def cancel_transfer(identity):
        actor = user('tenant')
        before = db().execute('SELECT invoice_id FROM rental_transfer_requests WHERE id=%s AND tenant_id=%s', (identity, actor['id'])).fetchone()
        if not before:
            raise error('Không tìm thấy yêu cầu của bạn.', 404)
        db().begin()
        db().execute('SELECT id FROM rental_invoices WHERE id=%s FOR UPDATE', (before['invoice_id'],))
        row = db().execute('SELECT * FROM rental_transfer_requests WHERE id=%s FOR UPDATE', (identity,)).fetchone()
        if row['status'] == 'cancelled':
            return jsonify(transfer_json(row))
        if row['status'] != 'pending':
            raise error('Yêu cầu đã được xử lý, không thể hủy.', 409)
        db().execute("UPDATE rental_transfer_requests SET status='cancelled',resolved=%s WHERE id=%s", (now(), identity))
        log(actor, 'transfer-cancel', identity)
        db().commit()
        return jsonify(transfer_json(db().execute('SELECT * FROM rental_transfer_requests WHERE id=%s', (identity,)).fetchone()))
