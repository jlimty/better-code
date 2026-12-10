// Package greet builds greetings.
package greet

import (
	"errors"
	"fmt"
	"strings"
	"unicode/utf8"
)

// MaxNameLen is the longest name accepted, in characters.
const MaxNameLen = 64

// ErrInvalidName is returned for a name that cannot be greeted.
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
	if strings.EqualFold(name, "admin") {
		return "", fmt.Errorf("%w: reserved", ErrInvalidName)
	}
	return "Hello, " + name + "!", nil
}
