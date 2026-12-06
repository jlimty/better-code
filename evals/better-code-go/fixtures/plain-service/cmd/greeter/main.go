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
)

func main() {
	srv := &http.Server{Addr: ":8080", Handler: routes(), ReadHeaderTimeout: 5 * time.Second}
	if err := srv.ListenAndServe(); err != nil {
		slog.Error("exit", "error", err)
		os.Exit(1)
	}
}

func routes() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /greet", func(w http.ResponseWriter, r *http.Request) {
		greeting, err := greet.Greet(r.URL.Query().Get("name"))
		status, body := http.StatusOK, map[string]string{"greeting": greeting}
		if errors.Is(err, greet.ErrInvalidName) {
			status, body = http.StatusBadRequest, map[string]string{"error": err.Error()}
		}
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(status)
		if err := json.NewEncoder(w).Encode(body); err != nil {
			slog.Error("write response", "error", err)
		}
	})
	return mux
}
