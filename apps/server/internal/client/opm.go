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

type OpenWeatherMapClient struct {
	apiKey string
	Cache  time.Duration
	client http.Client
}

func NewOpenWeatherMapClient(cfg *config.WeatherConfig) *OpenWeatherMapClient {
	return &OpenWeatherMapClient{
		apiKey: cfg.APIKey,
		Cache:  cfg.CacheTTL,
		// Keep client timeout bounded so upstream stalls don't pin handler goroutines.
		client: http.Client{Timeout: time.Second * 30},
	}
}

// GetWeather fetches all weather data (current, hourly, daily) in a single API call
func (c *OpenWeatherMapClient) GetWeather(lat, lon float64) (*model.WeatherResponse, error) {
	log := util.GetLogger()
	endpoint := "https://api.openweathermap.org/data/3.0/onecall"
	params := url.Values{}
	params.Add("lat", fmt.Sprintf("%f", lat))
	params.Add("lon", fmt.Sprintf("%f", lon))
	params.Add("units", "metric")
	params.Add("appid", c.apiKey)
	// Keep hourly+daily in one payload; only drop sections unused by current UI.
	params.Add("exclude", "minutely,alerts")

	reqURL := fmt.Sprintf("%s?%s", endpoint, params.Encode())
	log.Debug().Str("url", reqURL).Msg("Calling OpenWeatherMap OneCall API")

	resp, err := c.client.Get(reqURL)
	if err != nil {
		log.Error().Err(err).Msg("Failed to call OpenWeatherMap OneCall API")
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		// Surface status only; provider error body may include quota details but can
		// also contain transient HTML responses from intermediaries.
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

// GetRainPrecipitationLayer fetches precipitation tile from OpenWeatherMap and returns raw PNG bytes
func (c *OpenWeatherMapClient) GetRainPrecipitationLayer(z, x, y int) ([]byte, error) {
	log := util.GetLogger()
	// PR0 is OpenWeather's precipitation raster layer identifier.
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
