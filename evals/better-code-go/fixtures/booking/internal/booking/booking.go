// Package booking holds room bookings. Rules: docs/spec.md (BOOK-*).
package booking

import (
	"errors"
	"fmt"
	"slices"
	"sync"
	"time"
)

// Rooms that can be booked (BOOK-2).
var Rooms = []string{"ada", "babbage", "hopper"}

// Errors returned by Create.
var (
	ErrInvalidTime = errors.New("end must be after start")
	ErrUnknownRoom = errors.New("unknown room")
)

// Booking is one reservation of a room.
type Booking struct {
	ID    int
	Room  string
	Start time.Time
	End   time.Time
}

// Store keeps bookings in memory. The zero value is ready to use.
type Store struct {
	mu       sync.Mutex
	nextID   int
	bookings []Booking
}

// Create books room from start to end.
func (s *Store) Create(room string, start, end time.Time) (Booking, error) {
	if !end.After(start) {
		return Booking{}, fmt.Errorf("%w: %s to %s", ErrInvalidTime, start.Format(time.RFC3339), end.Format(time.RFC3339))
	}
	if !slices.Contains(Rooms, room) {
		return Booking{}, fmt.Errorf("%w: %q", ErrUnknownRoom, room)
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	s.nextID++
	b := Booking{ID: s.nextID, Room: room, Start: start.UTC(), End: end.UTC()}
	s.bookings = append(s.bookings, b)
	return b, nil
}

// List returns every booking for room, in creation order.
func (s *Store) List(room string) []Booking {
	s.mu.Lock()
	defer s.mu.Unlock()
	var out []Booking
	for _, b := range s.bookings {
		if b.Room == room {
			out = append(out, b)
		}
	}
	return out
}
