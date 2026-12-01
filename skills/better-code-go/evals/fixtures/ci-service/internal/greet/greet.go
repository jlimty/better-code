// Package greet builds greetings. Rules: docs/spec.md (GREET-*).
package greet

import (
	"errors"
	"fmt"
	"strings"
	"unicode/utf8"
)

// MaxNameLen is the longest name accepted, in characters (GREET-2).
const MaxNameLen = 64

// ErrInvalidName is returned for a name that breaks GREET-1 or GREET-2.
var ErrInvalidName = errors.New("invalid name")

// Greet returns the greeting for name. Surrounding spaces are ignored.
func Greet(name string) (string, error) {
	name = strings.TrimSpace(name)
	if name == "" {
		return "", fmt.Errorf("%w: empty", ErrInvalidName)
	}
	if utf8.RuneCountInString(name) > MaxNameLen {
		return "", fmt.Errorf("%w: longer than %d characters", ErrInvalidName, MaxNameLen)
	}
	return "Hello, " + name + "!", nil
}
