package service

import (
	"fmt"
	"time"

	c "github.com/fms/fms-server/internal/client"
	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/util"
	gocache "github.com/patrickmn/go-cache"
)

// WeatherService fetches weather data from the OpenWeatherMap One Call API and
// serves it through an in-memory cache with per-component TTLs:
//
//   - current:   5 minutes
//   - hourly:    1 hour
//   - daily:     12 hours
//   - tile:      5 minutes
//
// A single API call populates all three caches simultaneously, so individual
// endpoint requests only trigger a network round-trip when their specific cache
// segment misses.
type WeatherService struct {
	client *c.OpenWeatherMapClient
	cache  *gocache.Cache
}

const (
	currentCacheTTL = 5 * time.Minute
	hourlyCacheTTL  = 1 * time.Hour
	dailyCacheTTL   = 12 * time.Hour
	tileCacheTTL    = 5 * time.Minute
)

func NewWeatherService(client *c.OpenWeatherMapClient) *WeatherService {
	return &WeatherService{
		client: client,
		cache:  gocache.New(currentCacheTTL, currentCacheTTL*2),
	}
}

// fetchAndCacheWeather makes a single API call and caches current/hourly/daily separately with different TTLs
func (s *WeatherService) fetchAndCacheWeather(lat, lon float64) (*model.WeatherResponse, error) {
	log := util.GetLogger()

	log.Debug().
		Float64("lat", lat).
		Float64("lon", lon).
		Msg("Fetching weather data from OpenWeatherMap API (single call)")

	resp, err := s.client.GetWeather(lat, lon)
	if err != nil {
		log.Error().
			Err(err).
			Float64("lat", lat).
			Float64("lon", lon).
			Msg("Failed to fetch weather data")
		return nil, err
	}

	// Cache each part separately with different TTLs
	currentKey := fmt.Sprintf("opm:current:%.2f_%.2f", lat, lon)
	hourlyKey := fmt.Sprintf("opm:hourly:%.2f_%.2f", lat, lon)
	dailyKey := fmt.Sprintf("opm:daily:%.2f_%.2f", lat, lon)

	s.cache.Set(currentKey, resp.Current, currentCacheTTL)
	s.cache.Set(hourlyKey, resp.Hourly, hourlyCacheTTL)
	s.cache.Set(dailyKey, resp.Daily, dailyCacheTTL)

	log.Info().
		Float64("lat", resp.Lat).
		Float64("lon", resp.Lon).
		Float64("temperature", resp.Current.Temp).
		Float64("feels_like", resp.Current.FeelsLike).
		Int("pressure", resp.Current.Pressure).
		Int("humidity", resp.Current.Humidity).
		Float64("uv_index", resp.Current.Uvi).
		Interface("weather", resp.Current.Weather).
		Float64("wind_speed", resp.Current.WindSpeed).
		Int("wind_deg", resp.Current.WindDeg).
		Int64("sunrise", resp.Current.Sunrise).
		Int64("sunset", resp.Current.Sunset).
		Int("clouds", resp.Current.Clouds).
		Float64("rain_intensity", resp.Current.Rain.OneHour).
		Int("hourly_count", len(resp.Hourly)).
		Int("daily_count", len(resp.Daily)).
		Msg("Weather data fetched and cached with separate TTLs")

	return resp, nil
}

// GetCurrent returns only the current weather data (5 min cache)
func (s *WeatherService) GetCurrent(lat, lon float64) (model.WeatherResponse, error) {
	log := util.GetLogger()
	key := fmt.Sprintf("opm:current:%.2f_%.2f", lat, lon)

	if cached, found := s.cache.Get(key); found {
		if current, ok := cached.(*model.Current); ok {
			log.Trace().Str("cache_key", key).Msg("Weather cache hit - current")
			return model.WeatherResponse{Lat: lat, Lon: lon, Current: current}, nil
		}
	}

	// Cache miss - fetch all data (will populate all caches)
	resp, err := s.fetchAndCacheWeather(lat, lon)
	if err != nil {
		return model.WeatherResponse{}, err
	}

	return model.WeatherResponse{
		Lat:     resp.Lat,
		Lon:     resp.Lon,
		Current: resp.Current,
	}, nil
}

