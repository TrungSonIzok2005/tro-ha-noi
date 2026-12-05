CREATE TABLE IF NOT EXISTS users (
 id VARCHAR(32) PRIMARY KEY, email VARCHAR(254) UNIQUE NOT NULL,
 name VARCHAR(80) NOT NULL, phone VARCHAR(12) NOT NULL DEFAULT '', password VARCHAR(256) NOT NULL,
 role VARCHAR(16) NOT NULL CHECK(role IN ('tenant','landlord','admin')),
 blocked TINYINT NOT NULL DEFAULT 0, created VARCHAR(40) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS sessions (
 token_hash VARCHAR(64) PRIMARY KEY, user_id VARCHAR(32) NOT NULL,
 expires DOUBLE NOT NULL,
 FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS rooms (
 id VARCHAR(32) PRIMARY KEY, owner_id VARCHAR(32), title VARCHAR(100) NOT NULL,
 district VARCHAR(40) NOT NULL, address VARCHAR(200) NOT NULL, price INT NOT NULL,
 area INT NOT NULL, description TEXT NOT NULL, phone VARCHAR(12) NOT NULL,
 features JSON NOT NULL, available TINYINT NOT NULL DEFAULT 1,
 status VARCHAR(16) NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','approved','rejected','hidden')),
 reason VARCHAR(500) NOT NULL DEFAULT '', sample TINYINT NOT NULL DEFAULT 0,
 demo TINYINT NOT NULL DEFAULT 0,
 created VARCHAR(40) NOT NULL,
 FOREIGN KEY(owner_id) REFERENCES users(id), INDEX room_owner(owner_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS favorites (
 user_id VARCHAR(32) NOT NULL, room_id VARCHAR(32) NOT NULL,
 PRIMARY KEY(user_id,room_id),
 FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE,
 FOREIGN KEY(room_id) REFERENCES rooms(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS reviews (
 id VARCHAR(32) PRIMARY KEY, user_id VARCHAR(32) NOT NULL, room_id VARCHAR(32) NOT NULL,
 stars TINYINT NOT NULL CHECK(stars BETWEEN 1 AND 5), comment VARCHAR(1500) NOT NULL,
 reply VARCHAR(1500) NOT NULL DEFAULT '', hidden TINYINT NOT NULL DEFAULT 0,
 created VARCHAR(40) NOT NULL, UNIQUE(user_id,room_id),
 FOREIGN KEY(user_id) REFERENCES users(id),
 FOREIGN KEY(room_id) REFERENCES rooms(id) ON DELETE CASCADE,
 INDEX review_room(room_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS bookings (
 id VARCHAR(32) PRIMARY KEY, user_id VARCHAR(32) NOT NULL, room_id VARCHAR(32) NOT NULL,
 scheduled VARCHAR(40) NOT NULL, message VARCHAR(1000) NOT NULL, phone VARCHAR(12) NOT NULL,
 status VARCHAR(16) NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','confirmed','rejected','cancelled','completed')),
 created VARCHAR(40) NOT NULL,
 FOREIGN KEY(user_id) REFERENCES users(id),
 FOREIGN KEY(room_id) REFERENCES rooms(id) ON DELETE CASCADE,
 INDEX booking_room(room_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS reports (
 id VARCHAR(32) PRIMARY KEY, user_id VARCHAR(32) NOT NULL, room_id VARCHAR(32) NOT NULL,
 reason VARCHAR(1500) NOT NULL, status VARCHAR(16) NOT NULL DEFAULT 'open',
 resolution VARCHAR(1500) NOT NULL DEFAULT '', created VARCHAR(40) NOT NULL,
 FOREIGN KEY(user_id) REFERENCES users(id),
 FOREIGN KEY(room_id) REFERENCES rooms(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS audit (
 id BIGINT PRIMARY KEY AUTO_INCREMENT, actor VARCHAR(32) NOT NULL,
 action VARCHAR(80) NOT NULL, target VARCHAR(32) NOT NULL, created VARCHAR(40) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS attempts (
 `key` VARCHAR(255) PRIMARY KEY, count INT NOT NULL, started DOUBLE NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS migrations (
 name VARCHAR(255) PRIMARY KEY, applied_at VARCHAR(40) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS buildings (
 id VARCHAR(32) PRIMARY KEY, owner_id VARCHAR(32) NOT NULL,
 name VARCHAR(100) NOT NULL, district VARCHAR(40) NOT NULL, address VARCHAR(200) NOT NULL,
 floors INT NOT NULL DEFAULT 1, notes VARCHAR(1500) NOT NULL DEFAULT '',
 demo TINYINT NOT NULL DEFAULT 0, created VARCHAR(40) NOT NULL,
 FOREIGN KEY(owner_id) REFERENCES users(id), INDEX building_owner(owner_id),
 CHECK(floors BETWEEN 1 AND 99)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS building_rooms (
 room_id VARCHAR(32) PRIMARY KEY, building_id VARCHAR(32) NOT NULL,
 room_number VARCHAR(20) NOT NULL, floor INT NOT NULL,
 FOREIGN KEY(room_id) REFERENCES rooms(id) ON DELETE CASCADE,
 FOREIGN KEY(building_id) REFERENCES buildings(id),
 UNIQUE(building_id,room_number), CHECK(floor BETWEEN 1 AND 99)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS community_items (
 id VARCHAR(32) PRIMARY KEY, subject_id VARCHAR(32) NOT NULL,
 source_type VARCHAR(16) NOT NULL, source_id VARCHAR(32) NOT NULL,
 content_hash VARCHAR(64) NOT NULL, analysis_version VARCHAR(64) NOT NULL,
 content TEXT NOT NULL, state VARCHAR(16) NOT NULL DEFAULT 'queued',
 category VARCHAR(32) NOT NULL DEFAULT '', engine VARCHAR(32) NOT NULL DEFAULT '',
 reason VARCHAR(1000) NOT NULL DEFAULT '', confidence DOUBLE NOT NULL DEFAULT 0,
 reviewer_id VARCHAR(32), review_note VARCHAR(1000) NOT NULL DEFAULT '',
 appeal_text VARCHAR(1000) NOT NULL DEFAULT '', appeal_state VARCHAR(16) NOT NULL DEFAULT 'none',
 created DOUBLE NOT NULL, updated DOUBLE NOT NULL, claimed DOUBLE NOT NULL DEFAULT 0,
 claim_token VARCHAR(32) NOT NULL DEFAULT '',
 FOREIGN KEY(subject_id) REFERENCES users(id), FOREIGN KEY(reviewer_id) REFERENCES users(id),
 UNIQUE(source_type,source_id,content_hash,analysis_version), INDEX community_queue(state,updated),
 INDEX community_subject(subject_id,state),
 CHECK(state IN ('queued','processing','clear','flagged','confirmed','dismissed','revoked','failed')),
 CHECK(confidence BETWEEN 0 AND 1), CHECK(appeal_state IN ('none','open','resolved'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS community_accounts (
 user_id VARCHAR(32) PRIMARY KEY, restricted_until DOUBLE NOT NULL DEFAULT 0,
 sanction_level INT NOT NULL DEFAULT 0, reason VARCHAR(500) NOT NULL DEFAULT '', updated DOUBLE NOT NULL,
 FOREIGN KEY(user_id) REFERENCES users(id), CHECK(sanction_level >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS notifications (
 id VARCHAR(32) PRIMARY KEY, user_id VARCHAR(32) NOT NULL,
 kind VARCHAR(32) NOT NULL, title VARCHAR(160) NOT NULL, body VARCHAR(1000) NOT NULL,
 item_id VARCHAR(32) NOT NULL DEFAULT '', dedupe_key VARCHAR(120) NOT NULL,
 created DOUBLE NOT NULL, read_at DOUBLE NOT NULL DEFAULT 0,
 FOREIGN KEY(user_id) REFERENCES users(id), UNIQUE(user_id,dedupe_key), INDEX user_notifications(user_id,created)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS assistant_limits (
 `key` VARCHAR(120) PRIMARY KEY, count INT NOT NULL, started DOUBLE NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS rental_leases (
 id VARCHAR(32) PRIMARY KEY, room_id VARCHAR(32) NOT NULL,
 tenant_name VARCHAR(80) NOT NULL, tenant_phone VARCHAR(12) NOT NULL,
 start_date DATE NOT NULL, end_date DATE NOT NULL, actual_end_date DATE,
 monthly_rent INT NOT NULL, deposit INT NOT NULL DEFAULT 0, max_occupants INT NOT NULL DEFAULT 4,
 notes VARCHAR(1500) NOT NULL DEFAULT '', status VARCHAR(16) NOT NULL DEFAULT 'active',
 created VARCHAR(40) NOT NULL,
 FOREIGN KEY(room_id) REFERENCES rooms(id), INDEX rental_room(room_id),
 CHECK(end_date >= start_date), CHECK(monthly_rent >= 0), CHECK(deposit >= 0),
 CHECK(max_occupants BETWEEN 1 AND 50), CHECK(status IN ('active','ended'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS rental_residents (
 id VARCHAR(32) PRIMARY KEY, lease_id VARCHAR(32) NOT NULL,
 name VARCHAR(80) NOT NULL, phone VARCHAR(12) NOT NULL DEFAULT '',
 move_in DATE NOT NULL, move_out DATE, notes VARCHAR(500) NOT NULL DEFAULT '',
 FOREIGN KEY(lease_id) REFERENCES rental_leases(id), INDEX resident_lease(lease_id),
 CHECK(move_out IS NULL OR move_out >= move_in)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS rental_invoices (
 id VARCHAR(32) PRIMARY KEY, lease_id VARCHAR(32) NOT NULL, period VARCHAR(7) NOT NULL,
 due_date DATE NOT NULL, rent INT NOT NULL,
 electricity_units INT NOT NULL DEFAULT 0, electricity_rate INT NOT NULL DEFAULT 0,
 water_units INT NOT NULL DEFAULT 0, water_rate INT NOT NULL DEFAULT 0,
 service_fee INT NOT NULL DEFAULT 0, discount INT NOT NULL DEFAULT 0,
 total BIGINT NOT NULL, notes VARCHAR(1500) NOT NULL DEFAULT '', created VARCHAR(40) NOT NULL,
 FOREIGN KEY(lease_id) REFERENCES rental_leases(id), UNIQUE(lease_id,period),
 CHECK(total > 0), CHECK(rent >= 0), CHECK(discount >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS rental_payments (
 id VARCHAR(32) PRIMARY KEY, invoice_id VARCHAR(32) NOT NULL,
 amount BIGINT NOT NULL, paid_on DATE NOT NULL, method VARCHAR(16) NOT NULL,
 reference VARCHAR(200) NOT NULL DEFAULT '', request_key VARCHAR(80) NOT NULL,
 created VARCHAR(40) NOT NULL,
 FOREIGN KEY(invoice_id) REFERENCES rental_invoices(id), UNIQUE(invoice_id,request_key),
 CHECK(amount > 0), CHECK(method IN ('cash','transfer'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS rental_tenant_links (
 lease_id VARCHAR(32) PRIMARY KEY, user_id VARCHAR(32) NOT NULL, created VARCHAR(40) NOT NULL,
 FOREIGN KEY(lease_id) REFERENCES rental_leases(id),
 FOREIGN KEY(user_id) REFERENCES users(id), INDEX tenant_rentals(user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS rental_payment_profiles (
 owner_id VARCHAR(32) PRIMARY KEY, bank_name VARCHAR(100) NOT NULL,
 account_number VARCHAR(40) NOT NULL, account_name VARCHAR(100) NOT NULL,
 instructions VARCHAR(500) NOT NULL DEFAULT '', qr_image MEDIUMBLOB NOT NULL,
 enabled TINYINT NOT NULL DEFAULT 1, revision VARCHAR(64) NOT NULL, updated VARCHAR(40) NOT NULL,
 FOREIGN KEY(owner_id) REFERENCES users(id), CHECK(enabled IN (0,1))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS rental_transfer_requests (
 id VARCHAR(32) PRIMARY KEY, invoice_id VARCHAR(32) NOT NULL, tenant_id VARCHAR(32) NOT NULL,
 amount BIGINT NOT NULL, paid_on DATE NOT NULL, reference VARCHAR(200) NOT NULL DEFAULT '',
 bank_name VARCHAR(100) NOT NULL, account_number VARCHAR(40) NOT NULL, account_name VARCHAR(100) NOT NULL,
 profile_revision VARCHAR(64) NOT NULL, memo VARCHAR(80) NOT NULL,
 request_key VARCHAR(80) NOT NULL, status VARCHAR(16) NOT NULL DEFAULT 'pending',
 review_note VARCHAR(500) NOT NULL DEFAULT '', created VARCHAR(40) NOT NULL, resolved VARCHAR(40),
 FOREIGN KEY(invoice_id) REFERENCES rental_invoices(id), FOREIGN KEY(tenant_id) REFERENCES users(id),
 UNIQUE(invoice_id,tenant_id,request_key), INDEX transfer_invoice(invoice_id,status), INDEX transfer_tenant(tenant_id),
 CHECK(amount > 0), CHECK(status IN ('pending','approved','rejected','cancelled'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
