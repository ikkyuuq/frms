package repository

import (
	"context"
	"encoding/json"
	"fmt"
	"time"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/util"
	"github.com/jackc/pgx/v5/pgxpool"
)

// DeviceRepository manages IoT device records and their sensor readings in PostgreSQL.
// Sensor locations are stored as PostGIS geography points (SRID 4326).
type DeviceRepository struct {
	db *pgxpool.Pool
}

// ReadingQueryOptions controls how device readings are fetched and optionally aggregated.
// When SliceMinutes > 0, readings are bucket-averaged over the specified interval.
// Samples limits the number of returned buckets (default 1000).
type ReadingQueryOptions struct {
	Limit        int
	StartTime    *time.Time
	EndTime      *time.Time
	SliceMinutes int
	Samples      int
}

// NewDeviceRepository returns a DeviceRepository backed by the given connection pool.
func NewDeviceRepository(db *pgxpool.Pool) *DeviceRepository {
	return &DeviceRepository{db: db}
}

// Create inserts a new device record with its geographic location (PostGIS SRID 4326),
// threshold configuration, and metadata. Populates the returned ID, CreatedAt, and UpdatedAt.
func (r *DeviceRepository) Create(ctx context.Context, device *model.Device) error {
	log := util.GetLogger()

	query := `
		INSERT INTO devices (device_id, location, status, threshold, metadata)
		VALUES ($1, ST_SetSRID(ST_MakePoint($2, $3), 4326), $4, $5, $6)
		RETURNING id, created_at, updated_at
	`

	thresholdJSON, err := json.Marshal(device.Threshold)
	if err != nil {
		log.Error().Err(err).Msg("Failed to marshal threshold")
		return fmt.Errorf("failed to marshal threshold: %w", err)
	}

	metadataJSON, err := json.Marshal(device.Metadata)
	if err != nil {
		log.Error().Err(err).Msg("Failed to marshal metadata")
		return fmt.Errorf("failed to marshal metadata: %w", err)
	}

	err = r.db.QueryRow(
		ctx,
		query,
		device.DeviceID,
		device.Location.Longitude,
		device.Location.Latitude,
		device.Status,
		thresholdJSON,
		metadataJSON,
	).Scan(&device.ID, &device.CreatedAt, &device.UpdatedAt)

	if err != nil {
		log.Error().Err(err).Str("device_id", device.DeviceID).Msg("Failed to create device")
		return fmt.Errorf("failed to create device: %w", err)
	}

	return nil
}

// FindAll returns every device ordered by creation date descending.
func (r *DeviceRepository) FindAll(ctx context.Context) ([]model.Device, error) {
	log := util.GetLogger()

	query := `
		SELECT
			id,
			device_id,
			ST_Y(location) as latitude,
			ST_X(location) as longitude,
			status,
			threshold,
			metadata,
			created_at,
			updated_at,
			last_seen_at
		FROM devices
		ORDER BY created_at DESC
	`

	rows, err := r.db.Query(ctx, query)
	if err != nil {
		log.Error().Err(err).Msg("Failed to query devices")
		return nil, fmt.Errorf("failed to query devices: %w", err)
	}
	defer rows.Close()

	var devices []model.Device
	for rows.Next() {
		var device model.Device
		var thresholdJSON []byte
		var metadataJSON []byte

		err := rows.Scan(
			&device.ID,
			&device.DeviceID,
			&device.Location.Latitude,
			&device.Location.Longitude,
			&device.Status,
			&thresholdJSON,
			&metadataJSON,
			&device.CreatedAt,
			&device.UpdatedAt,
			&device.LastSeenAt,
		)
		if err != nil {
			log.Error().Err(err).Msg("Failed to scan device")
			return nil, fmt.Errorf("failed to scan device: %w", err)
		}

		if len(thresholdJSON) > 0 {
			if err := json.Unmarshal(thresholdJSON, &device.Threshold); err != nil {
				log.Error().Err(err).Msg("Failed to unmarshal threshold")
				return nil, fmt.Errorf("failed to unmarshal threshold: %w", err)
			}
		}

		if len(metadataJSON) > 0 {
			if err := json.Unmarshal(metadataJSON, &device.Metadata); err != nil {
				log.Error().Err(err).Msg("Failed to unmarshal metadata")
				return nil, fmt.Errorf("failed to unmarshal metadata: %w", err)
			}
		}

		devices = append(devices, device)
	}

	return devices, nil
}

