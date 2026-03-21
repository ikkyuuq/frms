import {
  useRef,
  useCallback,
  useState,
  useMemo,
  useEffect,
  type ReactNode,
} from "react";
import MapGL, {
  Marker,
  Source,
  Layer,
  NavigationControl,
  type MapRef,
} from "react-map-gl/mapbox";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { deviceService } from "@/services/device";
import {
  XAxis,
  YAxis,
  Tooltip,
  ResponsiveContainer,
  CartesianGrid,
  ReferenceLine,
  Area,
  AreaChart,
} from "recharts";
import { emergencyService } from "@/services/emergency";
import { teamService } from "@/services/team";
import { authorityService } from "@/services/authority";
import { userService } from "@/services/user";
import {
  useAllEmergenciesRealtime,
  useDeviceReadingsRealtime,
} from "@/hooks/use-realtime";
import { useAuth } from "@/hooks/use-auth";
import { hasRole } from "@/types/user";
import {
  MAPBOX_TOKEN,
  DEFAULT_CENTER,
  DEFAULT_ZOOM,
  API_BASE_URL,
} from "@/config/constants";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Select } from "@/components/ui/select";
import {
  Panel,
  PanelSection,
  PanelStat,
  PanelAlert,
} from "@/components/ui/panel";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { useTheme } from "@/hooks/use-theme";
import {
  AlertTriangle,
  Radio,
  MapPin,
  Activity,
  Waves,
  CloudRain,
  Thermometer,
  Droplets,
  CheckCircle,
  UserPlus,
  Loader2,
  Users,
  Clock,
  ExternalLink,
  Check,
  X,
  Building2,
  Shield,
  AlertCircle,
  Layers,
  TrendingUp,
} from "lucide-react";
import { cn } from "@/lib/utils";
import type { Device, DeviceReading } from "@/types/device";
import type { Emergency } from "@/types/emergency";
import type { Team } from "@/types/team";
import type { Authority } from "@/types/authority";
import { STATUS_LABELS, EMERGENCY_TYPE_LABELS } from "@/types/emergency";
import {
  formatRelativeTime,
  getStatusColor,
  formatCoordinate,
} from "@/lib/utils";
import type { BadgeVariant } from "@/components/ui/badge";
import { Link, useLocation } from "react-router";
import "mapbox-gl/dist/mapbox-gl.css";

type SelectedItem =
  | { type: "device"; data: Device }
  | { type: "emergency"; id: string };

type MapFilter = "all" | "devices" | "emergencies" | "alerts";
type Severity = "critical" | "danger" | "info";

const SEVERITY_CONFIG: Record<
  Severity,
  { bg: string; badge: string; badgeVariant: "alert" | "warning" | "info" }
> = {
  critical: {
    bg: "bg-alert-600",
    badge: "bg-alert-100 text-alert-700",
    badgeVariant: "alert",
  },
  danger: {
    bg: "bg-alert-500",
    badge: "bg-alert-100 text-alert-700",
    badgeVariant: "alert",
  },
  info: {
    bg: "bg-info-500",
    badge: "bg-info-100 text-info-700",
    badgeVariant: "info",
  },
};

const SEVERITY_ORDER: Record<string, number> = {
  critical: 3,
  danger: 2,
  info: 1,
};

function getWaterSurfaceDistance(reading?: DeviceReading) {
  // Support both the newer canonical field and legacy payloads during migration.
  return reading?.water_surface_distance ?? reading?.water_level;
}

function getSafeDistanceThreshold(device: Device) {
  return device.threshold?.safe ?? device.metadata?.water_level_threshold;
}

function DeviceMarker({
  device,
  reading,
  onClick,
  isSelected,
}: {
  device: Device;
  reading?: DeviceReading;
  onClick: () => void;
  isSelected?: boolean;
}) {
  const severity = reading?.alert_severity as Severity | undefined;
  const config = severity ? SEVERITY_CONFIG[severity] : null;
  const bgColor = config
    ? config.bg
    : device.status === "active"
      ? "bg-primary-600"
      : "bg-gray-400";

  return (
    <Marker
      longitude={device.location.longitude}
      latitude={device.location.latitude}
      anchor="center"
      onClick={(e) => {
        e.originalEvent.stopPropagation();
        onClick();
      }}
    >
      <div className="relative flex items-center justify-center">
        {config && (
          <span
            className={cn(
              "absolute h-11 w-11 rounded-full opacity-30 animate-ping",
              config.bg,
            )}
          />
        )}
        {isSelected && (
          <span className="absolute h-14 w-14 rounded-full border-2 border-primary-500 animate-pulse" />
        )}
        <div
          className={cn(
            "relative z-10 flex h-9 w-9 cursor-pointer items-center justify-center rounded-full border-2 border-white shadow-lg transition-transform hover:scale-110",
            bgColor,
          )}
        >
          <Radio className="h-4 w-4 text-white" />
        </div>
        {config && (
          <div
            className={cn(
              "absolute -bottom-5 left-1/2 z-20 -translate-x-1/2 whitespace-nowrap rounded-full px-2 py-0.5 text-[9px] font-bold uppercase tracking-wider shadow",
              config.badge,
            )}
          >
            {severity || "Normal"}
          </div>
        )}
      </div>
    </Marker>
  );
}

function EmergencyMarker({
  emergency,
  onClick,
  isSelected,
}: {
  emergency: Emergency;
  onClick: () => void;
  isSelected?: boolean;
}) {
  const statusColor = getStatusColor(emergency.status);
  const isPending = emergency.status === "pending";
  const bgClass =
    statusColor === "warning"
      ? "bg-warning-500"
      : statusColor === "alert"
        ? "bg-alert-500"
        : statusColor === "success"
          ? "bg-success-500"
          : "bg-info-500";

  return (
    <Marker
      longitude={emergency.location.longitude}
      latitude={emergency.location.latitude}
      anchor="center"
      onClick={(e) => {
        e.originalEvent.stopPropagation();
        onClick();
      }}
    >
      <div className="relative flex items-center justify-center">
        {isPending && (
          <span
            className={cn(
              "absolute h-12 w-12 rounded-full opacity-30 animate-ping",
              bgClass,
            )}
          />
        )}
        {isSelected && (
          <span className="absolute h-14 w-14 rounded-full border-2 border-primary-500 animate-pulse" />
        )}
        <div
          className={cn(
            "relative z-10 flex h-9 w-9 cursor-pointer items-center justify-center rounded-full border-2 border-white shadow-lg transition-transform hover:scale-110",
            bgClass,
          )}
        >
          <AlertTriangle className="h-4 w-4 text-white" />
        </div>
        <div
          className={cn(
            "absolute -bottom-5 left-1/2 z-20 -translate-x-1/2 whitespace-nowrap rounded-full px-2 py-0.5 text-[9px] font-bold uppercase tracking-wider shadow bg-white dark:bg-zinc-800",
          )}
        >
          {STATUS_LABELS[emergency.status]}
        </div>
      </div>
    </Marker>
  );
}

// Team marker for responder admin view
function TeamMarker({
  team,
  onClick,
  isSelected,
}: {
  team: Team;
  onClick: () => void;
  isSelected?: boolean;
}) {
  if (team.center_latitude == null || team.center_longitude == null) return null;

  return (
    <Marker
      longitude={team.center_longitude}
      latitude={team.center_latitude}
      anchor="center"
      onClick={(e) => {
        e.originalEvent.stopPropagation();
        onClick();
      }}
    >
      <div className="relative flex items-center justify-center">
        {isSelected && (
          <span className="absolute h-14 w-14 rounded-full border-2 border-primary-500 animate-pulse" />
        )}
        <div
          className={cn(
            "relative z-10 flex h-8 w-8 cursor-pointer items-center justify-center rounded-full border-2 border-white shadow-lg transition-transform hover:scale-110 bg-purple-600",
          )}
        >
          <Users className="h-3.5 w-3.5 text-white" />
        </div>
        <div className="absolute -bottom-5 left-1/2 z-20 -translate-x-1/2 whitespace-nowrap rounded-full px-2 py-0.5 text-[9px] font-bold uppercase tracking-wider shadow bg-purple-100 text-purple-700">
          {team.name}
        </div>
      </div>
    </Marker>
  );
}

