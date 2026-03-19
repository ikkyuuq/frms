// Package handler provides HTTP handlers for the FRMS API.
// All handlers use a standardized JSON response format via the helpers in this file.
package handler

import (
	"net/http"
	"strconv"
	"time"

	"github.com/fms/fms-server/internal/repository"
	"github.com/fms/fms-server/internal/service"
	"github.com/fms/fms-server/internal/util"
	"github.com/go-chi/chi/v5"
)

const (
	defaultReadingLimit = 50
	maxReadingLimit     = 1000
	maxSliceSamples     = 1000
)

// DeviceHandler handles device listing, lookup, and sensor reading queries.
type DeviceHandler struct {
	deviceService *service.DeviceService
}

// NewDeviceHandler creates a new DeviceHandler backed by the given DeviceService.
func NewDeviceHandler(deviceService *service.DeviceService) *DeviceHandler {
	return &DeviceHandler{
		deviceService: deviceService,
	}
}

// GetAllDevices returns all registered devices in the system.
func (h *DeviceHandler) GetAllDevices(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()

	log.Debug().Msg("Fetching all devices")

	devices, err := h.deviceService.GetAllDevices(r.Context())
	if err != nil {
		log.Error().Err(err).Msg("Failed to fetch devices")
		respondInternalError(w, "Failed to fetch devices")
		return
	}

	log.Info().Int("count", len(devices)).Msg("Devices retrieved successfully")
	respondSuccess(w, "Devices retrieved successfully", devices)
}

// GetDeviceByID returns a specific device identified by its UUID.
func (h *DeviceHandler) GetDeviceByID(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()
	deviceID := chi.URLParam(r, "id")

	if deviceID == "" {
		log.Warn().Msg("Device ID missing in request")
		respondBadRequest(w, "Device ID is required")
		return
	}

	log.Debug().Str("device_id", deviceID).Msg("Fetching device by ID")

	device, err := h.deviceService.GetDeviceByID(r.Context(), deviceID)
	if err != nil {
		log.Warn().Err(err).Str("device_id", deviceID).Msg("Device not found")
		respondNotFound(w, "Device not found")
		return
	}

	log.Info().Str("device_id", deviceID).Str("device_name", device.DeviceID).Msg("Device retrieved successfully")
	respondSuccess(w, "Device retrieved successfully", device)
}

// GetDeviceReadings returns sensor readings for a device with optional time range
// and time-slice aggregation. Supports query params: limit, start_time, end_time
// (RFC3339), slice_minutes, and samples.
func (h *DeviceHandler) GetDeviceReadings(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()
	deviceID := chi.URLParam(r, "device_id")

	if deviceID == "" {
		log.Warn().Msg("Device ID missing in readings request")
		respondBadRequest(w, "Device ID is required")
		return
	}

	// Parse limit parameter (default: 50, max: 1000)
	limitStr := r.URL.Query().Get("limit")
	limit := defaultReadingLimit
	if limitStr != "" {
		parsedLimit, err := strconv.Atoi(limitStr)
		if err != nil {
			respondBadRequest(w, "Invalid limit parameter")
			return
		}
		if parsedLimit <= 0 || parsedLimit > maxReadingLimit {
			respondBadRequest(w, "limit must be between 1 and 1000")
			return
		}
		limit = parsedLimit
	}

	parseTimeParam := func(name string) (*time.Time, error) {
		value := r.URL.Query().Get(name)
		if value == "" {
			return nil, nil
		}

		parsed, err := time.Parse(time.RFC3339, value)
		if err != nil {
			parsedNano, nanoErr := time.Parse(time.RFC3339Nano, value)
			if nanoErr != nil {
				return nil, err
			}
			parsed = parsedNano
		}

		return &parsed, nil
	}

	startTime, err := parseTimeParam("start_time")
	if err != nil {
		respondBadRequest(w, "start_time must be RFC3339 format")
		return
	}

	endTime, err := parseTimeParam("end_time")
	if err != nil {
		respondBadRequest(w, "end_time must be RFC3339 format")
		return
	}

	sliceMinutes := 0
	sliceMinutesStr := r.URL.Query().Get("slice_minutes")
	if sliceMinutesStr != "" {
		parsedSlice, err := strconv.Atoi(sliceMinutesStr)
		if err != nil {
			respondBadRequest(w, "slice_minutes must be a positive integer")
			return
		}
		if parsedSlice <= 0 {
			respondBadRequest(w, "slice_minutes must be greater than zero")
			return
		}
		sliceMinutes = parsedSlice
	}

	samples := maxSliceSamples
	samplesStr := r.URL.Query().Get("samples")
	if samplesStr != "" {
		parsedSamples, err := strconv.Atoi(samplesStr)
		if err != nil {
			respondBadRequest(w, "samples must be a positive integer")
			return
		}
		if parsedSamples <= 0 {
			respondBadRequest(w, "samples must be greater than zero")
			return
		}
		if parsedSamples > maxSliceSamples {
			samples = maxSliceSamples
		} else {
			samples = parsedSamples
		}
	}

	if startTime != nil && endTime != nil && endTime.Before(*startTime) {
		respondBadRequest(w, "end_time must be after start_time")
		return
	}

	if sliceMinutes > 0 {
		maxDuration := time.Duration(sliceMinutes*samples) * time.Minute

		if startTime != nil && endTime != nil {
			if endTime.Sub(*startTime) > maxDuration {
				clampedEnd := startTime.Add(maxDuration)
				endTime = &clampedEnd
			}
		} else if startTime != nil {
			computedEnd := startTime.Add(maxDuration)
			endTime = &computedEnd
		} else if endTime != nil {
			computedStart := endTime.Add(-maxDuration)
			startTime = &computedStart
		}
	}

	queryOptions := repository.ReadingQueryOptions{
		Limit:        limit,
		StartTime:    startTime,
		EndTime:      endTime,
		SliceMinutes: sliceMinutes,
		Samples:      samples,
	}

	log.Debug().
		Str("device_id", deviceID).
		Int("limit", limit).
		Int("slice_minutes", sliceMinutes).
		Int("samples", samples).
		Msg("Fetching device readings")

	readings, err := h.deviceService.GetDeviceReadings(r.Context(), deviceID, queryOptions)
	if err != nil {
		log.Error().Err(err).Str("device_id", deviceID).Msg("Failed to fetch device readings")
		respondInternalError(w, "Failed to fetch device readings")
		return
	}

	log.Info().Str("device_id", deviceID).Int("count", len(readings)).Msg("Device readings retrieved successfully")
	respondSuccess(w, "Readings retrieved successfully", readings)
}

// GetDeviceLatestReading returns the most recent sensor reading for a device.
func (h *DeviceHandler) GetDeviceLatestReading(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()
	deviceID := chi.URLParam(r, "device_id")

	if deviceID == "" {
		log.Warn().Msg("Device ID missing in latest reading request")
		respondBadRequest(w, "Device ID is required")
		return
	}

	log.Debug().Str("device_id", deviceID).Msg("Fetching latest device reading")

	reading, err := h.deviceService.GetDeviceLatestReading(r.Context(), deviceID)
	if err != nil {
		log.Warn().Err(err).Str("device_id", deviceID).Msg("No readings found for device")
		respondNotFound(w, "No readings found for device")
		return
	}

	log.Info().Str("device_id", deviceID).Time("timestamp", reading.Timestamp).Msg("Latest reading retrieved successfully")
	respondSuccess(w, "Latest reading retrieved successfully", reading)
}
