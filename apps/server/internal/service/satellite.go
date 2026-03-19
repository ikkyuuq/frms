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
	// satelliteCacheTTL caches satellite images for 30 days because device
	// locations change infrequently.
	satelliteCacheTTL = 30 * 24 * time.Hour
)

// SatelliteService fetches satellite imagery thumbnails from the Mapbox Static
// Images API and caches them in memory for 30 days. Coordinates are rounded to
// five decimal places (~1.1 m precision) so nearby requests share a cache entry.
type SatelliteService struct {
	accessToken string
	cache       *gocache.Cache
	httpClient  *http.Client
}

// NewSatelliteService creates a new SatelliteService configured with the given
// Mapbox access token.
func NewSatelliteService(cfg *config.MapboxConfig) *SatelliteService {
	return &SatelliteService{
		accessToken: cfg.AccessToken,
		cache:       gocache.New(satelliteCacheTTL, satelliteCacheTTL),
		httpClient: &http.Client{
			Timeout: 30 * time.Second,
		},
	}
}

// GetSatelliteThumbnail returns a satellite image (JPEG bytes) for the given
// coordinates, zoom level, and pixel dimensions. Results are cached for 30 days
// to minimise Mapbox API usage.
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
