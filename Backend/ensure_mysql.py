"""Start this project's local MySQL when configured; leave external instances alone."""
import json
from pathlib import Path
import subprocess
import time

from database import ROOT, DATABASE_ROOT, configuration, connect


def ensure():
    options = configuration()
    try:
        connection = connect()
        connection.close()
        print('MySQL connection ready.')
        return
    except Exception:
        if options['host'] not in ('127.0.0.1', 'localhost') or options['port'] != 3306:
            raise SystemExit('Cannot connect to configured MySQL. Check Backend/.env and the database service.')
    executable = ROOT.parent / '.tools' / 'mysql-8.4.13-winx64' / 'bin' / 'mysqld.exe'
    config = DATABASE_ROOT / 'data' / 'mysql.ini'
    if not executable.is_file() or not config.is_file():
        raise SystemExit('Start your MySQL service first, then retry.')
    # Do not spawn a second server when the first is listening but credentials fail.
    import socket
    with socket.socket() as sock:
        if sock.connect_ex(('127.0.0.1', 3306)) == 0:
            raise SystemExit('MySQL is listening, but login failed. Check credentials in Backend/.env.')
    process = subprocess.Popen([str(executable), f'--defaults-file={config.as_posix()}'], cwd=str(ROOT.parent), stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, creationflags=subprocess.CREATE_NO_WINDOW)
    for _ in range(30):
        if process.poll() is not None:
            raise SystemExit('MySQL exited. Check Database/data/mysql-error.log.')
        try:
            connection = connect()
            connection.close()
            print('Started local MySQL on 127.0.0.1:3306.')
            return
        except Exception:
            time.sleep(1)
    raise SystemExit('MySQL not ready within 30 seconds. Check Database/data/mysql-error.log.')


if __name__ == '__main__':
    ensure()
