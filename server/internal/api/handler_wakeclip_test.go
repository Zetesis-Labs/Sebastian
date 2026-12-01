package api

import (
	"context"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/zetesis-labs/sebastian/server/internal/session"
	"github.com/zetesis-labs/sebastian/server/internal/wakeclip"
)

func createWithClip(t *testing.T, clips *wakeclip.Store, kind *SessionRequestKind, clip []byte) {
	t.Helper()
	handler := NewHandler(stubSessions{created: session.Created{Room: "sebastian-room"}}, nil, nil, stubReadiness{}, testLogger(), time.Second).
		WithWakeClips(clips)
	response, err := handler.CreateSession(context.Background(), CreateSessionRequestObject{
		Params: CreateSessionParams{XDeviceId: "e072a1f96ef0", XDeviceSecret: "secret"},
		Body:   &CreateSessionJSONRequestBody{Kind: kind, WakeClip: &clip},
	})
	if err != nil {
		t.Fatalf("CreateSession() error = %v", err)
	}
	if _, ok := response.(CreateSession201JSONResponse); !ok {
		t.Fatalf("response = %T, want 201: a clip never fails the session", response)
	}
}

func TestCreateSessionKeepsTheWakeClipUnderItsRoom(t *testing.T) {
	clips := wakeclip.NewStore()
	createWithClip(t, clips, nil, []byte{1, 0, 2, 0})
	got, ok := clips.Get("sebastian-room")
	if !ok || string(got) != string([]byte{1, 0, 2, 0}) {
		t.Fatalf("clip = %v, %v; want it kept under the created room", got, ok)
	}
}

func TestCreateSessionDropsAnInvalidWakeClip(t *testing.T) {
	clips := wakeclip.NewStore()
	createWithClip(t, clips, nil, []byte{1, 2, 3})
	if _, ok := clips.Get("sebastian-room"); ok {
		t.Fatal("an odd-sized clip must be dropped")
	}
}

func TestCreateSessionIgnoresAWakeClipOutsideAConversation(t *testing.T) {
	clips := wakeclip.NewStore()
	kind := SessionRequestKindMeeting
	createWithClip(t, clips, &kind, []byte{1, 0})
	if _, ok := clips.Get("sebastian-room"); ok {
		t.Fatal("only a conversation opened by the wake word carries a clip")
	}
}

func getClip(clips *wakeclip.Store, room, secret string) *httptest.ResponseRecorder {
	mux := http.NewServeMux()
	mux.Handle("GET /v1/sessions/{room}/wake-clip", WakeClip(clips, "agent-secret"))
	req := httptest.NewRequest(http.MethodGet, "/v1/sessions/"+room+"/wake-clip", nil)
	if secret != "" {
		req.Header.Set("X-Agent-Secret", secret)
	}
	rec := httptest.NewRecorder()
	mux.ServeHTTP(rec, req)
	return rec
}

func TestWakeClipServesTheClipToTheAgent(t *testing.T) {
	clips := wakeclip.NewStore()
	if err := clips.Put("sebastian-room", []byte{1, 0, 2, 0}); err != nil {
		t.Fatal(err)
	}
	rec := getClip(clips, "sebastian-room", "agent-secret")
	if rec.Code != 200 || rec.Body.String() != string([]byte{1, 0, 2, 0}) {
		t.Fatalf("GET = %d %v; want 200 with the clip", rec.Code, rec.Body.Bytes())
	}
	if ct := rec.Header().Get("Content-Type"); ct != "audio/L16;rate=16000;channels=1" {
		t.Fatalf("Content-Type = %q", ct)
	}
}

func TestWakeClipRefusesWithoutTheAgentSecret(t *testing.T) {
	clips := wakeclip.NewStore()
	_ = clips.Put("sebastian-room", []byte{1, 0})
	for _, secret := range []string{"", "wrong"} {
		if rec := getClip(clips, "sebastian-room", secret); rec.Code != 401 {
			t.Fatalf("secret %q: GET = %d; want 401", secret, rec.Code)
		}
	}
}

func TestWakeClipIsNotFoundWithoutAClip(t *testing.T) {
	if rec := getClip(wakeclip.NewStore(), "sebastian-room", "agent-secret"); rec.Code != 404 {
		t.Fatalf("GET = %d; want 404 (old firmware sends no clip)", rec.Code)
	}
}
