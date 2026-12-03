"""Prepare a new workspace-local MySQL instance, never alter an existing instance."""
import json
from pathlib import Path
import secrets
import socket

ROOT = Path(__file__).resolve().parent
DATA = ROOT.parent / 'Database' / 'data'
MYSQL = ROOT.parent / '.tools' / 'mysql-8.4.13-winx64'


def prepare():
    if (ROOT / '.env').exists() or (DATA / 'mysql-admin.json').exists():
        raise SystemExit('Existing configuration found. Refusing to replace database credentials.')
    with socket.socket() as sock:
        if sock.connect_ex(('127.0.0.1', 3306)) == 0:
            raise SystemExit('Port 3306 already in use. Configure Backend/.env for your existing MySQL.')
    DATA.mkdir(exist_ok=True)
    root_password, app_password, test_password = (secrets.token_urlsafe(32) for _ in range(3))
    # Credentials are deliberately kept out of console output and source control.
    (DATA / 'mysql-admin.json').write_text(json.dumps({'host': '127.0.0.1', 'port': 3306, 'user': 'root', 'password': root_password}), encoding='utf-8')
    (ROOT / '.env').write_text(f'MYSQL_HOST=127.0.0.1\nMYSQL_PORT=3306\nMYSQL_DATABASE=tro_hanoi\nMYSQL_USER=tro_app\nMYSQL_PASSWORD={app_password}\nMYSQL_TEST_USER=tro_test\nMYSQL_TEST_PASSWORD={test_password}\n', encoding='utf-8')
    sql = [
        f"ALTER USER 'root'@'localhost' IDENTIFIED BY '{root_password}';",
        "CREATE DATABASE IF NOT EXISTS tro_hanoi CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;",
        f"CREATE USER 'tro_app'@'localhost' IDENTIFIED BY '{app_password}';",
        "GRANT SELECT,INSERT,UPDATE,DELETE,CREATE,ALTER,INDEX,REFERENCES ON tro_hanoi.* TO 'tro_app'@'localhost';",
        f"CREATE USER 'tro_test'@'localhost' IDENTIFIED BY '{test_password}';",
        "GRANT ALL PRIVILEGES ON `tro_test_%`.* TO 'tro_test'@'localhost';",
    ]
    (DATA / 'mysql-init.sql').write_text('\n'.join(sql) + '\n', encoding='utf-8')
    (DATA / 'mysql.ini').write_text(f'[mysqld]\nbasedir={MYSQL.as_posix()}\ndatadir={(DATA / "mysql").as_posix()}\nport=3306\nbind-address=127.0.0.1\nmysqlx=0\ncharacter-set-server=utf8mb4\ncollation-server=utf8mb4_unicode_ci\nlog-error={(DATA / "mysql-error.log").as_posix()}\n', encoding='utf-8')
    print('Prepared local MySQL configuration. Secrets saved only in ignored local files.')


if __name__ == '__main__':
    prepare()
