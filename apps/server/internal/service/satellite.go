package service

import (
	"fmt"
	"io"
	"net/http"
	"time"

	"github.com/fms/fms-server/internal/config"
	"github.com/fms/fms-server/internal/util"
	gocache "github.com/patrickmn/go-cache"
)

const (
	// Cache satellite images for 30 days (device locations rarely change)
	satelliteCacheTTL = 30 * 24 * time.Hour
)

type SatelliteService struct {
	accessToken string
	cache       *gocache.Cache
	httpClient  *http.Client
}

func NewSatelliteService(cfg *config.MapboxConfig) *SatelliteService {
	return &SatelliteService{
		accessToken: cfg.AccessToken,
		// Long cleanup interval matches TTL because entries are intentionally
		// long-lived and low-churn.
		cache: gocache.New(satelliteCacheTTL, satelliteCacheTTL),
		httpClient: &http.Client{
			Timeout: 30 * time.Second,
		},
	}
}

// GetSatelliteThumbnail fetches a satellite image for a given lat/lng
// Images are cached for 30 days to minimize Mapbox API calls
func (s *SatelliteService) GetSatelliteThumbnail(lat, lng float64, zoom int, width, height int) ([]byte, error) {
	log := util.GetLogger()

	// Round coordinates to 5 decimal places for cache key (about 1.1m precision)
	// This allows nearby requests to hit the same cache entry
	cacheKey := fmt.Sprintf("sat:%.5f_%.5f_%d_%dx%d", lat, lng, zoom, width, height)

	// Check cache first
	if cached, found := s.cache.Get(cacheKey); found {
		log.Trace().
			Str("cache_key", cacheKey).
			Msg("Satellite image cache hit (30 day TTL)")
		// Type assertion is safe because this key is only ever written with []byte.
		return cached.([]byte), nil
	}

	// Cache miss - fetch from Mapbox Static Images API
	url := fmt.Sprintf(
		"https://api.mapbox.com/styles/v1/mapbox/satellite-v9/static/%.6f,%.6f,%d,0/%dx%d?access_token=%s",
		lng, lat, zoom, width, height, s.accessToken,
	)

	log.Debug().
		Float64("lat", lat).
		Float64("lng", lng).
		Int("zoom", zoom).
		Int("width", width).
		Int("height", height).
		Msg("Fetching satellite image from Mapbox")

	resp, err := s.httpClient.Get(url)
	if err != nil {
		log.Error().Err(err).Msg("Failed to fetch satellite image from Mapbox")
		return nil, fmt.Errorf("failed to fetch satellite image: %w", err)
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		log.Error().
			Int("status_code", resp.StatusCode).
			Msg("Mapbox API returned non-200 status")
		return nil, fmt.Errorf("mapbox API returned status %d", resp.StatusCode)
	}

	imageBytes, err := io.ReadAll(resp.Body)
	if err != nil {
		log.Error().Err(err).Msg("Failed to read satellite image response")
		return nil, fmt.Errorf("failed to read response: %w", err)
	}

	// Cache the image for 30 days
	s.cache.Set(cacheKey, imageBytes, satelliteCacheTTL)

	log.Info().
		Float64("lat", lat).
		Float64("lng", lng).
		Int("bytes", len(imageBytes)).
		Msg("Satellite image fetched and cached for 30 days")

	return imageBytes, nil
}
