package service

import (
	"context"

	"github.com/fms/fms-server/internal/model"
)

// NotificationChannel defines the interface for sending notifications.
// Implement this interface to add new notification channels (e.g., SMS, Webhook, Slack).
type NotificationChannel interface {
	// Type returns the channel identifier (e.g., "fcm", "email", "sms").
	Type() model.NotificationChannel

	// Send delivers a notification to a single user.
	// Returns nil on success; the caller handles status tracking.
	Send(ctx context.Context, user *model.User, alert *model.Alert) error

	// SendBatch delivers a notification to multiple users at once.
	// Returns a map of userID -> error (nil means success for that user).
	// Implementations should attempt delivery to all users even if some fail.
	SendBatch(ctx context.Context, users []*model.User, alert *model.Alert) map[string]error

	// IsAvailableFor checks whether this channel can deliver to the given user
	// (e.g., has a device token for FCM, has an email address for email).
	IsAvailableFor(user *model.User) bool
}

// ChannelRegistry holds registered notification channels keyed by type.
// Adding a new channel is as simple as implementing NotificationChannel
// and calling Register().
type ChannelRegistry struct {
	channels map[model.NotificationChannel]NotificationChannel
}

// NewChannelRegistry creates an empty registry.
func NewChannelRegistry() *ChannelRegistry {
	return &ChannelRegistry{
		channels: make(map[model.NotificationChannel]NotificationChannel),
	}
}

// Register adds a channel to the registry.
func (r *ChannelRegistry) Register(ch NotificationChannel) {
	r.channels[ch.Type()] = ch
}

// Get returns a channel by type, or nil if not registered.
func (r *ChannelRegistry) Get(t model.NotificationChannel) NotificationChannel {
	return r.channels[t]
}

// All returns all registered channels.
func (r *ChannelRegistry) All() []NotificationChannel {
	out := make([]NotificationChannel, 0, len(r.channels))
	for _, ch := range r.channels {
		out = append(out, ch)
	}
	// Order is map-iteration dependent; callers must not rely on stable channel
	// execution sequence.
	return out
}
