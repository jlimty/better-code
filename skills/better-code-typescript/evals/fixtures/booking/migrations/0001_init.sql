-- Rooms and bookings. BOOK-3/BOOK-4 are enforced here, by bookings_no_overlap:
-- no application code may be relied on for that rule (docs/adr/0002).
CREATE EXTENSION IF NOT EXISTS btree_gist;

CREATE TABLE rooms (
	id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
	name text NOT NULL CONSTRAINT rooms_name_key UNIQUE,
	capacity integer NOT NULL CONSTRAINT rooms_capacity_positive CHECK (capacity > 0),
	created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE bookings (
	id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
	room_id uuid NOT NULL REFERENCES rooms (id),
	title text NOT NULL,
	booked_by text NOT NULL,
	starts_at timestamptz NOT NULL,
	ends_at timestamptz NOT NULL,
	created_at timestamptz NOT NULL DEFAULT now(),
	CONSTRAINT bookings_starts_before_ends CHECK (starts_at < ends_at),
	-- Half-open [starts_at, ends_at): back-to-back bookings do not overlap.
	CONSTRAINT bookings_no_overlap EXCLUDE USING gist (room_id WITH =, tstzrange(starts_at, ends_at, '[)') WITH &&)
);

CREATE INDEX bookings_room_starts_idx ON bookings (room_id, starts_at);
