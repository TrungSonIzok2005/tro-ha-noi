import os
import secrets
import pymysql
from database import configuration, connect
from contextlib import closing
import tempfile
import unittest
from datetime import datetime, timezone, timedelta
from pathlib import Path
from app import create_app, create_admin


class ApiTests(unittest.TestCase):
    def setUp(self):
        self.database = 'tro_test_' + secrets.token_hex(8)
        self.original_user = os.environ.get('MYSQL_USER', 'tro_app')
        self.original_password = os.environ['MYSQL_PASSWORD']
        os.environ['MYSQL_USER'] = os.environ['MYSQL_TEST_USER']
        os.environ['MYSQL_PASSWORD'] = os.environ['MYSQL_TEST_PASSWORD']
        options = configuration(self.database)
        options.pop('database')
        with closing(pymysql.connect(**options)) as admin:
            with admin.cursor() as cursor:
                cursor.execute(f'CREATE DATABASE `{self.database}` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci')
        self.app = create_app(self.database)
        self.client = self.app.test_client()
        create_admin(self.app, 'admin@example.test', 'Admin', 'admin-password-123')
        self.admin = self.login('admin@example.test', 'admin-password-123')
        self.tenant = self.register('tenant')
        self.other = self.register('tenant', 'other')
        self.owner = self.register('landlord')
        self.other_owner = self.register('landlord', 'other-owner')
        self.room_body = dict(title='Phong dep Cau Giay', district='Cầu Giấy', address='Dich Vong, Ha Noi', price=3000000, area=25, description='Phong khep kin co cua so', phone='0912345678', available=True, features=['Điều hòa'])

    def tearDown(self):
        try:
            with closing(connect(self.database)) as connection:
                connection.execute(f'DROP DATABASE `{self.database}`')
        finally:
            os.environ['MYSQL_USER'] = self.original_user
            os.environ['MYSQL_PASSWORD'] = self.original_password

    def call(self, method, path, token=None, body=None):
        return self.client.open(path, method=method, json=body, headers={'Authorization': f'Bearer {token}'} if token else {})

    def register(self, role, prefix=None):
        result = self.call('POST', '/auth/register', body=dict(name='Test User', email=f'{prefix or role}@example.test', phone='0912345678', password='password-12345', role=role))
        self.assertEqual(result.status_code, 200, result.json)
        return result.json['token']

    def login(self, email, password):
        response = self.call('POST', '/auth/login', body=dict(email=email, password=password))
        self.assertEqual(response.status_code, 200, response.json)
        return response.json['token']

    def room(self, approve=True):
        result = self.call('POST', '/rooms', self.owner, self.room_body)
        self.assertEqual(result.status_code, 201, result.json)
        identity = result.json['id']
        if approve:
            self.assertEqual(self.call('PUT', f'/admin/rooms/{identity}', self.admin, dict(status='approved', reason='')).status_code, 200)
        return identity

    def test_registration_login_and_admin_escalation(self):
        self.assertEqual(self.call('POST', '/auth/register', body=dict(role='admin')).status_code, 400)
        self.assertEqual(self.call('GET', '/admin/users', self.tenant).status_code, 403)
        self.assertEqual(self.call('GET', '/me').status_code, 401)
        self.assertEqual(self.call('POST', '/auth/login', body=dict(email='tenant@example.test', password='wrong')).status_code, 401)
        duplicate = self.call('POST', '/auth/register', body=dict(name='Another User', email='TENANT@example.test', phone='0912345678', password='password-12345', role='tenant'))
        self.assertEqual(duplicate.status_code, 409)
        self.call('POST', '/auth/logout', self.tenant)
        self.assertEqual(self.call('GET', '/me', self.tenant).status_code, 401)

    def test_web_login_role_gate_and_static_routes(self):
        for path in ('/web/', '/web/admin/', '/web/landlord/'):
            response = self.client.get(path)
            self.assertEqual(response.status_code, 200)
            self.assertIn(b'/web/assets/app.js', response.data)
            self.assertIn("script-src 'self'", response.headers['Content-Security-Policy'])
            response.close()
        for path in ('/web/assets/app.js', '/web/assets/core.mjs', '/web/assets/styles.css', '/web/assets/brand.svg'):
            with self.client.get(path) as response:
                self.assertEqual(response.status_code, 200)
        self.assertEqual(self.client.get('/web/assets/../../../Backend/.env').status_code, 404)
        self.assertEqual(self.client.get('/web/.env').status_code, 404)
        with closing(connect(self.database)) as conn:
            before = conn.execute('SELECT COUNT(*) FROM sessions').fetchone()[0]
        denied = self.call('POST', '/auth/web-login', body=dict(email='tenant@example.test', password='password-12345'))
        self.assertEqual(denied.status_code, 403)
        with closing(connect(self.database)) as conn:
            self.assertEqual(conn.execute('SELECT COUNT(*) FROM sessions').fetchone()[0], before)
        for email, password, role in [('landlord@example.test', 'password-12345', 'landlord'), ('admin@example.test', 'admin-password-123', 'admin')]:
            result = self.call('POST', '/auth/web-login', body=dict(email=email, password=password))
            self.assertEqual(result.status_code, 200)
            self.assertEqual(result.json['user']['role'], role)
            self.assertEqual(self.call('GET', '/me', result.json['token']).json['role'], role)

    def test_landlord_availability_and_own_review_scope(self):
        identity = self.room()
        self.call('PUT', f'/rooms/{identity}/review', self.tenant, dict(stars=4, comment='Phong sach se va dep'))
        own = self.call('GET', '/reviews?scope=mine', self.owner)
        self.assertEqual(len(own.json), 1)
        self.assertEqual(self.call('GET', '/reviews?scope=mine', self.other_owner).json, [])
        self.assertEqual(self.call('GET', '/reviews?scope=mine', self.tenant).status_code, 403)
        self.assertEqual(self.call('GET', '/reviews?scope=mine', self.admin).status_code, 403)
        path = f'/rooms/{identity}/availability'
        self.assertEqual(self.call('PUT', path, self.other_owner, dict(available=False)).status_code, 403)
        self.assertEqual(self.call('PUT', path, self.admin, dict(available=False)).status_code, 403)
        self.assertEqual(self.call('PUT', path, self.tenant, dict(available=False)).status_code, 403)
        self.assertEqual(self.call('PUT', path, self.owner, dict(available='false')).status_code, 400)
        changed = self.call('PUT', path, self.owner, dict(available=False))
        self.assertEqual(changed.status_code, 200)
        self.assertFalse(changed.json['available'])
        self.assertEqual(changed.json['status'], 'approved')
        booking = dict(roomId=identity, scheduled=(datetime.now(timezone.utc) + timedelta(days=2)).isoformat(), message='', phone='0912345678')
        self.assertEqual(self.call('POST', '/bookings', self.tenant, booking).status_code, 400)
        self.assertTrue(self.call('PUT', path, self.owner, dict(available=True)).json['available'])
        review_id = own.json[0]['id']
        self.call('PUT', f'/admin/reviews/{review_id}', self.admin, dict(hidden=True))
        self.assertEqual(self.call('GET', '/reviews?scope=mine', self.owner).json, [])

    def test_room_ownership_and_approval(self):
        identity = self.room(False)
        self.assertEqual(self.call('GET', '/rooms', self.tenant).json, [])
        self.assertEqual(self.call('GET', f'/rooms/{identity}', self.other_owner).status_code, 404)
        self.assertEqual(self.call('PUT', f'/rooms/{identity}', self.other_owner, self.room_body).status_code, 403)
        self.assertEqual(self.call('DELETE', f'/rooms/{identity}', self.other_owner).status_code, 403)
        self.assertEqual(self.call('POST', '/rooms', self.tenant, self.room_body).status_code, 403)
        self.assertEqual(self.call('GET', '/rooms?scope=all', self.owner).status_code, 403)
        self.call('PUT', f'/admin/rooms/{identity}', self.admin, dict(status='approved', reason=''))
        self.assertEqual(len(self.call('GET', '/rooms', self.tenant).json), 1)
        self.call('PUT', f'/rooms/{identity}', self.owner, {**self.room_body, 'status': 'approved', 'ownerId': 'forged'})
        self.assertEqual(self.call('GET', '/rooms', self.tenant).json, [])
        self.assertEqual(self.call('GET', '/rooms?scope=mine', self.owner).json[0]['status'], 'pending')

    def test_favorites_are_private(self):
        identity = self.room()
        self.call('PUT', f'/favorites/{identity}', self.tenant, dict(saved=True))
        self.assertEqual(self.call('GET', '/favorites', self.tenant).json, [identity])
        self.assertEqual(self.call('GET', '/favorites', self.other).json, [])
        self.call('PUT', f'/favorites/{identity}', self.tenant, dict(saved=False))
        self.assertEqual(self.call('GET', '/favorites', self.tenant).json, [])

    def test_reviews_uniqueness_permissions_and_moderation(self):
        identity = self.room()
        path = f'/rooms/{identity}/review'
        self.assertEqual(self.call('PUT', path, self.owner, dict(stars=5, comment='Owner self review')).status_code, 403)
        self.assertEqual(self.call('PUT', path, self.tenant, dict(stars=6, comment='Invalid rating')).status_code, 400)
        self.assertEqual(self.call('PUT', path, self.tenant, dict(stars=4, comment='Phong rat sach se')).status_code, 200)
        self.call('PUT', path, self.tenant, dict(stars=3, comment='Cap nhat danh gia'))
        reviews = self.call('GET', f'/reviews?room={identity}', self.tenant).json
        self.assertEqual(len(reviews), 1)
        review_id = reviews[0]['id']
        self.assertEqual(self.call('DELETE', f'/reviews/{review_id}', self.other).status_code, 403)
        self.assertEqual(self.call('PUT', f'/reviews/{review_id}/reply', self.other_owner, dict(reply='Fake')).status_code, 403)
        self.assertEqual(self.call('PUT', f'/reviews/{review_id}/reply', self.owner, dict(reply='Cam on ban')).status_code, 200)
        self.assertEqual(self.call('GET', f'/rooms/{identity}', self.tenant).json['rating'], 3)
        self.call('PUT', f'/admin/reviews/{review_id}', self.admin, dict(hidden=True))
        self.assertEqual(self.call('GET', f'/reviews?room={identity}', self.other).json, [])
        self.assertEqual(self.call('GET', f'/rooms/{identity}', self.tenant).json['reviewCount'], 0)
        self.call('PUT', path, self.tenant, dict(stars=5, comment='Edit does not unhide'))
        self.assertEqual(self.call('GET', f'/reviews?room={identity}', self.other).json, [])
        self.call('PUT', f'/admin/reviews/{review_id}', self.admin, dict(hidden=False))
        self.assertEqual(self.call('GET', f'/rooms/{identity}', self.tenant).json['rating'], 5)

    def test_booking_lifecycle_and_access(self):
        identity = self.room()
        body = dict(roomId=identity, scheduled=(datetime.now(timezone.utc) + timedelta(days=2)).isoformat(), message='', phone='0912345678')
        self.assertEqual(self.call('POST', '/bookings', self.tenant, body).status_code, 201)
        self.assertEqual(self.call('POST', '/bookings', self.tenant, body).status_code, 409)
        self.assertEqual(self.call('GET', '/bookings', self.other_owner).json, [])
        bid = self.call('GET', '/bookings', self.owner).json[0]['id']
        self.assertEqual(self.call('PUT', f'/bookings/{bid}', self.other_owner, dict(status='confirmed')).status_code, 403)
        self.assertEqual(self.call('PUT', f'/bookings/{bid}', self.tenant, dict(status='confirmed')).status_code, 403)
        self.assertEqual(self.call('PUT', f'/bookings/{bid}', self.owner, dict(status='confirmed')).status_code, 200)
        self.assertEqual(self.call('PUT', f'/bookings/{bid}', self.tenant, dict(status='cancelled')).status_code, 200)
        self.assertEqual(self.call('PUT', f'/bookings/{bid}', self.owner, dict(status='completed')).status_code, 403)
        self.assertEqual(self.call('POST', '/bookings', self.tenant, {**body, 'scheduled': '2020-01-01T00:00:00Z'}).status_code, 400)

    def test_reports_and_user_block(self):
        identity = self.room()
        body = dict(roomId=identity, reason='Thong tin khong dung nhu mo ta')
        self.assertEqual(self.call('POST', '/reports', self.tenant, body).status_code, 201)
        self.assertEqual(self.call('POST', '/reports', self.tenant, body).status_code, 409)
        self.assertEqual(self.call('GET', '/reports', self.other).json, [])
        report = self.call('GET', '/reports', self.admin).json[0]
        self.assertEqual(self.call('PUT', f'/admin/reports/{report["id"]}', self.admin, dict(resolution='Da kiem tra va an tin')).status_code, 200)
        owner_id = self.call('GET', '/me', self.owner).json['id']
        self.call('PUT', f'/admin/users/{owner_id}', self.admin, dict(blocked=True))
        self.assertEqual(self.call('GET', '/me', self.owner).status_code, 401)
        self.assertEqual(self.call('GET', '/rooms', self.tenant).json, [])
        admin_id = self.call('GET', '/me', self.admin).json['id']
        self.assertEqual(self.call('PUT', f'/admin/users/{admin_id}', self.admin, dict(blocked=True)).status_code, 403)
        self.call('PUT', f'/admin/users/{owner_id}', self.admin, dict(blocked=False))
        self.assertEqual(self.call('GET', '/me', self.owner).status_code, 401)
        self.assertEqual(len(self.call('GET', '/rooms', self.tenant).json), 1)

    def test_password_revokes_all_sessions_and_no_plaintext_storage(self):
        second = self.login('tenant@example.test', 'password-12345')
        self.assertEqual(self.call('POST', '/auth/password', self.tenant, dict(currentPassword='password-12345', newPassword='new-password-6789')).status_code, 200)
        self.assertEqual(self.call('GET', '/me', second).status_code, 401)
        self.assertEqual(self.call('GET', '/me', self.tenant).status_code, 401)
        self.login('tenant@example.test', 'new-password-6789')
        with closing(connect(self.app.config['DATABASE'])) as conn:
            passwords = [r[0] for r in conn.execute('SELECT password FROM users')]
            self.assertTrue(all('password' not in p for p in passwords))
            tokens = [r[0] for r in conn.execute('SELECT token_hash FROM sessions')]
            self.assertNotIn(self.admin, tokens)

    def test_delete_cascades_and_data_survives_restart(self):
        identity = self.room()
        self.call('PUT', f'/favorites/{identity}', self.tenant, dict(saved=True))
        self.call('PUT', f'/rooms/{identity}/review', self.tenant, dict(stars=4, comment='Phong sach se va dep'))
        restarted = create_app(self.app.config['DATABASE']).test_client()
        self.assertEqual(restarted.get('/rooms', headers={'Authorization': f'Bearer {self.tenant}'}).json[0]['id'], identity)
        self.assertEqual(self.call('DELETE', f'/rooms/{identity}', self.owner).status_code, 200)
        self.assertEqual(self.call('GET', '/favorites', self.tenant).json, [])
        self.assertEqual(self.call('GET', '/reviews', self.admin).json, [])


if __name__ == '__main__':
    unittest.main()
