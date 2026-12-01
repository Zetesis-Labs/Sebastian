package httpserver

import (
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func TestOpenAPISpecHandlerServesGeneratedContract(t *testing.T) {
	logger := slog.New(slog.NewTextHandler(io.Discard, nil))
	recorder := httptest.NewRecorder()
	request := httptest.NewRequest(http.MethodGet, "/openapi.json", nil)

	openAPISpecHandler(logger).ServeHTTP(recorder, request)

	if recorder.Code != http.StatusOK {
		t.Fatalf("status = %d, want %d", recorder.Code, http.StatusOK)
	}
	if contentType := recorder.Header().Get("Content-Type"); contentType != "application/json" {
		t.Fatalf("Content-Type = %q, want application/json", contentType)
	}
	var document struct {
		OpenAPI string `json:"openapi"`
		Info    struct {
			Title string `json:"title"`
		} `json:"info"`
	}
	if err := json.NewDecoder(recorder.Body).Decode(&document); err != nil {
		t.Fatalf("decode OpenAPI document: %v", err)
	}
	if document.OpenAPI != "3.0.3" || document.Info.Title != "Sebastian API" {
		t.Fatalf("unexpected OpenAPI document: %#v", document)
	}
}

func TestSessionRequestBodyIsCapped(t *testing.T) {
	var read int64
	var readErr error
	handler := limitSessionBody(http.HandlerFunc(func(_ http.ResponseWriter, r *http.Request) {
		read, readErr = io.Copy(io.Discard, r.Body)
	}))
	big := strings.Repeat("a", sessionBodyLimit+1)

	handler.ServeHTTP(httptest.NewRecorder(), httptest.NewRequest(http.MethodPost, "/v1/sessions", strings.NewReader(big)))
	if readErr == nil || read > sessionBodyLimit {
		t.Fatalf("read %d bytes, err %v; want the body cut at %d", read, readErr, sessionBodyLimit)
	}

	handler.ServeHTTP(httptest.NewRecorder(), httptest.NewRequest(http.MethodPut, "/v1/meetings/x/audio", strings.NewReader(big)))
	if readErr != nil || read != int64(len(big)) {
		t.Fatalf("meeting upload read %d bytes, err %v; other routes must stay unlimited", read, readErr)
	}
}
