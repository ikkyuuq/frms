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

function calcFloodRisk(hourly: HourlyWeather[]) {
  const next6 = hourly.slice(0, 6);
  const totalRain = next6.reduce((s, h) => s + (h.rain?.["1h"] ?? 0), 0);
  const peakRate = Math.max(...next6.map((h) => h.rain?.["1h"] ?? 0));
  if (totalRain >= 50 || peakRate >= 15) return { level: "High", color: "alert" as const, total: totalRain, peak: peakRate };
  if (totalRain >= 30 || peakRate >= 7.5) return { level: "Moderate", color: "warning" as const, total: totalRain, peak: peakRate };
  if (totalRain >= 10 || peakRate >= 2.5) return { level: "Low", color: "info" as const, total: totalRain, peak: peakRate };
  return { level: "None", color: "success" as const, total: totalRain, peak: peakRate };
}

export default function DashboardPage() {
  const { data: weather, isLoading } = useQuery({
    queryKey: ["weather", "full", DEFAULT_CENTER.lat, DEFAULT_CENTER.lng],
    queryFn: () => weatherService.getFull(DEFAULT_CENTER.lat, DEFAULT_CENTER.lng),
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
        <p className="mt-4 text-sm font-medium text-gray-900 dark:text-zinc-100">Failed to load weather data</p>
      </div>
    );
  }

  const floodRisk = calcFloodRisk(weather.hourly);

  const chartData = weather.hourly.slice(0, 24).map((h) => ({
    time: new Date(h.dt * 1000).toLocaleTimeString("en-US", { hour: "numeric" }),
    rain: h.rain?.["1h"] ?? 0,
    pop: Math.round(h.pop * 100),
  }));

  return (
    <div className="space-y-6">
      <h1 className="text-2xl font-semibold text-gray-900 dark:text-zinc-100">Weather Dashboard</h1>

      {/* Current + Flood risk */}
      <div className="grid grid-cols-1 gap-4 md:grid-cols-2">
        {/* Current weather */}
        <Card>
          <CardHeader>
            <CardTitle className="flex items-center gap-2">
              {getWeatherIcon(weather.current.weather[0]?.icon ?? "03d")}
              Current Weather
            </CardTitle>
          </CardHeader>
          <CardContent className="space-y-3">
            <div className="flex items-baseline gap-2">
              <span className="text-4xl font-light">{formatTemperature(weather.current.temp)}</span>
              <span className="text-sm text-gray-500">{weather.current.weather[0]?.description}</span>
            </div>
            <div className="grid grid-cols-3 gap-3 text-sm">
              <div className="flex items-center gap-1.5 text-gray-600 dark:text-zinc-400">
                <Droplets className="h-4 w-4" /> {weather.current.humidity}%
              </div>
              <div className="flex items-center gap-1.5 text-gray-600 dark:text-zinc-400">
                <Wind className="h-4 w-4" /> {Math.round(weather.current.wind_speed * 3.6)} km/h
              </div>
              <div className="flex items-center gap-1.5 text-gray-600 dark:text-zinc-400">
                <Thermometer className="h-4 w-4" /> {weather.current.pressure} hPa
              </div>
            </div>
          </CardContent>
        </Card>

        {/* Flood risk */}
        <Card>
          <CardHeader>
            <CardTitle className="flex items-center gap-2">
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
              Next 6h: {floodRisk.total.toFixed(1)}mm expected &middot; Peak: {floodRisk.peak.toFixed(1)}mm/h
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
          <ResponsiveContainer width="100%" height={250}>
            <BarChart data={chartData}>
              <CartesianGrid strokeDasharray="3 3" className="stroke-gray-200 dark:stroke-zinc-700" />
              <XAxis dataKey="time" tick={{ fontSize: 12 }} className="fill-gray-500" />
              <YAxis tick={{ fontSize: 12 }} className="fill-gray-500" />
              <Tooltip
                contentStyle={{
                  backgroundColor: "var(--color-gray-50)",
                  border: "1px solid var(--color-gray-200)",
                  borderRadius: "8px",
                  fontSize: "13px",
                }}
              />
              <Bar dataKey="rain" name="Rain (mm)" fill="#3b82f6" radius={[4, 4, 0, 0]} />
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
                <div key={day.dt} className="flex items-center gap-4 py-3">
                  <span className="w-20 text-sm font-medium">
                    {i === 0
                      ? "Today"
                      : date.toLocaleDateString("en-US", { weekday: "short" })}
                  </span>
                  {getWeatherIcon(day.weather[0]?.icon ?? "03d")}
                  <span className="flex-1 text-sm text-gray-500 dark:text-zinc-400">
                    {day.weather[0]?.description}
                  </span>
                  {day.pop > 0.5 && (
                    <Badge variant="info" className="text-xs">
                      {Math.round(day.pop * 100)}%
                    </Badge>
                  )}
                  {(day.rain ?? 0) > 0 && (
                    <span className="text-xs text-info-600">{day.rain?.toFixed(1)}mm</span>
                  )}
                  <span className="w-24 text-right text-sm">
                    <span className="text-gray-400">{formatTemperature(day.temp.min)}</span>
                    {" / "}
                    <span className="font-medium">{formatTemperature(day.temp.max)}</span>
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
