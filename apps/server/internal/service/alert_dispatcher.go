package service

import (
	"context"
	"errors"
	"fmt"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/util"
)

// GetAlertRadius extracts radius from alert metadata with default fallback.
func GetAlertRadius(alert *model.Alert) float64 {
	return util.GetFloat64(alert.Metadata, "notify_radius", 10.0)
}

// AlertDispatcher handles alert notifications - decouples AlertService from NotificationService.
type AlertDispatcher struct {
	notificationService *NotificationService
}

func NewAlertDispatcher(notificationService *NotificationService) *AlertDispatcher {
	return &AlertDispatcher{
		notificationService: notificationService,
	}
}

// DispatchAlert sends notifications for a created alert based on its type.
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
		var authoritiesErr error
		var nearbyErr error

		// Always notify authorities first (critical path)
		if err := d.notificationService.NotifyAuthorities(ctx, alert); err != nil {
			log.Error().Err(err).Str("alert_id", alert.ID).Msg("Failed to notify authorities for emergency")
			authoritiesErr = fmt.Errorf("authorities notification failed: %w", err)
		}

		// Also notify nearby users so the community is aware
		if err := d.notificationService.SendAlertToNearbyUsers(ctx, alert, radiusKm); err != nil {
			log.Error().Err(err).Str("alert_id", alert.ID).Msg("Failed to notify nearby users for emergency")
			nearbyErr = fmt.Errorf("nearby user notification failed: %w", err)
		}

		// Return combined error only if all critical paths failed; partial delivery
		// can still succeed for either authorities or nearby users.
		if authoritiesErr != nil && nearbyErr != nil {
			return errors.Join(authoritiesErr, nearbyErr)
		}

		if authoritiesErr != nil || nearbyErr != nil {
			log.Warn().
				Str("alert_id", alert.ID).
				Msg("Emergency alert partially delivered")
		}

		return nil

	case model.AlertEventFlood, model.AlertEventRain:
		log.Info().Str("alert_id", alert.ID).Float64("notfiy_radius", radiusKm).Msg("Dispatching geo-targeted alert")
		return d.notificationService.SendAlertToNearbyUsers(ctx, alert, radiusKm)

	default:
		log.Warn().Str("alert_id", alert.ID).Str("event", string(alert.Event)).Msg("Unknown alert event type")
		return nil
	}
}
