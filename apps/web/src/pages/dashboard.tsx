/**
 * @fileoverview Weather dashboard page showing current conditions, flood risk assessment,
 * hourly rain forecast chart, and 7-day forecast.
 *
 * Fetches full weather data from OpenWeatherMap via the backend weather service for the
 * configured default center coordinates. Computes a heuristic flood risk level based on
 * the next 6 hours of rainfall data (total accumulation and peak hourly rate).
 */

import { useQuery } from "@tanstack/react-query";
import { weatherService } from "@/services/weather";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Skeleton } from "@/components/ui/skeleton";
import {
  CloudRain,
  Droplets,
  Thermometer,
  Wind,
  AlertTriangle,
  Sun,
  Cloud,
  CloudLightning,
  CloudSnow,
  CloudFog,
  Moon,
  CloudSun,
} from "lucide-react";
import { formatTemperature } from "@/lib/utils";
import { DEFAULT_CENTER } from "@/config/constants";
import {
  BarChart,
  Bar,
  XAxis,
  YAxis,
  Tooltip,
  ResponsiveContainer,
  CartesianGrid,
} from "recharts";
import type { HourlyWeather } from "@/types/weather";

/** Maps OpenWeatherMap icon codes to weather icon components. */
function getWeatherIcon(icon: string) {
  const map: Record<string, React.ReactNode> = {
    "01d": <Sun className="h-5 w-5 text-warning-500" />,
    "01n": <Moon className="h-5 w-5 text-info-400" />,
    "02d": <Cloud className="h-5 w-5 text-gray-400" />,
    "02n": <Cloud className="h-5 w-5 text-gray-500" />,
    "03d": <Cloud className="h-5 w-5 text-gray-400" />,
    "03n": <Cloud className="h-5 w-5 text-gray-500" />,
    "04d": <Cloud className="h-5 w-5 text-gray-500" />,
    "04n": <Cloud className="h-5 w-5 text-gray-600" />,
    "09d": <CloudRain className="h-5 w-5 text-info-500" />,
    "09n": <CloudRain className="h-5 w-5 text-info-500" />,
    "10d": <CloudRain className="h-5 w-5 text-info-600" />,
    "10n": <CloudRain className="h-5 w-5 text-info-600" />,
    "11d": <CloudLightning className="h-5 w-5 text-warning-600" />,
    "11n": <CloudLightning className="h-5 w-5 text-warning-600" />,
    "13d": <CloudSnow className="h-5 w-5 text-info-300" />,
    "13n": <CloudSnow className="h-5 w-5 text-info-300" />,
    "50d": <CloudFog className="h-5 w-5 text-gray-400" />,
    "50n": <CloudFog className="h-5 w-5 text-gray-400" />,
  };
  return map[icon] ?? <Cloud className="h-5 w-5 text-gray-400" />;
}

/**
 * Calculates a heuristic flood risk level from the next 6 hours of hourly forecast data.
 *
 * Risk thresholds:
 * - **High**: total rain >= 50mm or peak rate >= 15mm/h
 * - **Moderate**: total rain >= 30mm or peak rate >= 7.5mm/h
 * - **Low**: total rain >= 10mm or peak rate >= 2.5mm/h
 * - **None**: below all thresholds
 */
function calcFloodRisk(hourly: HourlyWeather[]) {
  const next6 = hourly.slice(0, 6);
  const totalRain = next6.reduce((s, h) => s + (h.rain?.["1h"] ?? 0), 0);
  const peakRate = Math.max(...next6.map((h) => h.rain?.["1h"] ?? 0));
  if (totalRain >= 50 || peakRate >= 15)
    return {
      level: "High",
      color: "alert" as const,
      total: totalRain,
      peak: peakRate,
    };
  if (totalRain >= 30 || peakRate >= 7.5)
    return {
      level: "Moderate",
      color: "warning" as const,
      total: totalRain,
      peak: peakRate,
    };
  if (totalRain >= 10 || peakRate >= 2.5)
    return {
      level: "Low",
      color: "info" as const,
      total: totalRain,
      peak: peakRate,
    };
  return {
    level: "None",
    color: "success" as const,
    total: totalRain,
    peak: peakRate,
  };
}

