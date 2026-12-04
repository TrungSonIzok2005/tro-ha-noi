import base64
from concurrent.futures import ThreadPoolExecutor
from datetime import timedelta
from io import BytesIO
import secrets
import unittest

from PIL import Image
from rentals import today
import test_rentals


def qr_fixture():
    # Private test image only: no real bank destination or live payment data.
    output = BytesIO()
    Image.new('RGB', (240, 240), 'white').save(output, format='PNG')
    return 'data:image/png;base64,' + base64.b64encode(output.getvalue()).decode('ascii')


class QrPaymentTests(unittest.TestCase):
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

    def profile_body(self):
        return dict(bank_name='TEST BANK', account_number='0000000000', account_name='TEST ONLY',
            instructions='PRIVATE TEST - DO NOT TRANSFER', qr_image=qr_fixture(), enabled=True)

    def prepare(self):
        result = self.call('PUT', '/landlord/payment-profile', self.owner, self.profile_body())
        self.assertEqual(result.status_code, 200, result.json)
        _, lease = self.lease(tenant_email='tenant@example.test')
        invoice = self.invoice(lease['id'])
        self.base = f'/tenant/invoices/{invoice["id"]}'
        self.invoice_path = f'/landlord/invoices/{invoice["id"]}'
        self.details = self.call('GET', self.base + '/transfer', self.tenant).json
        self.body = dict(amount=invoice['total'], paid_on=today().isoformat(), reference='TEST-REFERENCE',
            profile_revision=result.json['revision'], request_key=secrets.token_hex(16))
        return invoice, lease

    def submit(self, **updates):
        return self.call('POST', self.base + '/transfer-requests', self.tenant, {**self.body, **updates})

    def review(self, identity, decision='approved', token=None, **updates):
        return self.call('POST', f'/landlord/transfer-requests/{identity}/review', token or self.owner,
            dict(decision=decision, review_note='Test verification', **updates))

    def test_transfer_only_becomes_paid_after_owner_confirmation(self):
        invoice, _ = self.prepare()
        self.assertTrue(self.details['profile']['configured'])
        self.assertEqual(self.details['memo'], 'TRO ' + invoice['id'].upper())
        sent = self.submit()
        self.assertEqual(sent.status_code, 201, sent.json)
        identity = sent.json['id']
        self.assertEqual(self.submit().json['id'], identity)
        self.assertEqual(self.submit(amount=1).status_code, 409)
        self.assertEqual(self.submit(request_key=secrets.token_hex(16)).status_code, 409)
        pending = self.call('GET', self.base + '/transfer', self.tenant).json
        self.assertTrue(pending['has_pending'])
        self.assertEqual(pending['remaining'], invoice['total'])
        self.assertEqual(self.call('GET', self.base, self.tenant).json['paid'], 0)
        self.assertEqual(self.call('PUT', self.invoice_path, self.owner, self.invoice_body(invoice['lease_id'])).status_code, 409)
        self.assertEqual(self.call('POST', self.invoice_path + '/payments', self.owner, self.payment(1)).status_code, 409)
        for _ in range(2):
            accepted = self.review(identity)
            self.assertEqual(accepted.status_code, 200, accepted.json)
            self.assertEqual(accepted.json['status'], 'approved')
        detail = self.call('GET', self.base, self.tenant).json
        self.assertEqual(detail['paid'], invoice['total'])
        self.assertEqual(detail['payment_count'], 1)
        self.assertEqual(detail['payments'][0]['method'], 'transfer')
        self.assertNotIn('request_key', detail['payments'][0])
        final = self.call('GET', self.base + '/transfer', self.tenant).json
        self.assertFalse(final['has_pending'])
        self.assertFalse(final['profile']['configured'])
        self.assertEqual(self.submit(request_key=secrets.token_hex(16)).status_code, 409)

    def test_roles_ownership_link_and_private_destination(self):
        invoice, lease = self.prepare()
        for token in (None, self.tenant, self.admin):
            expected = 401 if token is None else 403
            self.assertEqual(self.call('GET', '/landlord/payment-profile', token).status_code, expected)
            self.assertEqual(self.call('PUT', '/landlord/payment-profile', token, self.profile_body()).status_code, expected)
        self.assertFalse(self.call('GET', '/landlord/payment-profile', self.other_owner).json['configured'])
        self.assertEqual(self.call('GET', self.base + '/transfer', self.other).status_code, 404)
        self.assertEqual(self.call('POST', self.base + '/transfer-requests', self.other, self.body).status_code, 404)
        sent = self.submit().json
        self.assertEqual(self.call('GET', '/landlord/transfer-requests', self.other_owner).json, [])
        self.assertEqual(self.review(sent['id'], token=self.other_owner).status_code, 404)
        self.assertEqual(self.review(sent['id'], token=self.tenant).status_code, 403)
        self.assertEqual(self.call('POST', f'/tenant/transfer-requests/{sent["id"]}/cancel', self.other).status_code, 404)
        # Reassigning a lease must never expose the previous tenant's transaction reference.
        self.call('PUT', f'/landlord/leases/{lease["id"]}/tenant-account', self.owner, {'tenant_email': 'other@example.test'})
        changed = self.call('GET', self.base + '/transfer', self.other).json
        self.assertTrue(changed['has_pending'])
        self.assertEqual(changed['transfers'], [])
        self.assertEqual(self.call('GET', self.base + '/transfer', self.tenant).status_code, 404)
        # The original sender can still withdraw their pending declaration after unlinking.
        self.assertEqual(self.call('POST', f'/tenant/transfer-requests/{sent["id"]}/cancel', self.tenant).json['status'], 'cancelled')

    def test_rejection_cancellation_partial_payment_and_destination_revision(self):
        invoice, _ = self.prepare()
        sent = self.submit(amount=1000000).json
        rejected = self.call('POST', f'/landlord/transfer-requests/{sent["id"]}/review', self.owner, {'decision': 'rejected', 'review_note': ''})
        self.assertEqual(rejected.status_code, 400)
        self.assertEqual(self.review(sent['id'], 'rejected').json['status'], 'rejected')
        self.assertEqual(self.review(sent['id']).status_code, 409)
        second = self.submit(request_key=secrets.token_hex(16), amount=1000000).json
        self.assertEqual(self.review(second['id']).status_code, 200)
        self.assertEqual(self.call('GET', self.base, self.tenant).json['remaining'], invoice['total'] - 1000000)
        third = self.submit(request_key=secrets.token_hex(16), amount=100).json
        cancel_path = f'/tenant/transfer-requests/{third["id"]}/cancel'
        self.assertEqual(self.call('POST', cancel_path, self.tenant).json['status'], 'cancelled')
        self.assertEqual(self.call('POST', cancel_path, self.tenant).status_code, 200)
        self.assertEqual(self.review(third['id']).status_code, 409)
        updated = self.call('PUT', '/landlord/payment-profile', self.owner, self.profile_body()).json
        self.assertNotEqual(updated['revision'], self.body['profile_revision'])
        self.assertEqual(self.submit(request_key=secrets.token_hex(16), amount=1).status_code, 409)
        disabled = self.profile_body(); disabled['enabled'] = False
        updated = self.call('PUT', '/landlord/payment-profile', self.owner, disabled).json
        self.assertFalse(self.call('GET', self.base + '/transfer', self.tenant).json['profile']['configured'])
        self.assertEqual(self.submit(request_key=secrets.token_hex(16), amount=1, profile_revision=updated['revision']).status_code, 409)

    def test_validation_images_and_amounts(self):
        self.prepare()
        body = self.profile_body()
        for image in ('data:image/svg+xml;base64,PHN2Zy8+', 'data:image/png;base64,AAAA', 'https://example.test/qr.png'):
            self.assertEqual(self.call('PUT', '/landlord/payment-profile', self.owner, {**body, 'qr_image': image}).status_code, 400)
        for amount in (-1, 0, True, 1.2, 1_000_000_001):
            self.assertEqual(self.submit(amount=amount).status_code, 400)
        self.assertEqual(self.submit(amount=self.body['amount'] + 1).status_code, 409)
        self.assertEqual(self.submit(paid_on=(today() + timedelta(days=1)).isoformat()).status_code, 400)
        self.assertEqual(self.submit(request_key='short').status_code, 400)
        without_image = {k: v for k, v in body.items() if k != 'qr_image'}
        self.assertEqual(self.call('PUT', '/landlord/payment-profile', self.owner, without_image).status_code, 200)
        self.assertEqual(self.call('PUT', '/landlord/payment-profile', self.owner, {**without_image, 'account_number': '1111111111'}).status_code, 400)
        # A decoded image bigger than the old 64 KB API limit is valid on this endpoint only.
        output = BytesIO(); Image.frombytes('RGB', (240, 240), secrets.token_bytes(240 * 240 * 3)).save(output, format='PNG')
        body['qr_image'] = 'data:image/png;base64,' + base64.b64encode(output.getvalue()).decode('ascii')
        self.assertEqual(self.call('PUT', '/landlord/payment-profile', self.owner, body).status_code, 200)
        self.assertEqual(self.call('PUT', '/me', self.owner, {'name': 'x' * 70000}).status_code, 413)

    def test_large_phone_qr_upload_and_failed_replacement_preserves_profile(self):
        body = self.profile_body()
        output = BytesIO()
        Image.new('RGB', (1440, 3200), 'white').save(output, format='JPEG')
        body['qr_image'] = 'data:image/jpeg;base64,' + base64.b64encode(output.getvalue()).decode('ascii')
        saved = self.call('PUT', '/landlord/payment-profile', self.owner, body)
        self.assertEqual(saved.status_code, 200, saved.json)
        with Image.open(BytesIO(base64.b64decode(saved.json['qr_image'].split(',')[1]))) as result:
            self.assertEqual(result.size, (922, 2048))
        bad = self.call('PUT', '/landlord/payment-profile', self.owner, {**body, 'qr_image': 'data:image/jpeg;base64,AAAA'})
        self.assertEqual(bad.status_code, 400)
        profile = self.call('GET', '/landlord/payment-profile', self.owner).json
        self.assertEqual(profile['revision'], saved.json['revision'])
        self.assertEqual(profile['qr_image'], saved.json['qr_image'])

    def test_concurrent_submission_and_confirmation_record_once(self):
        self.prepare()
        def send(_):
            with self.app.test_client() as client:
                return client.post(self.base + '/transfer-requests', json={**self.body, 'request_key': secrets.token_hex(16)}, headers={'Authorization': 'Bearer ' + self.tenant})
        with ThreadPoolExecutor(max_workers=3) as pool:
            results = list(pool.map(send, range(3)))
        self.assertEqual(sorted(r.status_code for r in results), [201, 409, 409])
        identity = next(r.json['id'] for r in results if r.status_code == 201)
        def confirm(_):
            with self.app.test_client() as client:
                return client.post(f'/landlord/transfer-requests/{identity}/review', json={'decision': 'approved'}, headers={'Authorization': 'Bearer ' + self.owner})
        with ThreadPoolExecutor(max_workers=3) as pool:
            results = list(pool.map(confirm, range(3)))
        self.assertEqual([r.status_code for r in results], [200, 200, 200])
        self.assertEqual(self.call('GET', self.base, self.tenant).json['payment_count'], 1)
