package repository

import (
	"context"
	"encoding/json"
	"errors"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/util"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

type AlertRepository struct {
	db *pgxpool.Pool
}

func NewAlertRepository(db *pgxpool.Pool) *AlertRepository {
	return &AlertRepository{db: db}
}

func (r *AlertRepository) CreateAlert(ctx context.Context, alert *model.Alert) (*string, error) {
	log := util.GetLogger()

	// Serialize metadata to JSON for JSONB column
	var metadataJSON []byte
	var err error
	if alert.Metadata != nil {
		metadataJSON, err = json.Marshal(alert.Metadata)
		if err != nil {
			log.Error().Err(err).Msg("Failed to marshal alert metadata")
			return nil, err
		}
	}

	// Default source_type to 'device' when not explicitly set (preserves existing device-alert behaviour).
	sourceType := alert.SourceType
	if sourceType == "" {
		sourceType = model.AlertSourceTypeDevice
	}

	query := `INSERT INTO alerts (event, message, severity, source, source_type, location, metadata) VALUES ($1, $2, $3, $4, $5, ST_SetSRID(ST_MakePoint($6, $7), 4326), $8) RETURNING id`
	var id string
	err = r.db.QueryRow(ctx, query,
		alert.Event, alert.Message, alert.Severity, alert.Source, sourceType,
		alert.Location.Longitude, alert.Location.Latitude,
		metadataJSON,
	).Scan(&id)
	if err != nil {
		log.Error().Err(err).
			Str("source", alert.Source).
			Str("source_type", string(sourceType)).
			Msg("Failed to create alert in database")
		return nil, err
	}
	return &id, nil
}

func (r *AlertRepository) UpdateAlertStatus(ctx context.Context, alertID string, status model.AlertStatus) error {
	log := util.GetLogger()

	query := `UPDATE alerts SET status = $1 WHERE id = $2`
	_, err := r.db.Exec(ctx, query, status, alertID)
	if err != nil {
		log.Error().Err(err).Str("alert_id", alertID).Str("status", string(status)).Msg("Failed to update alert status")
		return err
	}
	return nil
}

func (r *AlertRepository) DeleteAlert(ctx context.Context, alertID string) error {
	log := util.GetLogger()

	if _, err := r.db.Exec(ctx, `DELETE FROM alerts WHERE id = $1`, alertID); err != nil {
		log.Error().Err(err).Str("alert_id", alertID).Msg("Failed to delete alert")
		return err
	}

	return nil
}

func (r *AlertRepository) FindAlertByID(ctx context.Context, alertID string) (*model.Alert, error) {
	log := util.GetLogger()

	query := `SELECT id, event, severity, source, ST_Y(location) as latitude, ST_X(location) as longitude, status, message, metadata, created_at, updated_at FROM alerts WHERE id = $1`
	// NOTE: source_type is not selected in legacy read queries; callers currently
	// rely on source/severity/event and may need extension when source typing is required.
	var alert model.Alert
	alert.Location = &model.Location{}
	err := r.db.QueryRow(ctx, query, alertID).Scan(&alert.ID, &alert.Event, &alert.Severity, &alert.Source, &alert.Location.Latitude, &alert.Location.Longitude, &alert.Status, &alert.Message, &alert.Metadata, &alert.CreatedAt, &alert.UpdatedAt)
	if err != nil {
		log.Warn().Err(err).Str("alert_id", alertID).Msg("Failed to find alert by ID")
		return nil, err
	}
	return &alert, nil
}

func (r *AlertRepository) FindAlertBySource(ctx context.Context, deviceID string) ([]model.Alert, error) {
	log := util.GetLogger()

	query := `SELECT id, event, severity, source, ST_Y(location) as latitude, ST_X(location) as longitude, status FROM alerts WHERE source = $1`
	rows, err := r.db.Query(ctx, query, deviceID)
	if err != nil {
		log.Error().Err(err).Str("source", deviceID).Msg("Failed to query alerts by source")
		return nil, err
	}
	defer rows.Close()

	var alerts []model.Alert
	for rows.Next() {
		var alert model.Alert
		alert.Location = &model.Location{}
		err := rows.Scan(&alert.ID, &alert.Event, &alert.Severity, &alert.Source, &alert.Location.Latitude, &alert.Location.Longitude, &alert.Status)
		if err != nil {
			log.Error().Err(err).Msg("Failed to scan alert row")
			return nil, err
		}
		alerts = append(alerts, alert)
	}
	return alerts, nil
}

func (r *AlertRepository) FindAlertsByStatus(ctx context.Context, status model.AlertStatus) ([]model.Alert, error) {
	log := util.GetLogger()

	query := `SELECT id, event, severity, source, ST_Y(location) as latitude, ST_X(location) as longitude, status, message, metadata, created_at FROM alerts WHERE status = $1`
	rows, err := r.db.Query(ctx, query, status)
	if err != nil {
		log.Error().Err(err).Str("status", string(status)).Msg("Failed to query alerts by status")
		return nil, err
	}
	defer rows.Close()

	var alerts []model.Alert
	for rows.Next() {
		var alert model.Alert
		alert.Location = &model.Location{}
		err := rows.Scan(&alert.ID, &alert.Event, &alert.Severity, &alert.Source, &alert.Location.Latitude, &alert.Location.Longitude, &alert.Status, &alert.Message, &alert.Metadata, &alert.CreatedAt)
		if err != nil {
			log.Error().Err(err).Msg("Failed to scan alert row")
			return nil, err
		}
		alerts = append(alerts, alert)
	}
	return alerts, nil
}

func (r *AlertRepository) FindLatestAlertBySourceAndEvent(ctx context.Context, source string, event model.AlertEvent) (*model.Alert, error) {
	log := util.GetLogger()

	query := `
		SELECT id, event, severity, source, ST_Y(location) as latitude, ST_X(location) as longitude, status, message, metadata, created_at
		FROM alerts
		WHERE source = $1 AND event = $2
		ORDER BY created_at DESC
		LIMIT 1`

	var alert model.Alert
	alert.Location = &model.Location{}
	err := r.db.QueryRow(ctx, query, source, event).Scan(
		&alert.ID, &alert.Event, &alert.Severity, &alert.Source,
		&alert.Location.Latitude, &alert.Location.Longitude,
		&alert.Status, &alert.Message, &alert.Metadata, &alert.CreatedAt,
	)

	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return nil, nil // Not found is not an error here
		}
		log.Error().Err(err).Str("source", source).Str("event", string(event)).Msg("Failed to find latest alert")
		return nil, err
	}

	return &alert, nil
}

