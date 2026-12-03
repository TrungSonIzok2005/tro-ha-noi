from contextlib import closing
import unittest
from unittest.mock import patch

from database import Connection, connect
from demo_data import seed, demo_id, DEMO_PASSWORD
from demo_rentals import seed_rentals
import test_rentals


class TenantBillingTests(unittest.TestCase):
    setUp = test_rentals.RentalTests.setUp
    tearDown = test_rentals.RentalTests.tearDown
    call = test_rentals.RentalTests.call
    register = test_rentals.RentalTests.register
    login = test_rentals.RentalTests.login
    room = test_rentals.RentalTests.room
    lease_body = test_rentals.RentalTests.lease_body
    lease = test_rentals.RentalTests.lease
    invoice_body = test_rentals.RentalTests.invoice_body
    invoice = test_rentals.RentalTests.invoice
    payment = test_rentals.RentalTests.payment

    def test_explicit_account_link_scope_and_unlink(self):
        _, lease = self.lease()
        invoice = self.invoice(lease['id'])
        link = f'/landlord/leases/{lease["id"]}/tenant-account'
        detail = f'/tenant/invoices/{invoice["id"]}'
        # Every test tenant has the same phone: phone/name matching must not grant billing access.
        self.assertEqual(self.call('GET', '/tenant/invoices', self.tenant).json, [])
        self.assertEqual(self.call('GET', detail, self.tenant).status_code, 404)
        self.assertEqual(self.call('PUT', link, self.other_owner, {'tenant_email': 'tenant@example.test'}).status_code, 404)
        self.assertEqual(self.call('PUT', link, self.tenant, {'tenant_email': 'tenant@example.test'}).status_code, 403)
        for email in ('missing@example.test', 'landlord@example.test', 'admin@example.test'):
            self.assertEqual(self.call('PUT', link, self.owner, {'tenant_email': email}).status_code, 400)
        result = self.call('PUT', link, self.owner, {'tenant_email': 'TENANT@example.test'})
        self.assertEqual(result.status_code, 200)
        self.assertEqual(result.json['tenant_email'], 'tenant@example.test')
        listed = self.call('GET', '/tenant/invoices', self.tenant).json
        self.assertEqual(len(listed), 1)
        self.assertEqual(listed[0]['remaining'], invoice['total'])
        self.assertNotIn('payments', listed[0])
        self.assertNotIn('tenant_phone', listed[0])
        self.assertEqual(self.call('GET', '/tenant/invoices', self.other).json, [])
        self.assertEqual(self.call('GET', detail, self.other).status_code, 404)
        for token in (self.owner, self.admin):
            self.assertEqual(self.call('GET', '/tenant/invoices', token).status_code, 403)
        path = f'/landlord/invoices/{invoice["id"]}/payments'
        self.assertEqual(self.call('POST', path, self.tenant, self.payment(1)).status_code, 403)
        self.call('POST', path, self.owner, {**self.payment(1000000), 'reference': 'owner-private-reference'})
        details = self.call('GET', detail, self.tenant).json
        self.assertEqual(details['paid'], 1000000)
        self.assertEqual(len(details['payments']), 1)
        self.assertNotIn('request_key', details['payments'][0])
        self.assertNotIn('reference', details['payments'][0])
        self.assertEqual(self.call('PUT', link, self.owner, {'tenant_email': ''}).status_code, 200)
        self.assertEqual(self.call('GET', detail, self.tenant).status_code, 404)

    def test_create_with_tenant_email_and_read_only_history(self):
        _, lease = self.lease(tenant_email='tenant@example.test')
        invoice = self.invoice(lease['id'])
        paid = self.call('POST', f'/landlord/invoices/{invoice["id"]}/payments', self.owner, self.payment(invoice['total']))
        self.assertEqual(paid.json['remaining'], 0)
        rows = self.call('GET', '/tenant/invoices', self.tenant).json
        self.assertEqual(rows[0]['status'], 'paid')
        self.assertEqual(rows[0]['payment_count'], 1)
        self.assertEqual(self.call('GET', f'/tenant/invoices/{invoice["id"]}', self.tenant).json['paid'], invoice['total'])

    def test_list_queries_are_batched(self):
        for _ in range(3):
            _, lease = self.lease(tenant_email='tenant@example.test')
            self.invoice(lease['id'])
        original = Connection.execute
        calls = []
        def counted(connection, statement, arguments=()):
            calls.append(statement)
            return original(connection, statement, arguments)
        for path, actor, maximum in [('/rooms', self.tenant, 2), ('/landlord/leases', self.owner, 3), ('/landlord/invoices', self.owner, 3), ('/tenant/invoices', self.tenant, 3)]:
            calls.clear()
            with patch.object(Connection, 'execute', counted):
                result = self.call('GET', path, actor)
            self.assertEqual(result.status_code, 200)
            self.assertEqual(len(result.json), 3)
            self.assertLessEqual(len(calls), maximum, f'{path}: {len(calls)} SQL queries')

    def test_rental_demo_is_idempotent_and_isolated(self):
        seed(self.database)
        counts = seed_rentals(self.database)
        self.assertEqual(counts, dict(rooms=2, leases=2, residents=3, invoices=6, payments=4, links=2, skipped=0))
        student = self.login('sinhvien@demo.trohanoi.test', DEMO_PASSWORD)
        worker = self.login('nguoilaodong@demo.trohanoi.test', DEMO_PASSWORD)
        student_rows = self.call('GET', '/tenant/invoices', student).json
        worker_rows = self.call('GET', '/tenant/invoices', worker).json
        self.assertEqual(len(student_rows), 3)
        self.assertEqual(len(worker_rows), 3)
        self.assertEqual({i['status'] for i in student_rows}, {'unpaid', 'overdue', 'paid'})
        self.assertTrue(all(i['room_id'] == demo_id('billing-room-v1-r1') for i in student_rows))
        self.assertTrue(all(i['room_id'] == demo_id('billing-room-v1-r4') for i in worker_rows))
        self.assertEqual(self.call('GET', f'/tenant/invoices/{worker_rows[0]["id"]}', student).status_code, 404)
        self.assertEqual(self.call('GET', '/tenant/invoices', self.tenant).json, [])
        with closing(connect(self.database)) as conn:
            with conn:
                conn.execute('UPDATE rental_leases SET notes=%s WHERE id=%s', ('Edited notes', demo_id('rental-v1-r1')))
        self.assertTrue(all(n == 0 for n in seed_rentals(self.database).values()))
        with closing(connect(self.database)) as conn:
            self.assertEqual(conn.execute('SELECT notes FROM rental_leases WHERE id=%s', (demo_id('rental-v1-r1'),)).fetchone()[0], 'Edited notes')
