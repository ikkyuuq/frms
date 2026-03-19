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

// WeatherHandler handles weather data lookups and precipitation tile requests.
type WeatherHandler struct {
	weatherService *service.WeatherService
}

// NewWeatherHandler creates a new WeatherHandler backed by the given WeatherService.
func NewWeatherHandler(weatherService *service.WeatherService) *WeatherHandler {
	return &WeatherHandler{weatherService: weatherService}
}

// parseLatLon extracts latitude and longitude from URL path parameters.
// Returns (0, 0, false) if either parameter is missing or invalid.
func parseLatLon(r *http.Request) (float64, float64, bool) {
	lat := chi.URLParam(r, "lat")
	lon := chi.URLParam(r, "lon")
	if lat == "" || lon == "" {
		return 0, 0, false
	}
	latF, err := strconv.ParseFloat(lat, 64)
	if err != nil {
		return 0, 0, false
	}
	lonF, err := strconv.ParseFloat(lon, 64)
	if err != nil {
		return 0, 0, false
	}
	return latF, lonF, true
}

// GetWeather returns full weather data for the given coordinates.
func (h *WeatherHandler) GetWeather(w http.ResponseWriter, r *http.Request) {
	latF, lonF, ok := parseLatLon(r)
	if !ok {
		respondBadRequest(w, "Invalid or missing latitude/longitude")
		return
	}

	result, err := h.weatherService.GetWeather(latF, lonF)
	if err != nil {
		respondInternalError(w, "Failed to get weather data")
		return
	}

	respondSuccess(w, "Weather data retrieved successfully", result)
}

// GetCurrentWeather returns current conditions for the given coordinates.
func (h *WeatherHandler) GetCurrentWeather(w http.ResponseWriter, r *http.Request) {
	latF, lonF, ok := parseLatLon(r)
	if !ok {
		respondBadRequest(w, "Invalid or missing latitude/longitude")
		return
	}

	result, err := h.weatherService.GetCurrent(latF, lonF)
	if err != nil {
		respondInternalError(w, "Failed to get current weather")
		return
	}

	respondSuccess(w, "Current weather retrieved successfully", result)
}

// GetHourlyWeather returns hourly forecast for the given coordinates.
func (h *WeatherHandler) GetHourlyWeather(w http.ResponseWriter, r *http.Request) {
	latF, lonF, ok := parseLatLon(r)
	if !ok {
		respondBadRequest(w, "Invalid or missing latitude/longitude")
		return
	}

	result, err := h.weatherService.GetHourly(latF, lonF)
	if err != nil {
		respondInternalError(w, "Failed to get hourly weather")
		return
	}

	respondSuccess(w, "Hourly weather retrieved successfully", result)
}

// GetDailyWeather returns daily forecast for the given coordinates.
func (h *WeatherHandler) GetDailyWeather(w http.ResponseWriter, r *http.Request) {
	latF, lonF, ok := parseLatLon(r)
	if !ok {
		respondBadRequest(w, "Invalid or missing latitude/longitude")
		return
	}

	result, err := h.weatherService.GetDaily(latF, lonF)
	if err != nil {
		respondInternalError(w, "Failed to get daily weather")
		return
	}

	respondSuccess(w, "Daily weather retrieved successfully", result)
}

// GetPrecipitationTile returns a rain precipitation map tile as a PNG image.
// Accepts z/x/y tile coordinates in the URL path.
func (h *WeatherHandler) GetPrecipitationTile(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()

	z, err := strconv.Atoi(chi.URLParam(r, "z"))
	if err != nil {
		respondBadRequest(w, "Invalid zoom level")
		return
	}
	x, err := strconv.Atoi(chi.URLParam(r, "x"))
	if err != nil {
		respondBadRequest(w, "Invalid x coordinate")
		return
	}
	y, err := strconv.Atoi(chi.URLParam(r, "y"))
	if err != nil {
		respondBadRequest(w, "Invalid y coordinate")
		return
	}

	tileData, err := h.weatherService.GetRainPrecipitationLayer(z, x, y)
	if err != nil {
		log.Error().Err(err).Msg("Failed to get precipitation tile")
		respondInternalError(w, "Failed to fetch precipitation tile")
		return
	}

	w.Header().Set("Content-Type", "image/png")
	w.Header().Set("Cache-Control", "public, max-age=300")
	w.WriteHeader(http.StatusOK)
	w.Write(tileData)
}
