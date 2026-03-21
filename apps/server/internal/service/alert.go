package service

import (
	"context"
	"time"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/repository"
	"github.com/fms/fms-server/internal/util"
)

// Cooldown durations per severity level.
// After a notification is sent, the same severity won't re-trigger until the cooldown expires.
// Higher severity always triggers immediately regardless of lower-severity cooldowns.
var alertCooldowns = map[model.AlertSeverity]time.Duration{
	model.AlertSeverityInfo:     2 * time.Hour,
	model.AlertSeverityDanger:   20 * time.Minute,
	model.AlertSeverityCritical: 10 * time.Minute,
}

type AlertService struct {
	deviceRepo      *repository.DeviceRepository
	alertRepo       *repository.AlertRepository
	alertDispatcher *AlertDispatcher
}

func NewAlertService(deviceRepo *repository.DeviceRepository, alertRepo *repository.AlertRepository, alertDispatcher *AlertDispatcher) *AlertService {
	return &AlertService{deviceRepo, alertRepo, alertDispatcher}
}

// MonitorReadings monitors device readings and creates alerts if needed.
func (s *AlertService) MonitorReadings(ctx context.Context, readings *model.DeviceReading, device *model.Device) {
	log := util.GetLogger()

	log.Info().
		Str("device_id", device.DeviceID).
		Float64("water_surface_distance", readings.WaterSurfaceDistance).
		Any("threshold", device.Threshold).
		Bool("rain_detected", readings.RainDetected).
		Msg("ALERT_MONITOR: Starting monitoring")

	// Check fixed distance threshold
	threshold := device.Threshold
	if threshold.IsConfigured() && readings.WaterSurfaceDistance < threshold.Safe {
		severity := util.CreateSeverity(readings.WaterSurfaceDistance, threshold)
		if severity != "" {
			s.processAlert(ctx, device, model.AlertEventFlood, severity, "Water surface distance crossed threshold")
		}
	} else {
		if threshold.IsConfigured() {
			log.Info().
				Str("device_id", device.DeviceID).
				Float64("water_surface_distance", readings.WaterSurfaceDistance).
				Any("threshold", threshold).
				Msg("ALERT_MONITOR: Water surface distance is in safe zone")
		}
		s.autoResolve(ctx, device.ID, model.AlertEventFlood)
	}

	// Check rain detection
	if readings.RainDetected && device.Metadata.RainDetectionEnabled {
		s.processAlert(ctx, device, model.AlertEventRain, model.AlertSeverityInfo, "Rain detected")
	}
}

