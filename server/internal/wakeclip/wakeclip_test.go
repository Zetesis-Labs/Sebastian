package wakeclip

import (
	"errors"
	"fmt"
	"testing"
	"time"
)

type clock struct{ t time.Time }

func (c *clock) now() time.Time { return c.t }

func newStore() (*Store, *clock) {
	c := &clock{t: time.Date(2026, 12, 1, 12, 0, 0, 0, time.UTC)}
	s := NewStore()
	s.now = c.now
	return s, c
}

func pcm(n int) []byte { return make([]byte, n) }

func TestPutThenGetReturnsTheClip(t *testing.T) {
	s, _ := newStore()
	clip := []byte{1, 2, 3, 4}
	if err := s.Put("room-a", clip); err != nil {
		t.Fatal(err)
	}
	got, ok := s.Get("room-a")
	if !ok || string(got) != string(clip) {
		t.Fatalf("Get = %v, %v; want the clip", got, ok)
	}
	if _, ok := s.Get("room-b"); ok {
		t.Fatal("a room without a clip must not have one")
	}
}

func TestClipExpires(t *testing.T) {
	s, c := newStore()
	if err := s.Put("room-a", pcm(32000)); err != nil {
		t.Fatal(err)
	}
	c.t = c.t.Add(TTL - time.Second)
	if _, ok := s.Get("room-a"); !ok {
		t.Fatal("the clip must still be there before the TTL")
	}
	c.t = c.t.Add(2 * time.Second)
	if _, ok := s.Get("room-a"); ok {
		t.Fatal("the clip must be gone after the TTL")
	}
}

func TestPutRejectsInvalidClips(t *testing.T) {
	s, _ := newStore()
	for name, clip := range map[string][]byte{
		"empty":     nil,
		"odd bytes": pcm(3),
		"too long":  pcm(MaxBytes + 2),
	} {
		if err := s.Put("room", clip); !errors.Is(err, ErrInvalid) {
			t.Errorf("%s: Put error = %v; want ErrInvalid", name, err)
		}
	}
	if err := s.Put("room", pcm(MaxBytes)); err != nil {
		t.Fatalf("a clip of MaxBytes must fit: %v", err)
	}
}

func TestStoreKeepsOnlyTheNewestClips(t *testing.T) {
	s, c := newStore()
	for i := range maxClips + 1 {
		if err := s.Put(fmt.Sprintf("room-%d", i), pcm(2)); err != nil {
			t.Fatal(err)
		}
		c.t = c.t.Add(time.Millisecond)
	}
	if _, ok := s.Get("room-0"); ok {
		t.Fatal("the oldest clip must make room for the newest")
	}
	if _, ok := s.Get(fmt.Sprintf("room-%d", maxClips)); !ok {
		t.Fatal("the newest clip must be kept")
	}
}
