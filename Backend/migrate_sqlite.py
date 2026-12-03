"""Read-only SQLite snapshot -> a new, empty MySQL database. Never overwrite records."""
import argparse
from contextlib import closing
from datetime import datetime, timezone
from pathlib import Path
import sqlite3

from database import DATABASE_ROOT, connect, initialize

TABLES = ['users', 'rooms', 'sessions', 'favorites', 'reviews', 'bookings', 'reports', 'audit', 'attempts']


def migrate(source, database=None, backup_directory=None):
    source = Path(source).resolve()
    if not source.is_file():
        raise ValueError('SQLite source file not found.')
    initialize(database)
    with closing(connect(database)) as target:
        if target.execute("SELECT name FROM migrations WHERE name='sqlite-import-v1'").fetchone():
            return {'already_imported': True}
        if any(target.execute(f'SELECT COUNT(*) FROM `{table}`').fetchone()[0] for table in TABLES):
            raise ValueError('MySQL target must be empty. Do not seed demo data before migration.')
        backup_dir = Path(backup_directory or DATABASE_ROOT / 'data' / 'backups')
        backup_dir.mkdir(parents=True, exist_ok=True)
        snapshot = backup_dir / f'sqlite-before-mysql-{datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%S-%f")}.sqlite3'
        with closing(sqlite3.connect(source.as_uri() + '?mode=ro', uri=True)) as old, closing(sqlite3.connect(snapshot)) as backup:
            old.backup(backup)
        counts = {}
        with closing(sqlite3.connect(snapshot.as_uri() + '?mode=ro', uri=True)) as old:
            old.row_factory = sqlite3.Row
            with target:
                for table in TABLES:
                    rows = old.execute(f'SELECT * FROM "{table}"').fetchall()
                    counts[table] = len(rows)
                    for row in rows:
                        cols = list(row.keys())
                        sql = f'INSERT INTO `{table}` ({",".join(f"`{c}`" for c in cols)}) VALUES ({",".join(["%s"] * len(cols))})'
                        target.execute(sql, tuple(row))
                    if target.execute(f'SELECT COUNT(*) FROM `{table}`').fetchone()[0] != len(rows):
                        raise ValueError(f'Row count mismatch for {table}; rolling back.')
                target.execute('INSERT INTO migrations VALUES (%s,%s)', ('sqlite-import-v1', datetime.now(timezone.utc).isoformat()))
        return {'backup': str(snapshot), 'counts': counts}


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('source', nargs='?', default=str(DATABASE_ROOT / 'data' / 'tro.sqlite3'))
    args = parser.parse_args()
    print(migrate(args.source))