/**
 * Weather dashboard page component.
 *
 * Displays:
 * - Current weather conditions (temperature, humidity, wind, pressure)
 * - Flood risk assessment badge with 6-hour rainfall summary
 * - 24-hour hourly rain bar chart
 * - 7-day daily forecast with min/max temperatures
 */
export default function DashboardPage() {
  const { data: weather, isLoading } = useQuery({
    queryKey: ["weather", "full", DEFAULT_CENTER.lat, DEFAULT_CENTER.lng],
    queryFn: () =>
      weatherService.getFull(DEFAULT_CENTER.lat, DEFAULT_CENTER.lng),
  });

  if (isLoading) {
    return (
      <div className="space-y-4">
        <Skeleton className="h-8 w-48" />
        <div className="grid grid-cols-1 gap-4 md:grid-cols-2">
          <Skeleton className="h-48" />
          <Skeleton className="h-48" />
        </div>
        <Skeleton className="h-64" />
      </div>
    );
  }

  if (!weather) {
    return (
      <div className="flex flex-col items-center py-12">
        <div className="flex h-16 w-16 items-center justify-center rounded-full bg-gray-100 dark:bg-zinc-800">
          <CloudSun className="h-8 w-8 text-gray-400 dark:text-zinc-500" />
        </div>
        <p className="mt-4 text-sm font-medium text-gray-900 dark:text-zinc-100">
          Failed to load weather data
        </p>
      </div>
    );
  }

  const floodRisk = calcFloodRisk(weather.hourly);

  const chartData = weather.hourly.slice(0, 24).map((h) => ({
    time: new Date(h.dt * 1000).toLocaleTimeString("en-US", {
      hour: "numeric",
    }),
    rain: h.rain?.["1h"] ?? 0,
    pop: Math.round(h.pop * 100),
  }));

  return (
    <div className="space-y-6">
      <h1 className="text-xl font-semibold text-gray-900 dark:text-zinc-100 sm:text-2xl">
        Weather Dashboard
      </h1>

      {/* Current + Flood risk */}
      <div className="grid grid-cols-1 gap-3 sm:gap-4 md:grid-cols-2">
        {/* Current weather */}
        <Card>
          <CardHeader>
            <CardTitle className="flex items-center gap-2 text-sm sm:text-base">
              {getWeatherIcon(weather.current.weather[0]?.icon ?? "03d")}
              Current Weather
            </CardTitle>
          </CardHeader>
          <CardContent className="space-y-3">
            <div className="flex items-baseline gap-2">
              <span className="text-4xl font-light">
                {formatTemperature(weather.current.temp)}
              </span>
              <span className="text-sm text-gray-500">
                {weather.current.weather[0]?.description}
              </span>
            </div>
            <div className="grid grid-cols-2 gap-2 text-sm sm:grid-cols-3 sm:gap-3">
              <div className="flex items-center gap-1.5 text-gray-600 dark:text-zinc-400">
                <Droplets className="h-4 w-4 shrink-0" />{" "}
                {weather.current.humidity}%
              </div>
              <div className="flex items-center gap-1.5 text-gray-600 dark:text-zinc-400">
                <Wind className="h-4 w-4 shrink-0" />{" "}
                {Math.round(weather.current.wind_speed * 3.6)} km/h
              </div>
              <div className="flex items-center gap-1.5 text-gray-600 dark:text-zinc-400">
                <Thermometer className="h-4 w-4 shrink-0" />{" "}
                {weather.current.pressure} hPa
              </div>
            </div>
          </CardContent>
        </Card>

        {/* Flood risk */}
        <Card>
          <CardHeader>
            <CardTitle className="flex items-center gap-2 text-sm sm:text-base">
              <AlertTriangle className="h-5 w-5" />
              Flood Risk Assessment
            </CardTitle>
          </CardHeader>
          <CardContent>
            <div className="flex items-center gap-3">
              <Badge variant={floodRisk.color} className="text-base px-3 py-1">
                {floodRisk.level}
              </Badge>
            </div>
            <p className="mt-2 text-sm text-gray-500 dark:text-zinc-400">
              Next 6h: {floodRisk.total.toFixed(1)}mm expected &middot; Peak:{" "}
              {floodRisk.peak.toFixed(1)}mm/h
            </p>
          </CardContent>
        </Card>
      </div>

      {/* Hourly rain chart */}
      <Card>
        <CardHeader>
          <CardTitle>Hourly Rain Forecast (24h)</CardTitle>
        </CardHeader>
        <CardContent>
          <ResponsiveContainer
            width="100%"
            height={200}
            className="sm:[&]:h-[250px]"
          >
            <BarChart data={chartData}>
              <CartesianGrid
                strokeDasharray="3 3"
                className="stroke-gray-200 dark:stroke-zinc-700"
              />
              <XAxis
                dataKey="time"
                tick={{ fontSize: 10 }}
                interval="preserveStartEnd"
                className="fill-gray-500"
              />
              <YAxis
                tick={{ fontSize: 10 }}
                className="fill-gray-500"
                width={30}
              />
              <Tooltip
                contentStyle={{
                  backgroundColor: "var(--color-gray-50)",
                  border: "1px solid var(--color-gray-200)",
                  borderRadius: "8px",
                  fontSize: "13px",
                }}
              />
              <Bar
                dataKey="rain"
                name="Rain (mm)"
                fill="#3b82f6"
                radius={[4, 4, 0, 0]}
              />
            </BarChart>
          </ResponsiveContainer>
        </CardContent>
      </Card>

      {/* 7-day forecast */}
      <Card>
        <CardHeader>
          <CardTitle>7-Day Forecast</CardTitle>
        </CardHeader>
        <CardContent>
          <div className="divide-y divide-gray-100 dark:divide-zinc-800">
            {weather.daily.slice(0, 7).map((day, i) => {
              const date = new Date(day.dt * 1000);
              return (
                <div
                  key={day.dt}
                  className="flex items-center gap-2 py-2.5 sm:gap-4 sm:py-3"
                >
                  <span className="w-12 shrink-0 text-xs font-medium sm:w-20 sm:text-sm">
                    {i === 0
                      ? "Today"
                      : date.toLocaleDateString("en-US", { weekday: "short" })}
                  </span>
                  <span className="shrink-0">
                    {getWeatherIcon(day.weather[0]?.icon ?? "03d")}
                  </span>
                  <span className="hidden flex-1 text-sm text-gray-500 dark:text-zinc-400 sm:block">
                    {day.weather[0]?.description}
                  </span>
                  <span className="flex-1 sm:hidden" />
                  {day.pop > 0.5 && (
                    <Badge
                      variant="info"
                      className="hidden text-[10px] sm:inline-flex sm:text-xs"
                    >
                      {Math.round(day.pop * 100)}%
                    </Badge>
                  )}
                  {(day.rain ?? 0) > 0 && (
                    <span className="hidden text-xs text-info-600 sm:inline">
                      {day.rain?.toFixed(1)}mm
                    </span>
                  )}
                  <span className="shrink-0 text-right text-xs sm:w-24 sm:text-sm">
                    <span className="text-gray-400">
                      {formatTemperature(day.temp.min)}
                    </span>
                    {" / "}
                    <span className="font-medium">
                      {formatTemperature(day.temp.max)}
                    </span>
                  </span>
                </div>
              );
            })}
          </div>
        </CardContent>
      </Card>
    </div>
  );
}