// processAlert decides whether to create a new alert based on severity escalation and cooldowns.
//
// Rules:
//   - No existing active alert -> create new alert
//   - New severity higher than latest alert severity -> create immediately
//   - Existing active alert with LOWER severity -> resolve old, create new (escalation)
//   - Existing active alert with SAME severity and cooldown expired -> resolve old, create new
//   - Existing active alert with SAME severity and within cooldown -> skip
//   - Existing active alert with HIGHER severity -> skip (situation is improving)
//   - Stale active alert (>24h) -> auto-resolve and create new
func (s *AlertService) processAlert(ctx context.Context, device *model.Device, event model.AlertEvent, severity model.AlertSeverity, message string) {
	log := util.GetLogger()

	latestAlert, err := s.alertRepo.FindLatestAlertBySourceAndEvent(ctx, device.ID, event)
	if err != nil {
		log.Error().Err(err).Str("device_id", device.ID).Msg("Failed to find latest alert")
		// Continue with best-effort flow; dropping all alerts on lookup failure is worse
		// than occasionally creating an extra alert.
	}

	// No existing alert -> create
	if latestAlert == nil {
		log.Info().
			Str("device_id", device.DeviceID).
			Str("severity", string(severity)).
			Msg("No existing alert, creating new")
		s.createAndDispatch(ctx, device, event, severity, message, false)
		return
	}

	existingLevel := util.SeverityLevel(latestAlert.Severity)
	newLevel := util.SeverityLevel(severity)

	// Auto-resolve stale alerts (>24h old)
	if latestAlert.Status == model.AlertStatusActive && time.Since(latestAlert.CreatedAt) > 24*time.Hour {
		log.Info().Str("alert_id", latestAlert.ID).Msg("Auto-resolving stale alert (>24h)")
		s.alertRepo.UpdateAlertStatus(ctx, latestAlert.ID, model.AlertStatusResolved)
		s.createAndDispatch(ctx, device, event, severity, message, false)
		return
	}

	// Alert is resolved/dismissed -> higher severity should notify immediately.
	// Otherwise, enforce cooldown for the incoming severity.
	if latestAlert.Status != model.AlertStatusActive && latestAlert.Status != model.AlertStatusPending {
		if newLevel > existingLevel {
			log.Info().
				Str("device_id", device.DeviceID).
				Str("old_severity", string(latestAlert.Severity)).
				Str("new_severity", string(severity)).
				Msg("Severity increased since latest non-active alert, creating new alert immediately")
			s.createAndDispatch(ctx, device, event, severity, message, true)
			return
		}

		cooldown := alertCooldowns[severity]
		if time.Since(latestAlert.CreatedAt) > cooldown {
			log.Info().
				Str("device_id", device.DeviceID).
				Str("severity", string(severity)).
				Dur("cooldown", cooldown).
				Msg("Cooldown expired, creating new alert")
			s.createAndDispatch(ctx, device, event, severity, message, false)
		} else {
			log.Debug().
				Str("device_id", device.DeviceID).
				Str("severity", string(severity)).
				Dur("remaining", cooldown-time.Since(latestAlert.CreatedAt)).
				Msg("Within cooldown, skipping")
		}
		return
	}

	// Alert is active/pending -> check severity
	if newLevel > existingLevel {
		// ESCALATION: higher severity -> resolve old, create new immediately
		log.Info().
			Str("device_id", device.DeviceID).
			Str("old_severity", string(latestAlert.Severity)).
			Str("new_severity", string(severity)).
			Msg("Severity escalation, resolving old alert and creating new")
		s.alertRepo.UpdateAlertStatus(ctx, latestAlert.ID, model.AlertStatusResolved)
		s.createAndDispatch(ctx, device, event, severity, message, true)
		return
	}

	if newLevel == existingLevel {
		// Same severity -> check cooldown
		cooldown := alertCooldowns[severity]
		if time.Since(latestAlert.CreatedAt) > cooldown {
			log.Info().
				Str("device_id", device.DeviceID).
				Str("severity", string(severity)).
				Dur("cooldown", cooldown).
				Msg("Same severity cooldown expired, resolving old and creating new alert")
			s.alertRepo.UpdateAlertStatus(ctx, latestAlert.ID, model.AlertStatusResolved)
			s.createAndDispatch(ctx, device, event, severity, message, false)
		} else {
			log.Debug().
				Str("device_id", device.DeviceID).
				Str("severity", string(severity)).
				Dur("remaining", cooldown-time.Since(latestAlert.CreatedAt)).
				Msg("Same severity within cooldown, skipping")
		}
		return
	}

	// Lower severity than active -> situation improving, skip
	log.Debug().
		Str("device_id", device.DeviceID).
		Str("active_severity", string(latestAlert.Severity)).
		Str("current_severity", string(severity)).
		Msg("Severity lower than active alert, skipping")
}

