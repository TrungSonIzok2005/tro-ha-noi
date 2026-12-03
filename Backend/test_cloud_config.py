import os
import ssl
import unittest
from unittest.mock import patch

from database import configuration


class CloudConfigTests(unittest.TestCase):
    def options(self, **updates):
        values = dict(MYSQL_HOST='127.0.0.1', MYSQL_PORT='3306', MYSQL_DATABASE='test_config',
            MYSQL_USER='test', MYSQL_PASSWORD='test-config-only', MYSQL_SSL='', MYSQL_SSL_CA='')
        values.update(updates)
        with patch.dict(os.environ, values):
            return configuration()

    def test_cloud_tls_checks_certificate_and_hostname_without_custom_ca(self):
        options = self.options(MYSQL_HOST='gateway.example.tidbcloud.com')
        self.assertIsInstance(options['ssl'], ssl.SSLContext)
        self.assertEqual(options['ssl'].verify_mode, ssl.CERT_REQUIRED)
        self.assertTrue(options['ssl'].check_hostname)
        self.assertGreater(options['ssl'].cert_store_stats()['x509'], 0)
        # An explicit false flag cannot accidentally downgrade a TiDB Cloud connection.
        self.assertIn('ssl', self.options(MYSQL_HOST='gateway.example.tidbcloud.com', MYSQL_SSL='0'))
        self.assertTrue(self.options(MYSQL_HOST='other-cloud.example', MYSQL_SSL='1')['ssl'].check_hostname)

    def test_local_mysql_and_invalid_configuration(self):
        self.assertNotIn('ssl', self.options())
        with self.assertRaises(ValueError):
            self.options(MYSQL_SSL='disable-verification')
        with self.assertRaises((FileNotFoundError, ssl.SSLError)):
            self.options(MYSQL_SSL_CA='missing-cloud-ca.pem')
