package ratelimit

import (
	"sync"
	"time"
)

// Limiter implements a per-key sliding-window rate limiter.
type Limiter struct {
	mu      sync.Mutex
	limit   int
	window  time.Duration
	now     func() time.Time
	buckets map[string][]time.Time
}

// New creates a Limiter allowing up to limit events per key within window.
func New(limit int, window time.Duration, now func() time.Time) *Limiter {
	if now == nil {
		now = time.Now
	}
	return &Limiter{
		limit:   limit,
		window:  window,
		now:     now,
		buckets: make(map[string][]time.Time),
	}
}

// Allow reports whether key is permitted to proceed and records the attempt if allowed.
func (l *Limiter) Allow(key string) bool {
	l.mu.Lock()
	defer l.mu.Unlock()

	now := l.now()
	cutoff := now.Add(-l.window)

	entries := prune(l.buckets[key], cutoff)
	if len(entries) >= l.limit {
		l.buckets[key] = entries
		return false
	}
	entries = append(entries, now)
	l.buckets[key] = entries

	// Periodically evict stale keys to bound memory usage.
	if len(l.buckets) > 1024 {
		for k, ts := range l.buckets {
			kept := prune(ts, cutoff)
			if len(kept) == 0 {
				delete(l.buckets, k)
			} else {
				l.buckets[k] = kept
			}
		}
	}
	return true
}

func prune(ts []time.Time, cutoff time.Time) []time.Time {
	i := 0
	for i < len(ts) && !ts[i].After(cutoff) {
		i++
	}
	if i == 0 {
		return ts
	}
	kept := make([]time.Time, len(ts)-i)
	copy(kept, ts[i:])
	return kept
}