// FindByID returns the device matching the given internal database ID.
func (r *DeviceRepository) FindByID(ctx context.Context, id string) (*model.Device, error) {
	log := util.GetLogger()

	query := `
		SELECT
			id,
			device_id,
			ST_Y(location) as latitude,
			ST_X(location) as longitude,
			status,
			threshold,
			metadata,
			created_at,
			updated_at,
			last_seen_at
		FROM devices
		WHERE id = $1
	`

	var device model.Device
	var thresholdJSON []byte
	var metadataJSON []byte

	err := r.db.QueryRow(ctx, query, id).Scan(
		&device.ID,
		&device.DeviceID,
		&device.Location.Latitude,
		&device.Location.Longitude,
		&device.Status,
		&thresholdJSON,
		&metadataJSON,
		&device.CreatedAt,
		&device.UpdatedAt,
		&device.LastSeenAt,
	)

	if err != nil {
		log.Warn().Err(err).Str("id", id).Msg("Failed to find device")
		return nil, fmt.Errorf("failed to find device: %w", err)
	}

	if len(thresholdJSON) > 0 {
		if err := json.Unmarshal(thresholdJSON, &device.Threshold); err != nil {
			log.Error().Err(err).Str("id", id).Msg("Failed to unmarshal threshold")
			return nil, fmt.Errorf("failed to unmarshal threshold: %w", err)
		}
	}

	if len(metadataJSON) > 0 {
		if err := json.Unmarshal(metadataJSON, &device.Metadata); err != nil {
			log.Error().Err(err).Str("id", id).Msg("Failed to unmarshal metadata")
			return nil, fmt.Errorf("failed to unmarshal metadata: %w", err)
		}
	}

	return &device, nil
}

// FindByDeviceID returns the device matching the given external device identifier
// (e.g., "LORA-NODE-001"). Returns nil error on not found.
func (r *DeviceRepository) FindByDeviceID(ctx context.Context, deviceID string) (*model.Device, error) {
	log := util.GetLogger()

	query := `
		SELECT
			id,
			device_id,
			ST_Y(location) as latitude,
			ST_X(location) as longitude,
			status,
			threshold,
			metadata,
			created_at,
			updated_at,
			last_seen_at
		FROM devices
		WHERE device_id = $1
	`

	var device model.Device
	var thresholdJSON []byte
	var metadataJSON []byte

	err := r.db.QueryRow(ctx, query, deviceID).Scan(
		&device.ID,
		&device.DeviceID,
		&device.Location.Latitude,
		&device.Location.Longitude,
		&device.Status,
		&thresholdJSON,
		&metadataJSON,
		&device.CreatedAt,
		&device.UpdatedAt,
		&device.LastSeenAt,
	)

	if err != nil {
		log.Debug().Err(err).Str("device_id", deviceID).Msg("Device not found by DeviceID")
		return nil, fmt.Errorf("failed to find device: %w", err)
	}

	if len(thresholdJSON) > 0 {
		if err := json.Unmarshal(thresholdJSON, &device.Threshold); err != nil {
			log.Error().Err(err).Str("device_id", deviceID).Msg("Failed to unmarshal threshold")
			return nil, fmt.Errorf("failed to unmarshal threshold: %w", err)
		}
	}

	if len(metadataJSON) > 0 {
		if err := json.Unmarshal(metadataJSON, &device.Metadata); err != nil {
			log.Error().Err(err).Str("device_id", deviceID).Msg("Failed to unmarshal metadata")
			return nil, fmt.Errorf("failed to unmarshal metadata: %w", err)
		}
	}

	return &device, nil
}