// Authority marker for admin view
function AuthorityMarker({
  authority,
  onClick,
  isSelected,
}: {
  authority: Authority;
  onClick: () => void;
  isSelected?: boolean;
}) {
  if (authority.center_latitude == null || authority.center_longitude == null) return null;

  return (
    <Marker
      longitude={authority.center_longitude}
      latitude={authority.center_latitude}
      anchor="center"
      onClick={(e) => {
        e.originalEvent.stopPropagation();
        onClick();
      }}
    >
      <div className="relative flex items-center justify-center">
        {isSelected && (
          <span className="absolute h-16 w-16 rounded-full border-2 border-primary-500 animate-pulse" />
        )}
        <div
          className={cn(
            "relative z-10 flex h-10 w-10 cursor-pointer items-center justify-center rounded-full border-2 border-white shadow-lg transition-transform hover:scale-110 bg-indigo-600",
          )}
        >
          <Shield className="h-5 w-5 text-white" />
        </div>
        <div className="absolute -bottom-5 left-1/2 z-20 -translate-x-1/2 whitespace-nowrap rounded-full px-2 py-0.5 text-[9px] font-bold uppercase tracking-wider shadow bg-indigo-100 text-indigo-700">
          {authority.name}
        </div>
      </div>
    </Marker>
  );
}

function MapLegend() {
  return (
    <div className="absolute bottom-6 left-4 z-10 hidden sm:block">
      <div className="rounded-xl border border-gray-200 bg-white p-2.5 shadow-lg dark:border-zinc-700 dark:bg-zinc-900 sm:p-3 max-h-60 overflow-y-auto sm:max-h-72">
        <div className="mb-2 flex items-center gap-2">
          <Layers className="h-3.5 w-3.5 text-gray-400" />
          <p className="text-[10px] font-semibold uppercase tracking-wider text-gray-500 dark:text-zinc-400">
            Legend
          </p>
        </div>

        {/* Alert Levels */}
        <div className="space-y-1.5">
          <p className="text-[10px] font-medium text-gray-400 dark:text-zinc-500">
            Alert Levels
          </p>
          {(["critical", "danger", "info"] as const).map((s) => (
            <div key={s} className="flex items-center gap-2">
              <span
                className={cn(
                  "h-2.5 w-2.5 rounded-full",
                  SEVERITY_CONFIG[s].bg,
                )}
              />
              <span className="text-[11px] capitalize text-gray-600 dark:text-zinc-400">
                {s}
              </span>
            </div>
          ))}
        </div>

        {/* Device Status */}
        <div className="mt-2 space-y-1.5 border-t border-gray-100 pt-2 dark:border-zinc-800">
          <p className="text-[10px] font-medium text-gray-400 dark:text-zinc-500">
            Device Status
          </p>
          <div className="flex items-center gap-2">
            <span className="h-2.5 w-2.5 rounded-full bg-primary-600" />
            <span className="text-[11px] text-gray-600 dark:text-zinc-400">
              Active
            </span>
          </div>
          <div className="flex items-center gap-2">
            <span className="h-2.5 w-2.5 rounded-full bg-gray-400" />
            <span className="text-[11px] text-gray-600 dark:text-zinc-400">
              Inactive
            </span>
          </div>
          <div className="flex items-center gap-2">
            <span className="h-2.5 w-2.5 rounded-full bg-warning-400" />
            <span className="text-[11px] text-gray-600 dark:text-zinc-400">
              Maintenance
            </span>
          </div>
        </div>

        {/* Emergency Status */}
        <div className="mt-2 space-y-1.5 border-t border-gray-100 pt-2 dark:border-zinc-800">
          <p className="text-[10px] font-medium text-gray-400 dark:text-zinc-500">
            Emergency Status
          </p>
          <div className="flex items-center gap-2">
            <span className="h-2.5 w-2.5 rounded-full bg-warning-500" />
            <span className="text-[11px] text-gray-600 dark:text-zinc-400">
              Pending
            </span>
          </div>
          <div className="flex items-center gap-2">
            <span className="h-2.5 w-2.5 rounded-full bg-info-500" />
            <span className="text-[11px] text-gray-600 dark:text-zinc-400">
              Active
            </span>
          </div>
          <div className="flex items-center gap-2">
            <span className="h-2.5 w-2.5 rounded-full bg-success-500" />
            <span className="text-[11px] text-gray-600 dark:text-zinc-400">
              Resolved
            </span>
          </div>
        </div>

        {/* Teams (Responder Admin Only) */}
        <div className="mt-2 space-y-1.5 border-t border-gray-100 pt-2 dark:border-zinc-800">
          <p className="text-[10px] font-medium text-gray-400 dark:text-zinc-500">
            Response Teams
          </p>
          <div className="flex items-center gap-2">
            <span className="h-2.5 w-2.5 rounded-full bg-purple-600" />
            <span className="text-[11px] text-gray-600 dark:text-zinc-400">
              Team Location
            </span>
          </div>
        </div>

        {/* Authorities (Admin Only) */}
        <div className="mt-2 space-y-1.5 border-t border-gray-100 pt-2 dark:border-zinc-800">
          <p className="text-[10px] font-medium text-gray-400 dark:text-zinc-500">
            Authorities
          </p>
          <div className="flex items-center gap-2">
            <span className="h-3 w-3 rounded-full bg-indigo-600" />
            <span className="text-[11px] text-gray-600 dark:text-zinc-400">
              Authority Center
            </span>
          </div>
        </div>
      </div>
    </div>
  );
}

function AlertBar({
  readings,
  onAlertClick,
}: {
  readings: Record<string, DeviceReading>;
  onAlertClick: (deviceId: string) => void;
}) {
  const alerts = useMemo(() => {
    return Object.entries(readings)
      .filter(([, r]) => r.alert_severity)
      .sort(
        ([, a], [, b]) =>
          (SEVERITY_ORDER[b.alert_severity!] ?? 0) -
          (SEVERITY_ORDER[a.alert_severity!] ?? 0),
      )
      .map(([deviceId, reading]) => ({
        deviceId,
        reading,
        severity: reading.alert_severity as Severity,
      }));
  }, [readings]);

  if (alerts.length === 0) return null;

  return (
    <div className="absolute left-2 top-14 z-10 max-w-[calc(100vw-1rem)] sm:left-4 sm:top-4 sm:max-w-xs">
      <div className="rounded-xl border border-gray-200 bg-white p-2.5 text-gray-900 shadow-lg dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-100 sm:p-3">
        <div className="mb-1.5 flex items-center gap-2 sm:mb-2">
          <Activity className="h-4 w-4 shrink-0 text-alert-600 dark:text-alert-400" />
          <span className="text-[11px] font-semibold sm:text-xs">
            {alerts.length} Alert{alerts.length !== 1 ? "s" : ""}
          </span>
        </div>
        <div className="max-h-28 space-y-1 overflow-y-auto sm:max-h-40">
          {alerts.map(({ deviceId, reading, severity }) => {
            const config = SEVERITY_CONFIG[severity];
            const waterSurfaceDistance = getWaterSurfaceDistance(reading);
            return (
              <button
                key={deviceId}
                onClick={() => onAlertClick(deviceId)}
                className="flex w-full items-center gap-2 rounded-lg p-2 text-left text-xs transition-colors hover:bg-gray-50 dark:hover:bg-zinc-800"
              >
                <span
                  className={cn("h-2 w-2 shrink-0 rounded-full", config?.bg)}
                />
                <span className="flex-1 truncate font-medium text-gray-900 dark:text-zinc-100">
                  {deviceId}
                </span>
                {waterSurfaceDistance != null && (
                  <span className="text-gray-500 dark:text-zinc-400">
                    {waterSurfaceDistance.toFixed(2)} m
                  </span>
                )}
                <Badge
                  variant={config?.badgeVariant ?? "info"}
                  className="text-[10px]"
                >
                  {severity}
                </Badge>
              </button>
            );
          })}
        </div>
      </div>
    </div>
  );
}

