import { apiFetch } from "@/config/api";
import type { WeatherData, CurrentWeather, HourlyWeather, DailyWeather } from "@/types/weather";

export const weatherService = {
  getFull: (lat: number, lon: number) =>
    apiFetch<WeatherData>(`/weather/${lat}/${lon}`),
  getCurrent: (lat: number, lon: number) =>
    apiFetch<CurrentWeather>(`/weather/current/${lat}/${lon}`),
  getHourly: (lat: number, lon: number) =>
    apiFetch<HourlyWeather[]>(`/weather/hourly/${lat}/${lon}`),
  getDaily: (lat: number, lon: number) =>
    apiFetch<DailyWeather[]>(`/weather/daily/${lat}/${lon}`),
};
