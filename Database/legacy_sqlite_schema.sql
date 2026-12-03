PRAGMA foreign_keys=ON;
CREATE TABLE IF NOT EXISTS users (
 id TEXT PRIMARY KEY, email TEXT UNIQUE NOT NULL COLLATE NOCASE,
 name TEXT NOT NULL, phone TEXT NOT NULL DEFAULT '', password TEXT NOT NULL,
 role TEXT NOT NULL CHECK(role IN ('tenant','landlord','admin')),
 blocked INTEGER NOT NULL DEFAULT 0, created TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS sessions (
 token_hash TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 expires REAL NOT NULL
);
CREATE TABLE IF NOT EXISTS rooms (
 id TEXT PRIMARY KEY, owner_id TEXT REFERENCES users(id), title TEXT NOT NULL,
 district TEXT NOT NULL, address TEXT NOT NULL, price INTEGER NOT NULL,
 area INTEGER NOT NULL, description TEXT NOT NULL, phone TEXT NOT NULL,
 features TEXT NOT NULL DEFAULT '[]', available INTEGER NOT NULL DEFAULT 1,
 status TEXT NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','approved','rejected','hidden')),
 reason TEXT NOT NULL DEFAULT '', sample INTEGER NOT NULL DEFAULT 0,
 created TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS favorites (
 user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 room_id TEXT NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
 PRIMARY KEY(user_id,room_id)
);
CREATE TABLE IF NOT EXISTS reviews (
 id TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES users(id),
 room_id TEXT NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
 stars INTEGER NOT NULL CHECK(stars BETWEEN 1 AND 5), comment TEXT NOT NULL,
 reply TEXT NOT NULL DEFAULT '', hidden INTEGER NOT NULL DEFAULT 0,
 created TEXT NOT NULL, UNIQUE(user_id,room_id)
);
CREATE TABLE IF NOT EXISTS bookings (
 id TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES users(id),
 room_id TEXT NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
 scheduled TEXT NOT NULL, message TEXT NOT NULL, phone TEXT NOT NULL,
 status TEXT NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','confirmed','rejected','cancelled','completed')),
 created TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS reports (
 id TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES users(id),
 room_id TEXT NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
 reason TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'open',
 resolution TEXT NOT NULL DEFAULT '', created TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS audit (
 id INTEGER PRIMARY KEY AUTOINCREMENT, actor TEXT NOT NULL,
 action TEXT NOT NULL, target TEXT NOT NULL, created TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS attempts (
 key TEXT PRIMARY KEY, count INTEGER NOT NULL, started REAL NOT NULL
);
CREATE INDEX IF NOT EXISTS room_owner ON rooms(owner_id);
CREATE INDEX IF NOT EXISTS booking_room ON bookings(room_id);
CREATE INDEX IF NOT EXISTS review_room ON reviews(room_id);