function MapFilterBar({
  value,
  onChange,
  counts,
}: {
  value: MapFilter;
  onChange: (filter: MapFilter) => void;
  counts: { all: number; devices: number; emergencies: number; alerts: number };
}) {
  const options = [
    { value: "all" as MapFilter, label: "All", badge: counts.all },
    { value: "devices" as MapFilter, label: "Devices", badge: counts.devices },
    {
      value: "emergencies" as MapFilter,
      label: "Emergencies",
      badge: counts.emergencies,
    },
    { value: "alerts" as MapFilter, label: "Alerts", badge: counts.alerts },
  ];

  return (
    <div className="absolute top-4 left-1/2 z-10 -translate-x-1/2">
      <SegmentedControl
        options={options}
        value={value}
        onChange={onChange}
        size="sm"
      />
    </div>
  );
}

function DeviceMetricCard({
  title,
  value,
  icon,
  accent,
  support,
  compact = false,
}: {
  title: string;
  value: string;
  icon: ReactNode;
  accent: "blue" | "teal" | "amber" | "cyan" | "violet";
  support?: string;
  compact?: boolean;
}) {
  const accentStyles = {
    blue: "border-blue-200/70 bg-blue-500/10 text-blue-600 dark:border-blue-400/20 dark:bg-blue-500/20 dark:text-blue-300",
    teal: "border-teal-200/70 bg-teal-500/10 text-teal-600 dark:border-teal-400/20 dark:bg-teal-500/20 dark:text-teal-300",
    amber:
      "border-amber-200/70 bg-amber-500/10 text-amber-700 dark:border-amber-400/20 dark:bg-amber-500/20 dark:text-amber-300",
    cyan: "border-cyan-200/70 bg-cyan-500/10 text-cyan-700 dark:border-cyan-400/20 dark:bg-cyan-500/20 dark:text-cyan-300",
    violet:
      "border-violet-200/70 bg-violet-500/10 text-violet-700 dark:border-violet-400/20 dark:bg-violet-500/20 dark:text-violet-300",
  }[accent];

  return (
    <div
      className={cn(
        "rounded-2xl border border-gray-200/80 bg-gradient-to-b from-white/95 to-gray-50/80 px-3.5 py-2.5 shadow-[0_10px_24px_-20px_rgba(15,23,42,0.65)] dark:border-zinc-700/80 dark:from-zinc-900/90 dark:to-zinc-900/60",
        compact ? "min-h-[78px]" : "min-h-[88px]",
      )}
    >
      <div className="flex items-center gap-2">
        <span
          className={cn(
            "inline-flex h-7 w-7 shrink-0 items-center justify-center rounded-lg border",
            accentStyles,
          )}
        >
          {icon}
        </span>
        <p className="min-w-0 text-[13px] font-semibold leading-tight text-gray-700 dark:text-zinc-200">
          {title}
        </p>
      </div>
      <p
        className={cn(
          "mt-2 font-semibold leading-tight tracking-tight text-gray-900 dark:text-zinc-100",
          compact ? "text-lg" : "text-xl",
        )}
      >
        {value}
      </p>
      {support && (
        <p className="mt-1.5 text-[11px] font-medium text-gray-500 dark:text-zinc-400">
          {support}
        </p>
      )}
    </div>
  );
}

