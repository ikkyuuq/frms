// Package client provides wrappers around external service SDKs.
//
// This file contains the OpenWeatherMap API client for fetching weather data
// and precipitation map tiles from the OneCall 3.0 and tile map endpoints.
package client

import (
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"time"

	"github.com/fms/fms-server/internal/config"
	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/util"
)

// OpenWeatherMapClient holds the API key, cache TTL, and HTTP client for
// communicating with the OpenWeatherMap API.
type OpenWeatherMapClient struct {
	apiKey string
	Cache  time.Duration
	client http.Client
}

// NewOpenWeatherMapClient creates a new OpenWeatherMap client from the weather
// configuration. The HTTP client has a 30-second timeout.
func NewOpenWeatherMapClient(cfg *config.WeatherConfig) *OpenWeatherMapClient {
	return &OpenWeatherMapClient{
		apiKey: cfg.APIKey,
		Cache:  cfg.CacheTTL,
		client: http.Client{Timeout: time.Second * 30},
	}
}

// GetWeather fetches current, hourly, and daily weather forecasts in a single
// call to the OpenWeatherMap OneCall 3.0 API. Minutely and alerts data are
// excluded to reduce payload size.
func (c *OpenWeatherMapClient) GetWeather(lat, lon float64) (*model.WeatherResponse, error) {
	log := util.GetLogger()
	endpoint := "https://api.openweathermap.org/data/3.0/onecall"
	params := url.Values{}
	params.Add("lat", fmt.Sprintf("%f", lat))
	params.Add("lon", fmt.Sprintf("%f", lon))
	params.Add("units", "metric")
	params.Add("appid", c.apiKey)
	params.Add("exclude", "minutely,alerts") // Only exclude minutely and alerts

	reqURL := fmt.Sprintf("%s?%s", endpoint, params.Encode())
	log.Debug().Str("url", reqURL).Msg("Calling OpenWeatherMap OneCall API")

	resp, err := c.client.Get(reqURL)
	if err != nil {
		log.Error().Err(err).Msg("Failed to call OpenWeatherMap OneCall API")
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		log.Error().Int("status_code", resp.StatusCode).Msg("OpenWeatherMap API returned unexpected status")
		return nil, fmt.Errorf("unexpected status code: %d", resp.StatusCode)
	}
	var weatherResponse model.WeatherResponse
	if err := json.NewDecoder(resp.Body).Decode(&weatherResponse); err != nil {
		log.Error().Err(err).Msg("Failed to decode OpenWeatherMap response")
		return nil, err
	}
	return &weatherResponse, nil
}

// GetRainPrecipitationLayer fetches a single precipitation map tile (PNG) from
// the OpenWeatherMap tile API at the given slippy map coordinates (zoom/x/y).
// Returns raw PNG bytes that can be streamed directly to the client.
func (c *OpenWeatherMapClient) GetRainPrecipitationLayer(z, x, y int) ([]byte, error) {
	log := util.GetLogger()
	endpoint := fmt.Sprintf("https://maps.openweathermap.org/maps/2.0/weather/PR0/%d/%d/%d", z, x, y)
	params := url.Values{}
	params.Add("appid", c.apiKey)

	reqURL := fmt.Sprintf("%s?%s", endpoint, params.Encode())
	log.Debug().Str("url", reqURL).Msg("Calling OpenWeatherMap Tile API")

	resp, err := c.client.Get(reqURL)
	if err != nil {
		log.Error().Err(err).Msg("Failed to fetch precipitation layer")
		return nil, fmt.Errorf("failed to fetch precipitation layer: %w", err)
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		log.Error().Int("status_code", resp.StatusCode).Msg("OpenWeatherMap Tile API returned unexpected status")
		return nil, fmt.Errorf("unexpected status code from OpenWeatherMap: %d", resp.StatusCode)
	}

	data, err := io.ReadAll(resp.Body)
	if err != nil {
		log.Error().Err(err).Msg("Failed to read response body")
		return nil, fmt.Errorf("failed to read response body: %w", err)
	}

	return data, nil
}