// UpdateDevice updates the device's status, location, metadata, and threshold configuration.
func (r *DeviceRepository) UpdateDevice(ctx context.Context, id string, payload *model.ConfigurePayload) error {
	log := util.GetLogger()

	query := `
		UPDATE devices
		SET
			status = $1,
			location = ST_SetSRID(ST_MakePoint($2, $3), 4326),
			metadata = $4,
			threshold = $5,
			updated_at = NOW()
		WHERE id = $6
	`

	thresholdJSON, err := json.Marshal(payload.Threshold)
	if err != nil {
		log.Error().Err(err).Msg("Failed to marshal threshold")
		return fmt.Errorf("failed to marshal threshold: %w", err)
	}

	metadataJSON, err := json.Marshal(payload.Metadata)
	if err != nil {
		log.Error().Err(err).Msg("Failed to marshal metadata")
		return fmt.Errorf("failed to marshal metadata: %w", err)
	}

	_, err = r.db.Exec(ctx, query, payload.Status, payload.Location.Longitude, payload.Location.Latitude, metadataJSON, thresholdJSON, id)
	if err != nil {
		log.Error().Err(err).Str("id", id).Msg("Failed to update device status")
		return fmt.Errorf("failed to update device status: %w", err)
	}

	return nil
}

// NewReading inserts a new sensor reading for the device identified by reading.DeviceID.
// The device_id foreign key is resolved via a subquery on the devices table.
func (r *DeviceRepository) NewReading(ctx context.Context, reading *model.DeviceReading) error {
	log := util.GetLogger()

	query := `
		INSERT INTO device_readings (
			device_id,
			timestamp,
			temperature_bme,
			humidity_bme,
			temperature_dht,
			humidity_dht,
			air_quality,
			pressure,
			water_surface_distance,
			rain_detected,
			raw_data
		)
		VALUES (
			(SELECT id FROM devices WHERE device_id = $1),
			$2, $3, $4, $5, $6, $7, $8, $9, $10, $11
		)
		RETURNING id, created_at
	`

	rawDataJSON, err := json.Marshal(reading.RawData)
	if err != nil {
		log.Error().Err(err).Msg("Failed to marshal raw_data")
		return fmt.Errorf("failed to marshal raw_data: %w", err)
	}

	var airQuality any
	if reading.AirQuality != nil {
		airQuality = string(*reading.AirQuality)
	}

	err = r.db.QueryRow(
		ctx,
		query,
		reading.DeviceID,
		reading.Timestamp,
		reading.TemperatureBME,
		reading.HumidityBME,
		reading.TemperatureDHT,
		reading.HumidityDHT,
		airQuality,
		reading.Pressure,
		reading.WaterSurfaceDistance,
		reading.RainDetected,
		rawDataJSON,
	).Scan(&reading.ID, &reading.CreatedAt)

	if err != nil {
		log.Error().Err(err).Str("device_id", reading.DeviceID).Msg("Failed to create device reading")
		return fmt.Errorf("failed to create device reading: %w", err)
	}

	return nil
}

