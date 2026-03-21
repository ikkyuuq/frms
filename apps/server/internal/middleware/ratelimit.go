package middleware

import (
	"net/http"
	"sync"
	"time"
)

// RateLimiter provides a simple in-memory rate limiter per IP address.
type RateLimiter struct {
	mu       sync.Mutex
	visitors map[string]*visitor
	limit    int
	window   time.Duration
}

type visitor struct {
	count    int
	lastSeen time.Time
}

// NewRateLimiter creates a rate limiter that allows `limit` requests per `window`.
func NewRateLimiter(limit int, window time.Duration) *RateLimiter {
	rl := &RateLimiter{
		visitors: make(map[string]*visitor),
		limit:    limit,
		window:   window,
	}
	go rl.cleanup()
	return rl
}

func (rl *RateLimiter) cleanup() {
	ticker := time.NewTicker(time.Minute)
	defer ticker.Stop()
	for range ticker.C {
		rl.mu.Lock()
		for ip, v := range rl.visitors {
			// Keep entries for 2x window to reduce churn for active clients while
			// eventually reclaiming memory from dormant addresses.
			if time.Since(v.lastSeen) > rl.window*2 {
				delete(rl.visitors, ip)
			}
		}
		rl.mu.Unlock()
	}
}

// Middleware returns an http.Handler middleware that enforces rate limiting.
func (rl *RateLimiter) Middleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		ip := r.RemoteAddr
		if fwd := r.Header.Get("X-Forwarded-For"); fwd != "" {
			// NOTE: This trusts raw header value (possibly a comma-separated chain).
			// Deployments should ensure a trusted proxy sanitizes X-Forwarded-For.
			ip = fwd
		}

		rl.mu.Lock()
		v, exists := rl.visitors[ip]
		if !exists || time.Since(v.lastSeen) > rl.window {
			// Reset count on window rollover (fixed-window limiter semantics).
			v = &visitor{lastSeen: time.Now()}
			rl.visitors[ip] = v
		}
		v.count++
		exceeded := v.count > rl.limit
		rl.mu.Unlock()

		if exceeded {
			w.Header().Set("Content-Type", "application/json")
			// Retry-After is coarse because limiter is fixed-window, not token-bucket.
			w.Header().Set("Retry-After", "60")
			w.WriteHeader(http.StatusTooManyRequests)
			w.Write([]byte(`{"success":false,"message":"rate limit exceeded"}`))
			return
		}

		next.ServeHTTP(w, r)
	})
}
