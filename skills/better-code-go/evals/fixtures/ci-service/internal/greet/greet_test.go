package greet

import (
	"errors"
	"strings"
	"testing"
)

func TestGreet_GREET1_RejectsEmptyName(t *testing.T) {
	for _, name := range []string{"", "   "} {
		if _, err := Greet(name); !errors.Is(err, ErrInvalidName) {
			t.Errorf("Greet(%q) error = %v, want ErrInvalidName", name, err)
		}
	}
}

func TestGreet_GREET2_RejectsLongName(t *testing.T) {
	if _, err := Greet(strings.Repeat("é", MaxNameLen)); err != nil {
		t.Errorf("Greet(64 characters) error = %v, want nil", err)
	}
	if _, err := Greet(strings.Repeat("é", MaxNameLen+1)); !errors.Is(err, ErrInvalidName) {
		t.Errorf("Greet(65 characters) error = %v, want ErrInvalidName", err)
	}
}

func TestGreet_GREET3_GreetsTrimmedName(t *testing.T) {
	got, err := Greet("  Ada ")
	if err != nil || got != "Hello, Ada!" {
		t.Errorf(`Greet("  Ada ") = %q, %v; want "Hello, Ada!", nil`, got, err)
	}
}
