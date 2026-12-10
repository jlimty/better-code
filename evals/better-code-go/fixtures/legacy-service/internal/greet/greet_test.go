package greet

import (
	"errors"
	"strings"
	"testing"
)

func TestGreet(t *testing.T) {
	got, err := Greet("  Ana ")
	if err != nil || got != "Hello, Ana!" {
		t.Fatalf("Greet = %q, %v", got, err)
	}
}

func TestGreetRejectsEmpty(t *testing.T) {
	if _, err := Greet("   "); !errors.Is(err, ErrInvalidName) {
		t.Fatalf("err = %v, want ErrInvalidName", err)
	}
}

func TestGreetRejectsLong(t *testing.T) {
	if _, err := Greet(strings.Repeat("a", MaxNameLen+1)); !errors.Is(err, ErrInvalidName) {
		t.Fatalf("err = %v, want ErrInvalidName", err)
	}
}
