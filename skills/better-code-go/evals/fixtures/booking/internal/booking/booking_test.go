package booking

import (
	"errors"
	"testing"
	"time"
)

var t0 = time.Date(2026, 12, 1, 9, 0, 0, 0, time.UTC)

func TestCreate_BOOK1_RejectsEndBeforeStart(t *testing.T) {
	var s Store
	for _, end := range []time.Time{t0, t0.Add(-time.Minute)} {
		if _, err := s.Create("ada", t0, end); !errors.Is(err, ErrInvalidTime) {
			t.Errorf("Create(end %v) error = %v, want ErrInvalidTime", end, err)
		}
	}
}

func TestCreate_BOOK2_RejectsUnknownRoom(t *testing.T) {
	var s Store
	if _, err := s.Create("lovelace", t0, t0.Add(time.Hour)); !errors.Is(err, ErrUnknownRoom) {
		t.Errorf("Create(unknown room) error = %v, want ErrUnknownRoom", err)
	}
}

func TestCreate_BOOK2_ListsBookingsPerRoom(t *testing.T) {
	var s Store
	a, err := s.Create("ada", t0, t0.Add(time.Hour))
	if err != nil {
		t.Fatal(err)
	}
	if _, err := s.Create("hopper", t0, t0.Add(time.Hour)); err != nil {
		t.Fatal(err)
	}
	got := s.List("ada")
	if len(got) != 1 || got[0] != a {
		t.Errorf("List(ada) = %v, want [%v]", got, a)
	}
}
