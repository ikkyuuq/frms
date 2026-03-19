package service

import (
	"github.com/fms/fms-server/internal/model"
)

// AlertBuilder provides a fluent builder for constructing model.Alert instances
// step by step. It initialises sensible defaults (status=Pending, empty metadata)
// and can be chained with With* methods before calling Build().
type AlertBuilder struct {
	alert *model.Alert
}

// NewAlertBuilder returns an AlertBuilder with default Pending status and an
// initialised metadata map.
func NewAlertBuilder() *AlertBuilder {
	return &AlertBuilder{
		alert: &model.Alert{
			Status:   model.AlertStatusPending,
			Metadata: make(map[string]any),
		},
	}
}

// WithEvent sets the alert event type (flood, rain, emergency).
func (b *AlertBuilder) WithEvent(event model.AlertEvent) *AlertBuilder {
	b.alert.Event = event
	return b
}

// WithSeverity sets the alert severity level.
func (b *AlertBuilder) WithSeverity(severity model.AlertSeverity) *AlertBuilder {
	b.alert.Severity = severity
	return b
}

// WithSource sets the alert source UUID (device ID, user ID, or system entity ID).
func (b *AlertBuilder) WithSource(source string) *AlertBuilder {
	b.alert.Source = source
	return b
}

// WithSourceType sets the source discriminator: 'device', 'user', or 'system'.
// Defaults to 'device' when not called (preserving existing behaviour for device alerts).
func (b *AlertBuilder) WithSourceType(sourceType model.AlertSourceType) *AlertBuilder {
	b.alert.SourceType = sourceType
	return b
}

// WithMessage sets the alert message
func (b *AlertBuilder) WithMessage(message string) *AlertBuilder {
	b.alert.Message = message
	return b
}

// WithLocation sets the alert location
func (b *AlertBuilder) WithLocation(lat, lon float64) *AlertBuilder {
	b.alert.Location = &model.Location{
		Latitude:  lat,
		Longitude: lon,
	}
	return b
}

// WithRadius sets the notification radius (km) stored in metadata.
func (b *AlertBuilder) WithRadius(radiusKm float64) *AlertBuilder {
	b.alert.Metadata["notify_radius"] = radiusKm
	return b
}

// WithMetadata adds an arbitrary key-value pair to the alert metadata.
func (b *AlertBuilder) WithMetadata(key string, value any) *AlertBuilder {
	b.alert.Metadata[key] = value
	return b
}

// WithExcludedIDs sets user IDs that should be excluded from notification delivery.
func (b *AlertBuilder) WithExcludedIDs(ids []string) *AlertBuilder {
	b.alert.ExcludeUserIDs = ids
	return b
}

// Build finalises and returns the constructed alert.
func (b *AlertBuilder) Build() *model.Alert {
	return b.alert
}
