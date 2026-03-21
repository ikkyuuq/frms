package handler

import (
	"net/http"

	"github.com/fms/fms-server/internal/middleware"
	"github.com/fms/fms-server/internal/service"
	"github.com/go-chi/chi/v5"
)

type NotificationHandler struct {
	notificationService *service.NotificationService
}

func NewNotificationHandler(notificationService *service.NotificationService) *NotificationHandler {
	return &NotificationHandler{notificationService}
}

// GetNotificationsByID retrieves a single notification.
// Security: verifies the notification belongs to the authenticated user.
func (h *NotificationHandler) GetNotificationsByID(w http.ResponseWriter, r *http.Request) {
	notificationID := chi.URLParam(r, "id")
	if notificationID == "" {
		respondBadRequest(w, "Notification ID is required")
		return
	}

	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	notification, err := h.notificationService.FindNotificationByID(r.Context(), notificationID)
	if err != nil {
		respondNotFound(w, "Notification not found")
		return
	}

	// Ownership check: notification must belong to authenticated user
	if notification.UserID != user.ID {
		// Return forbidden to block cross-user reads even when ID is valid.
		respondError(w, http.StatusForbidden, "Forbidden")
		return
	}

	respondSuccess(w, "Notification retrieved successfully", notification)
}

// GetUserNotifications returns notifications for the authenticated user.
// Security: always uses authenticated user from context.
func (h *NotificationHandler) GetUserNotifications(w http.ResponseWriter, r *http.Request) {
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	notifications, err := h.notificationService.FindUserNotificationsWithAlerts(r.Context(), user.ID)
	if err != nil {
		// Repository/service errors are treated as read failures rather than empty
		// lists so clients can surface retry states.
		respondNotFound(w, "Notifications not found")
		return
	}

	respondSuccess(w, "Notifications retrieved successfully", notifications)
}

// MarkAsRead marks a single notification as read.
// Security: verifies the notification belongs to the authenticated user.
func (h *NotificationHandler) MarkAsRead(w http.ResponseWriter, r *http.Request) {
	notificationID := chi.URLParam(r, "id")
	if notificationID == "" {
		respondBadRequest(w, "Notification ID is required")
		return
	}

	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	// Verify ownership before marking
	notification, err := h.notificationService.FindNotificationByID(r.Context(), notificationID)
	if err != nil {
		respondNotFound(w, "Notification not found")
		return
	}
	if notification.UserID != user.ID {
		// Keep write permissions scoped to the owner to prevent read-state tampering.
		respondError(w, http.StatusForbidden, "Forbidden")
		return
	}

	if err := h.notificationService.MarkAsRead(r.Context(), notificationID); err != nil {
		respondInternalError(w, "Failed to mark notification as read")
		return
	}

	respondSuccess(w, "Notification marked as read", nil)
}

// MarkAllAsRead marks all notifications as read for the authenticated user.
// Security: always uses authenticated user from context.
func (h *NotificationHandler) MarkAllAsRead(w http.ResponseWriter, r *http.Request) {
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	if err := h.notificationService.MarkAllAsReadByUserID(r.Context(), user.ID); err != nil {
		respondInternalError(w, "Failed to mark all notifications as read")
		return
	}

	respondSuccess(w, "All notifications marked as read", nil)
}

// GetUnreadCount returns unread notification count for the authenticated user.
// Security: always uses authenticated user from context.
func (h *NotificationHandler) GetUnreadCount(w http.ResponseWriter, r *http.Request) {
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	count, err := h.notificationService.CountUnreadByUserID(r.Context(), user.ID)
	if err != nil {
		respondInternalError(w, "Failed to count unread notifications")
		return
	}

	respondSuccess(w, "Unread count retrieved", map[string]int{"unread_count": count})
}
