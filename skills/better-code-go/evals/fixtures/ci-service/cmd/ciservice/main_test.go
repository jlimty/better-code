package main

import (
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"testing"
)

func TestRoutes_GREET1_EmptyNameIs400(t *testing.T) {
	rec := httptest.NewRecorder()
	routes(slog.New(slog.NewTextHandler(io.Discard, nil))).ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/greet?name=", nil))
	if rec.Code != http.StatusBadRequest {
		t.Errorf("status = %d, want 400", rec.Code)
	}
}

func TestRoutes_GreetsByName(t *testing.T) {
	rec := httptest.NewRecorder()
	routes(slog.New(slog.NewTextHandler(io.Discard, nil))).ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/greet?name=Ada", nil))
	if rec.Code != http.StatusOK || rec.Body.String() != "{\"message\":\"Hello, Ada!\"}\n" {
		t.Errorf("got %d %q", rec.Code, rec.Body.String())
	}
}
