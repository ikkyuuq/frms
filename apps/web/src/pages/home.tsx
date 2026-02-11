import { useQuery } from "@tanstack/react-query";
import { Link } from "react-router";
import { weatherService } from "@/services/weather";
import { deviceService } from "@/services/device";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Skeleton } from "@/components/ui/skeleton";
import {
  Thermometer,
  Droplets,
  Wind,
  MapPin,
  ArrowRight,
  CloudRain,
  Waves,
  Radio,
} from "lucide-react";
import { formatTemperature, formatWindDirection } from "@/lib/utils";
import { DEFAULT_CENTER } from "@/config/constants";

export default function HomePage() {
  const { data: weather, isLoading: weatherLoading } = useQuery({
    queryKey: ["weather", "full", DEFAULT_CENTER.lat, DEFAULT_CENTER.lng],
    queryFn: () => weatherService.getFull(DEFAULT_CENTER.lat, DEFAULT_CENTER.lng),
  });

  const { data: devices } = useQuery({
    queryKey: ["devices"],
    queryFn: deviceService.list,
  });

  const activeDevices = devices?.filter((d) => d.status === "active") ?? [];

  return (
    <div className="space-y-6">
      {/* Page header */}
      <div>
        <h1 className="text-2xl font-semibold text-gray-900 dark:text-zinc-100">Dashboard</h1>
        <p className="text-sm text-gray-500 dark:text-zinc-400">
          {new Date().toLocaleDateString("en-US", {
            weekday: "long",
            year: "numeric",
            month: "long",
            day: "numeric",
          })}
        </p>
      </div>

      {/* Weather overview */}
      {weatherLoading ? (
        <div className="grid grid-cols-1 gap-4 md:grid-cols-4">
          {Array.from({ length: 4 }).map((_, i) => (
            <Skeleton key={i} className="h-32" />
          ))}
        </div>
      ) : weather ? (
        <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-4">
          <Card>
            <CardContent className="flex items-center gap-4 p-5">
              <div className="flex h-12 w-12 shrink-0 items-center justify-center rounded-xl bg-primary-100 dark:bg-primary-900/30">
                <Thermometer className="h-6 w-6 text-primary-600" />
              </div>
              <div>
                <p className="text-sm text-gray-500 dark:text-zinc-400">Temperature</p>
                <p className="text-2xl font-semibold">{formatTemperature(weather.current.temp)}</p>
                <p className="text-xs text-gray-400">
                  Feels like {formatTemperature(weather.current.feels_like)}
                </p>
              </div>
            </CardContent>
          </Card>
          <Card>
            <CardContent className="flex items-center gap-4 p-5">
              <div className="flex h-12 w-12 shrink-0 items-center justify-center rounded-xl bg-info-100 dark:bg-info-900/30">
                <Droplets className="h-6 w-6 text-info-600" />
              </div>
              <div>
                <p className="text-sm text-gray-500 dark:text-zinc-400">Humidity</p>
                <p className="text-2xl font-semibold">{weather.current.humidity}%</p>
                <p className="text-xs text-gray-400">
                  {weather.current.weather[0]?.description}
                </p>
              </div>
            </CardContent>
          </Card>
          <Card>
            <CardContent className="flex items-center gap-4 p-5">
              <div className="flex h-12 w-12 shrink-0 items-center justify-center rounded-xl bg-warning-100 dark:bg-warning-900/30">
                <Wind className="h-6 w-6 text-warning-600" />
              </div>
              <div>
                <p className="text-sm text-gray-500 dark:text-zinc-400">Wind</p>
                <p className="text-2xl font-semibold">
                  {Math.round(weather.current.wind_speed * 3.6)} km/h
                </p>
                <p className="text-xs text-gray-400">
                  {formatWindDirection(weather.current.wind_deg)} wind
                </p>
              </div>
            </CardContent>
          </Card>
          <Card>
            <CardContent className="flex items-center gap-4 p-5">
              <div className="flex h-12 w-12 shrink-0 items-center justify-center rounded-xl bg-alert-100 dark:bg-alert-900/30">
                <CloudRain className="h-6 w-6 text-alert-600" />
              </div>
              <div>
                <p className="text-sm text-gray-500 dark:text-zinc-400">Rain (1h)</p>
                <p className="text-2xl font-semibold">
                  {weather.current.rain?.["1h"]?.toFixed(1) ?? "0.0"} mm
                </p>
                <p className="text-xs text-gray-400">
                  Pressure {weather.current.pressure} hPa
                </p>
              </div>
            </CardContent>
          </Card>
        </div>
      ) : null}

      {/* Quick links row */}
      <div className="grid grid-cols-1 gap-4 md:grid-cols-2">
        {/* Map preview */}
        <Link to="/map">
          <Card className="group cursor-pointer transition-shadow hover:shadow-md">
            <CardHeader className="pb-2">
              <div className="flex items-center justify-between">
                <CardTitle className="flex items-center gap-2">
                  <MapPin className="h-5 w-5 text-primary-600" />
                  Map View
                </CardTitle>
                <ArrowRight className="h-4 w-4 text-gray-400 transition-transform group-hover:translate-x-1" />
              </div>
            </CardHeader>
            <CardContent>
              <p className="text-sm text-gray-500 dark:text-zinc-400">
                View real-time device locations, emergency markers, and precipitation radar
              </p>
              <div className="mt-3 flex gap-2">
                <Badge variant="default">
                  <Radio className="mr-1 h-3 w-3" />
                  {activeDevices.length} devices
                </Badge>
              </div>
            </CardContent>
          </Card>
        </Link>

        {/* Weather dashboard link */}
        <Link to="/dashboard">
          <Card className="group cursor-pointer transition-shadow hover:shadow-md">
            <CardHeader className="pb-2">
              <div className="flex items-center justify-between">
                <CardTitle className="flex items-center gap-2">
                  <CloudRain className="h-5 w-5 text-info-600" />
                  Weather Dashboard
                </CardTitle>
                <ArrowRight className="h-4 w-4 text-gray-400 transition-transform group-hover:translate-x-1" />
              </div>
            </CardHeader>
            <CardContent>
              <p className="text-sm text-gray-500 dark:text-zinc-400">
                Detailed hourly and daily forecasts with flood risk assessment
              </p>
              {weather && (
                <div className="mt-3 flex gap-2">
                  <Badge variant="info">
                    <Waves className="mr-1 h-3 w-3" />
                    {weather.hourly?.filter((h) => (h.rain?.["1h"] ?? 0) > 0).length || 0}h rain expected
                  </Badge>
                </div>
              )}
            </CardContent>
          </Card>
        </Link>
      </div>

      {/* Active devices summary */}
      {devices && devices.length > 0 && (
        <Card>
          <CardHeader>
            <CardTitle>Monitoring Devices</CardTitle>
          </CardHeader>
          <CardContent>
            <div className="grid grid-cols-1 gap-3 sm:grid-cols-2 lg:grid-cols-3">
              {devices.slice(0, 6).map((device) => (
                <div
                  key={device.id}
                  className="flex items-center gap-3 rounded-lg border border-gray-100 p-3 dark:border-zinc-800"
                >
                  <div
                    className={`h-2.5 w-2.5 rounded-full ${
                      device.status === "active"
                        ? "bg-success-500"
                        : device.status === "maintenance"
                          ? "bg-warning-500"
                          : "bg-gray-400"
                    }`}
                  />
                  <div className="min-w-0 flex-1">
                    <p className="truncate text-sm font-medium">{device.device_id}</p>
                    <p className="text-xs text-gray-400">{device.status}</p>
                  </div>
                </div>
              ))}
            </div>
          </CardContent>
        </Card>
      )}
    </div>
  );
}
