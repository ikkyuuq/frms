package handler

import (
	"net/http"
	"strconv"

	"github.com/fms/fms-server/internal/service"
	"github.com/fms/fms-server/internal/util"
	"github.com/go-chi/chi/v5"
)

type DeviceHandler struct {
	deviceService *service.DeviceService
}

func NewDeviceHandler(deviceService *service.DeviceService) *DeviceHandler {
	return &DeviceHandler{
		deviceService: deviceService,
	}
}

// GetAllDevices returns all registered devices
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

// GetDeviceByID returns a specific device by UUID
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

// GetDeviceReadings returns recent readings for a device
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
	limit := 50
	if limitStr != "" {
		if parsedLimit, err := strconv.Atoi(limitStr); err == nil {
			if parsedLimit > 0 && parsedLimit <= 1000 {
				limit = parsedLimit
			}
		}
	}

	log.Debug().Str("device_id", deviceID).Int("limit", limit).Msg("Fetching device readings")

	readings, err := h.deviceService.GetDeviceReadings(r.Context(), deviceID, limit)
	if err != nil {
		log.Error().Err(err).Str("device_id", deviceID).Msg("Failed to fetch device readings")
		respondInternalError(w, "Failed to fetch device readings")
		return
	}

	log.Info().Str("device_id", deviceID).Int("count", len(readings)).Msg("Device readings retrieved successfully")
	respondSuccess(w, "Readings retrieved successfully", readings)
}

// GetDeviceLatestReading returns the most recent reading for a device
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
