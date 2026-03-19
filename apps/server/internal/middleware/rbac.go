// Package middleware provides HTTP middleware for the FRMS server.
// This includes authentication, rate limiting, and role-based access control.
package middleware

import (
	"encoding/json"
	"net/http"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/util"
)

// RequireRole returns HTTP middleware that authorizes requests based on user role.
// It verifies the authenticated user has one of the specified roles. The user must
// be active (not deactivated). Deactivated users and role mismatches receive a 403.
func RequireRole(roles ...model.UserRole) func(http.Handler) http.Handler {
	allowed := make(map[model.UserRole]bool, len(roles))
	for _, r := range roles {
		allowed[r] = true
	}

	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			log := util.GetLogger()

			user := UserFromContext(r.Context())
			if user == nil {
				log.Warn().Msg("RBAC: No user object in context")
				respondForbidden(w, "Unauthorized")
				return
			}

			if !user.IsActive {
				log.Warn().Str("user_id", user.ID).Msg("RBAC: User is deactivated")
				respondForbidden(w, "Account is deactivated")
				return
			}

			// Check if user has any of the allowed roles
			if !user.HasAnyRole(roles...) {
				log.Warn().
					Str("user_id", user.ID).
					Str("user_role", string(user.Role)).
					Msg("RBAC: Insufficient permissions")
				respondForbidden(w, "Insufficient permissions")
				return
			}

			next.ServeHTTP(w, r)
		})
	}
}

// RequireAuthority returns middleware that requires responder, responder_admin, or admin role.
func RequireAuthority() func(http.Handler) http.Handler {
	return RequireRole(model.UserRoleResponder, model.UserRoleResponderAdmin, model.UserRoleAdmin)
}

// RequireResponderAdmin returns middleware that requires responder_admin or admin role.
func RequireResponderAdmin() func(http.Handler) http.Handler {
	return RequireRole(model.UserRoleResponderAdmin, model.UserRoleAdmin)
}

// RequireAdmin returns middleware that requires admin role only.
func RequireAdmin() func(http.Handler) http.Handler {
	return RequireRole(model.UserRoleAdmin)
}

// respondForbidden writes a 403 Forbidden JSON response.
func respondForbidden(w http.ResponseWriter, message string) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(http.StatusForbidden)
	json.NewEncoder(w).Encode(map[string]any{"success": false, "message": message})
}
