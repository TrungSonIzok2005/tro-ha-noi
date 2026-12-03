"""MySQL protocol persistence, with verified TLS for cloud connections."""
import os
from pathlib import Path
import re
import ssl

from dotenv import load_dotenv
import pymysql

ROOT = Path(__file__).resolve().parent
DATABASE_ROOT = ROOT.parent / 'Database'
load_dotenv(ROOT / '.env')
IntegrityError = pymysql.IntegrityError


class Record(dict):
    def __getitem__(self, key):
        return list(self.values())[key] if isinstance(key, int) else super().__getitem__(key)


class Result:
    def __init__(self, cursor):
        self.rowcount = cursor.rowcount
        self.rows = [Record(r) for r in cursor.fetchall()] if cursor.description else []

    def fetchone(self):
        return self.rows[0] if self.rows else None

    def fetchall(self):
        return self.rows

    def __iter__(self):
        return iter(self.rows)


class Connection:
    def __init__(self, raw):
        self.raw = raw
        self.engine = 'tidb' if 'tidb' in raw.get_server_info().lower() else 'mysql'
        if self.engine == 'tidb':
            # SELECT FOR UPDATE must serialize payment/booking writers on TiDB too.
            self.execute("SET SESSION tidb_txn_mode='pessimistic'")

    def execute(self, sql, args=()):
        with self.raw.cursor() as cursor:
            cursor.execute(sql, args)
            return Result(cursor)

    def begin(self):
        self.raw.begin()

    def commit(self):
        self.raw.commit()

    def rollback(self):
        self.raw.rollback()

    def close(self):
        self.raw.close()

    def __enter__(self):
        return self

    def __exit__(self, kind, value, traceback):
        if kind is None:
            self.commit()
        else:
            self.rollback()


def configuration(database=None):
    name = database or os.environ.get('MYSQL_DATABASE', 'tro_hanoi')
    if not re.fullmatch(r'[A-Za-z0-9_]{1,64}', name):
        raise ValueError('MYSQL_DATABASE must be a MySQL database name, not a SQLite file path.')
    password = os.environ.get('MYSQL_PASSWORD')
    if not password or password == 'replace_with_your_database_password':
        raise ValueError('Configure MYSQL_PASSWORD in Backend/.env before starting the API.')
    options = dict(host=os.environ.get('MYSQL_HOST', '127.0.0.1'), port=int(os.environ.get('MYSQL_PORT', '3306')), user=os.environ.get('MYSQL_USER', 'tro_app'), password=password, database=name, charset='utf8mb4', autocommit=False, cursorclass=pymysql.cursors.DictCursor, connect_timeout=8, read_timeout=30, write_timeout=30, init_command='SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED')
    tls = os.environ.get('MYSQL_SSL', '').strip().lower()
    if tls not in ('', '0', '1', 'false', 'true'):
        raise ValueError('MYSQL_SSL must be 1/true or 0/false.')
    ca = os.environ.get('MYSQL_SSL_CA') or None
    cloud_host = options['host'].lower().endswith(('.tidbcloud.com', '.tidb-cloud.com'))
    if ca or tls in ('1', 'true') or cloud_host:
        # Passing a real SSLContext prevents driver defaults disabling hostname checks.
        options['ssl'] = ssl.create_default_context(cafile=ca)
    return options


def connect(database=None):
    return Connection(pymysql.connect(**configuration(database)))


def initialize(database=None):
    connection = connect(database)
    try:
        if connection.engine == 'tidb':
            checks = connection.execute("SHOW GLOBAL VARIABLES LIKE 'tidb_enable_check_constraint'").fetchone()
            if not checks or str(checks[1]).upper() not in ('ON', '1'):
                raise ValueError('TiDB CHECK constraints are disabled. Enable tidb_enable_check_constraint in the TiDB SQL console before initializing this database.')
        # Schema contains simple DDL statements, no stored procedures or delimiters.
        for statement in (DATABASE_ROOT / 'schema.sql').read_text(encoding='utf-8').split(';'):
            if statement.strip():
                connection.execute(statement)
        connection.commit()
    finally:
        connection.close()