function DevicePanel({
  device,
  reading,
}: {
  device: Device;
  reading?: DeviceReading;
}) {
  const severity = reading?.alert_severity as Severity | undefined;
  const config = severity ? SEVERITY_CONFIG[severity] : null;
  const threshold = getSafeDistanceThreshold(device);
  const waterSurfaceDistance = getWaterSurfaceDistance(reading);
  const averageReading = (a?: number, b?: number) => {
    if (a == null && b == null) return null;
    if (a == null) return b ?? null;
    if (b == null) return a;
    return (a + b) / 2;
  };
  const buildProbeDetails = (a?: number, b?: number, unit = "") => {
    if (a == null && b == null) return null;
    const probeA = a != null ? a.toFixed(2) : "--";
    const probeB = b != null ? b.toFixed(2) : "--";
    const delta =
      a != null && b != null
        ? ` • Δ ${Math.abs(a - b).toFixed(2)}${unit}`
        : "";
    return `A ${probeA}${unit} • B ${probeB}${unit}${delta}`;
  };

  const temperature = averageReading(
    reading?.temperature_bme,
    reading?.temperature_dht,
  );
  const humidity = averageReading(reading?.humidity_bme, reading?.humidity_dht);
  const temperatureDetails = buildProbeDetails(
    reading?.temperature_bme,
    reading?.temperature_dht,
    "°C",
  );
  const humidityDetails = buildProbeDetails(
    reading?.humidity_bme,
    reading?.humidity_dht,
    "%",
  );
  const isRaining = reading?.rain_detected ?? false;

  const { data: readingsHistory } = useQuery({
    queryKey: ["device-readings", device.device_id, "24h"],
    queryFn: () => deviceService.getReadings(device.device_id, 24),
    enabled: !!device.device_id,
    refetchInterval: 60000,
  });

  const chartData = useMemo(() => {
    return (
      readingsHistory
        ?.filter((r: DeviceReading) => getWaterSurfaceDistance(r) != null)
        .slice()
        .reverse()
        .map((r: DeviceReading) => ({
          time: new Date(r.timestamp).toLocaleTimeString([], {
            hour: "2-digit",
            minute: "2-digit",
          }),
          water_surface_distance: getWaterSurfaceDistance(r),
        })) ?? []
    );
  }, [readingsHistory]);

  return (
    <div className="space-y-4">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="font-semibold text-gray-900 dark:text-zinc-100">
            Current Conditions
          </h2>
          <p className="text-xs text-gray-500 dark:text-zinc-400">
            Live telemetry
          </p>
        </div>
        <div className="flex gap-1.5">
          {severity && (
            <Badge variant={config?.badgeVariant ?? "info"} dot>
              {severity}
            </Badge>
          )}
          <Badge variant={device.status === "active" ? "success" : "outline"}>
            {device.status}
          </Badge>
        </div>
      </div>

      <div className="space-y-2.5 rounded-2xl border border-gray-200/70 bg-white/40 p-2.5 backdrop-blur-sm dark:border-zinc-700/80 dark:bg-zinc-900/40">
        <DeviceMetricCard
          title="Water Surface Distance"
          value={
            waterSurfaceDistance != null
              ? `${waterSurfaceDistance.toFixed(2)} m`
              : "N/A"
          }
          icon={<Waves className="h-3.5 w-3.5" />}
          accent="blue"
          support="Lower distance = higher flood risk"
        />

        <DeviceMetricCard
          title="Temperature"
          value={temperature != null ? `${temperature.toFixed(2)}°C` : "N/A"}
          icon={<Thermometer className="h-3.5 w-3.5" />}
          accent="amber"
          support={temperatureDetails ?? undefined}
        />
        <DeviceMetricCard
          title="Humidity"
          value={humidity != null ? `${humidity.toFixed(2)}%` : "N/A"}
          icon={<Droplets className="h-3.5 w-3.5" />}
          accent="cyan"
          support={humidityDetails ?? undefined}
        />
        <div className="grid grid-cols-2 gap-2.5">
          <DeviceMetricCard
            title="Rain Detection"
            value={isRaining ? "Raining" : "Dry"}
            icon={<CloudRain className="h-3.5 w-3.5" />}
            accent={isRaining ? "blue" : "teal"}
            compact
          />
          <DeviceMetricCard
            title="Pressure"
            value={
              reading?.pressure != null
                ? `${reading.pressure.toFixed(2)} hPa`
                : "N/A"
            }
            icon={<Activity className="h-3.5 w-3.5" />}
            accent="violet"
            compact
          />
        </div>
      </div>

      {threshold != null &&
        waterSurfaceDistance != null &&
        waterSurfaceDistance < threshold && (
          <PanelAlert
            variant="warning"
            icon={<AlertTriangle className="h-4 w-4" />}
            title="Critical Distance Zone"
          >
            Water surface distance ({waterSurfaceDistance.toFixed(2)} m) is
            below the safe threshold ({threshold} m)
          </PanelAlert>
        )}

      {chartData.length > 1 && (
        <PanelSection
          title="24-Hour Trend"
          icon={<TrendingUp className="h-3.5 w-3.5" />}
        >
          <div className="h-44 w-full">
            <ResponsiveContainer width="100%" height="100%">
              <AreaChart
                data={chartData}
                margin={{ top: 5, right: 5, left: -20, bottom: 0 }}
              >
                <defs>
                  <linearGradient id="waterSurfaceDistance" x1="0" y1="0" x2="0" y2="1">
                    <stop offset="5%" stopColor="#3b82f6" stopOpacity={0.3} />
                    <stop offset="95%" stopColor="#3b82f6" stopOpacity={0} />
                  </linearGradient>
                </defs>
                <CartesianGrid strokeDasharray="3 3" stroke="#e5e7eb" />
                <XAxis
                  dataKey="time"
                  tick={{ fontSize: 10 }}
                  interval="preserveStartEnd"
                  stroke="#9ca3af"
                />
                <YAxis
                  tick={{ fontSize: 10 }}
                  domain={["auto", "auto"]}
                  stroke="#9ca3af"
                  tickFormatter={(v: number) => `${v} m`}
                />
                <Tooltip
                  contentStyle={{
                    backgroundColor: "white",
                    border: "1px solid #e5e7eb",
                    borderRadius: "6px",
                    fontSize: "12px",
                  }}
                  formatter={(value) => {
                    const numericValue =
                      typeof value === "number"
                        ? value
                        : typeof value === "string"
                          ? Number(value)
                          : Number.NaN;

                    return [
                      Number.isFinite(numericValue)
                        ? `${numericValue.toFixed(2)} m`
                        : "N/A",
                      "Water Surface Distance (m)",
                    ];
                  }}
                />
                {threshold != null && (
                  <ReferenceLine
                    y={threshold}
                    stroke="#ef4444"
                    strokeDasharray="5 5"
                    label={{
                      value: "Safe Threshold",
                      position: "right",
                      fontSize: 10,
                      fill: "#ef4444",
                    }}
                  />
                )}
                <Area
                  type="monotone"
                  dataKey="water_surface_distance"
                  stroke="#3b82f6"
                  strokeWidth={2}
                  fillOpacity={1}
                  fill="url(#waterSurfaceDistance)"
                />
              </AreaChart>
            </ResponsiveContainer>
          </div>
        </PanelSection>
      )}
    </div>
  );
}

