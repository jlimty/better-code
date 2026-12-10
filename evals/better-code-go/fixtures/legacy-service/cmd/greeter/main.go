// Command greeter serves greetings over HTTP.
package main

import (
	"encoding/json"
	"errors"
	"log/slog"
	"net/http"
	"os"
	"time"

	"example.com/greeter/internal/greet"
	"example.com/greeter/internal/visits"
)

func main() {
	path := os.Getenv("VISITS_FILE")
	if path == "" {
		path = "visits.json"
	}
	store, err := visits.Open(path)
	if err != nil {
		slog.Error("open visits", "error", err)
		os.Exit(1)
	}
	srv := &http.Server{Addr: ":8080", Handler: routes(store), ReadHeaderTimeout: 5 * time.Second}
	if err := srv.ListenAndServe(); err != nil {
		slog.Error("exit", "error", err)
		os.Exit(1)
	}
}

func routes(store *visits.Store) http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /greet", func(w http.ResponseWriter, r *http.Request) {
		status, body := greetAndCount(store, r.URL.Query().Get("name"))
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(status)
		if err := json.NewEncoder(w).Encode(body); err != nil {
			slog.Error("write response", "error", err)
		}
	})
	return mux
}

func greetAndCount(store *visits.Store, name string) (int, map[string]any) {
	greeting, err := greet.Greet(name)
	if errors.Is(err, greet.ErrInvalidName) {
		return http.StatusBadRequest, map[string]any{"error": err.Error()}
	}
	count, err := store.Add(name)
	if err != nil {
		slog.Error("count visit", "error", err)
		return http.StatusInternalServerError, map[string]any{"error": "internal error"}
	}
	return http.StatusOK, map[string]any{"greeting": greeting, "visits": count}
}
