// Package wakeclip keeps, for a couple of minutes, the audio that ended at a
// unit's wake word fire. The agent re-verifies the fire on it: the pre-roll
// that reaches the agent is capped at 2.5 s and, with a typical connect, keeps
// only ~0.6 s from before the fire, which cuts the wake word.
//
// Living-room audio: memory only, never on disk or in the logs.
package wakeclip

import (
	"errors"
	"sync"
	"time"
)

const (
	// SampleRate of a clip: PCM s16le mono, like the pre-roll.
	SampleRate = 16000
	// MaxBytes caps one clip at 4 s.
	MaxBytes = SampleRate * 2 * 4
	// TTL is how long a clip waits for the agent.
	TTL      = 2 * time.Minute
	maxClips = 32
)

var ErrInvalid = errors.New("wakeclip: empty, odd-sized or longer than 4 s")

type entry struct {
	pcm []byte
	at  time.Time
}

type Store struct {
	mu    sync.Mutex
	clips map[string]entry
	now   func() time.Time
}

func NewStore() *Store {
	return &Store{clips: map[string]entry{}, now: time.Now}
}

// Put keeps the clip of a room's wake fire.
func (s *Store) Put(room string, pcm []byte) error {
	if len(pcm) == 0 || len(pcm)%2 != 0 || len(pcm) > MaxBytes {
		return ErrInvalid
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	now := s.now()
	s.prune(now)
	s.clips[room] = entry{pcm: pcm, at: now}
	return nil
}

// Get returns the clip of a room's wake fire while it has not expired.
func (s *Store) Get(room string) ([]byte, bool) {
	s.mu.Lock()
	defer s.mu.Unlock()
	e, ok := s.clips[room]
	if !ok || s.now().Sub(e.at) >= TTL {
		return nil, false
	}
	return e.pcm, true
}

func (s *Store) prune(now time.Time) {
	for room, e := range s.clips {
		if now.Sub(e.at) >= TTL {
			delete(s.clips, room)
		}
	}
	for len(s.clips) >= maxClips {
		oldest, at := "", now
		for room, e := range s.clips {
			if !e.at.After(at) {
				oldest, at = room, e.at
			}
		}
		delete(s.clips, oldest)
	}
}
