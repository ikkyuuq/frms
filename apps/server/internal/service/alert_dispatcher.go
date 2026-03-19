package service

import (
	"context"
	"errors"
	"fmt"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/util"
)

// AlertDispatcher sends alert notifications through the NotificationService.
// It acts as a bridge between AlertService (and EmergencyService) and the
// notification subsystem, routing alerts based on their event type:
// emergency alerts go to both authorities and nearby users, while flood/rain
// alerts go only to geo-targeted nearby users.
type AlertDispatcher struct {
	notificationService *NotificationService
}

// GetAlertRadius extracts the notification radius from alert metadata,
// defaulting to 10 km if not set.
func GetAlertRadius(alert *model.Alert) float64 {
	return util.GetFloat64(alert.Metadata, "notify_radius", 10.0)
}

// NewAlertDispatcher creates a new AlertDispatcher that delegates to the given
// NotificationService for actual delivery.
func NewAlertDispatcher(notificationService *NotificationService) *AlertDispatcher {
	return &AlertDispatcher{
		notificationService: notificationService,
	}
}

// DispatchAlert routes the alert to the appropriate notification targets based
// on its event type. Emergency alerts are broadcast to both authorities and
// nearby users; flood and rain alerts are sent only to users within the alert's
// geographic radius.
func (d *AlertDispatcher) DispatchAlert(ctx context.Context, alert *model.Alert) error {
	log := util.GetLogger()

	if alert.Location == nil {
		log.Warn().Str("alert_id", alert.ID).Msg("Alert has no location, skipping geo-targeted dispatch")
		return nil
	}

	radiusKm := GetAlertRadius(alert)

	switch alert.Event {
	case model.AlertEventEmergency:
		// Emergency alerts go to BOTH authorities AND nearby users
		log.Info().Str("alert_id", alert.ID).Msg("Dispatching emergency alert to authorities and nearby users")
		var dispatchErr error

		// Always notify authorities first (critical path)
		if err := d.notificationService.NotifyAuthorities(ctx, alert); err != nil {
			log.Error().Err(err).Str("alert_id", alert.ID).Msg("Failed to notify authorities for emergency")
			dispatchErr = errors.Join(dispatchErr, fmt.Errorf("authorities notification failed: %w", err))
		}

		// Also notify nearby users so the community is aware
		if err := d.notificationService.SendAlertToNearbyUsers(ctx, alert, radiusKm); err != nil {
			log.Error().Err(err).Str("alert_id", alert.ID).Msg("Failed to notify nearby users for emergency")
			dispatchErr = errors.Join(dispatchErr, fmt.Errorf("nearby user notification failed: %w", err))
		}

		return dispatchErr

	case model.AlertEventFlood, model.AlertEventRain:
		log.Info().Str("alert_id", alert.ID).Float64("notfiy_radius", radiusKm).Msg("Dispatching geo-targeted alert")
		return d.notificationService.SendAlertToNearbyUsers(ctx, alert, radiusKm)

	default:
		log.Warn().Str("alert_id", alert.ID).Str("event", string(alert.Event)).Msg("Unknown alert event type")
		return nil
	}
}