// createAndDispatch builds, persists, and dispatches a new alert.
func (s *AlertService) createAndDispatch(ctx context.Context, device *model.Device, event model.AlertEvent, severity model.AlertSeverity, message string, isEscalation bool) {
	log := util.GetLogger()

	alert := NewAlertBuilder().
		WithEvent(event).
		WithSeverity(severity).
		WithSource(device.ID).
		WithMessage(message).
		WithLocation(device.Location.Latitude, device.Location.Longitude).
		WithRadius(device.Metadata.NotifyRadius).
		WithMetadata("escalation", isEscalation).
		Build()

	if _, err := s.CreateAlert(ctx, alert); err != nil {
		log.Error().Err(err).Str("source", alert.Source).Str("event", string(alert.Event)).Msg("Failed to create and dispatch alert")
	}
}

// CreateAlert creates and dispatches an alert.
func (s *AlertService) CreateAlert(ctx context.Context, alert *model.Alert) (*string, error) {
	log := util.GetLogger()

	id, err := s.alertRepo.CreateAlert(ctx, alert)
	if err != nil {
		return nil, err
	}

	alert.ID = *id

	if err := s.alertDispatcher.DispatchAlert(ctx, alert); err != nil {
		log.Error().Err(err).Str("alert_id", alert.ID).Msg("Failed to dispatch alert")
		return id, err
	}

	if err := s.alertRepo.UpdateAlertStatus(ctx, alert.ID, model.AlertStatusActive); err != nil {
		log.Error().Err(err).Str("alert_id", alert.ID).Msg("Failed to activate alert")
	}

	return id, nil
}

// CreateAlertRecord persists and activates an alert WITHOUT dispatching any notifications.
// Use this when you need a fresh, unique alert ID as a deduplication scope for a targeted
// notification (e.g. team-assignment alerts), where the full broadcast dispatcher must NOT run.
func (s *AlertService) CreateAlertRecord(ctx context.Context, alert *model.Alert) (*string, error) {
	log := util.GetLogger()

	id, err := s.alertRepo.CreateAlert(ctx, alert)
	if err != nil {
		log.Error().Err(err).Msg("Failed to create alert record")
		return nil, err
	}

	alert.ID = *id

	if err := s.alertRepo.UpdateAlertStatus(ctx, alert.ID, model.AlertStatusActive); err != nil {
		log.Error().Err(err).Str("alert_id", alert.ID).Msg("Failed to activate alert record")
	}

	log.Debug().Str("alert_id", alert.ID).Str("source", alert.Source).Msg("Alert record created (no dispatch)")
	return id, nil
}

// autoResolve resolves active alerts when conditions normalize.
func (s *AlertService) autoResolve(ctx context.Context, deviceID string, event model.AlertEvent) {
	log := util.GetLogger()

	latestAlert, _ := s.alertRepo.FindLatestAlertBySourceAndEvent(ctx, deviceID, event)
	// Lookup errors are intentionally ignored here; auto-resolve is opportunistic
	// and must not block the hot monitoring path.
	if latestAlert != nil && latestAlert.Status == model.AlertStatusActive {
		if err := s.alertRepo.UpdateAlertStatus(ctx, latestAlert.ID, model.AlertStatusResolved); err != nil {
			log.Error().Err(err).Str("alert_id", latestAlert.ID).Msg("Failed to auto-resolve alert")
		} else {
			log.Info().Str("alert_id", latestAlert.ID).Str("event", string(event)).Msg("Alert auto-resolved")
		}
	}
}

// Query methods
func (s *AlertService) FindAlertsRecent(ctx context.Context, limit int) ([]model.Alert, error) {
	return s.alertRepo.FindAlertsRecent(ctx, limit)
}

func (s *AlertService) FindAlertByID(ctx context.Context, alertID string) (*model.Alert, error) {
	return s.alertRepo.FindAlertByID(ctx, alertID)
}

func (s *AlertService) DeleteAlert(ctx context.Context, alertID string) error {
	return s.alertRepo.DeleteAlert(ctx, alertID)
}

func (s *AlertService) UpdateAlertStatus(ctx context.Context, alertID string, status model.AlertStatus) error {
	return s.alertRepo.UpdateAlertStatus(ctx, alertID, status)
}
