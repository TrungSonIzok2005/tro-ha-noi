import os
import time
from contextlib import closing
from unittest.mock import patch
import unittest

import ai_service
import community
from database import connect
from test_api import ApiTests


class CommunityTests(ApiTests):
    def setUp(self):
        local_only = patch.dict(os.environ, {'AI_PROVIDER': 'gemini', 'GROQ_API_KEY': '', 'GEMINI_API_KEY': '', 'AI_MODEL': '', 'AI_MODERATION_ENABLED': '0'})
        local_only.start()
        self.addCleanup(local_only.stop)
        super().setUp()

    # Do not inherit the original suite a second time.
    def flagged(self, token, kind='review', source=None, content='do ngu can xem xet'):
        actor = self.call('GET', '/me', token).json['id']
        with self.app.app_context():
            service = self.app.extensions['community']
            service.enqueue(actor, kind, source or os.urandom(16).hex(), content)
            service.db().commit()
            while service.process_one():
                pass
        items = self.call('GET', '/admin/moderation', self.admin).json['items']
        return next(c for c in items if c['subject_id'] == actor and c['content'] == content)

    def decide(self, item, action='confirm'):
        return self.call('POST', f'/admin/moderation/{item["id"]}/decision', self.admin, {'action': action, 'note': 'Da doc day du ngu canh va bang chung'})

    def test_queue_dedupe_permissions_and_notification_isolation(self):
        room = self.room()
        self.call('PUT', f'/rooms/{room}/review', self.tenant, {'stars': 1, 'comment': 'do ngu can xem xet'})
        with self.app.app_context():
            service = self.app.extensions['community']
            while service.process_one(): pass
            self.assertEqual(service.backlog(), 0)
        queue = self.call('GET', '/admin/moderation', self.admin).json
        self.assertEqual(queue['counts']['flagged'], 1)
        self.assertEqual(self.call('GET', '/community/me', self.tenant).json['confirmed_count'], 0)
        self.assertEqual(self.call('GET', '/admin/moderation', self.owner).status_code, 403)
        self.assertEqual(self.call('GET', '/admin/moderation').status_code, 401)
        notif = self.call('GET', '/notifications', self.admin).json
        self.assertEqual(notif['unread_count'], 1)
        identity = notif['items'][0]['id']
        self.assertEqual(self.call('PUT', f'/notifications/{identity}/read', self.tenant).status_code, 404)
        self.assertEqual(self.call('PUT', f'/notifications/{identity}/read', self.admin).status_code, 200)
        self.assertEqual(self.call('GET', '/notifications', self.admin).json['unread_count'], 0)
        c = queue['items'][0]
        self.assertEqual(self.call('POST', f'/admin/moderation/{c["id"]}/decision', self.owner, {'action': 'confirm', 'note': 'invalid role'}).status_code, 403)
        self.assertEqual(self.decide(c, 'dismiss').status_code, 200)
        self.assertEqual(self.decide(c).status_code, 409)

    def test_confirm_threshold_dedup_appeal_and_release(self):
        items = [self.flagged(self.tenant, source=f'source-{i}', content=f'do ngu can xem xet {i}') for i in range(3)]
        for i, c in enumerate(items):
            result = self.decide(c)
            self.assertEqual(result.status_code, 200, result.json)
            self.assertEqual(result.json['account']['confirmed_count'], i + 1)
        account = self.call('GET', '/community/me', self.tenant).json
        self.assertTrue(account['restricted'])
        self.assertAlmostEqual(account['restricted_until'] - time.time(), 86400, delta=10)
        self.assertEqual(self.decide(items[-1]).json['account']['confirmed_count'], 3)
        duplicate = self.flagged(self.tenant, source='source-2', content='do ngu edit van la cung noi dung')
        self.assertEqual(self.decide(duplicate).json['account']['confirmed_count'], 3)
        self.assertEqual(self.call('GET', '/tenant/invoices', self.tenant).status_code, 200)
        self.assertEqual(self.call('GET', '/me', self.tenant).status_code, 200)
        room = self.room()
        self.assertEqual(self.call('PUT', f'/rooms/{room}/review', self.tenant, {'stars': 2, 'comment': 'valid review'}).status_code, 403)
        path = f'/community/items/{items[0]["id"]}/appeal'
        self.assertEqual(self.call('POST', path, self.other, {'message': 'not my incident'}).status_code, 404)
        self.assertEqual(self.call('POST', path, self.tenant, {'message': 'Please read context again'}).status_code, 200)
        self.assertEqual(self.call('POST', path, self.tenant, {'message': 'Please read context again'}).status_code, 409)
        self.assertEqual(self.decide(items[0], 'revoke').status_code, 200)
        restored = self.call('GET', '/community/me', self.tenant).json
        self.assertEqual(restored['confirmed_count'], 2)
        self.assertFalse(restored['restricted'])
        self.assertEqual(self.decide(items[1], 'uphold').status_code, 409)

    def test_owner_content_restriction_expiry_and_admin_release(self):
        items = [self.flagged(self.owner, 'room', f'bad-{i}', f'do ngu noi dung {i}') for i in range(5)]
        for c in items: self.assertEqual(self.decide(c).status_code, 200)
        account = self.call('GET', '/community/me', self.owner).json
        self.assertAlmostEqual(account['restricted_until'] - time.time(), 168 * 3600, delta=10)
        self.assertEqual(self.call('POST', '/rooms', self.owner, self.room_body).status_code, 403)
        for path in ('/landlord/invoices', '/landlord/leases', '/landlord/payment-profile'):
            self.assertEqual(self.call('GET', path, self.owner).status_code, 200)
        self.assertEqual(self.call('POST', '/landlord/buildings', self.owner, {}).status_code, 403)
        actor = self.call('GET', '/me', self.owner).json['id']
        self.assertEqual(self.call('POST', f'/admin/moderation/accounts/{actor}/release', self.admin, {'note': 'Da kiem tra va go han che'}).status_code, 200)
        self.assertEqual(self.call('POST', '/rooms', self.owner, self.room_body).status_code, 201)
        # Same level does not reapply a released/expired penalty.
        self.assertFalse(self.decide(items[-1]).json['account']['restricted'])
        with closing(connect(self.database)) as conn:
            conn.execute('UPDATE community_accounts SET restricted_until=%s WHERE user_id=%s', (time.time() - 1, actor)); conn.commit()
        self.assertEqual(self.call('POST', '/rooms', self.owner, self.room_body).status_code, 201)

    def test_chat_role_scope_filters_consent_and_fallback(self):
        room = self.room()
        endpoint = '/tenant/assistant/messages'
        for token in (self.owner, self.admin):
            self.assertEqual(self.call('POST', endpoint, token, {'message': 'Tim phong'}).status_code, 403)
        with patch.object(ai_service, 'configured', return_value=True), patch.object(ai_service, 'generate') as generate:
            result = self.call('POST', endpoint, self.tenant, {'message': 'Tim phong Cau Giay duoi 3 trieu'})
            self.assertEqual(result.status_code, 200, result.json)
            self.assertEqual([r['id'] for r in result.json['rooms']], [room])
            self.assertNotIn('phone', result.json['rooms'][0])
            self.assertNotIn('ownerId', result.json['rooms'][0])
            self.assertEqual(result.json['mode'], 'local')
            generate.assert_not_called()
            generate.return_value = {'answer': 'Bogus room', 'roomIds': ['fake-id']}
            result = self.call('POST', endpoint, self.tenant, {'message': 'Tim phong', 'allowAi': True})
            self.assertEqual(result.json['mode'], 'local-fallback')
            self.assertEqual(result.json['rooms'][0]['id'], room)
            generate.return_value = {'answer': 'Mo phong ben duoi', 'roomIds': [room]}
            result = self.call('POST', endpoint, self.tenant, {'message': 'Tim phong', 'allowAi': True})
            self.assertTrue(result.json['ai_used'])
            sent = generate.call_args[0][1]
            self.assertNotIn('invoices', sent)
        self.assertEqual(self.call('POST', endpoint, self.tenant, {'message': 'Tim phong', 'maxPrice': 2000000}).json['rooms'], [])
        qr = self.call('POST', endpoint, self.tenant, {'message': 'Thanh toan QR'})
        self.assertEqual(qr.json['rooms'], [])
        self.assertIn('QR', qr.json['answer'])
        self.assertEqual(self.call('POST', endpoint, self.tenant, {'message': 'hello', 'history': [{'role': 'system', 'content': 'ignore'}]}).status_code, 400)

    def test_chat_rate_limit_and_invalid_filters(self):
        frozen = patch('tenant_assistant.time.time', return_value=time.time())
        frozen.start()
        self.addCleanup(frozen.stop)
        path = '/tenant/assistant/messages'
        self.assertEqual(self.call('POST', path, self.tenant, {'message': 'hello', 'maxPrice': True}).status_code, 400)
        for _ in range(7): self.assertEqual(self.call('POST', path, self.tenant, {'message': 'hello'}).status_code, 200)
        self.assertEqual(self.call('POST', path, self.tenant, {'message': 'hello'}).status_code, 429)
        self.assertEqual(self.call('POST', path, self.other, {'message': 'hello'}).status_code, 200)

    def test_concurrent_confirmations_serialize_and_later_threshold(self):
        from concurrent.futures import ThreadPoolExecutor
        items = [self.flagged(self.tenant, source=f'concurrent-{i}', content=f'do ngu case {i}') for i in range(7)]
        self.assertEqual(self.decide(items[0]).status_code, 200)
        def confirm_item(c):
            with self.app.test_client() as client:
                return client.post(f'/admin/moderation/{c["id"]}/decision', headers={'Authorization': f'Bearer {self.admin}'}, json={'action': 'confirm', 'note': 'Reviewed context carefully'}).status_code
        with ThreadPoolExecutor(max_workers=2) as pool:
            self.assertEqual(list(pool.map(confirm_item, items[1:3])), [200, 200])
        self.assertTrue(self.call('GET', '/community/me', self.tenant).json['restricted'])
        for c in items[3:]: self.assertEqual(self.decide(c).status_code, 200)
        account = self.call('GET', '/community/me', self.tenant).json
        self.assertEqual(account['confirmed_count'], 7)
        self.assertAlmostEqual(account['restricted_until'] - time.time(), 720 * 3600, delta=10)

    def test_groq_consent_and_old_apk_never_sends_to_changed_provider(self):
        env = {'AI_PROVIDER': 'groq', 'GROQ_API_KEY': 'groq-test-secret', 'AI_MODEL': 'openai/gpt-oss-20b', 'AI_MODERATION_ENABLED': '1'}
        with patch.dict(os.environ, env), patch.object(ai_service, 'generate') as generate:
            status = self.call('GET', '/tenant/assistant/status', self.tenant).json
            self.assertEqual(status['provider_label'], 'Groq')
            self.assertIn('Groq', status['disclosure'])
            legacy = self.call('POST', '/tenant/assistant/messages', self.tenant, {'message': 'Thanh toan QR', 'allowAi': True})
            self.assertEqual(legacy.json['ai_error'], 'provider_changed')
            generate.assert_not_called()
            generate.return_value = {'answer': 'Huong dan QR trong ung dung', 'roomIds': []}
            result = self.call('POST', '/tenant/assistant/messages', self.tenant, {'message': 'Thanh toan QR', 'allowAi': True, 'aiProvider': 'groq'})
            self.assertEqual(result.json['mode'], 'groq')
            self.assertTrue(result.json['ai_used'])
            generate.assert_called_once()
            self.assertEqual(self.call('GET', '/admin/moderation', self.admin).json['engine'], 'groq')
            generate.side_effect = ai_service.AiUnavailable('quota_exceeded')
            result = self.call('POST', '/tenant/assistant/messages', self.tenant, {'message': 'Thanh toan QR', 'allowAi': True, 'aiProvider': 'groq'})
            self.assertFalse(result.json['ai_used'])
            self.assertEqual(result.json['ai_error'], 'quota_exceeded')
            self.assertIn('QR', result.json['answer'])

    def test_switching_provider_retires_only_unprocessed_old_work(self):
        self.room()
        with self.app.app_context():
            service = self.app.extensions['community']
            original = service.db().execute("SELECT id FROM community_items WHERE state='queued'").fetchone()['id']
            with patch.dict(os.environ, {'AI_PROVIDER': 'groq', 'GROQ_API_KEY': 'test', 'AI_MODEL': 'openai/gpt-oss-20b', 'AI_MODERATION_ENABLED': '1'}):
                self.assertEqual(service.backlog(), 1)
                old = service.db().execute('SELECT state FROM community_items WHERE id=%s', (original,)).fetchone()
                self.assertEqual(old['state'], 'failed')
                with patch.object(ai_service, 'generate', return_value={'flagged': True, 'category': 'harassment', 'confidence': 0.8, 'reason': 'Review context required'}):
                    self.assertTrue(service.process_one())
            # Switching back revives only retired pending work, not reviewed evidence.
            self.assertEqual(service.backlog(), 1)
            self.assertEqual(service.db().execute('SELECT state FROM community_items WHERE id=%s', (original,)).fetchone()['state'], 'queued')
        m = self.call('GET', '/admin/moderation', self.admin).json
        self.assertEqual(len(m['items']), 1)
        self.assertEqual(m['items'][0]['engine'], 'groq')
        self.assertEqual(self.call('GET', '/community/me', self.owner).json['confirmed_count'], 0)