// GetReadings returns sensor readings for the given device, ordered newest-first.
// When options.SliceMinutes > 0, readings are aggregated into time buckets using AVG
// for numeric fields and BOOL_OR for rain_detected. Otherwise, raw readings are returned.
func (r *DeviceRepository) GetReadings(ctx context.Context, deviceID string, options ReadingQueryOptions) ([]model.DeviceReading, error) {
	log := util.GetLogger()
	limit := options.Limit
	if limit <= 0 {
		limit = 50
	}

	if options.SliceMinutes > 0 {
		samples := options.Samples
		if samples <= 0 {
			samples = 1000
		}

		query := `
			WITH sliced AS (
				SELECT
					to_timestamp(floor(extract(epoch FROM dr.timestamp) / ($2::double precision * 60)) * ($2::double precision * 60)) AS bucket_time,
					AVG(dr.temperature_bme) AS temperature_bme,
					AVG(dr.humidity_bme) AS humidity_bme,
					AVG(dr.temperature_dht) AS temperature_dht,
					AVG(dr.humidity_dht) AS humidity_dht,
					AVG(dr.pressure) AS pressure,
					AVG(dr.water_surface_distance) AS water_surface_distance,
					BOOL_OR(dr.rain_detected) AS rain_detected,
					COUNT(*)::bigint AS sample_count
				FROM device_readings dr
				JOIN devices d ON dr.device_id = d.id
				WHERE d.device_id = $1
					AND ($3::timestamptz IS NULL OR dr.timestamp >= $3)
					AND ($4::timestamptz IS NULL OR dr.timestamp <= $4)
				GROUP BY bucket_time
				ORDER BY bucket_time ASC
				LIMIT $5
			)
			SELECT
				ROW_NUMBER() OVER (ORDER BY s.bucket_time DESC) AS id,
				$1 AS device_id,
				s.bucket_time,
				COALESCE(s.temperature_bme, 0),
				COALESCE(s.humidity_bme, 0),
				COALESCE(s.temperature_dht, 0),
				COALESCE(s.humidity_dht, 0),
				NULL::text AS air_quality,
				COALESCE(s.pressure, 0),
				COALESCE(s.water_surface_distance, 0),
				COALESCE(s.rain_detected, FALSE),
				'{}'::jsonb AS raw_data,
				NOW() AS created_at,
				s.sample_count
			FROM sliced s
			ORDER BY s.bucket_time DESC
		`

		rows, err := r.db.Query(ctx, query, deviceID, options.SliceMinutes, options.StartTime, options.EndTime, samples)
		if err != nil {
			log.Error().Err(err).Str("device_id", deviceID).Msg("Failed to query sliced device readings")
			return nil, fmt.Errorf("failed to query sliced device readings: %w", err)
		}
		defer rows.Close()

		var readings []model.DeviceReading
		for rows.Next() {
			var reading model.DeviceReading
			var rawDataJSON []byte
			var airQuality *string

			err := rows.Scan(
				&reading.ID,
				&reading.DeviceID,
				&reading.Timestamp,
				&reading.TemperatureBME,
				&reading.HumidityBME,
				&reading.TemperatureDHT,
				&reading.HumidityDHT,
				&airQuality,
				&reading.Pressure,
				&reading.WaterSurfaceDistance,
				&reading.RainDetected,
				&rawDataJSON,
				&reading.CreatedAt,
				&reading.SampleCount,
			)
			if err != nil {
				log.Error().Err(err).Msg("Failed to scan sliced reading")
				return nil, fmt.Errorf("failed to scan sliced reading: %w", err)
			}

			if len(rawDataJSON) > 0 {
				if err := json.Unmarshal(rawDataJSON, &reading.RawData); err != nil {
					log.Error().Err(err).Msg("Failed to unmarshal raw_data")
					return nil, fmt.Errorf("failed to unmarshal raw_data: %w", err)
				}
			}

			if airQuality != nil {
				aq := model.AirQuality(*airQuality)
				reading.AirQuality = &aq
			}

			readings = append(readings, reading)
		}

		return readings, nil
	}

	query := `
		SELECT
			dr.id,
			d.device_id,
			dr.timestamp,
			dr.temperature_bme,
			dr.humidity_bme,
			dr.temperature_dht,
			dr.humidity_dht,
			dr.air_quality,
			dr.pressure,
			dr.water_surface_distance,
			dr.rain_detected,
			dr.raw_data,
			dr.created_at,
			1::bigint AS sample_count
		FROM device_readings dr
		JOIN devices d ON dr.device_id = d.id
		WHERE d.device_id = $1
			AND ($2::timestamptz IS NULL OR dr.timestamp >= $2)
			AND ($3::timestamptz IS NULL OR dr.timestamp <= $3)
		ORDER BY dr.timestamp DESC
		LIMIT $4
	`

	rows, err := r.db.Query(ctx, query, deviceID, options.StartTime, options.EndTime, limit)
	if err != nil {
		log.Error().Err(err).Str("device_id", deviceID).Msg("Failed to query device readings")
		return nil, fmt.Errorf("failed to query device readings: %w", err)
	}
	defer rows.Close()

	var readings []model.DeviceReading
	for rows.Next() {
		var reading model.DeviceReading
		var rawDataJSON []byte
		var airQuality *string

		err := rows.Scan(
			&reading.ID,
			&reading.DeviceID,
			&reading.Timestamp,
			&reading.TemperatureBME,
			&reading.HumidityBME,
			&reading.TemperatureDHT,
			&reading.HumidityDHT,
			&airQuality,
			&reading.Pressure,
			&reading.WaterSurfaceDistance,
			&reading.RainDetected,
			&rawDataJSON,
			&reading.CreatedAt,
			&reading.SampleCount,
		)
		if err != nil {
			log.Error().Err(err).Msg("Failed to scan reading")
			return nil, fmt.Errorf("failed to scan reading: %w", err)
		}

		if len(rawDataJSON) > 0 {
			if err := json.Unmarshal(rawDataJSON, &reading.RawData); err != nil {
				log.Error().Err(err).Msg("Failed to unmarshal raw_data")
				return nil, fmt.Errorf("failed to unmarshal raw_data: %w", err)
			}
		}

		if airQuality != nil {
			aq := model.AirQuality(*airQuality)
			reading.AirQuality = &aq
		}

		readings = append(readings, reading)
	}

	return readings, nil
}