function EmergencyPanel({ emergency }: { emergency: Emergency }) {
  const { user } = useAuth();
  const qc = useQueryClient();
  const [actionNote, setActionNote] = useState("");
  const [selectedTeamId, setSelectedTeamId] = useState("");
  const [selectedAuthorityId, setSelectedAuthorityId] = useState("");

  const isAuthority = hasRole(user, "responder");
  const isAdmin = hasRole(user, "responder_admin");
  const isSuperAdmin = hasRole(user, "admin");
  // Terminal states disable workflow actions to avoid offering stale mutations
  // after the incident is already closed or no longer actionable.
  const isTerminal = ["resolved", "expired", "cancelled"].includes(
    emergency.status,
  );
  const isPending = emergency.status === "pending";
  const isAccepted = emergency.status === "accepted";
  const statusColor = getStatusColor(emergency.status);

  const { data: myAuthority } = useQuery({
    queryKey: ["authority-mine"],
    queryFn: () => authorityService.getMine(),
    // Super admin can act across authorities, so a scoped "mine" lookup is unnecessary.
    enabled: isAdmin && !isSuperAdmin,
  });

  const { data: authorities } = useQuery({
    queryKey: ["authorities"],
    queryFn: authorityService.list,
    enabled: isSuperAdmin,
  });

  const { data: allTeams } = useQuery({
    queryKey: ["teams"],
    queryFn: teamService.list,
    // Team operations are only exposed in admin workflows.
    enabled: isAdmin,
  });

  const myTeams = allTeams?.filter(
    // Super admin can assign any team; responder_admin is constrained to their authority.
    (t) => isSuperAdmin || t.authority_id === myAuthority?.id,
  );
  const isMyAuthority =
    emergency.authority_id &&
    (isSuperAdmin ||
      (myAuthority && emergency.authority_id === myAuthority.id));

  const onSuccess = () => {
    // Keep list and detail views coherent after every transition mutation.
    qc.invalidateQueries({ queryKey: ["emergencies"] });
    qc.invalidateQueries({ queryKey: ["emergency", emergency.id] });
  };

  const acceptAsAuthority = useMutation({
    mutationFn: () => {
      const authorityIdForAccept = isSuperAdmin
        ? selectedAuthorityId
        : myAuthority?.id;
      if (!authorityIdForAccept) {
        return Promise.reject(new Error("authority_id is required"));
      }
      return emergencyService.acceptAsAuthority(
        emergency.id,
        authorityIdForAccept,
      );
    },
    onSuccess,
  });

  const assignTeam = useMutation({
    mutationFn: () => emergencyService.assignTeam(emergency.id, selectedTeamId),
    onSuccess: async () => {
      const trimmed = actionNote.trim();
      if (trimmed) {
        await emergencyService.addNote(emergency.id, trimmed);
        setActionNote("");
      }
      onSuccess();
      setSelectedTeamId("");
    },
  });

  const cancelAcceptance = useMutation({
    mutationFn: () => emergencyService.cancelAcceptance(emergency.id),
    onSuccess,
  });

  const resolve = useMutation({
    mutationFn: () => emergencyService.resolve(emergency.id),
    onSuccess,
  });

  // Get workflow step
  const isAssigned = emergency.status === "assigned";
  const isDispatched = emergency.status === "dispatched";

  const [rejectReason, setRejectReason] = useState("");
  const [showRejectForm, setShowRejectForm] = useState(false);
  const actionTeamId =
    // Prefer pending assignment first, then accepted, then first available entry.
    // This matches workflow intent when multiple team assignments exist.
    emergency.team_assignments?.find((ta) => ta.status === "pending")?.team_id ||
    emergency.team_assignments?.find((ta) => ta.status === "accepted")?.team_id ||
    emergency.team_assignments?.[0]?.team_id ||
    "";

  const teamAccept = useMutation({
    mutationFn: () => {
      if (!actionTeamId) {
        return Promise.reject(new Error("No assigned team found for this emergency"));
      }
      return emergencyService.teamAccept(emergency.id, actionTeamId);
    },
    onSuccess,
  });
  const teamReject = useMutation({
    mutationFn: () => {
      if (!actionTeamId) {
        return Promise.reject(new Error("No assigned team found for this emergency"));
      }
      return emergencyService.teamReject(emergency.id, actionTeamId, rejectReason);
    },
    onSuccess: () => {
      setRejectReason("");
      setShowRejectForm(false);
      onSuccess();
    },
  });

  return (
    <div className="space-y-4">
      {/* Header */}
      <div className="flex items-start justify-between gap-3">
        <div className="flex-1 min-w-0">
          <h2 className="font-semibold text-gray-900 dark:text-zinc-100">
            {EMERGENCY_TYPE_LABELS[emergency.type]}
          </h2>
          <div className="mt-1 flex items-center gap-2">
            <Badge variant={statusColor as BadgeVariant} dot>
              {STATUS_LABELS[emergency.status]}
            </Badge>
            {emergency.priority === "critical" && (
              <Badge variant="alert" className="text-[10px]">
                Critical Priority
              </Badge>
            )}
          </div>
        </div>
        <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-lg bg-gray-100 dark:bg-zinc-800">
          <Users className="h-5 w-5 text-gray-600 dark:text-zinc-400" />
        </div>
      </div>

      {/* Key Stats */}
      <div className="grid grid-cols-2 gap-2">
        <PanelStat
          label="People Affected"
          value={`${emergency.number_of_people}`}
          icon={<Users className="h-4 w-4 text-primary-500" />}
        />
        <PanelStat
          label="Time Elapsed"
          value={formatRelativeTime(emergency.created_at)}
          icon={<Clock className="h-4 w-4 text-gray-400" />}
        />
        <PanelStat
          label="Location"
          value={formatCoordinate(
            emergency.location.latitude,
            emergency.location.longitude,
          )}
          icon={<MapPin className="h-4 w-4 text-gray-400" />}
        />
      </div>

      {/* Authority Banner */}
      {isPending ? (
        <PanelAlert
          variant="warning"
          icon={<AlertCircle className="h-4 w-4" />}
          title="Awaiting Response"
        >
          This emergency has not been accepted by any authority yet.
        </PanelAlert>
      ) : isMyAuthority ? (
        <PanelAlert
          variant="success"
          icon={<Building2 className="h-4 w-4" />}
          title="Your Authority"
        >
          Accepted by {myAuthority?.name || "your authority"}
        </PanelAlert>
      ) : emergency.authority_id ? (
        <PanelAlert
          variant="info"
          icon={<Shield className="h-4 w-4" />}
          title="Assigned to Another Authority"
        >
          This emergency is being handled by another authority.
        </PanelAlert>
      ) : null}

      {/* Message */}
      {emergency.message && (
        <div className="rounded-lg bg-gray-50 p-3 dark:bg-zinc-800">
          <p className="text-xs text-gray-500 dark:text-zinc-400">Message</p>
          <p className="mt-1 text-sm text-gray-700 dark:text-zinc-300 italic">
            &ldquo;{emergency.message}&rdquo;
          </p>
        </div>
      )}

      {/* Action Steps */}
      {!isTerminal && isAuthority && (
        <PanelSection
          title="Response Workflow"
          icon={<Activity className="h-3.5 w-3.5" />}
        >
          <div className="space-y-3">
            {/* Step 1: Accept for Authority */}
            {isAdmin && isPending && (
              <div className="rounded-lg border border-primary-200 bg-primary-50 p-3 dark:border-primary-800 dark:bg-primary-900/20">
                <div className="flex items-center gap-2 mb-2">
                  <div className="flex h-5 w-5 items-center justify-center rounded-full bg-primary-600 text-[10px] font-bold text-white">
                    1
                  </div>
                  <p className="text-sm font-medium text-primary-900 dark:text-primary-100">
                    Accept for Authority
                  </p>
                </div>
                <p className="text-xs text-primary-700 dark:text-primary-300 mb-2">
                  {isSuperAdmin
                    ? "Select authority"
                    : myAuthority?.name || "Your Authority"}
                </p>
                {isSuperAdmin && (
                  <Select
                    value={selectedAuthorityId}
                    onChange={(e) => setSelectedAuthorityId(e.target.value)}
                    className="h-8 text-xs mb-2"
                  >
                    <option value="">Select an authority...</option>
                    {authorities?.map((auth) => (
                      <option key={auth.id} value={auth.id}>
                        {auth.name}
                      </option>
                    ))}
                  </Select>
                )}
                <Button
                  size="sm"
                  className="w-full bg-primary-600 hover:bg-primary-700"
                  onClick={() => acceptAsAuthority.mutate()}
                  disabled={
                    acceptAsAuthority.isPending ||
                    (isSuperAdmin ? !selectedAuthorityId : !myAuthority)
                  }
                >
                  {acceptAsAuthority.isPending ? (
                    <Loader2 className="h-3.5 w-3.5 animate-spin mr-1" />
                  ) : (
                    <Check className="h-3.5 w-3.5 mr-1" />
                  )}
                  Accept Emergency
                </Button>
              </div>
            )}

            {/* Step 2: Assign Team */}
            {isAdmin &&
              (isAccepted || isAssigned || isDispatched) &&
              isMyAuthority && (
              <div className="rounded-lg border border-warning-200 bg-warning-50 p-3 dark:border-warning-800 dark:bg-warning-900/20">
                <div className="flex items-center gap-2 mb-2">
                  <div className="flex h-5 w-5 items-center justify-center rounded-full bg-warning-600 text-[10px] font-bold text-white">
                    2
                  </div>
                  <p className="text-sm font-medium text-warning-900 dark:text-warning-100">
                    {isAccepted
                      ? "Assign Response Team"
                      : "Assign Additional Team"}
                  </p>
                </div>
                <Select
                  value={selectedTeamId}
                  onChange={(e) => setSelectedTeamId(e.target.value)}
                  className="h-8 text-xs mb-2"
                >
                  <option value="">Select a team...</option>
                  {myTeams
                    ?.filter(
                      (t) =>
                        !emergency.team_assignments?.some(
                          (ta) => ta.team_id === t.id,
                        ),
                    )
                    .map((t) => (
                      <option key={t.id} value={t.id}>
                        {t.name} ({t.member_count} members)
                      </option>
                    ))}
                </Select>
                <div className="flex gap-2">
                  <Button
                    size="sm"
                    className="flex-1 bg-warning-600 hover:bg-warning-700"
                    onClick={() => assignTeam.mutate()}
                    disabled={!selectedTeamId || assignTeam.isPending}
                  >
                    {assignTeam.isPending ? (
                      <Loader2 className="h-3.5 w-3.5 animate-spin mr-1" />
                    ) : (
                      <UserPlus className="h-3.5 w-3.5 mr-1" />
                    )}
                    Assign
                  </Button>
                  {isAccepted && (
                    <Button
                      size="sm"
                      variant="outline"
                      className="border-alert-300 text-alert-600"
                      onClick={() => {
                        if (confirm("Cancel acceptance?"))
                          cancelAcceptance.mutate();
                      }}
                      disabled={cancelAcceptance.isPending}
                    >
                      {cancelAcceptance.isPending ? (
                        <Loader2 className="h-3.5 w-3.5 animate-spin" />
                      ) : (
                        <X className="h-3.5 w-3.5" />
                      )}
                    </Button>
                  )}
                </div>
                <label className="text-[10px] font-medium uppercase tracking-wide text-warning-700 dark:text-warning-200">
                  Optional responder note
                </label>
                <textarea
                  value={actionNote}
                  onChange={(e) => setActionNote(e.target.value)}
                  placeholder="e.g. Prepare pumps, coordinate with local police"
                  className="min-h-[64px] w-full rounded-md border border-warning-200 bg-white p-2 text-xs text-warning-900 placeholder:text-warning-400 focus:outline-none focus:ring-2 focus:ring-warning-500 dark:border-warning-800 dark:bg-zinc-900 dark:text-warning-100"
                />
              </div>
            )}

            {/* Step 3: Team Lead Accept/Reject Assignment (responder only) */}
            {isAssigned && isAuthority && !isAdmin && !isSuperAdmin && (
              <div className="rounded-lg border border-info-200 bg-info-50 p-3 dark:border-info-800 dark:bg-info-900/20">
                <div className="flex items-center gap-2 mb-2">
                  <div className="flex h-5 w-5 items-center justify-center rounded-full bg-info-600 text-[10px] font-bold text-white">
                    3
                  </div>
                  <p className="text-sm font-medium text-info-900 dark:text-info-100">
                    Team Assignment
                  </p>
                </div>
                <p className="text-xs text-info-700 dark:text-info-300 mb-2">
                  {(emergency.team_assignments?.length ?? 0) > 0
                    ? `Assigned to ${emergency.team_assignments!.map((ta) => ta.team_name || "Team").join(", ")}`
                    : "Awaiting team lead acceptance"}
                </p>
                {!showRejectForm ? (
                  <div className="flex gap-2">
                    <Button
                      size="sm"
                      className="flex-1 bg-info-600 hover:bg-info-700"
                      onClick={() => teamAccept.mutate()}
                      disabled={teamAccept.isPending}
                    >
                      {teamAccept.isPending ? (
                        <Loader2 className="h-3.5 w-3.5 animate-spin mr-1" />
                      ) : (
                        <Check className="h-3.5 w-3.5 mr-1" />
                      )}
                      Accept & Dispatch
                    </Button>
                    <Button
                      size="sm"
                      variant="outline"
                      className="border-alert-300 text-alert-600"
                      onClick={() => setShowRejectForm(true)}
                    >
                      <X className="h-3.5 w-3.5 mr-1" /> Reject
                    </Button>
                  </div>
                ) : (
                  <div className="space-y-2">
                    <textarea
                      value={rejectReason}
                      onChange={(e) => setRejectReason(e.target.value)}
                      placeholder="Reason for rejecting (required)"
                      className="min-h-[48px] w-full rounded-md border border-alert-200 bg-white p-2 text-xs dark:border-zinc-800 dark:bg-zinc-900"
                    />
                    <div className="flex gap-2">
                      <Button
                        size="sm"
                        variant="outline"
                        className="flex-1 border-alert-300 text-alert-600"
                        onClick={() => teamReject.mutate()}
                        disabled={teamReject.isPending || !rejectReason.trim()}
                      >
                        {teamReject.isPending ? (
                          <Loader2 className="h-3.5 w-3.5 animate-spin mr-1" />
                        ) : (
                          <X className="h-3.5 w-3.5 mr-1" />
                        )}
                        Confirm Reject
                      </Button>
                      <Button
                        size="sm"
                        variant="outline"
                        onClick={() => {
                          setShowRejectForm(false);
                          setRejectReason("");
                        }}
                      >
                        Cancel
                      </Button>
                    </div>
                  </div>
                )}
              </div>
            )}

            {/* Step 4-5: Dispatched → Resolve (team lead only) */}
            {isDispatched && isAuthority && !isAdmin && !isSuperAdmin && (
              <div className="space-y-2">
                <Button
                  size="sm"
                  variant="outline"
                  onClick={() => resolve.mutate()}
                  disabled={resolve.isPending}
                  className="w-full border-success-300 text-success-700 hover:bg-success-50"
                >
                  {resolve.isPending ? (
                    <Loader2 className="h-3.5 w-3.5 animate-spin mr-1" />
                  ) : (
                    <CheckCircle className="h-3.5 w-3.5 mr-1" />
                  )}
                  Resolve Emergency
                </Button>
              </div>
            )}

            <div className="pt-2 border-t border-gray-100 dark:border-zinc-800 text-[11px] text-gray-500 dark:text-zinc-400">
              Responder notes can be added during team assignment.
            </div>
          </div>
        </PanelSection>
      )}

      {/* Terminal State */}
      {isTerminal && (
        <PanelAlert
          variant={emergency.status === "resolved" ? "success" : "info"}
          icon={
            emergency.status === "resolved" ? (
              <CheckCircle className="h-4 w-4" />
            ) : (
              <AlertCircle className="h-4 w-4" />
            )
          }
          title={
            emergency.status === "resolved"
              ? "Emergency Resolved"
              : `Status: ${emergency.status}`
          }
        >
          {emergency.status === "resolved"
            ? "This emergency has been successfully resolved."
            : `This emergency is ${emergency.status}.`}
        </PanelAlert>
      )}

      {/* Link to Full */}
      <Link
        to={`/emergencies/${emergency.id}`}
        className="flex items-center justify-center gap-1.5 rounded-lg border border-gray-200 p-2 text-xs font-medium text-primary-600 transition-colors hover:bg-primary-50 dark:border-zinc-700 dark:hover:bg-primary-900/10"
      >
        <ExternalLink className="h-3 w-3" />
        View full details & timeline
      </Link>
    </div>
  );
}

