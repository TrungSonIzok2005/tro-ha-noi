"""Owner-scoped buildings and room locations; existing rooms need no migration."""
from flask import jsonify
from database import IntegrityError


def register_buildings(app, db, user, data, text, uid, now, ApiError, districts, audit, moderate=None):
    def owned(identity, actor):
        row = db().execute('SELECT * FROM buildings WHERE id=%s AND owner_id=%s FOR UPDATE', (identity, actor['id'])).fetchone()
        if not row:
            raise ApiError('Không tìm thấy tòa nhà của bạn.', 404)
        return row

    def fields(payload):
        name, district, address = text(payload, 'name', 2, 100), text(payload, 'district'), text(payload, 'address', 5, 200)
        if district not in districts:
            raise ApiError('Khu vực không hợp lệ.')
        floors = payload.get('floors')
        if type(floors) is not int or not 1 <= floors <= 99:
            raise ApiError('Số tầng cần từ 1 đến 99.')
        return name, district, address, floors, text({'notes': payload.get('notes', '')}, 'notes', 0, 1500)

    def assign(room_id, actor, payload):
        # Old mobile clients omit this field, so they never erase a web assignment.
        if 'buildingId' not in payload:
            return
        room = db().execute('SELECT owner_id FROM rooms WHERE id=%s FOR UPDATE', (room_id,)).fetchone()
        if not room or room['owner_id'] != actor['id']:
            raise ApiError('Không tìm thấy phòng của bạn.', 404)
        identity = payload['buildingId']
        if identity is None or identity == '':
            db().execute('DELETE FROM building_rooms WHERE room_id=%s', (room_id,))
            return
        if not isinstance(identity, str) or len(identity) > 32:
            raise ApiError('Tòa nhà không hợp lệ.')
        building = owned(identity, actor)
        number = text(payload, 'roomNumber', 1, 20)
        floor = payload.get('floor')
        if type(floor) is not int or not 1 <= floor <= building['floors']:
            raise ApiError(f'Tầng cần từ 1 đến {building["floors"]}.')
        try:
            # UPDATE and INSERT separately: an upsert could silently target another
            # room when UNIQUE(building_id,room_number) is the conflicting key.
            if db().execute('SELECT room_id FROM building_rooms WHERE room_id=%s', (room_id,)).fetchone():
                db().execute('UPDATE building_rooms SET building_id=%s,room_number=%s,floor=%s WHERE room_id=%s', (identity, number, floor, room_id))
            else:
                db().execute('INSERT INTO building_rooms(room_id,building_id,room_number,floor) VALUES (%s,%s,%s,%s)', (room_id, identity, number, floor))
        except IntegrityError:
            raise ApiError('Số phòng đã tồn tại trong tòa nhà này.', 409)

    @app.get('/landlord/buildings')
    def listing():
        actor = user('landlord')
        rows = db().execute("""SELECT b.*,COUNT(r.id) AS total_rooms,
            COALESCE(SUM(r.id IS NOT NULL AND l.room_id IS NULL AND r.available=1),0) AS vacant_rooms,
            COALESCE(SUM(l.room_id IS NOT NULL),0) AS occupied_rooms,
            COALESCE(SUM(r.id IS NOT NULL AND l.room_id IS NULL AND r.available=0),0) AS unavailable_rooms
            FROM buildings b LEFT JOIN building_rooms br ON br.building_id=b.id
            LEFT JOIN rooms r ON r.id=br.room_id AND r.owner_id=b.owner_id
            LEFT JOIN (SELECT DISTINCT room_id FROM rental_leases WHERE status='active') l ON l.room_id=r.id
            WHERE b.owner_id=%s GROUP BY b.id ORDER BY b.name,b.id""", (actor['id'],)).fetchall()
        return jsonify([{**r, **{k: int(r[k]) for k in ('total_rooms', 'vacant_rooms', 'occupied_rooms', 'unavailable_rooms')}} for r in rows])

    @app.post('/landlord/buildings')
    def create():
        actor, payload, identity = user('landlord'), data(), uid()
        values = fields(payload)
        db().execute('INSERT INTO buildings(id,owner_id,name,district,address,floors,notes,created) VALUES (%s,%s,%s,%s,%s,%s,%s,%s)', (identity, actor['id'], *values, now()))
        if moderate:
            moderate(actor['id'], 'building', identity, values[0])
        audit(actor, 'create-building', identity)
        db().commit()
        return jsonify(id=identity), 201

    @app.put('/landlord/buildings/<identity>')
    def update(identity):
        actor, payload = user('landlord'), data()
        owned(identity, actor)
        values = fields(payload)
        highest = db().execute('SELECT MAX(floor) FROM building_rooms WHERE building_id=%s', (identity,)).fetchone()[0]
        if highest and values[3] < highest:
            raise ApiError(f'Có phòng ở tầng {highest}. Hãy chuyển phòng trước khi giảm số tầng.', 409)
        db().execute('UPDATE buildings SET name=%s,district=%s,address=%s,floors=%s,notes=%s WHERE id=%s', (*values, identity))
        if moderate:
            moderate(actor['id'], 'building', identity, values[0])
        audit(actor, 'update-building', identity)
        db().commit()
        return jsonify(ok=True)

    @app.delete('/landlord/buildings/<identity>')
    def delete(identity):
        actor = user('landlord')
        owned(identity, actor)
        if db().execute('SELECT room_id FROM building_rooms WHERE building_id=%s LIMIT 1', (identity,)).fetchone():
            raise ApiError('Tòa nhà còn phòng. Hãy chuyển hoặc gỡ phòng khỏi tòa trước khi xóa.', 409)
        db().execute('DELETE FROM buildings WHERE id=%s', (identity,))
        audit(actor, 'delete-building', identity)
        db().commit()
        return jsonify(ok=True)

    @app.put('/landlord/rooms/<room_id>/location')
    def location(room_id):
        actor, payload = user('landlord'), data()
        if 'buildingId' not in payload:
            raise ApiError('Cần chọn tòa nhà hoặc gỡ liên kết.')
        assign(room_id, actor, payload)
        audit(actor, 'locate-room', room_id)
        db().commit()
        return jsonify(ok=True)

    return assign
