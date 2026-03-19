/**
 * Weather service for the FRMS web dashboard.
 *
 * Provides access to weather forecast data from the OpenWeatherMap
 * One Call API, proxied through the FRMS backend. Supports full
 * responses as well as sliced access to current, hourly, and daily
 * forecasts.
 */

import { apiFetch } from "@/config/api";
import type { WeatherData, CurrentWeather, HourlyWeather, DailyWeather } from "@/types/weather";

export const weatherService = {
  /**
   * Retrieve the full One Call weather response for a location.
   *
   * Includes current conditions, 48-hour hourly forecast, and
   * 7-day daily forecast.
   *
   * @param lat - Latitude of the query point.
   * @param lon - Longitude of the query point.
   * @returns Complete weather data.
   */
  getFull: (lat: number, lon: number) =>
    apiFetch<WeatherData>(`/weather/${lat}/${lon}`),

  /**
   * Retrieve only the current weather conditions for a location.
   *
   * @param lat - Latitude of the query point.
   * @param lon - Longitude of the query point.
   * @returns Current weather snapshot.
   */
  getCurrent: (lat: number, lon: number) =>
    apiFetch<CurrentWeather>(`/weather/current/${lat}/${lon}`),

  /**
   * Retrieve the 48-hour hourly forecast for a location.
   *
   * @param lat - Latitude of the query point.
   * @param lon - Longitude of the query point.
   * @returns Array of hourly forecast entries.
   */
  getHourly: (lat: number, lon: number) =>
    apiFetch<HourlyWeather[]>(`/weather/hourly/${lat}/${lon}`),

  /**
   * Retrieve the 7-day daily forecast for a location.
   *
   * @param lat - Latitude of the query point.
   * @param lon - Longitude of the query point.
   * @returns Array of daily forecast entries.
   */
  getDaily: (lat: number, lon: number) =>
    apiFetch<DailyWeather[]>(`/weather/daily/${lat}/${lon}`),
};