function DetailPanel({
  selected,
  readings,
  emergencies,
  onClose,
}: {
  selected: SelectedItem;
  readings: Record<string, DeviceReading>;
  emergencies: Record<string, Emergency>;
  onClose: () => void;
}) {
  const emergencyId = selected.type === "emergency" ? selected.id : undefined;
  const liveEmergency = emergencyId ? emergencies[emergencyId] : null;

  const { data: apiEmergency } = useQuery({
    queryKey: ["emergency", emergencyId],
    queryFn: () => emergencyService.get(emergencyId!),
    enabled: !!emergencyId && !liveEmergency,
    refetchInterval: !liveEmergency ? 5000 : false,
  });

  const emergency = liveEmergency ?? apiEmergency;

  if (selected.type === "device") {
    const device = selected.data;
    const reading = readings[device.device_id];
    return (
      <Panel
        title="Device Details"
        subtitle={device.device_id}
        onClose={onClose}
        width="md"
        loading={false}
      >
        <DevicePanel device={device} reading={reading} />
      </Panel>
    );
  }

  return (
    <Panel
      title="Emergency Response"
      subtitle={
        emergency ? EMERGENCY_TYPE_LABELS[emergency.type] : "Loading..."
      }
      onClose={onClose}
      width="lg"
      loading={!emergency}
    >
      {emergency && <EmergencyPanel emergency={emergency} />}
    </Panel>
  );
}