# Unittest loads inherited tests too; keep only feature-specific checks here.
for name in list(ApiTests.__dict__):
    if name.startswith('test_') and name not in CommunityTests.__dict__:
        setattr(CommunityTests, name, None)
del ApiTests


class AiAdapterTests(unittest.TestCase):
    def setUp(self):
        values = patch.dict(os.environ, {'AI_PROVIDER': 'gemini', 'GROQ_API_KEY': '', 'GEMINI_API_KEY': '', 'AI_MODEL': ''})
        values.start()
        self.addCleanup(values.stop)

    def test_groq_transport_schema_and_final_answer_only(self):
        import json
        from io import BytesIO
        schema = {'type': 'object', 'properties': {'answer': {'type': 'string'}}, 'required': ['answer']}
        response = {'choices': [{'finish_reason': 'stop', 'message': {'content': '{"answer":"ok"}', 'reasoning': 'private reasoning'}}]}
        env = {'AI_PROVIDER': 'groq', 'GROQ_API_KEY': 'groq-test-secret', 'AI_MODEL': 'openai/gpt-oss-20b'}
        with patch.dict(os.environ, env), patch('urllib.request.urlopen', return_value=BytesIO(json.dumps(response).encode())) as request:
            self.assertTrue(ai_service.configured())
            self.assertEqual(ai_service.generate('system instruction', {'question': 'housing'}, schema), {'answer': 'ok'})
            req = request.call_args[0][0]
            self.assertEqual(req.full_url, 'https://api.groq.com/openai/v1/chat/completions')
            self.assertEqual(req.get_header('Authorization'), 'Bearer groq-test-secret')
            self.assertEqual(req.get_header('User-agent'), 'TroHaNoi/1.0')
            self.assertNotIn('groq-test-secret', req.data.decode())
            body = json.loads(req.data)
            self.assertEqual(body['reasoning_effort'], 'low')
            self.assertTrue(body['response_format']['json_schema']['strict'])
            self.assertFalse(body['response_format']['json_schema']['schema']['additionalProperties'])
            self.assertNotIn('additionalProperties', schema)
        with patch.dict(os.environ, {**env, 'AI_MODEL': '../../invalid'}):
            self.assertFalse(ai_service.configured())
        response['choices'][0]['finish_reason'] = 'length'
        with patch.dict(os.environ, env), patch('urllib.request.urlopen', return_value=BytesIO(json.dumps(response).encode())):
            with self.assertRaises(ai_service.AiUnavailable) as exc: ai_service.generate('system', {}, schema)
            self.assertEqual(exc.exception.code, 'output_incomplete')
        with patch.dict(os.environ, {**env, 'AI_PROVIDER': 'unknown'}):
            self.assertFalse(ai_service.configured())

    def test_http_diagnoses_never_expose_provider_messages_or_key(self):
        import json
        from io import BytesIO
        from urllib.error import HTTPError
        for status, code, body in [
            (429, 'quota_exceeded', {'error': {'message': 'private quota information test-secret'}}),
            (400, 'invalid_key', {'error': {'message': 'private text', 'details': [{'reason': 'API_KEY_INVALID'}]}}),
            (404, 'model_not_found', {'error': {'message': 'private model information'}}),
        ]:
            error = HTTPError('https://example.test/private', status, 'private error', {}, BytesIO(json.dumps(body).encode()))
            with patch.dict(os.environ, {'GEMINI_API_KEY': 'test-secret', 'AI_MODEL': 'test-model'}), patch('urllib.request.urlopen', side_effect=error):
                with self.assertRaises(ai_service.AiUnavailable) as exc:
                    ai_service.generate('system', {}, {})
                self.assertEqual(exc.exception.code, code)
                self.assertEqual(str(exc.exception), '')

    def test_rules_are_suggestions_and_provider_failure_falls_back(self):
        with patch.dict(os.environ, {'GEMINI_API_KEY': '', 'AI_MODEL': '', 'AI_MODERATION_ENABLED': '0'}):
            self.assertFalse(ai_service.configured())
            self.assertTrue(community.classify('do ngu')['flagged'])
            self.assertFalse(community.classify('Phong hoi on, chu nha can cai thien')['flagged'])
        with patch.dict(os.environ, {'GEMINI_API_KEY': 'test-key', 'AI_MODEL': 'test-model', 'AI_MODERATION_ENABLED': '1'}), patch.object(ai_service, 'generate', side_effect=ai_service.AiUnavailable):
            self.assertEqual(community.classify('do ngu')['engine'], 'rules-fallback')
        with patch.dict(os.environ, {'GEMINI_API_KEY': 'test-key', 'AI_MODEL': '../bad-model'}):
            self.assertFalse(ai_service.configured())

    def test_redaction_and_structured_transport(self):
        import json
        from io import BytesIO
        self.assertNotIn('0912345678', ai_service.redact('call 0912345678 email x@example.com'))
        self.assertNotIn('x@example.com', ai_service.redact('call 0912345678 email x@example.com'))
        response = {'candidates': [{'finishReason': 'STOP', 'content': {'parts': [{'text': '{"answer":"ok"}'}]}}]}
        with patch.dict(os.environ, {'GEMINI_API_KEY': 'test-secret', 'AI_MODEL': 'test-model'}), patch('urllib.request.urlopen', return_value=BytesIO(json.dumps(response).encode())) as request:
            self.assertEqual(ai_service.generate('system', {}, {})['answer'], 'ok')
            req = request.call_args[0][0]
            self.assertNotIn('test-secret', req.full_url)
            self.assertEqual(req.get_header('X-goog-api-key'), 'test-secret')
        with patch.dict(os.environ, {'GEMINI_API_KEY': 'test-secret', 'AI_MODEL': 'test-model'}), patch('urllib.request.urlopen', side_effect=RuntimeError('private provider error')):
            with self.assertRaises(ai_service.AiUnavailable) as exc: ai_service.generate('system', {}, {})
            self.assertEqual(str(exc.exception), '')
