// Command booking serves room bookings over HTTP.
package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"example.com/booking/internal/booking"
)

const shutdownTimeout = 10 * time.Second

func main() {
	log := slog.New(slog.NewJSONHandler(os.Stderr, nil))
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	if err := run(ctx, log, ":"+envOr("PORT", "8080")); err != nil {
		log.Error("exit", "error", err)
		os.Exit(1)
	}
}

func envOr(key, fallback string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return fallback
}

func run(ctx context.Context, log *slog.Logger, addr string) error {
	srv := &http.Server{Addr: addr, Handler: routes(log, &booking.Store{}), ReadHeaderTimeout: 5 * time.Second}
	errc := make(chan error, 1)
	go func() { errc <- srv.ListenAndServe() }()
	select {
	case err := <-errc:
		return fmt.Errorf("listen: %w", err)
	case <-ctx.Done():
	}
	shutdownCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), shutdownTimeout)
	defer cancel()
	if err := srv.Shutdown(shutdownCtx); err != nil {
		return errors.Join(fmt.Errorf("shutdown: %w", err), srv.Close())
	}
	return nil
}

type createRequest struct {
	Room  string    `json:"room"`
	Start time.Time `json:"start"`
	End   time.Time `json:"end"`
}

func routes(log *slog.Logger, store *booking.Store) http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("POST /bookings", func(w http.ResponseWriter, r *http.Request) {
		var req createRequest
		if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 1<<16)).Decode(&req); err != nil {
			writeJSON(w, log, http.StatusBadRequest, map[string]string{"error": "invalid JSON body"})
			return
		}
		b, err := store.Create(req.Room, req.Start, req.End)
		if err != nil {
			writeJSON(w, log, http.StatusBadRequest, map[string]string{"error": err.Error()})
			return
		}
		writeJSON(w, log, http.StatusCreated, b)
	})
	mux.HandleFunc("GET /rooms/{room}/bookings", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, log, http.StatusOK, store.List(r.PathValue("room")))
	})
	return mux
}

func writeJSON(w http.ResponseWriter, log *slog.Logger, status int, v any) {
	body, err := json.Marshal(v)
	if err != nil {
		log.Error("encode response", "error", err)
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusInternalServerError)
		body = []byte(`{"error":"internal error"}`)
	} else {
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(status)
	}
	if _, err := w.Write(append(body, '\n')); err != nil {
		log.Info("write response", "error", err) // the client went away
	}
}