export default function MapPage() {
  const mapRef = useRef<MapRef>(null);
  const { dark } = useTheme();
  const { user, refreshUser } = useAuth();
  const location = useLocation();
  const [selected, setSelected] = useState<SelectedItem | null>(null);
  const [filter, setFilter] = useState<MapFilter>("all");
  const [userLocation, setUserLocation] = useState<{
    latitude: number;
    longitude: number;
  } | null>(null);
  const [locationMode, setLocationMode] = useState<"gps" | "manual" | "default">("default");
  const [manualOpen, setManualOpen] = useState(false);
  const [manualPin, setManualPin] = useState<{
    latitude: number;
    longitude: number;
  } | null>(null);
  const [manualError, setManualError] = useState("");

  const isAdmin = hasRole(user, "responder_admin");
  const isSuperAdmin = hasRole(user, "admin");
  const persistedLocation = useMemo(
    () =>
      user?.latitude != null && user?.longitude != null
        ? { latitude: user.latitude, longitude: user.longitude }
        : null,
    [user?.latitude, user?.longitude],
  );

  const { data: devices } = useQuery({
    queryKey: ["devices"],
    queryFn: deviceService.list,
    refetchInterval: 60000,
  });

  // Fetch teams for responder admin (to show team locations)
  const { data: myTeams } = useQuery({
    queryKey: ["teams", "mine"],
    queryFn: teamService.getMine,
    enabled: isAdmin && !isSuperAdmin,
  });

  // Fetch all authorities for admin
  const { data: authorities } = useQuery({
    queryKey: ["authorities"],
    queryFn: authorityService.list,
    enabled: isSuperAdmin,
  });

  const readings = useDeviceReadingsRealtime();
  const emergencies = useAllEmergenciesRealtime();
  const emergencyList = Object.entries(emergencies);

  const alertCount = useMemo(
    () => Object.values(readings).filter((r) => r.alert_severity).length,
    [readings],
  );

  const counts = useMemo(
    () => ({
      all: (devices?.length || 0) + emergencyList.length,
      devices: devices?.length || 0,
      emergencies: emergencyList.length,
      alerts: alertCount,
    }),
    [devices?.length, emergencyList.length, alertCount],
  );

  const isEmergencyVisible = () => filter === "all" || filter === "emergencies";

  const externalFocusLocation = useMemo(() => {
    const state = location.state as
      | {
          focusLocation?: { latitude?: number; longitude?: number };
        }
      | undefined;

    const stateLat = state?.focusLocation?.latitude;
    const stateLng = state?.focusLocation?.longitude;
    if (stateLat != null && stateLng != null) {
      return { latitude: stateLat, longitude: stateLng };
    }

    // Accept both navigation state and query params so deep links and in-app
    // "focus this location" actions resolve through the same center logic.
    const params = new URLSearchParams(location.search);
    const latRaw = params.get("lat") ?? params.get("focusLat");
    const lngRaw = params.get("lng") ?? params.get("focusLng");

    if (latRaw == null || lngRaw == null) {
      return null;
    }

    const qLat = Number(latRaw);
    const qLng = Number(lngRaw);

    if (Number.isFinite(qLat) && Number.isFinite(qLng)) {
      return { latitude: qLat, longitude: qLng };
    }

    return null;
  }, [location.search, location.state]);

  const initialMapCenter = useMemo(() => {
    // Priority: explicit focus target > user's saved/manual location > app default.
    // This prevents persisted location from overriding a deliberate deep-link target.
    if (externalFocusLocation) {
      return {
        longitude: externalFocusLocation.longitude,
        latitude: externalFocusLocation.latitude,
        zoom: 14,
      };
    }

    if (persistedLocation) {
      return {
        longitude: persistedLocation.longitude,
        latitude: persistedLocation.latitude,
        zoom: 14,
      };
    }

    return {
      longitude: DEFAULT_CENTER.lng,
      latitude: DEFAULT_CENTER.lat,
      zoom: DEFAULT_ZOOM,
    };
  }, [externalFocusLocation, persistedLocation]);

  const requestCurrentLocation = useCallback((shouldFly: boolean) => {
    // Saved profile location is the deterministic fallback when live GPS is
    // unavailable; otherwise fall back to app defaults.
    const fallbackLocation = persistedLocation || {
      latitude: DEFAULT_CENTER.lat,
      longitude: DEFAULT_CENTER.lng,
    };

    if (!navigator.geolocation) {
      // Browsers without geolocation still get a usable map centered on saved/default coords.
      setLocationMode(persistedLocation ? "manual" : "default");
      setUserLocation(persistedLocation);
      setManualPin((current) => current || fallbackLocation);
      setManualOpen(!persistedLocation);
      if (shouldFly) {
        mapRef.current?.flyTo({
          center: [fallbackLocation.longitude, fallbackLocation.latitude],
          zoom: DEFAULT_ZOOM,
        });
      }
      return;
    }

    navigator.geolocation.getCurrentPosition(
      (pos) => {
        const nextLocation = {
          latitude: pos.coords.latitude,
          longitude: pos.coords.longitude,
        };

        setUserLocation(nextLocation);
        setLocationMode("gps");

        if (shouldFly) {
          mapRef.current?.flyTo({
            center: [nextLocation.longitude, nextLocation.latitude],
            zoom: 14,
          });
        }
      },
      () => {
        // Permission denied / timeout follows the same fallback path to keep UX deterministic.
        setLocationMode(persistedLocation ? "manual" : "default");
        setUserLocation(persistedLocation);
        setManualPin((current) => current || fallbackLocation);
        setManualOpen(!persistedLocation);

        if (shouldFly) {
          mapRef.current?.flyTo({
            center: [fallbackLocation.longitude, fallbackLocation.latitude],
            zoom: DEFAULT_ZOOM,
          });
        }
      },
      {
        enableHighAccuracy: true,
        timeout: 10000,
        maximumAge: 0,
      },
    );
  }, [persistedLocation]);

  useEffect(() => {
    if (persistedLocation) {
      // Persisted profile coordinates represent an explicit user choice, so they
      // win over ad-hoc GPS samples on initial hydration.
      setUserLocation(persistedLocation);
      setManualPin((current) => current || persistedLocation);
      setLocationMode("manual");
      return;
    }

    requestCurrentLocation(false);
  }, [persistedLocation, requestCurrentLocation]);

  useEffect(() => {
    if (!mapRef.current || externalFocusLocation || !persistedLocation) return;

    // Re-entering the route should re-center on saved location unless a stronger
    // external focus target (deep link/navigation state) is active.
    mapRef.current.flyTo({
      center: [persistedLocation.longitude, persistedLocation.latitude],
      zoom: 14,
    });
  }, [externalFocusLocation, persistedLocation, location.key]);

  const handleRecenter = useCallback(() => {
    requestCurrentLocation(true);
  }, [requestCurrentLocation]);

  const openManualPicker = useCallback(() => {
    setManualError("");
    setManualPin((current) => {
      if (current) return current;

      // Seed from visible center so "set location" starts where the user is
      // currently inspecting, not from a distant default.
      const center = mapRef.current?.getMap().getCenter();
      if (center) {
        return {
          latitude: center.lat,
          longitude: center.lng,
        };
      }

      return userLocation || {
        latitude: DEFAULT_CENTER.lat,
        longitude: DEFAULT_CENTER.lng,
      };
    });
    setManualOpen(true);
  }, [userLocation]);

  const handleMapClick = useCallback(
    (event: { lngLat: { lat: number; lng: number } }) => {
      // Any map click exits existing detail selection to avoid stale side panels
      // when the user pivots to spatial exploration.
      setSelected(null);

      if (!manualOpen) return;

      setManualPin({
        latitude: event.lngLat.lat,
        longitude: event.lngLat.lng,
      });
      setManualError("");
    },
    [manualOpen],
  );

  const handleManualLocationSave = useCallback(async () => {
    if (!manualPin) {
      setManualError("Drop a pin on the map first.");
      return;
    }

    const { latitude, longitude } = manualPin;

    if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) {
      setManualError("Pin location is invalid.");
      return;
    }

    if (latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) {
      setManualError("Latitude must be -90 to 90, longitude must be -180 to 180.");
      return;
    }

    setManualError("");
    setUserLocation({ latitude, longitude });
    setLocationMode("manual");
    setManualOpen(false);

    mapRef.current?.flyTo({
      center: [longitude, latitude],
      zoom: 14,
    });

    try {
      // Persist manual pin so nearby-alert calculations remain stable across sessions.
      await userService.updateLocation(latitude, longitude);
      await refreshUser();
    } catch (error) {
      console.error("Failed to save manual location:", error);
    }
  }, [manualPin, refreshUser]);

  const flyToDevice = useCallback(
    (deviceId: string) => {
      const device = devices?.find((d) => d.device_id === deviceId);
      if (device) {
        mapRef.current?.flyTo({
          center: [device.location.longitude, device.location.latitude],
          zoom: 15,
        });
        setSelected({ type: "device", data: device });
      }
    },
    [devices],
  );

  const precipSource = {
    type: "raster" as const,
    // Keep tile URL anchored to API base so staging/prod environments switch
    // overlays automatically with the same frontend build.
    tiles: [`${API_BASE_URL}/api/v1/weather/tiles/precipitation/{z}/{x}/{y}`],
    tileSize: 256,
  };

  const mapStyle = dark
    ? "mapbox://styles/mapbox/dark-v11"
    : "mapbox://styles/mapbox/light-v11";

  return (
    <div className="relative -m-3 -mb-20 h-[calc(100dvh-3.5rem-5rem)] sm:-m-4 sm:-mb-4 sm:h-[calc(100dvh-4rem)] md:-m-6 md:-mb-6 md:h-[calc(100dvh-4rem)]">
      <MapGL
        ref={mapRef}
        // Recreate map instance on theme switch to guarantee style-controlled
        // layers/icons update consistently across Mapbox style boundaries.
        key={dark ? "dark" : "light"}
        initialViewState={{
          longitude: initialMapCenter.longitude,
          latitude: initialMapCenter.latitude,
          zoom: initialMapCenter.zoom,
        }}
        mapboxAccessToken={MAPBOX_TOKEN}
        mapStyle={mapStyle}
        style={{ width: "100%", height: "100%" }}
        onClick={handleMapClick}
      >
        <NavigationControl position="bottom-right" />

        <Source id="precip" {...precipSource}>
          <Layer
            id="precip-layer"
            type="raster"
            paint={{ "raster-opacity": 0.6 }}
          />
        </Source>

        {devices?.map((device) => (
          <DeviceMarker
            key={device.id}
            device={device}
            reading={readings[device.device_id]}
            onClick={() => setSelected({ type: "device", data: device })}
            isSelected={
              selected?.type === "device" && selected.data.id === device.id
            }
          />
        ))}

        {isEmergencyVisible() &&
          emergencyList.map(([id, em]) => (
            <EmergencyMarker
              key={id}
              emergency={em}
              onClick={() => setSelected({ type: "emergency", id })}
              isSelected={selected?.type === "emergency" && selected.id === id}
            />
          ))}

        {/* Team locations for responder admin */}
        {isAdmin &&
          !isSuperAdmin &&
          myTeams?.map((team) => (
            <TeamMarker
              key={team.id}
              team={team}
              onClick={() => {
                // Fly to team location
                if (team.center_latitude != null && team.center_longitude != null) {
                  mapRef.current?.flyTo({
                    center: [team.center_longitude, team.center_latitude],
                    zoom: 14,
                  });
                }
              }}
              isSelected={false}
            />
          ))}

        {/* Authority locations for admin */}
        {isSuperAdmin &&
          authorities?.map((authority) => (
            <AuthorityMarker
              key={authority.id}
              authority={authority}
              onClick={() => {
                // Fly to authority location
                if (
                  authority.center_latitude != null &&
                  authority.center_longitude != null
                ) {
                  mapRef.current?.flyTo({
                    center: [
                      authority.center_longitude,
                      authority.center_latitude,
                    ],
                    zoom: 13,
                  });
                }
              }}
              isSelected={false}
            />
          ))}

        {userLocation && (
          <Marker
            longitude={userLocation.longitude}
            latitude={userLocation.latitude}
            anchor="center"
          >
            {/* Keep user marker visible regardless of device/emergency filters. */}
            <div className="relative flex items-center justify-center">
              <span className="absolute h-10 w-10 rounded-full bg-info-500/30 animate-ping" />
              <div className="relative z-10 flex h-4 w-4 items-center justify-center rounded-full border-2 border-white bg-info-500 shadow-lg" />
            </div>
          </Marker>
        )}

        {manualOpen && manualPin && (
          <Marker
            longitude={manualPin.longitude}
            latitude={manualPin.latitude}
            anchor="bottom"
          >
            {/* Temporary pin previews unsaved manual location before persistence. */}
            <div className="relative flex flex-col items-center">
              <span className="absolute top-1 h-8 w-8 rounded-full bg-warning-400/30 animate-ping" />
              <MapPin className="relative z-10 h-8 w-8 text-warning-600 drop-shadow" />
            </div>
          </Marker>
        )}
      </MapGL>

      <MapFilterBar value={filter} onChange={setFilter} counts={counts} />
      {devices && <AlertBar readings={readings} onAlertClick={flyToDevice} />}
      <MapLegend />

      <button
        onClick={handleRecenter}
        className="absolute bottom-20 right-4 z-10 flex h-9 w-9 items-center justify-center rounded-full bg-white shadow-lg transition-transform hover:scale-105 sm:bottom-6 sm:right-16 sm:h-10 sm:w-10"
        aria-label="Recenter map"
        title="Recenter map"
      >
        <MapPin className="h-4 w-4 text-gray-600 sm:h-5 sm:w-5" />
      </button>

      <div className="absolute bottom-20 right-16 z-10 rounded-full bg-white/95 px-2.5 py-1 text-[10px] font-semibold uppercase tracking-wide text-gray-600 shadow sm:bottom-6 sm:right-28 sm:text-[11px]">
        {locationMode === "gps"
          ? "GPS"
          : locationMode === "manual"
            ? "Manual"
            : "Default"}
      </div>

      <button
        onClick={() => {
          if (manualOpen) {
            setManualOpen(false);
            return;
          }
          // Opening picker seeds the pin from map center/user fallback.
          openManualPicker();
        }}
        className="absolute bottom-20 right-36 z-10 rounded-full bg-white px-3 py-1.5 text-[10px] font-semibold uppercase tracking-wide text-gray-700 shadow sm:bottom-6 sm:right-44 sm:text-[11px]"
      >
        {manualOpen ? "Close Picker" : "Set Location"}
      </button>

      {manualOpen && (
        <div className="absolute bottom-32 right-4 z-20 w-64 rounded-xl border border-gray-200 bg-white p-3 shadow-xl sm:bottom-16 sm:right-4">
          <p className="text-xs font-semibold text-gray-800">Pin Your Location</p>
          <p className="mt-1 text-[11px] text-gray-500">
            Click anywhere on the map to drop a pin, then save it.
          </p>

          {manualPin ? (
            <div className="mt-2 rounded-md border border-gray-200 bg-gray-50 px-2.5 py-2 text-[11px] text-gray-700">
              {manualPin.latitude.toFixed(6)}, {manualPin.longitude.toFixed(6)}
            </div>
          ) : (
            <div className="mt-2 rounded-md border border-dashed border-gray-300 px-2.5 py-2 text-[11px] text-gray-500">
              No pin selected yet.
            </div>
          )}

          {manualError && (
            <p className="mt-2 text-[11px] text-alert-600">{manualError}</p>
          )}

          <div className="mt-3 flex items-center gap-2">
            <Button
              size="sm"
              className="flex-1"
              onClick={handleManualLocationSave}
              disabled={!manualPin}
            >
              Save Location
            </Button>
            <Button size="sm" variant="outline" onClick={() => setManualOpen(false)}>
              Close
            </Button>
          </div>
        </div>
      )}

      {selected && (
        <DetailPanel
          selected={selected}
          readings={readings}
          emergencies={emergencies}
          onClose={() => setSelected(null)}
        />
      )}
    </div>
  );
}
