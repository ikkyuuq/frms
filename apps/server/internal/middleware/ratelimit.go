// Package middleware provides HTTP middleware for the FRMS server.
// This includes authentication, rate limiting, and role-based access control.
package middleware

import (
	"net/http"
	"sync"
	"time"
)

// RateLimiter provides an in-memory, per-IP token-bucket style rate limiter.
type RateLimiter struct {
	mu       sync.Mutex
	visitors map[string]*visitor
	limit    int
	window   time.Duration
}

// visitor tracks request count and last activity time for a single IP address.
type visitor struct {
	count    int
	lastSeen time.Time
}

// NewRateLimiter creates a rate limiter that allows limit requests per window duration.
// Expired visitor entries are cleaned up periodically in the background.
func NewRateLimiter(limit int, window time.Duration) *RateLimiter {
	rl := &RateLimiter{
		visitors: make(map[string]*visitor),
		limit:    limit,
		window:   window,
	}
	go rl.cleanup()
	return rl
}

// cleanup periodically removes stale visitor entries whose last seen time
// exceeds twice the rate limit window.
func (rl *RateLimiter) cleanup() {
	ticker := time.NewTicker(time.Minute)
	defer ticker.Stop()
	for range ticker.C {
		rl.mu.Lock()
		for ip, v := range rl.visitors {
			if time.Since(v.lastSeen) > rl.window*2 {
				delete(rl.visitors, ip)
			}
		}
		rl.mu.Unlock()
	}
}

// Middleware returns an http.Handler that enforces per-IP rate limiting.
// Uses X-Forwarded-For when present, falling back to RemoteAddr.
// Returns 429 Too Many Requests with a Retry-After header when the limit is exceeded.
func (rl *RateLimiter) Middleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		ip := r.RemoteAddr
		if fwd := r.Header.Get("X-Forwarded-For"); fwd != "" {
			ip = fwd
		}

		rl.mu.Lock()
		v, exists := rl.visitors[ip]
		if !exists || time.Since(v.lastSeen) > rl.window {
			v = &visitor{lastSeen: time.Now()}
			rl.visitors[ip] = v
		}
		v.count++
		exceeded := v.count > rl.limit
		rl.mu.Unlock()

		if exceeded {
			w.Header().Set("Content-Type", "application/json")
			w.Header().Set("Retry-After", "60")
			w.WriteHeader(http.StatusTooManyRequests)
			w.Write([]byte(`{"success":false,"message":"rate limit exceeded"}`))
			return
		}

		next.ServeHTTP(w, r)
	})
}