// GetHourly returns only the hourly forecast data (1 hour cache)
func (s *WeatherService) GetHourly(lat, lon float64) (model.WeatherResponse, error) {
	log := util.GetLogger()
	key := fmt.Sprintf("opm:hourly:%.2f_%.2f", lat, lon)

	if cached, found := s.cache.Get(key); found {
		if hourly, ok := cached.([]model.Hourly); ok {
			log.Trace().Str("cache_key", key).Msg("Weather cache hit - hourly")
			return model.WeatherResponse{Lat: lat, Lon: lon, Hourly: hourly}, nil
		}
	}

	// Cache miss - fetch all data (will populate all caches)
	resp, err := s.fetchAndCacheWeather(lat, lon)
	if err != nil {
		return model.WeatherResponse{}, err
	}

	return model.WeatherResponse{
		Lat:    resp.Lat,
		Lon:    resp.Lon,
		Hourly: resp.Hourly,
	}, nil
}

// GetDaily returns only the daily forecast data (12 hour cache)
func (s *WeatherService) GetDaily(lat, lon float64) (model.WeatherResponse, error) {
	log := util.GetLogger()
	key := fmt.Sprintf("opm:daily:%.2f_%.2f", lat, lon)

	if cached, found := s.cache.Get(key); found {
		if daily, ok := cached.([]model.Daily); ok {
			log.Trace().Str("cache_key", key).Msg("Weather cache hit - daily")
			return model.WeatherResponse{Lat: lat, Lon: lon, Daily: daily}, nil
		}
	}

	// Cache miss - fetch all data (will populate all caches)
	resp, err := s.fetchAndCacheWeather(lat, lon)
	if err != nil {
		return model.WeatherResponse{}, err
	}

	return model.WeatherResponse{
		Lat:   resp.Lat,
		Lon:   resp.Lon,
		Daily: resp.Daily,
	}, nil
}

// GetWeather returns all weather data (current, hourly, daily)
func (s *WeatherService) GetWeather(lat, lon float64) (model.WeatherResponse, error) {
	log := util.GetLogger()

	currentKey := fmt.Sprintf("opm:current:%.2f_%.2f", lat, lon)
	hourlyKey := fmt.Sprintf("opm:hourly:%.2f_%.2f", lat, lon)
	dailyKey := fmt.Sprintf("opm:daily:%.2f_%.2f", lat, lon)

	currentCached, currentFound := s.cache.Get(currentKey)
	hourlyCached, hourlyFound := s.cache.Get(hourlyKey)
	dailyCached, dailyFound := s.cache.Get(dailyKey)

	// If all caches hit, return combined data without API call
	if currentFound && hourlyFound && dailyFound {
		current, cOk := currentCached.(*model.Current)
		hourly, hOk := hourlyCached.([]model.Hourly)
		daily, dOk := dailyCached.([]model.Daily)
		if cOk && hOk && dOk {
			log.Trace().Float64("lat", lat).Float64("lon", lon).Msg("Weather cache hit - all data")
			return model.WeatherResponse{Lat: lat, Lon: lon, Current: current, Hourly: hourly, Daily: daily}, nil
		}
	}

	// At least one cache miss - fetch fresh data (repopulates all caches)
	resp, err := s.fetchAndCacheWeather(lat, lon)
	if err != nil {
		log.Error().
			Err(err).
			Float64("lat", lat).
			Float64("lon", lon).
			Msg("Failed to fetch weather")
		return model.WeatherResponse{}, err
	}

	log.Info().
		Float64("lat", lat).
		Float64("lon", lon).
		Bool("current_was_cached", currentFound).
		Bool("hourly_was_cached", hourlyFound).
		Bool("daily_was_cached", dailyFound).
		Msg("Weather retrieved successfully")

	return *resp, nil
}

// GetRainPrecipitationLayer fetches precipitation tile from OpenWeatherMap
func (s *WeatherService) GetRainPrecipitationLayer(z, x, y int) ([]byte, error) {
	log := util.GetLogger()
	key := fmt.Sprintf("opm:tile:%d_%d_%d", z, x, y)

	if cached, found := s.cache.Get(key); found {
		if data, ok := cached.([]byte); ok {
			log.Trace().Str("cache_key", key).Msg("Weather cache hit - precipitation tile")
			return data, nil
		}
	}

	log.Debug().
		Int("z", z).
		Int("x", x).
		Int("y", y).
		Msg("Fetching rain precipitation layer from OpenWeatherMap API")

	resp, err := s.client.GetRainPrecipitationLayer(z, x, y)
	if err != nil {
		log.Error().
			Err(err).
			Msg("Failed to fetch rain precipitation layer")
		return nil, err
	}

	s.cache.Set(key, resp, tileCacheTTL)

	log.Info().
		Int("z", z).
		Int("x", x).
		Int("y", y).
		Int("bytes", len(resp)).
		Msg("Rain precipitation layer retrieved successfully")

	return resp, nil
}