// GetLatestReading returns the most recent reading for a device, or an error if none exist.
func (r *DeviceRepository) GetLatestReading(ctx context.Context, deviceID string) (*model.DeviceReading, error) {
	log := util.GetLogger()

	readings, err := r.GetReadings(ctx, deviceID, ReadingQueryOptions{Limit: 1})
	if err != nil {
		return nil, err
	}

	if len(readings) == 0 {
		log.Debug().Str("device_id", deviceID).Msg("No readings found for device")
		return nil, fmt.Errorf("no readings found for device %s", deviceID)
	}

	return &readings[0], nil
}

// GetRecentSurfaceDistances returns recent water surface distance readings for trend analysis.
// Results are ordered newest-first, limited to the given count.
func (r *DeviceRepository) GetRecentSurfaceDistances(ctx context.Context, deviceID string, limit int) ([]float64, error) {
	log := util.GetLogger()

	query := `
		SELECT dr.water_surface_distance
		FROM device_readings dr
		JOIN devices d ON dr.device_id = d.id
		WHERE d.device_id = $1
		ORDER BY dr.timestamp DESC
		LIMIT $2
	`

	rows, err := r.db.Query(ctx, query, deviceID, limit)
	if err != nil {
		log.Error().Err(err).Str("device_id", deviceID).Msg("Failed to query water surface distances")
		return nil, fmt.Errorf("failed to query water surface distances: %w", err)
	}
	defer rows.Close()

	var levels []float64
	for rows.Next() {
		var level float64
		if err := rows.Scan(&level); err != nil {
			log.Error().Err(err).Msg("Failed to scan water surface distance")
			return nil, fmt.Errorf("failed to scan water surface distance: %w", err)
		}
		levels = append(levels, level)
	}

	return levels, nil
}

// GetRecentWaterLevels is a compatibility alias for GetRecentSurfaceDistances.
func (r *DeviceRepository) GetRecentWaterLevels(ctx context.Context, deviceID string, limit int) ([]float64, error) {
	return r.GetRecentSurfaceDistances(ctx, deviceID, limit)
}
