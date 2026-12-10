// Package visits counts greetings per name in a JSON file.
package visits

import (
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"sync"
)

// Store holds the counts and writes them to its file on every change.
type Store struct {
	mu     sync.Mutex
	path   string
	counts map[string]int
}

// Open reads the counts from path. A missing file is an empty store.
func Open(path string) (*Store, error) {
	s := &Store{path: path, counts: map[string]int{}}
	f, err := os.Open(path)
	if errors.Is(err, os.ErrNotExist) {
		return s, nil
	}
	if err != nil {
		return nil, fmt.Errorf("open visits: %w", err)
	}
	defer func() { _ = f.Close() }()
	if err := json.NewDecoder(f).Decode(&s.counts); err != nil {
		return nil, fmt.Errorf("read visits: %w", err)
	}
	return s, nil
}

// Add counts one more greeting for name and returns the new count.
func (s *Store) Add(name string) (int, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.counts[name]++
	if err := s.save(); err != nil {
		s.counts[name]--
		return 0, err
	}
	return s.counts[name], nil
}

func (s *Store) save() error {
	f, err := os.Create(s.path)
	if err != nil {
		return fmt.Errorf("save visits: %w", err)
	}
	err = json.NewEncoder(f).Encode(s.counts)
	_ = f.Close()
	if err != nil {
		return fmt.Errorf("save visits: %w", err)
	}
	return nil
}
