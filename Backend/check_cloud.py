"""Check a separately configured cloud database without changing local .env or data.

Optional --create-database creates the named app database, --initialize creates missing
tables, and --create-admin prompts locally.
No secret credentials are printed. No data is imported or demo accounts seeded.
"""
import argparse
from contextlib import closing
import os
from pathlib import Path

from dotenv import dotenv_values


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--env-file', required=True)
    parser.add_argument('--initialize', action='store_true')
    parser.add_argument('--create-database', action='store_true')
    parser.add_argument('--create-admin', action='store_true')
    args = parser.parse_args()
    target = Path(args.env_file).resolve()
    local = Path(__file__).resolve().parent / '.env'
    if target == local or not target.is_file():
        raise SystemExit('Select a separate cloud env file, e.g. Backend/.env.cloud.')
    values = dotenv_values(target)
    required = ('MYSQL_HOST', 'MYSQL_PORT', 'MYSQL_DATABASE', 'MYSQL_USER', 'MYSQL_PASSWORD')
    if any(not values.get(key) or values[key].startswith('replace_') for key in required):
        raise SystemExit('Fill all cloud database settings in the selected env file first.')
    if values['MYSQL_HOST'].lower() in ('localhost', '127.0.0.1', '::1'):
        raise SystemExit('Cloud checks refuse localhost. Local data was not changed.')
    if values.get('MYSQL_SSL', '').lower() not in ('1', 'true'):
        raise SystemExit('Set MYSQL_SSL=1 in the cloud env file for verified TLS.')
    if values['MYSQL_DATABASE'].lower() in ('mysql', 'sys', 'information_schema', 'performance_schema'):
        raise SystemExit('Choose a separate application database, not a system schema.')
    for key in (*required, 'MYSQL_SSL', 'MYSQL_SSL_CA'):
        os.environ.pop(key, None)
    os.environ.update({key: value for key, value in values.items() if value is not None})
    # Import after loading the explicit cloud profile; dotenv will not overwrite its values.
    from database import connect, initialize, configuration
    try:
        if args.create_database:
            import pymysql
            options = configuration()
            name = options.pop('database')  # configuration validates this SQL identifier.
            with closing(pymysql.connect(**options)) as raw:
                if not raw._sock.cipher():
                    raise ValueError('Database connection is not encrypted.')
                with raw.cursor() as cursor:
                    cursor.execute(f'CREATE DATABASE IF NOT EXISTS `{name}` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci')
                raw.commit()
            print('Application database exists or was created. No existing database was replaced.')
        with closing(connect()) as connection:
            print('Cloud connection OK. Database engine:', connection.engine)
            if not connection.raw._sock.cipher():
                raise ValueError('Database connection is not encrypted.')
            print('Verified TLS connection OK.')
            if connection.engine == 'tidb':
                checks = connection.execute("SHOW GLOBAL VARIABLES LIKE 'tidb_enable_check_constraint'").fetchone()
                if not checks or str(checks[1]).upper() not in ('ON', '1'):
                    raise SystemExit('CHECK constraints are OFF. Run SET GLOBAL tidb_enable_check_constraint=ON in the TiDB SQL console, then retry. No application tables were created.')
                foreign = connection.execute("SHOW VARIABLES LIKE 'foreign_key_checks'").fetchone()
                if not foreign or str(foreign[1]).upper() not in ('ON', '1'):
                    raise SystemExit('Foreign key checks must be ON before using the app.')
                print('Constraint settings OK. Schema and concurrency tests still required.')
        if args.initialize or args.create_admin:
            initialize()
            print('Missing application tables initialized; existing data retained.')
        if args.create_admin:
            import getpass
            from app import create_app, create_admin
            email = input('Admin email: ')
            name = input('Admin name: ')
            password = getpass.getpass('Admin password (10+ characters): ')
            if password != getpass.getpass('Repeat password: '):
                raise SystemExit('Passwords do not match.')
            create_admin(create_app(), email, name, password)
            print('Cloud admin created. Existing accounts were not replaced.')
    except Exception as exc:
        # Some database errors contain connection details. Report a class/code, not credentials.
        code = exc.args[0] if exc.args and isinstance(exc.args[0], int) else 'check configuration/TLS'
        raise SystemExit(f'Cloud check failed: {type(exc).__name__} ({code}).') from None


if __name__ == '__main__':
    main()
