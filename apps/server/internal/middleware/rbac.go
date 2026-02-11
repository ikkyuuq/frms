package middleware

import (
	"encoding/json"
	"net/http"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/util"
)

// RequireRole checks that the authenticated user has one of the allowed roles.
// Uses the full *model.User from context (set by AuthMiddleware).
// Respects role hierarchy: super_admin satisfies any role requirement.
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

// RequireAuthority is a convenience middleware that requires member_authority, admin_authority, or super_admin.
func RequireAuthority() func(http.Handler) http.Handler {
	return RequireRole(model.UserRoleMemberAuthority, model.UserRoleAdminAuthority, model.UserRoleSuperAdmin)
}

// RequireAdminAuthority is a convenience middleware that requires admin_authority or super_admin.
func RequireAdminAuthority() func(http.Handler) http.Handler {
	return RequireRole(model.UserRoleAdminAuthority, model.UserRoleSuperAdmin)
}

// RequireSuperAdmin is a convenience middleware that requires super_admin only.
func RequireSuperAdmin() func(http.Handler) http.Handler {
	return RequireRole(model.UserRoleSuperAdmin)
}

func respondForbidden(w http.ResponseWriter, message string) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(http.StatusForbidden)
	json.NewEncoder(w).Encode(errorResponse{Success: false, Message: message})
}
