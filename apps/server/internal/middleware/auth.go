// Package middleware provides HTTP middleware for the FRMS server.
// This includes authentication, rate limiting, and role-based access control.
package middleware

import (
	"context"
	"encoding/json"
	"net/http"
	"strings"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/service"
	"github.com/fms/fms-server/internal/util"
)

// contextKey is an unexported type used for context keys to avoid collisions.
type contextKey struct{ name string }

// userObjectKey is the context key for the authenticated *model.User.
var userObjectKey = contextKey{"user"}

// respondUnauthorized writes a 401 Unauthorized JSON response.
func respondUnauthorized(w http.ResponseWriter, message string) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(http.StatusUnauthorized)
	json.NewEncoder(w).Encode(map[string]any{"success": false, "message": message})
}

// UserFromContext extracts the authenticated *model.User from the request context.
// Returns nil if no user is present (i.e., unauthenticated request).
func UserFromContext(ctx context.Context) *model.User {
	user, _ := ctx.Value(userObjectKey).(*model.User)
	return user
}

// ContextWithUser injects a *model.User into the given context.
func ContextWithUser(ctx context.Context, user *model.User) context.Context {
	return context.WithValue(ctx, userObjectKey, user)
}

// AuthMiddleware returns HTTP middleware that validates Firebase ID tokens from
// the Authorization header and loads the corresponding database user into context.
// Requests without a valid "Bearer <token>" header receive a 401 response.
func AuthMiddleware(authService *service.AuthService) func(http.Handler) http.Handler {
	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			log := util.GetLogger()

			authHeader := r.Header.Get("Authorization")
			if authHeader == "" {
				respondUnauthorized(w, "Unauthorized")
				return
			}

			parts := strings.SplitN(authHeader, " ", 2)
			if len(parts) != 2 || parts[0] != "Bearer" {
				respondUnauthorized(w, "Invalid Authorization header format")
				return
			}

			claims, err := authService.VerifyIDToken(r.Context(), parts[1])
			if err != nil {
				log.Warn().Err(err).Msg("Firebase token validation failed")
				respondUnauthorized(w, "Invalid or expired token")
				return
			}

			uid, _ := claims["uid"].(string)
			if uid == "" {
				respondUnauthorized(w, "Invalid token: missing uid")
				return
			}

			user, err := authService.GetUserByFirebaseUID(r.Context(), uid)
			if err != nil || user == nil {
				log.Warn().Err(err).Str("uid", uid).Msg("User not found in database")
				respondUnauthorized(w, "User not found")
				return
			}

			ctx := context.WithValue(r.Context(), userObjectKey, user)
			next.ServeHTTP(w, r.WithContext(ctx))
		})
	}
}
