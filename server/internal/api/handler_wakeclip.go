package api

import (
	"context"
	"crypto/sha256"
	"crypto/subtle"
	"net/http"
)

// WakeClipStore keeps the audio that ended at a wake fire for the agent.
type WakeClipStore interface {
	Put(room string, pcm []byte) error
	Get(room string) ([]byte, bool)
}

func (h *Server) WithWakeClips(clips WakeClipStore) *Server {
	h.wakeClips = clips
	return h
}

// keepWakeClip stores the clip a conversation came with. A missing or
// invalid clip never fails the session: the agent then verifies on the
// pre-roll, as with firmware that sends none.
func (h *Server) keepWakeClip(ctx context.Context, request CreateSessionRequestObject, room string) {
	body := request.Body
	if h.wakeClips == nil || body == nil || body.WakeClip == nil {
		return
	}
	if body.Kind != nil && *body.Kind != SessionRequestKindConversation {
		return
	}
	if err := h.wakeClips.Put(room, *body.WakeClip); err != nil {
		h.logger.WarnContext(ctx, "wake clip dropped", "device_id", request.Params.XDeviceId, "bytes", len(*body.WakeClip), "error", err)
	}
}

// WakeClip hands the agent the clip of its room's wake fire:
// GET /v1/sessions/{room}/wake-clip with X-Agent-Secret, PCM s16le 16 kHz
// mono. 404 when the unit sent none.
func WakeClip(clips WakeClipStore, agentSecret string) http.Handler {
	expected := sha256.Sum256([]byte(agentSecret))
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		provided := sha256.Sum256([]byte(r.Header.Get("X-Agent-Secret")))
		if agentSecret == "" || subtle.ConstantTimeCompare(expected[:], provided[:]) != 1 {
			writeProblem(w, 401, "Unauthorized", "Invalid agent credentials.")
			return
		}
		pcm, ok := clips.Get(r.PathValue("room"))
		if !ok {
			writeProblem(w, 404, "Wake clip not found", "The unit sent no clip for this room, or it expired.")
			return
		}
		w.Header().Set("Content-Type", "audio/L16;rate=16000;channels=1")
		w.Header().Set("Cache-Control", "no-store")
		_, _ = w.Write(pcm)
	})
}
