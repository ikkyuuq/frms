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

type contextKey struct{ name string }

var userObjectKey = contextKey{"user"}

type errorResponse struct {
	Success bool   `json:"success"`
	Message string `json:"message"`
}

func respondUnauthorized(w http.ResponseWriter, message string) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(http.StatusUnauthorized)
	json.NewEncoder(w).Encode(errorResponse{Success: false, Message: message})
}

// UserFromContext extracts the authenticated *model.User from request context.
func UserFromContext(ctx context.Context) *model.User {
	user, _ := ctx.Value(userObjectKey).(*model.User)
	return user
}

// ContextWithUser injects the *model.User into the request context.
func ContextWithUser(ctx context.Context, user *model.User) context.Context {
	return context.WithValue(ctx, userObjectKey, user)
}

// AuthMiddleware validates Firebase ID tokens and loads the full User into context.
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
