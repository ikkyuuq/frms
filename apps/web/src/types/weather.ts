/**
 * Weather data types for the FRMS web dashboard.
 *
 * These types model the OpenWeatherMap One Call API response consumed
 * by the backend. The dashboard uses current, hourly, and daily
 * forecasts to contextualise flood-risk alerts.
 */

/** A weather condition descriptor (e.g. "Rain", "Clouds"). */
export interface WeatherCondition {
  /** OpenWeatherMap condition ID. */
  id: number;

  /** Broad condition group (e.g. `"Rain"`, `"Clouds"`). */
  main: string;

  /** Human-readable condition description. */
  description: string;

  /** Icon code for the OpenWeatherMap icon CDN. */
  icon: string;
}

/** Current weather snapshot at the queried location. */
export interface CurrentWeather {
  /** Unix UTC timestamp of the observation. */
  dt: number;

  /** Unix UTC sunrise time (if available). */
  sunrise?: number;

  /** Unix UTC sunset time (if available). */
  sunset?: number;

  /** Current temperature (°C). */
  temp: number;

  /** Perceived temperature accounting for wind/humidity (°C). */
  feels_like: number;

  /** Atmospheric pressure at sea level (hPa). */
  pressure: number;

  /** Relative humidity (%). */
  humidity: number;

  /** Dew point temperature (°C). */
  dew_point?: number;

  /** UV index. */
  uvi?: number;

  /** Cloud cover (%). */
  clouds: number;

  /** Visibility in metres (max 10 000). */
  visibility?: number;

  /** Wind speed (m/s). */
  wind_speed: number;

  /** Wind direction in degrees (0–360, 0 = north). */
  wind_deg: number;

  /** Wind gust speed (m/s). */
  wind_gust?: number;

  /** Weather conditions array (usually one entry). */
  weather: WeatherCondition[];

  /** Precipitation volume for the last hour (mm). */
  rain?: { "1h"?: number };
}

/** Hourly weather forecast entry. */
export interface HourlyWeather {
  /** Unix UTC forecast timestamp. */
  dt: number;

  /** Forecast temperature (°C). */
  temp: number;

  /** Perceived temperature (°C). */
  feels_like: number;

  /** Atmospheric pressure (hPa). */
  pressure: number;

  /** Relative humidity (%). */
  humidity: number;

  /** Cloud cover (%). */
  clouds: number;

  /** Wind speed (m/s). */
  wind_speed: number;

  /** Wind direction in degrees. */
  wind_deg: number;

  /** Weather conditions array. */
  weather: WeatherCondition[];

  /** Probability of precipitation (0–1). */
  pop: number;

  /** Precipitation volume for the hour (mm). */
  rain?: { "1h"?: number };
}

/** Temperature breakdown for different times of day. */
export interface DailyTemp {
  /** Daytime temperature (°C). */
  day: number;

  /** Overnight minimum temperature (°C). */
  min: number;

  /** Overnight maximum temperature (°C). */
  max: number;

  /** Night-time temperature (°C). */
  night: number;

  /** Evening temperature (°C). */
  eve: number;

  /** Morning temperature (°C). */
  morn: number;
}

/** Daily weather forecast entry. */
export interface DailyWeather {
  /** Unix UTC date of the forecast day. */
  dt: number;

  /** Unix UTC sunrise time. */
  sunrise: number;

  /** Unix UTC sunset time. */
  sunset: number;

  /** Temperature breakdown for the day. */
  temp: DailyTemp;

  /** Feels-like temperature breakdown for the day. */
  feels_like: DailyTemp;

  /** Atmospheric pressure (hPa). */
  pressure: number;

  /** Relative humidity (%). */
  humidity: number;

  /** Wind speed (m/s). */
  wind_speed: number;

  /** Wind direction in degrees. */
  wind_deg: number;

  /** Weather conditions array. */
  weather: WeatherCondition[];

  /** Cloud cover (%). */
  clouds: number;

  /** Probability of precipitation (0–1). */
  pop: number;

  /** Total precipitation for the day (mm). */
  rain?: number;

  /** Optional textual weather summary for the day. */
  summary?: string;
}

/**
 * Full One Call API response containing current conditions and
 * multi-day forecasts for a geographic point.
 */
export interface WeatherData {
  /** Latitude of the queried location. */
  lat: number;

  /** Longitude of the queried location. */
  lon: number;

  /** Timezone name (e.g. `"Asia/Manila"`). */
  timezone: string;

  /** UTC offset in seconds for the timezone. */
  timezone_offset: number;

  /** Current weather conditions. */
  current: CurrentWeather;

  /** 48-hour hourly forecast. */
  hourly: HourlyWeather[];

  /** 7-day daily forecast. */
  daily: DailyWeather[];
}
