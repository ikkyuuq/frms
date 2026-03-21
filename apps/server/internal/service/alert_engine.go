package service

import (
	"context"
	"time"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/repository"
	"github.com/fms/fms-server/internal/util"
)

const (
	// MaxRetryAttempts is the maximum number of times the engine will attempt
	// to dispatch a pending alert before marking it as dismissed (giving up).
	MaxRetryAttempts = 5

	// AlertEngineInterval is how often the engine checks for pending alerts.
	AlertEngineInterval = 1 * time.Minute

	// StaleAlertThreshold is how old a pending alert must be before it's
	// considered stale and dismissed (prevents infinite retry of broken alerts).
	StaleAlertThreshold = 30 * time.Minute
)

// AlertEngine processes pending alerts that failed initial dispatch.
// It runs as a background goroutine, periodically checking for pending
// alerts and retrying dispatch up to MaxRetryAttempts times.
type AlertEngine struct {
	alertRepo    *repository.AlertRepository
	alertService *AlertService
}

func NewAlertEngine(alertRepo *repository.AlertRepository, alertService *AlertService) *AlertEngine {
	return &AlertEngine{alertRepo, alertService}
}

func (e *AlertEngine) Start(ctx context.Context) {
	ticker := time.NewTicker(AlertEngineInterval)
	defer ticker.Stop()

	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			e.processPending(ctx)
		}
	}
}

func (e *AlertEngine) processPending(ctx context.Context) {
	log := util.GetLogger()

	alerts, err := e.alertRepo.FindAlertsByStatus(ctx, model.AlertStatusPending)
	if err != nil {
		log.Error().Err(err).Msg("Failed to get pending alerts")
		return
	}

	for _, alert := range alerts {
		// Dismiss stale alerts that have been pending too long
		if time.Since(alert.CreatedAt) > StaleAlertThreshold {
			log.Warn().
				Str("alert_id", alert.ID).
				Time("created_at", alert.CreatedAt).
				Msg("Dismissing stale pending alert (exceeded retry window)")
			e.alertRepo.UpdateAlertStatus(ctx, alert.ID, model.AlertStatusDismissed)
			continue
		}

		// Mark as active to prevent duplicate processing
		if err := e.alertRepo.UpdateAlertStatus(ctx, alert.ID, model.AlertStatusActive); err != nil {
			log.Error().Err(err).Str("alert_id", alert.ID).Msg("Failed to activate alert")
			continue
		}

		// Retry dispatch
		if err := e.alertService.alertDispatcher.DispatchAlert(ctx, &alert); err != nil {
			log.Error().Err(err).Str("alert_id", alert.ID).Msg("Failed to dispatch alert on retry")
			// Revert to pending so it can be retried next cycle
			// This keeps retries idempotent while avoiding duplicate concurrent
			// workers for the same alert.
			e.alertRepo.UpdateAlertStatus(ctx, alert.ID, model.AlertStatusPending)
		}
	}
}