func (r *AlertRepository) FindAlertsBySeverity(ctx context.Context, severity model.AlertSeverity) ([]model.Alert, error) {
	log := util.GetLogger()

	query := `SELECT id, event, severity, source, ST_Y(location) as latitude, ST_X(location) as longitude, status FROM alerts WHERE severity = $1`
	rows, err := r.db.Query(ctx, query, severity)
	if err != nil {
		log.Error().Err(err).Str("severity", string(severity)).Msg("Failed to query alerts by severity")
		return nil, err
	}
	defer rows.Close()

	var alerts []model.Alert
	for rows.Next() {
		var alert model.Alert
		alert.Location = &model.Location{}
		err := rows.Scan(&alert.ID, &alert.Event, &alert.Severity, &alert.Source, &alert.Location.Latitude, &alert.Location.Longitude, &alert.Status)
		if err != nil {
			log.Error().Err(err).Msg("Failed to scan alert row")
			return nil, err
		}
		alerts = append(alerts, alert)
	}
	return alerts, nil
}

func (r *AlertRepository) FindAlertsByLocation(ctx context.Context, lat, lng, radiusKm float64) ([]model.Alert, error) {
	log := util.GetLogger()

	query := `SELECT id, event, severity, source, ST_Y(location) as latitude, ST_X(location) as longitude, status FROM alerts WHERE ST_DistanceSphere(location, ST_SetSRID(ST_MakePoint($1, $2), 4326)) <= $3`
	// ST_DistanceSphere operates in meters, so radius is converted from kilometers.
	rows, err := r.db.Query(ctx, query, lng, lat, radiusKm*1000)
	if err != nil {
		log.Error().Err(err).Float64("lat", lat).Float64("lng", lng).Float64("radius", radiusKm).Msg("Failed to query alerts by location")
		return nil, err
	}
	defer rows.Close()

	var alerts []model.Alert
	for rows.Next() {
		var alert model.Alert
		alert.Location = &model.Location{}
		err := rows.Scan(&alert.ID, &alert.Event, &alert.Severity, &alert.Source, &alert.Location.Latitude, &alert.Location.Longitude, &alert.Status)
		if err != nil {
			log.Error().Err(err).Msg("Failed to scan alert row")
			return nil, err
		}
		alerts = append(alerts, alert)
	}
	return alerts, nil
}

func (r *AlertRepository) FindAlertsRecent(ctx context.Context, limit int) ([]model.Alert, error) {
	log := util.GetLogger()

	// ORDER BY created_at DESC ensures API consumers always see newest alerts first,
	// which matches the timeline ordering used throughout the UI.
	query := `SELECT id, event, severity, source, ST_Y(location) as latitude, ST_X(location) as longitude, status, message, metadata, created_at, updated_at FROM alerts ORDER BY created_at DESC LIMIT $1`
	rows, err := r.db.Query(ctx, query, limit)
	if err != nil {
		log.Error().Err(err).Int("limit", limit).Msg("Failed to query recent alerts")
		return nil, err
	}
	defer rows.Close()

	var alerts []model.Alert
	for rows.Next() {
		var alert model.Alert
		alert.Location = &model.Location{}
		err := rows.Scan(&alert.ID, &alert.Event, &alert.Severity, &alert.Source, &alert.Location.Latitude, &alert.Location.Longitude, &alert.Status, &alert.Message, &alert.Metadata, &alert.CreatedAt, &alert.UpdatedAt)
		if err != nil {
			log.Error().Err(err).Msg("Failed to scan alert row")
			return nil, err
		}
		alerts = append(alerts, alert)
	}
	return alerts, nil
}
