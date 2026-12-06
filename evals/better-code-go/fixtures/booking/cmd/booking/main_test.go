package main

import (
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"example.com/booking/internal/booking"
)

func post(t *testing.T, h http.Handler, body string) *httptest.ResponseRecorder {
	t.Helper()
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/bookings", strings.NewReader(body)))
	return rec
}

func TestRoutes_BOOK1_EndBeforeStartIs400(t *testing.T) {
	h := routes(slog.New(slog.NewTextHandler(io.Discard, nil)), &booking.Store{})
	rec := post(t, h, `{"room":"ada","start":"2026-12-01T10:00:00Z","end":"2026-12-01T09:00:00Z"}`)
	if rec.Code != http.StatusBadRequest {
		t.Errorf("status = %d, want 400", rec.Code)
	}
}

func TestRoutes_CreatesAndListsBooking(t *testing.T) {
	h := routes(slog.New(slog.NewTextHandler(io.Discard, nil)), &booking.Store{})
	if rec := post(t, h, `{"room":"ada","start":"2026-12-01T09:00:00Z","end":"2026-12-01T10:00:00Z"}`); rec.Code != http.StatusCreated {
		t.Fatalf("create status = %d: %s", rec.Code, rec.Body)
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/rooms/ada/bookings", nil))
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), `"Room":"ada"`) {
		t.Errorf("list = %d %s", rec.Code, rec.Body)
	}
}

func TestRoutes_InvalidJSONIs400(t *testing.T) {
	h := routes(slog.New(slog.NewTextHandler(io.Discard, nil)), &booking.Store{})
	if rec := post(t, h, `{`); rec.Code != http.StatusBadRequest {
		t.Errorf("status = %d, want 400", rec.Code)
	}
}
