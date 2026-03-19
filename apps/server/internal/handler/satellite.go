// Package handler provides HTTP handlers for the FRMS API.
// All handlers use a standardized JSON response format via the helpers in this file.
package handler

import (
	"net/http"
	"strconv"

	"github.com/fms/fms-server/internal/service"
	"github.com/fms/fms-server/internal/util"
	"github.com/go-chi/chi/v5"
)

// SatelliteHandler handles satellite imagery requests for map overlays.
type SatelliteHandler struct {
	satelliteService *service.SatelliteService
}

// NewSatelliteHandler creates a new SatelliteHandler backed by the given SatelliteService.
func NewSatelliteHandler(satelliteService *service.SatelliteService) *SatelliteHandler {
	return &SatelliteHandler{
		satelliteService: satelliteService,
	}
}

// GetSatelliteThumbnail returns a satellite image thumbnail as PNG for the given
// coordinates. Optional query params: zoom (0-22, default 18), size (50-1280, default 350).
// Response is cached client-side for 30 days.
func (h *SatelliteHandler) GetSatelliteThumbnail(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()

	// Parse path parameters
	latStr := chi.URLParam(r, "lat")
	lngStr := chi.URLParam(r, "lng")

	if latStr == "" || lngStr == "" {
		log.Error().Msg("Missing latitude or longitude")
		http.Error(w, "Missing lat or lng parameters", http.StatusBadRequest)
		return
	}

	lat, err := strconv.ParseFloat(latStr, 64)
	if err != nil {
		log.Error().Err(err).Str("lat", latStr).Msg("Invalid latitude")
		http.Error(w, "Invalid latitude", http.StatusBadRequest)
		return
	}

	lng, err := strconv.ParseFloat(lngStr, 64)
	if err != nil {
		log.Error().Err(err).Str("lng", lngStr).Msg("Invalid longitude")
		http.Error(w, "Invalid longitude", http.StatusBadRequest)
		return
	}

	// Parse optional query parameters
	zoom := 18 // Default zoom level
	if zoomStr := r.URL.Query().Get("zoom"); zoomStr != "" {
		if z, err := strconv.Atoi(zoomStr); err == nil && z >= 0 && z <= 22 {
			zoom = z
		}
	}

	size := 350 // Default size (350x350)
	if sizeStr := r.URL.Query().Get("size"); sizeStr != "" {
		if s, err := strconv.Atoi(sizeStr); err == nil && s >= 50 && s <= 1280 {
			size = s
		}
	}

	// Fetch satellite image (with caching)
	imageBytes, err := h.satelliteService.GetSatelliteThumbnail(lat, lng, zoom, size, size)
	if err != nil {
		log.Error().Err(err).Msg("Failed to get satellite thumbnail")
		http.Error(w, "Failed to fetch satellite image", http.StatusInternalServerError)
		return
	}

	// Return the image with aggressive caching headers
	w.Header().Set("Content-Type", "image/png")
	w.Header().Set("Cache-Control", "public, max-age=2592000") // 30 days
	w.Header().Set("X-Cache-TTL", "30d")
	w.WriteHeader(http.StatusOK)
	w.Write(imageBytes)
}
