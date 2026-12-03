from contextlib import closing
from datetime import datetime, timezone
import os
from pathlib import Path
import secrets
import sqlite3
import tempfile
import unittest

import pymysql
from app import create_app, password_hash
from database import DATABASE_ROOT, configuration, connect, initialize
from demo_data import seed, demo_id, DEMO_PASSWORD
from migrate_sqlite import migrate


class DatasetTests(unittest.TestCase):
    def setUp(self):
        self.database = 'tro_test_' + secrets.token_hex(8)
        self.previous = os.environ['MYSQL_USER'], os.environ['MYSQL_PASSWORD']
        os.environ['MYSQL_USER'] = os.environ['MYSQL_TEST_USER']
        os.environ['MYSQL_PASSWORD'] = os.environ['MYSQL_TEST_PASSWORD']
        options = configuration(self.database)
        options.pop('database')
        with closing(pymysql.connect(**options)) as conn:
            with conn.cursor() as cursor:
                cursor.execute(f'CREATE DATABASE `{self.database}` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci')
        initialize(self.database)
        self.temp = tempfile.TemporaryDirectory()

    def tearDown(self):
        try:
            with closing(connect(self.database)) as conn:
                conn.execute(f'DROP DATABASE `{self.database}`')
            self.temp.cleanup()
        finally:
            os.environ['MYSQL_USER'], os.environ['MYSQL_PASSWORD'] = self.previous

    def source(self, email='old@example.test'):
        path = Path(self.temp.name) / 'old.sqlite3'
        with closing(sqlite3.connect(path)) as conn:
            conn.executescript((DATABASE_ROOT / 'legacy_sqlite_schema.sql').read_text(encoding='utf-8'))
            conn.execute('INSERT INTO users(id,email,name,password,role,created) VALUES (?,?,?,?,?,?)', ('old-user', email, 'Nguyễn Ánh • dữ liệu cũ', password_hash('old-password-123'), 'admin', datetime.now(timezone.utc).isoformat()))
            conn.commit()
        return path

    def test_migration_preserves_unicode_password_and_source(self):
        source = self.source()
        original = source.read_bytes()
        result = migrate(source, self.database, self.temp.name)
        self.assertEqual(result['counts']['users'], 1)
        self.assertTrue(Path(result['backup']).is_file())
        self.assertEqual(source.read_bytes(), original)
        client = create_app(self.database).test_client()
        response = client.post('/auth/login', json={'email': 'old@example.test', 'password': 'old-password-123'})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json['user']['name'], 'Nguyễn Ánh • dữ liệu cũ')
        self.assertEqual(migrate(source, self.database)['already_imported'], True)

    def test_migration_refuses_existing_target(self):
        seed(self.database)
        with self.assertRaisesRegex(ValueError, 'must be empty'):
            migrate(self.source(), self.database, self.temp.name)
        with closing(connect(self.database)) as conn:
            self.assertEqual(conn.execute('SELECT COUNT(*) FROM users').fetchone()[0], 5)

    def test_demo_is_repeatable_and_preserves_edits(self):
        self.assertEqual(seed(self.database), {'users': 5, 'rooms': 12, 'reviews': 8, 'bookings': 4, 'favorites': 4, 'reports': 2})
        with closing(connect(self.database)) as conn:
            with conn:
                conn.execute('UPDATE users SET password=%s WHERE id=%s', (password_hash('changed-password-123'), demo_id('student')))
                conn.execute('UPDATE rooms SET title=%s WHERE id=%s', ('Edited demo title', demo_id('r1')))
        self.assertTrue(all(n == 0 for n in seed(self.database).values()))
        client = create_app(self.database).test_client()
        response = client.post('/auth/login', json={'email': 'sinhvien@demo.trohanoi.test', 'password': 'changed-password-123'})
        self.assertEqual(response.status_code, 200)
        token = response.json['token']
        rooms = client.get('/rooms', headers={'Authorization': f'Bearer {token}'}).json
        self.assertEqual(len(rooms), 8)
        self.assertTrue(all(r['demo'] for r in rooms))
        room = next(r for r in rooms if r['id'] == demo_id('r1'))
        self.assertEqual(room['rating'], 4.5)
        self.assertEqual(room['title'], 'Edited demo title')
        self.assertEqual(client.post('/auth/login', json={'email': 'sinhvien@demo.trohanoi.test', 'password': DEMO_PASSWORD}).status_code, 401)

    def test_demo_email_collision_rolls_back(self):
        with closing(connect(self.database)) as conn:
            with conn:
                conn.execute('INSERT INTO users(id,email,name,password,role,created) VALUES (%s,%s,%s,%s,%s,%s)', ('existing', 'chutro1@demo.trohanoi.test', 'Existing', password_hash('existing-password'), 'landlord', datetime.now(timezone.utc).isoformat()))
        with self.assertRaisesRegex(ValueError, 'collision'):
            seed(self.database)
        with closing(connect(self.database)) as conn:
            self.assertEqual(conn.execute('SELECT COUNT(*) FROM users').fetchone()[0], 1)
            self.assertEqual(conn.execute('SELECT COUNT(*) FROM rooms').fetchone()[0], 0)


if __name__ == '__main__':
    unittest.main()
