from concurrent.futures import ThreadPoolExecutor
from datetime import timedelta
import secrets
import unittest

import test_api
from rentals import today


class RentalTests(unittest.TestCase):
    # Reuse isolated MySQL setup/helpers; keep the API suite in its original class.
    setUp = test_api.ApiTests.setUp
    tearDown = test_api.ApiTests.tearDown
    call = test_api.ApiTests.call
    register = test_api.ApiTests.register
    login = test_api.ApiTests.login
    room = test_api.ApiTests.room
    def lease_body(self, room_id, **updates):
        return dict(room_id=room_id, tenant_name='Nguoi thue dai dien', tenant_phone='0912345678',
            start_date=(today() - timedelta(days=40)).isoformat(), end_date=(today() + timedelta(days=20)).isoformat(),
            monthly_rent=3000000, max_occupants=2, deposit=3000000, notes='', **updates)

    def lease(self, **updates):
        identity = self.room()
        body = self.lease_body(identity)
        body.update(updates)
        response = self.call('POST', '/landlord/leases', self.owner, body)
        self.assertEqual(response.status_code, 201, response.json)
        return identity, response.json

    def invoice_body(self, lease_id):
        return dict(lease_id=lease_id, period=today().strftime('%Y-%m'), due_date=today().isoformat(),
            rent=3000000, electricity_units=50, electricity_rate=3500, water_units=4, water_rate=20000,
            service_fee=100000, discount=50000, notes='')

    def invoice(self, lease_id):
        response = self.call('POST', '/landlord/invoices', self.owner, self.invoice_body(lease_id))
        self.assertEqual(response.status_code, 201, response.json)
        return response.json

    def payment(self, amount, **updates):
        return dict(amount=amount, paid_on=today().isoformat(), method='cash', reference='', request_key=secrets.token_hex(16), **updates)

    def test_rental_owner_gate_and_room_history(self):
        room_id, lease = self.lease()
        self.assertEqual(lease['occupant_count'], 1)
        self.assertEqual(lease['days_stayed'], 40)
        self.assertEqual(lease['days_remaining'], 20)
        self.assertEqual(lease['stay_status'], 'expiring')
        self.assertFalse(self.call('GET', f'/rooms/{room_id}', self.owner).json['available'])
        for actor in (self.tenant, self.admin):
            self.assertEqual(self.call('GET', '/landlord/leases', actor).status_code, 403)
            self.assertEqual(self.call('GET', '/landlord/invoices', actor).status_code, 403)
        self.assertEqual(self.call('GET', '/landlord/leases', self.other_owner).json, [])
        self.assertEqual(self.call('POST', '/landlord/leases', self.other_owner, self.lease_body(room_id)).status_code, 404)
        self.assertEqual(self.call('POST', '/landlord/leases', self.owner, self.lease_body(room_id)).status_code, 409)
        self.assertEqual(self.call('PUT', f'/rooms/{room_id}/availability', self.owner, {'available': True}).status_code, 409)
        self.assertEqual(self.call('PUT', f'/rooms/{room_id}', self.owner, self.room_body).status_code, 409)
        self.assertEqual(self.call('DELETE', f'/rooms/{room_id}', self.owner).status_code, 409)
        self.assertEqual(self.call('DELETE', f'/rooms/{room_id}', self.admin).status_code, 409)
        path = f'/landlord/leases/{lease["id"]}'
        self.assertEqual(self.call('PUT', path, self.other_owner, {'end_date': today().isoformat()}).status_code, 404)
        updated = self.call('PUT', path, self.owner, dict(end_date=(today() + timedelta(days=90)).isoformat(), monthly_rent=3200000, max_occupants=2, notes='Gia han'))
        self.assertEqual(updated.status_code, 200)
        self.assertEqual(updated.json['stay_status'], 'staying')

    def test_rental_resident_capacity_leave_and_checkout(self):
        room_id, lease = self.lease()
        path = f'/landlord/leases/{lease["id"]}'
        person = dict(name='Nguoi o cung', phone='', move_in=today().isoformat(), notes='')
        self.assertEqual(self.call('POST', path + '/residents', self.other_owner, person).status_code, 404)
        response = self.call('POST', path + '/residents', self.owner, person)
        self.assertEqual(response.status_code, 201, response.json)
        self.assertEqual(response.json['occupant_count'], 2)
        second = next(p for p in response.json['residents'] if p['name'] == 'Nguoi o cung')
        self.assertEqual(self.call('POST', path + '/residents', self.owner, {**person, 'name': 'Nguoi thu ba'}).status_code, 409)
        leave = f'/landlord/residents/{second["id"]}/leave'
        self.assertEqual(self.call('POST', leave, self.other_owner, {'move_out': today().isoformat()}).status_code, 404)
        self.assertEqual(self.call('POST', leave, self.owner, {'move_out': (today() + timedelta(days=1)).isoformat()}).status_code, 400)
        self.assertEqual(self.call('POST', leave, self.owner, {'move_out': today().isoformat()}).json['occupant_count'], 1)
        self.assertEqual(self.call('POST', leave, self.owner, {'move_out': today().isoformat()}).status_code, 409)
        self.assertEqual(self.call('POST', path + '/residents', self.owner, {**person, 'name': 'Nguoi moi'}).json['occupant_count'], 2)
        invoice = self.invoice(lease['id'])
        ended = self.call('POST', path + '/end', self.owner, {'actual_end_date': today().isoformat()})
        self.assertEqual(ended.status_code, 200, ended.json)
        self.assertEqual(ended.json['occupant_count'], 0)
        self.assertEqual(ended.json['status'], 'ended')
        self.assertTrue(self.call('GET', f'/rooms/{room_id}', self.owner).json['available'])
        self.assertEqual(self.call('POST', path + '/residents', self.owner, person).status_code, 409)
        self.assertEqual(self.call('POST', path + '/end', self.owner, {'actual_end_date': today().isoformat()}).status_code, 409)
        self.assertEqual(self.call('GET', '/landlord/invoices', self.owner).json[0]['remaining'], invoice['total'])
        self.assertEqual(self.call('DELETE', f'/rooms/{room_id}', self.owner).status_code, 409)
        # A new tenancy can start after checkout; former debt remains attached to its old tenancy.
        self.assertEqual(self.call('POST', '/landlord/leases', self.owner, self.lease_body(room_id)).status_code, 409)
        self.assertEqual(self.call('POST', '/landlord/leases', self.owner, {**self.lease_body(room_id), 'start_date': today().isoformat()}).status_code, 201)

    def test_rental_dates_invoice_calculation_and_edit(self):
        room_id, lease = self.lease()
        self.assertEqual(self.call('POST', '/landlord/leases', self.owner, {**self.lease_body(room_id), 'start_date': '2026-02-30'}).status_code, 400)
        invoice = self.invoice(lease['id'])
        self.assertEqual(invoice['total'], 3305000)
        self.assertEqual(invoice['remaining'], 3305000)
        self.assertEqual(invoice['status'], 'unpaid')
        self.assertEqual(self.call('POST', '/landlord/invoices', self.owner, self.invoice_body(lease['id'])).status_code, 409)
        self.assertEqual(self.call('GET', '/landlord/invoices', self.other_owner).json, [])
        self.assertEqual(self.call('POST', '/landlord/invoices', self.other_owner, self.invoice_body(lease['id'])).status_code, 404)
        path = f'/landlord/invoices/{invoice["id"]}'
        body = {**self.invoice_body(lease['id']), 'rent': 3100000}
        self.assertEqual(self.call('PUT', path, self.other_owner, body).status_code, 404)
        edited = self.call('PUT', path, self.owner, body)
        self.assertEqual(edited.json['total'], 3405000)
        self.assertEqual(self.call('PUT', path, self.owner, {**body, 'discount': 10000000}).status_code, 400)
        self.assertEqual(self.call('PUT', path, self.owner, {**body, 'electricity_units': 1.5}).status_code, 400)
        self.assertEqual(self.call('PUT', path, self.owner, {**body, 'period': '2026-13'}).status_code, 400)
        self.assertEqual(self.call('PUT', path, self.owner, {**body, 'period': '2000-01'}).status_code, 400)

    def test_rental_payment_partial_full_idempotency_and_scope(self):
        _, lease = self.lease()
        invoice = self.invoice(lease['id'])
        path = f'/landlord/invoices/{invoice["id"]}'
        body = self.payment(1000000)
        self.assertEqual(self.call('POST', path + '/payments', self.other_owner, body).status_code, 404)
        for actor in (self.tenant, self.admin):
            self.assertEqual(self.call('POST', path + '/payments', actor, body).status_code, 403)
        first = self.call('POST', path + '/payments', self.owner, body)
        self.assertEqual(first.status_code, 201, first.json)
        self.assertEqual(first.json['status'], 'partial')
        self.assertEqual(first.json['remaining'], 2305000)
        duplicate = self.call('POST', path + '/payments', self.owner, body)
        self.assertEqual(duplicate.status_code, 200)
        self.assertEqual(len(duplicate.json['payments']), 1)
        self.assertEqual(self.call('POST', path + '/payments', self.owner, {**body, 'amount': 2000000}).status_code, 409)
        self.assertEqual(self.call('PUT', path, self.owner, self.invoice_body(lease['id'])).status_code, 409)
        self.assertEqual(self.call('POST', path + '/payments', self.owner, self.payment(2305001)).status_code, 409)
        self.assertEqual(self.call('POST', path + '/payments', self.owner, {**self.payment(1), 'paid_on': (today() + timedelta(days=1)).isoformat()}).status_code, 400)
        final = self.call('POST', path + '/payments', self.owner, {**self.payment(2305000), 'method': 'transfer'})
        self.assertEqual(final.json['status'], 'paid')
        self.assertEqual(final.json['remaining'], 0)
        self.assertEqual(len(final.json['payments']), 2)
        self.assertEqual(self.call('POST', path + '/payments', self.owner, self.payment(1)).status_code, 409)

    def test_rental_overdue_and_concurrent_payment_locking(self):
        _, lease = self.lease(end_date=(today() + timedelta(days=30)).isoformat())
        invoice = self.invoice(lease['id'])
        path = f'/landlord/invoices/{invoice["id"]}/payments'
        def pay(key):
            with self.app.test_client() as client:
                return client.post(path, json={**self.payment(invoice['total']), 'request_key': key}, headers={'Authorization': f'Bearer {self.owner}'}).status_code
        with ThreadPoolExecutor(max_workers=2) as pool:
            results = list(pool.map(pay, [secrets.token_hex(16), secrets.token_hex(16)]))
        self.assertEqual(sorted(results), [201, 409])
        saved = self.call('GET', '/landlord/invoices', self.owner).json[0]
        self.assertEqual(saved['paid'], invoice['total'])
        self.assertEqual(len(saved['payments']), 1)
        # An expired rental remains occupied until explicit checkout; it is never silently released.
        other_room = self.room()
        expired = self.call('POST', '/landlord/leases', self.owner, {**self.lease_body(other_room), 'end_date': (today() - timedelta(days=1)).isoformat()})
        self.assertEqual(expired.json['stay_status'], 'expired')
        self.assertFalse(self.call('GET', f'/rooms/{other_room}', self.owner).json['available'])
        last_month = today().replace(day=1) - timedelta(days=1)
        body = {**self.invoice_body(expired.json['id']), 'period': last_month.strftime('%Y-%m'), 'due_date': last_month.isoformat()}
        overdue = self.call('POST', '/landlord/invoices', self.owner, body)
        self.assertEqual(overdue.json['status'], 'overdue')



