from concurrent.futures import ThreadPoolExecutor
from contextlib import closing
from datetime import timedelta
import unittest

import test_api
from database import connect, initialize
from demo_data import seed
from demo_buildings import seed_buildings
from rentals import today


class BuildingTests(unittest.TestCase):
    setUp = test_api.ApiTests.setUp
    tearDown = test_api.ApiTests.tearDown
    call = test_api.ApiTests.call
    register = test_api.ApiTests.register
    login = test_api.ApiTests.login
    room = test_api.ApiTests.room

    def body(self, **values):
        return dict(name='Nha An Phu', district='Cầu Giấy', address='Dich Vong, Ha Noi', floors=4, notes='', **values)

    def building(self):
        r = self.call('POST', '/landlord/buildings', self.owner, self.body())
        self.assertEqual(r.status_code, 201, r.json)
        return r.json['id']

    def location(self, room, building, number='201', floor=2, actor=None):
        return self.call('PUT', f'/landlord/rooms/{room}/location', actor or self.owner, dict(buildingId=building, roomNumber=number, floor=floor))

    def test_owner_scope_location_validation_and_legacy_client(self):
        b, room = self.building(), self.room()
        for actor in (self.admin, self.tenant):
            self.assertEqual(self.call('GET', '/landlord/buildings', actor).status_code, 403)
            self.assertEqual(self.call('POST', '/landlord/buildings', actor, self.body()).status_code, 403)
        self.assertEqual(self.call('GET', '/landlord/buildings', self.other_owner).json, [])
        self.assertEqual(self.call('PUT', f'/landlord/buildings/{b}', self.other_owner, self.body()).status_code, 404)
        self.assertEqual(self.call('DELETE', f'/landlord/buildings/{b}', self.other_owner).status_code, 404)
        self.assertEqual(self.location(room, b, actor=self.other_owner).status_code, 404)
        own = self.call('POST', '/rooms', self.other_owner, {**self.room_body, 'buildingId': b, 'roomNumber': '101', 'floor': 1})
        self.assertEqual(own.status_code, 404)
        self.assertEqual(self.call('GET', '/rooms?scope=mine', self.other_owner).json, [])
        for bad in (0, 5, True, '2'):
            self.assertEqual(self.location(room, b, floor=bad).status_code, 400)
        self.assertEqual(self.location(room, b).status_code, 200)
        row = self.call('GET', f'/rooms/{room}', self.tenant).json
        self.assertEqual((row['buildingId'], row['roomNumber'], row['floor']), (b, '201', 2))
        self.assertEqual(row['buildingName'], 'Nha An Phu')
        self.assertEqual(row['buildingAddress'], 'Dich Vong, Ha Noi')
        self.assertEqual(row['buildingDistrict'], 'Cầu Giấy')
        self.assertNotIn('notes', row)
        self.assertEqual(self.call('PUT', f'/rooms/{room}', self.owner, self.room_body).status_code, 200)
        self.assertEqual(self.call('GET', f'/rooms/{room}', self.owner).json['buildingId'], b)
        self.assertEqual(self.call('PUT', f'/landlord/buildings/{b}', self.owner, {**self.body(), 'floors': 1}).status_code, 409)
        self.assertEqual(self.call('DELETE', f'/landlord/buildings/{b}', self.owner).status_code, 409)
        self.assertEqual(self.location(room, '').status_code, 200)
        self.assertEqual(self.call('DELETE', f'/landlord/buildings/{b}', self.owner).status_code, 200)
        self.assertEqual(self.call('GET', f'/rooms/{room}', self.owner).status_code, 200)

    def test_atomic_room_create_duplicate_numbers_and_statistics(self):
        b = self.building()
        body = {**self.room_body, 'buildingId': b, 'roomNumber': '101', 'floor': 1}
        first = self.call('POST', '/rooms', self.owner, body)
        self.assertEqual(first.status_code, 201, first.json)
        self.assertEqual(self.call('POST', '/rooms', self.owner, body).status_code, 409)
        self.assertEqual(len(self.call('GET', '/rooms?scope=mine', self.owner).json), 1)
        room = self.room()
        self.assertEqual(self.location(room, b, '102', 1).status_code, 200)
        self.assertEqual(self.location(room, b, '101', 1).status_code, 409)
        self.assertEqual(self.call('GET', f'/rooms/{room}', self.owner).json['roomNumber'], '102')
        r = self.call('GET', '/landlord/buildings', self.owner).json[0]
        self.assertEqual((r['total_rooms'], r['vacant_rooms'], r['occupied_rooms'], r['unavailable_rooms']), (2, 2, 0, 0))
        lease = self.call('POST', '/landlord/leases', self.owner, dict(room_id=room, tenant_name='Nguoi thue Demo', tenant_phone='0912345678', start_date=today().isoformat(), end_date=(today()+timedelta(days=30)).isoformat(), monthly_rent=3000000, max_occupants=2, deposit=0, notes=''))
        self.assertEqual(lease.status_code, 201, lease.json)
        r = self.call('GET', '/landlord/buildings', self.owner).json[0]
        self.assertEqual((r['vacant_rooms'], r['occupied_rooms']), (1, 1))
        self.call('PUT', f'/rooms/{first.json["id"]}/availability', self.owner, {'available': False})
        r = self.call('GET', '/landlord/buildings', self.owner).json[0]
        self.assertEqual((r['vacant_rooms'], r['occupied_rooms'], r['unavailable_rooms']), (0, 1, 1))
        self.call('POST', f'/landlord/leases/{lease.json["id"]}/end', self.owner, {'actual_end_date': today().isoformat()})
        r = self.call('GET', '/landlord/buildings', self.owner).json[0]
        self.assertEqual((r['vacant_rooms'], r['occupied_rooms']), (1, 0))
        initialize(self.database)
        self.assertEqual(len(self.call('GET', '/landlord/buildings', self.owner).json), 1)

    def test_concurrent_duplicate_assignment(self):
        b = self.building()
        rooms = [self.room(), self.room()]
        with ThreadPoolExecutor(max_workers=2) as pool:
            results = list(pool.map(lambda r: self.app.test_client().put(f'/landlord/rooms/{r}/location', json=dict(buildingId=b, roomNumber='A101', floor=1), headers={'Authorization': f'Bearer {self.owner}'}).status_code, rooms))
        self.assertEqual(sorted(results), [200, 409])
        self.assertEqual(self.call('GET', '/landlord/buildings', self.owner).json[0]['total_rooms'], 1)

    def test_more_demo_data_is_repeatable_and_preserves_edits(self):
        seed(self.database)
        result = seed_buildings(self.database)
        self.assertEqual(result, dict(buildings=6, rooms=48, leases=18, residents=36, invoices=36, payments=18, reviews=12, bookings=6))
        token = self.login('chutro1@demo.trohanoi.test', 'DemoTro@2026!')
        data = self.call('GET', '/landlord/buildings', token).json
        self.assertEqual(len(data), 4)
        self.assertTrue(all(b['total_rooms'] == 8 and b['vacant_rooms'] == 4 and b['occupied_rooms'] == 3 and b['unavailable_rooms'] == 1 for b in data))
        with closing(connect(self.database)) as conn, conn:
            conn.execute('UPDATE buildings SET notes=%s WHERE id=%s', ('Edited note', data[0]['id']))
        self.assertTrue(all(v == 0 for v in seed_buildings(self.database).values()))
        self.assertEqual(self.call('GET', '/landlord/buildings', token).json[0]['notes'], 'Edited note')
