import { apiFetch } from "@/config/api";
import type { WeatherData, CurrentWeather, HourlyWeather, DailyWeather } from "@/types/weather";

export const weatherService = {
  // Full payload powers dashboard cards and forecast chart in one request.
  getFull: (lat: number, lon: number) =>
    apiFetch<WeatherData>(`/weather/${lat}/${lon}`),
  // Split endpoints are used when only one panel needs refresh (e.g. current
  // conditions) to avoid transferring the full weather bundle.
  getCurrent: (lat: number, lon: number) =>
    apiFetch<CurrentWeather>(`/weather/current/${lat}/${lon}`),
  getHourly: (lat: number, lon: number) =>
    apiFetch<HourlyWeather[]>(`/weather/hourly/${lat}/${lon}`),
  getDaily: (lat: number, lon: number) =>
    apiFetch<DailyWeather[]>(`/weather/daily/${lat}/${lon}`),
};
