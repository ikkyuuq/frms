package handler

import (
	"net/http"
	"strconv"

	"github.com/fms/fms-server/internal/service"
	"github.com/fms/fms-server/internal/util"
	"github.com/go-chi/chi/v5"
)

type WeatherHandler struct {
	weatherService *service.WeatherService
}

func NewWeatherHandler(weatherService *service.WeatherService) *WeatherHandler {
	return &WeatherHandler{weatherService: weatherService}
}

// parseLatLon extracts and validates lat/lon from URL params.
func parseLatLon(r *http.Request) (float64, float64, bool) {
	lat := chi.URLParam(r, "lat")
	lon := chi.URLParam(r, "lon")
	// Keep parser strict (no defaults) so cache keys and downstream provider calls
	// never run on implicit coordinates.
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
	// Range validation is delegated to upstream weather providers; we only enforce numeric input here.
	return latF, lonF, true
}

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
	// Short cache keeps map panning responsive without serving stale radar frames for too long.
	w.Header().Set("Cache-Control", "public, max-age=300")
	w.WriteHeader(http.StatusOK)
	// Best-effort tile write; client disconnects are non-actionable at this layer.
	w.Write(tileData)
}
