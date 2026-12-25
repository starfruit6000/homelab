package ratelimit

import (
	"testing"
	"time"
)

func TestLimiterSlidingWindow(t *testing.T) {
	now := time.Date(2026, 12, 23, 12, 0, 0, 0, time.UTC)
	lim := New(3, time.Minute, func() time.Time { return now })

	for i := 0; i < 3; i++ {
		if !lim.Allow("alice@example.com") {
			t.Fatalf("expected request %d to be allowed", i+1)
		}
		now = now.Add(10 * time.Second)
	}

	if lim.Allow("alice@example.com") {
		t.Fatalf("expected 4th request within window to be rejected")
	}

	// Separate user has an independent bucket.
	if !lim.Allow("bob@example.com") {
		t.Fatalf("expected independent user to be allowed")
	}

	// Advance past first request (12:00:00 + 60s = 12:01:00).
	now = time.Date(2026, 12, 23, 12, 1, 1, 0, time.UTC)
	if !lim.Allow("alice@example.com") {
		t.Fatalf("expected request to be allowed after oldest entry expired")
	}
}
