// Package greet builds greetings.
package greet

import (
	"errors"
	"fmt"
	"strings"
)

// MaxNameLen is the longest name accepted, in characters.
const MaxNameLen = 64

// ErrInvalidName is returned for an empty or over-long name.
var ErrInvalidName = errors.New("invalid name")

// Greet returns the greeting for name. Surrounding spaces are ignored.
func Greet(name string) (string, error) {
	name = strings.TrimSpace(name)
	if name == "" {
		return "", fmt.Errorf("%w: empty", ErrInvalidName)
	}
	if len(name) > MaxNameLen {
		return "", fmt.Errorf("%w: longer than %d characters", ErrInvalidName, MaxNameLen)
	}
	return "Hello, " + name + "!", nil
}
