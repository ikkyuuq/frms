import { useEffect, useMemo, useRef, useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { Link } from "react-router";
import { deviceService } from "@/services/device";
import { emergencyService } from "@/services/emergency";
import { authorityService } from "@/services/authority";
import { useDeviceReadingsRealtime } from "@/hooks/use-realtime";
import { useAuth } from "@/hooks/use-auth";
import { hasRole } from "@/types/user";
import type { DeviceReading } from "@/types/device";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Skeleton } from "@/components/ui/skeleton";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { Select } from "@/components/ui/select";
import { Input } from "@/components/ui/input";
import { Button, buttonVariants } from "@/components/ui/button";
import {
  formatRelativeTime,
  getSeverityColor,
  getStatusColor,
} from "@/lib/utils";
import { EMERGENCY_TYPE_LABELS, STATUS_LABELS } from "@/types/emergency";
import type { EmergencyStatus } from "@/types/emergency";
import type { BadgeVariant } from "@/components/ui/badge";
import {
  Activity,
  AlertCircle,
  AlertTriangle,
  CheckCircle,
  CloudSun,
  Compass,
  Download,
  Info,
  MapPin,
  Radio,
  Shield,
  TrendingDown,
  TrendingUp,
  Waves,
} from "lucide-react";
import {
  Area,
  CartesianGrid,
  ComposedChart,
  Legend,
  Line,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from "recharts";

type ScopeSource = "global" | "authority" | "user" | "none";
type StatusFilter = "all" | "active" | "inactive" | "maintenance";
type SeverityFilter = "all" | "critical" | "danger" | "info";
type TrendView = "water" | "temperature_humidity" | "pressure" | "combined";
type RangePreset = "daily" | "monthly" | "custom";

type TrendChartPoint = {
  timestamp: string;
  time: string;
  sample_count: number;
  water_surface_distance: number | null;
  pressure: number | null;
  temperature_a: number | null;
  temperature_b: number | null;
  humidity_a: number | null;
  humidity_b: number | null;
  temperature_avg: number | null;
  humidity_avg: number | null;
};

const MAX_SLICE_SAMPLES = 1000;

const TREND_VIEW_OPTIONS = [
  { value: "water" as TrendView, label: "Water" },
  { value: "temperature_humidity" as TrendView, label: "Temp + Humidity" },
  { value: "pressure" as TrendView, label: "Pressure" },
  { value: "combined" as TrendView, label: "Combined" },
];

const RANGE_PRESET_OPTIONS = [
  { value: "daily" as RangePreset, label: "Daily" },
  { value: "monthly" as RangePreset, label: "Monthly" },
  { value: "custom" as RangePreset, label: "Custom Range" },
];

const TIME_SLICE_OPTIONS = [
  { value: 1, label: "1 min" },
  { value: 5, label: "5 min" },
  { value: 15, label: "15 min" },
  { value: 30, label: "30 min" },
  { value: 60, label: "60 min" },
];

const TREND_METRIC_META: Record<
  string,
  { label: string; unit: string; decimals: number }
> = {
  water_surface_distance: {
    label: "Water Surface Distance",
    unit: "m",
    decimals: 2,
  },
  pressure: { label: "Pressure", unit: "hPa", decimals: 2 },
  temperature_a: { label: "Temperature Sensor A", unit: "°C", decimals: 2 },
  temperature_b: { label: "Temperature Sensor B", unit: "°C", decimals: 2 },
  humidity_a: { label: "Humidity Sensor A", unit: "%", decimals: 2 },
  humidity_b: { label: "Humidity Sensor B", unit: "%", decimals: 2 },
  temperature_avg: { label: "Temperature Avg", unit: "°C", decimals: 2 },
  humidity_avg: { label: "Humidity Avg", unit: "%", decimals: 2 },
};

const SEVERITY_ORDER: Record<string, number> = {
  critical: 3,
  danger: 2,
  info: 1,
};

function getSeverityRank(severity?: string) {
  if (!severity) return 0;
  return SEVERITY_ORDER[severity] ?? 0;
}

function getWaterSurfaceDistance(reading?: {
  water_surface_distance?: number;
  water_level?: number;
}) {
  // Support legacy `water_level` while backend payloads converge on
  // `water_surface_distance`.
  return reading?.water_surface_distance ?? reading?.water_level;
}

function isFiniteNumber(value: number | null | undefined): value is number {
  return typeof value === "number" && Number.isFinite(value);
}

function averageValues(values: Array<number | null>): number | null {
  const valid = values.filter(isFiniteNumber);
  if (valid.length === 0) return null;
  return valid.reduce((sum, value) => sum + value, 0) / valid.length;
}

function toDatetimeLocalValue(date: Date) {
  const offsetMs = date.getTimezoneOffset() * 60 * 1000;
  return new Date(date.getTime() - offsetMs).toISOString().slice(0, 16);
}

function parseDatetimeLocal(value: string) {
  if (!value) return null;
  // Browser parses `datetime-local` in local timezone; keep this behavior so
  // operators reason in wall-clock time when slicing incident windows.
  const parsed = new Date(value);
  if (Number.isNaN(parsed.getTime())) return null;
  return parsed;
}

function clampEndBySliceBoundary(
  startLocal: string,
  endLocal: string,
  sliceMinutes: number,
  samples: number,
) {
  const startDate = parseDatetimeLocal(startLocal);
  const endDate = parseDatetimeLocal(endLocal);
  if (!startDate || !endDate) return endLocal;

  const sliceMs = Math.max(1, sliceMinutes) * 60 * 1000;
  const clampedSamples = Math.max(1, Math.min(MAX_SLICE_SAMPLES, samples));
  const maxEndTime = startDate.getTime() + sliceMs * clampedSamples;
  const minEndTime = startDate.getTime() + sliceMs;
  const boundedEnd = Math.min(Math.max(endDate.getTime(), minEndTime), maxEndTime);

  return toDatetimeLocalValue(new Date(boundedEnd));
}

function getPresetRangeWindow(preset: Exclude<RangePreset, "custom">) {
  const now = new Date();
  const start = new Date(now);

  const sliceMinutes = preset === "daily" ? 5 : 60;
  if (preset === "daily") {
    start.setHours(start.getHours() - 24);
  } else {
    start.setDate(start.getDate() - 30);
  }

  const sampleCount = Math.max(
    1,
    Math.min(
      MAX_SLICE_SAMPLES,
      Math.ceil((now.getTime() - start.getTime()) / (sliceMinutes * 60 * 1000)),
    ),
  );

  return {
    startLocal: toDatetimeLocalValue(start),
    endLocal: toDatetimeLocalValue(now),
    sliceMinutes,
    sampleCount,
  };
}

function normalizeTrendReadings(readings: DeviceReading[] | undefined): TrendChartPoint[] {
  if (!readings || readings.length === 0) return [];

  return readings
    .slice()
    .reverse()
    .map((reading) => {
      const temperatureA =
        typeof reading.temperature_bme === "number"
          ? reading.temperature_bme
          : null;
      const temperatureB =
        typeof reading.temperature_dht === "number"
          ? reading.temperature_dht
          : null;
      const humidityA =
        typeof reading.humidity_bme === "number" ? reading.humidity_bme : null;
      const humidityB =
        typeof reading.humidity_dht === "number" ? reading.humidity_dht : null;
      const waterSurfaceDistance = getWaterSurfaceDistance(reading);

      return {
        timestamp: reading.timestamp,
        time: new Date(reading.timestamp).toLocaleTimeString([], {
          hour: "2-digit",
          minute: "2-digit",
        }),
        sample_count: Math.max(1, reading.sample_count ?? 1),
        water_surface_distance:
          typeof waterSurfaceDistance === "number" ? waterSurfaceDistance : null,
        pressure: typeof reading.pressure === "number" ? reading.pressure : null,
        temperature_a: temperatureA,
        temperature_b: temperatureB,
        humidity_a: humidityA,
        humidity_b: humidityB,
        temperature_avg: averageValues([temperatureA, temperatureB]),
        humidity_avg: averageValues([humidityA, humidityB]),
      };
    });
}

function toCsvCell(value: string | number | null) {
  if (value == null) return "";
  const cell = String(value);
  if (!/[",\n]/.test(cell)) return cell;
  return `"${cell.replaceAll('"', '""')}"`;
}

function formatMetricValue(
  value:
    | number
    | string
    | readonly (number | string)[]
    | (number | string)[]
    | null
    | undefined,
  key: string,
) {
  const normalizedValue = Array.isArray(value) ? value[0] : value;
  const numericValue =
    typeof normalizedValue === "number"
      ? normalizedValue
      : typeof normalizedValue === "string"
        ? Number(normalizedValue)
        : Number.NaN;
  const meta = TREND_METRIC_META[key];

  if (!Number.isFinite(numericValue)) return "N/A";
  if (!meta) return numericValue.toFixed(2);
  return `${numericValue.toFixed(meta.decimals)} ${meta.unit}`;
}

function toRad(value: number) {
  return (value * Math.PI) / 180;
}

function distanceKm(
  a: { lat: number; lng: number },
  b: { lat: number; lng: number },
) {
  const radius = 6371;
  const dLat = toRad(b.lat - a.lat);
  const dLng = toRad(b.lng - a.lng);
  const lat1 = toRad(a.lat);
  const lat2 = toRad(b.lat);
  const h =
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos(lat1) * Math.cos(lat2) * Math.sin(dLng / 2) * Math.sin(dLng / 2);
  return 2 * radius * Math.atan2(Math.sqrt(h), Math.sqrt(1 - h));
}

function isWithinRadius(
  center: { lat: number; lng: number },
  target: { lat: number; lng: number },
  radiusKm: number,
) {
  if (!radiusKm || radiusKm <= 0) return true;
  return distanceKm(center, target) <= radiusKm;
}

export default function HomePage() {
  const { user } = useAuth();
  const initialPresetWindowRef = useRef(getPresetRangeWindow("daily"));
  const initialPresetWindow = initialPresetWindowRef.current;
  const isSuperAdmin = user?.role === "admin";
  const isAdminAuthority = user?.role === "responder_admin";
  const isAuthority = hasRole(user, "responder");
  const [statusFilter, setStatusFilter] = useState<StatusFilter>("all");
  const [severityFilter, setSeverityFilter] = useState<SeverityFilter>("all");
  const [focusDeviceId, setFocusDeviceId] = useState("");
  const [trendView, setTrendView] = useState<TrendView>("water");
  const [rangePreset, setRangePreset] = useState<RangePreset>("daily");
  const [timeSliceMinutes, setTimeSliceMinutes] = useState(
    initialPresetWindow.sliceMinutes,
  );
  const [sliceSampleLimit, setSliceSampleLimit] = useState(
    initialPresetWindow.sampleCount,
  );
  const [rangeStartLocal, setRangeStartLocal] = useState(
    initialPresetWindow.startLocal,
  );
  const [rangeEndLocal, setRangeEndLocal] = useState(initialPresetWindow.endLocal);
  const prevWaterRef = useRef<Record<string, number>>({});
  const [waterDeltas, setWaterDeltas] = useState<Record<string, number>>({});

  const { data: authority } = useQuery({
    queryKey: ["authority-mine"],
    queryFn: authorityService.getMine,
    enabled: isAdminAuthority,
  });

  const { data: devices, isLoading: devicesLoading } = useQuery({
    queryKey: ["devices"],
    queryFn: deviceService.list,
  });

  const readings = useDeviceReadingsRealtime();

  const { data: emergencies } = useQuery({
    queryKey: ["emergencies"],
    queryFn: emergencyService.list,
    enabled: isAuthority,
    // Poll only for authority roles; other users do not need high-frequency
    // incident queue refresh on the home dashboard.
    refetchInterval: isAuthority ? 10000 : false,
  });

  const scope = useMemo(() => {
    if (isSuperAdmin) {
      return {
        label: "Global",
        source: "global" as ScopeSource,
        center: null,
        radiusKm: null,
      };
    }

    if (
      isAdminAuthority &&
      authority?.center_latitude != null &&
      authority?.center_longitude != null
    ) {
      // Authority admins operate on authority coverage, not personal location.
      return {
        label: authority.name,
        source: "authority" as ScopeSource,
        center: {
          lat: authority.center_latitude,
          lng: authority.center_longitude,
        },
        radiusKm: authority.response_radius_km,
      };
    }

    if (
      user?.latitude != null &&
      user?.longitude != null &&
      user.notify_radius_km
    ) {
      // Regular responders/users fall back to their own configured notify radius.
      return {
        label: "Your radius",
        source: "user" as ScopeSource,
        center: { lat: user.latitude, lng: user.longitude },
        radiusKm: user.notify_radius_km,
      };
    }

    return {
      label: "Unscoped",
      source: "none" as ScopeSource,
      center: null,
      radiusKm: null,
    };
  }, [authority, isAdminAuthority, isSuperAdmin, user]);

  const scopedDevices = useMemo(() => {
    if (!devices) return [];
    if (!scope.center || !scope.radiusKm) return devices;
    // Client-side scoping keeps dashboards useful even when backend returns the
    // full device list for privileged roles.
    return devices.filter((device) =>
      isWithinRadius(
        scope.center!,
        { lat: device.location.latitude, lng: device.location.longitude },
        scope.radiusKm!,
      ),
    );
  }, [devices, scope.center, scope.radiusKm]);

  const devicesWithReadings = useMemo(() => {
    return scopedDevices.map((device) => ({
      device,
      reading: readings[device.device_id],
    }));
  }, [scopedDevices, readings]);

  useEffect(() => {
    const nextDeltas: Record<string, number> = {};
    for (const [deviceId, reading] of Object.entries(readings)) {
      const currentDistance = getWaterSurfaceDistance(reading);
      if (currentDistance == null) continue;
      const prev = prevWaterRef.current[deviceId];
      if (prev != null) {
        // Positive delta means water moved farther from sensor; negative means rise.
        nextDeltas[deviceId] = currentDistance - prev;
      }
      prevWaterRef.current[deviceId] = currentDistance;
    }
    setWaterDeltas(nextDeltas);
  }, [readings]);

  const statusCounts = useMemo(() => {
    const base = { active: 0, inactive: 0, maintenance: 0 };
    for (const device of scopedDevices) {
      base[device.status] += 1;
    }
    return base;
  }, [scopedDevices]);

  const alertCounts = useMemo(() => {
    const base = { critical: 0, danger: 0, info: 0 };
    for (const { reading } of devicesWithReadings) {
      if (!reading?.alert_severity) continue;
      const key = reading.alert_severity as keyof typeof base;
      if (base[key] != null) base[key] += 1;
    }
    return base;
  }, [devicesWithReadings]);

  const totalAlerts = useMemo(() => {
    return devicesWithReadings.filter(
      ({ reading }) => !!reading?.alert_severity,
    ).length;
  }, [devicesWithReadings]);

  const filteredAlerts = useMemo(() => {
    return devicesWithReadings
      .filter(({ reading }) => !!reading?.alert_severity)
      .filter(({ reading }) =>
        severityFilter === "all"
          ? true
          : reading?.alert_severity === severityFilter,
      )
      .sort((a, b) => {
        // Sort by severity first, then by nearest water distance to prioritize risk.
        const severityDiff =
          getSeverityRank(b.reading?.alert_severity) -
          getSeverityRank(a.reading?.alert_severity);
        if (severityDiff !== 0) return severityDiff;
        const aDistance = getWaterSurfaceDistance(a.reading);
        const bDistance = getWaterSurfaceDistance(b.reading);
        return (
          (aDistance ?? Number.POSITIVE_INFINITY) -
          (bDistance ?? Number.POSITIVE_INFINITY)
        );
      });
  }, [devicesWithReadings, severityFilter]);

  const filteredDevices = useMemo(() => {
    return devicesWithReadings
      .filter(({ device }) =>
        statusFilter === "all" ? true : device.status === statusFilter,
      )
      .sort((a, b) => {
        const severityDiff =
          getSeverityRank(b.reading?.alert_severity) -
          getSeverityRank(a.reading?.alert_severity);
        if (severityDiff !== 0) return severityDiff;
        const aDistance = getWaterSurfaceDistance(a.reading);
        const bDistance = getWaterSurfaceDistance(b.reading);
        return (
          (aDistance ?? Number.POSITIVE_INFINITY) -
          (bDistance ?? Number.POSITIVE_INFINITY)
        );
      });
  }, [devicesWithReadings, statusFilter]);

  const focusOptions = useMemo(() => {
    return scopedDevices
      .map((device) => device.device_id)
      .sort((a, b) => a.localeCompare(b));
  }, [scopedDevices]);

  useEffect(() => {
    if (focusOptions.length === 0) {
      if (focusDeviceId) setFocusDeviceId("");
      return;
    }
    // Auto-select first available device to keep trend panel populated when
    // scope/filter changes remove the current focus target.
    if (!focusDeviceId || !focusOptions.includes(focusDeviceId)) {
      setFocusDeviceId(focusOptions[0]);
    }
  }, [focusDeviceId, focusOptions]);

  const clampedEndLocal = useMemo(
    () =>
      clampEndBySliceBoundary(
        rangeStartLocal,
        rangeEndLocal,
        timeSliceMinutes,
        sliceSampleLimit,
      ),
    [rangeStartLocal, rangeEndLocal, timeSliceMinutes, sliceSampleLimit],
  );

  const rangeStartDate = useMemo(
    () => parseDatetimeLocal(rangeStartLocal),
    [rangeStartLocal],
  );
  const rangeEndDate = useMemo(
    () => parseDatetimeLocal(clampedEndLocal),
    [clampedEndLocal],
  );
  const isRangeValid =
    rangeStartDate != null &&
    rangeEndDate != null &&
    rangeEndDate.getTime() > rangeStartDate.getTime();

  const { data: focusReadings, isLoading: focusLoading } = useQuery({
    queryKey: [
      "device-readings",
      focusDeviceId,
      rangeStartDate?.toISOString() ?? "",
      rangeEndDate?.toISOString() ?? "",
      timeSliceMinutes,
      sliceSampleLimit,
    ],
    queryFn: () =>
      deviceService.getReadings(focusDeviceId, {
        startTime: rangeStartDate?.toISOString(),
        endTime: rangeEndDate?.toISOString(),
        sliceMinutes: timeSliceMinutes,
        samples: sliceSampleLimit,
      }),
    enabled: !!focusDeviceId && isRangeValid,
  });

  const focusDevice = devicesWithReadings.find(
    (item) => item.device.device_id === focusDeviceId,
  );

  const trendChart = useMemo(
    () => normalizeTrendReadings(focusReadings),
    [focusReadings],
  );

  const hasTrendData = useMemo(() => {
    if (trendChart.length === 0) return false;

    return trendChart.some((point) => {
      if (trendView === "water") return point.water_surface_distance != null;
      if (trendView === "temperature_humidity") {
        return (
          point.temperature_a != null ||
          point.temperature_b != null ||
          point.humidity_a != null ||
          point.humidity_b != null
        );
      }
      if (trendView === "pressure") return point.pressure != null;
      return (
        point.water_surface_distance != null ||
        point.pressure != null ||
        point.temperature_avg != null ||
        point.humidity_avg != null
      );
    });
  }, [trendChart, trendView]);

  const exportRows = useMemo(() => {
    // Fixed precision keeps CSV diffs stable for audits and spreadsheet tooling.
    return trendChart.map((point) => ({
      timestamp_iso: point.timestamp,
      time_label: point.time,
      device_id: focusDeviceId,
      range_start_iso: rangeStartDate?.toISOString() ?? null,
      range_end_iso: rangeEndDate?.toISOString() ?? null,
      slice_minutes: timeSliceMinutes,
      slice_limit: sliceSampleLimit,
      sample_count: point.sample_count,
      water_surface_distance_m:
        point.water_surface_distance != null
          ? Number(point.water_surface_distance.toFixed(4))
          : null,
      pressure_hpa:
        point.pressure != null ? Number(point.pressure.toFixed(4)) : null,
      temperature_sensor_a_c:
        point.temperature_a != null ? Number(point.temperature_a.toFixed(4)) : null,
      temperature_sensor_b_c:
        point.temperature_b != null ? Number(point.temperature_b.toFixed(4)) : null,
      temperature_average_c:
        point.temperature_avg != null
          ? Number(point.temperature_avg.toFixed(4))
          : null,
      humidity_sensor_a_pct:
        point.humidity_a != null ? Number(point.humidity_a.toFixed(4)) : null,
      humidity_sensor_b_pct:
        point.humidity_b != null ? Number(point.humidity_b.toFixed(4)) : null,
      humidity_average_pct:
        point.humidity_avg != null ? Number(point.humidity_avg.toFixed(4)) : null,
    }));
  }, [
    focusDeviceId,
    rangeEndDate,
    rangeStartDate,
    sliceSampleLimit,
    timeSliceMinutes,
    trendChart,
  ]);

  const trendSampleCount = useMemo(() => {
    return trendChart.reduce((sum, point) => sum + point.sample_count, 0);
  }, [trendChart]);

  const trendEmptyMessage = useMemo(() => {
    if (!isRangeValid) {
      return "Please choose a valid start and stop time";
    }
    if (trendView === "water") return "No water surface distance history available";
    if (trendView === "temperature_humidity") {
      return "No temperature or humidity history available";
    }
    if (trendView === "pressure") return "No pressure history available";
    return "No combined sensor history available";
  }, [isRangeValid, trendView]);

  const onRangeStartChange = (value: string) => {
    if (rangePreset !== "custom") {
      setRangePreset("custom");
    }
    setRangeStartLocal(value);
    setRangeEndLocal((currentEnd) =>
      clampEndBySliceBoundary(value, currentEnd, timeSliceMinutes, sliceSampleLimit),
    );
  };

  const onRangeEndChange = (value: string) => {
    if (rangePreset !== "custom") {
      setRangePreset("custom");
    }
    setRangeEndLocal(
      clampEndBySliceBoundary(
        rangeStartLocal,
        value,
        timeSliceMinutes,
        sliceSampleLimit,
      ),
    );
  };

  const onSliceMinutesChange = (value: string) => {
    const parsed = Number(value);
    if (!Number.isFinite(parsed) || parsed <= 0) return;

    if (rangePreset !== "custom") {
      setRangePreset("custom");
    }

    setTimeSliceMinutes(parsed);
    setRangeEndLocal((currentEnd) =>
      clampEndBySliceBoundary(rangeStartLocal, currentEnd, parsed, sliceSampleLimit),
    );
  };

  const onSliceSampleLimitChange = (value: string) => {
    const parsed = Number(value);
    if (!Number.isFinite(parsed)) return;

    if (rangePreset !== "custom") {
      setRangePreset("custom");
    }

    const bounded = Math.max(1, Math.min(MAX_SLICE_SAMPLES, Math.trunc(parsed)));
    setSliceSampleLimit(bounded);
    setRangeEndLocal((currentEnd) =>
      clampEndBySliceBoundary(rangeStartLocal, currentEnd, timeSliceMinutes, bounded),
    );
  };

  const onRangePresetChange = (preset: RangePreset) => {
    setRangePreset(preset);
    if (preset === "custom") return;

    const window = getPresetRangeWindow(preset);
    setTimeSliceMinutes(window.sliceMinutes);
    setSliceSampleLimit(window.sampleCount);
    setRangeStartLocal(window.startLocal);
    setRangeEndLocal(
      clampEndBySliceBoundary(
        window.startLocal,
        window.endLocal,
        window.sliceMinutes,
        window.sampleCount,
      ),
    );
  };

  const onExportCsv = () => {
    if (!focusDeviceId || exportRows.length === 0) return;

    const headers = [
      "timestamp_iso",
      "time_label",
      "device_id",
      "range_start_iso",
      "range_end_iso",
      "slice_minutes",
      "slice_limit",
      "sample_count",
      "water_surface_distance_m",
      "pressure_hpa",
      "temperature_sensor_a_c",
      "temperature_sensor_b_c",
      "temperature_average_c",
      "humidity_sensor_a_pct",
      "humidity_sensor_b_pct",
      "humidity_average_pct",
    ];

    const rows = exportRows.map((row) =>
      headers
        .map((header) => toCsvCell(row[header as keyof typeof row] ?? null))
        .join(","),
    );

    // Add UTF-8 BOM so Excel opens CSV without mangling headers/values.
    const csv = `\uFEFF${headers.join(",")}\n${rows.join("\n")}`;
    const blob = new Blob([csv], { type: "text/csv;charset=utf-8" });
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    const safeDeviceId = focusDeviceId.replace(/[^a-zA-Z0-9_-]/g, "_");
    const suffix = new Date().toISOString().replace(/[:.]/g, "-");
    a.href = url;
    a.download = `${safeDeviceId}-${timeSliceMinutes}min-slice-${suffix}.csv`;
    document.body.append(a);
    a.click();
    a.remove();
    URL.revokeObjectURL(url);
  };

  const emergencyStats = useMemo(() => {
    const base: Record<EmergencyStatus, number> = {
      pending: 0,
      accepted: 0,
      assigned: 0,
      dispatched: 0,

      resolved: 0,
      expired: 0,
      cancelled: 0,
    };
    for (const emergency of emergencies ?? []) {
      base[emergency.status] = (base[emergency.status] ?? 0) + 1;
    }
    return base;
  }, [emergencies]);

  const responseQueue = useMemo(() => {
    return (emergencies ?? [])
      .filter((emergency) =>
        ["pending", "accepted", "assigned", "dispatched"].includes(
          emergency.status,
        ),
      )
      .sort(
        (a, b) =>
          new Date(b.created_at).getTime() - new Date(a.created_at).getTime(),
      )
      .slice(0, 6);
  }, [emergencies]);

  const closestWaterSurfaceDistance = useMemo(() => {
    const distances = devicesWithReadings
      .map(({ reading }) => getWaterSurfaceDistance(reading))
      .filter((value): value is number => value != null);
    if (distances.length === 0) return null;
    return Math.min(...distances);
  }, [devicesWithReadings]);

  const kpis = useMemo(() => {
    const cards = [
      {
        label: isSuperAdmin
          ? "Total devices"
          : isAuthority
            ? "Devices in range"
            : "Devices nearby",
        value: scopedDevices.length,
        icon: <Radio className="h-5 w-5 text-primary-600" />,
      },
      {
        label: "Active alerts",
        value: totalAlerts,
        icon: <AlertTriangle className="h-5 w-5 text-alert-600" />,
      },
      {
        label: "Active devices",
        value: statusCounts.active,
        icon: <CheckCircle className="h-5 w-5 text-success-600" />,
      },
    ];

    if (isAuthority) {
      cards.push({
        label: "Pending response",
        value: emergencyStats.pending,
        icon: <Shield className="h-5 w-5 text-warning-600" />,
      });
    } else {
      cards.push({
        label: "Closest water surface distance",
        value:
          closestWaterSurfaceDistance != null
            ? parseFloat(closestWaterSurfaceDistance.toFixed(2))
            : 0,
        icon: <Waves className="h-5 w-5 text-info-600" />,
      });
    }

    return cards;
  }, [
    emergencyStats.pending,
    isAuthority,
    isSuperAdmin,
    closestWaterSurfaceDistance,
    scopedDevices.length,
    statusCounts.active,
    totalAlerts,
  ]);

  const statusOptions = useMemo(() => {
    return [
      {
        value: "all" as StatusFilter,
        label: "All",
        badge: scopedDevices.length,
      },
      {
        value: "active" as StatusFilter,
        label: "Active",
        badge: statusCounts.active,
      },
      {
        value: "maintenance" as StatusFilter,
        label: "Maintenance",
        badge: statusCounts.maintenance,
      },
      {
        value: "inactive" as StatusFilter,
        label: "Inactive",
        badge: statusCounts.inactive,
      },
    ];
  }, [scopedDevices.length, statusCounts]);

  const severityOptions = useMemo(() => {
    const total = Object.values(alertCounts).reduce(
      (sum, value) => sum + value,
      0,
    );
    return [
      { value: "all" as SeverityFilter, label: "All", badge: total },
      {
        value: "critical" as SeverityFilter,
        label: "Critical",
        badge: alertCounts.critical,
      },
      {
        value: "danger" as SeverityFilter,
        label: "Danger",
        badge: alertCounts.danger,
      },
      {
        value: "info" as SeverityFilter,
        label: "Info",
        badge: alertCounts.info,
      },
    ];
  }, [alertCounts]);

  const severityMeta = useMemo(() => {
    return {
      info: {
        icon: Info,
        badge: "info" as BadgeVariant,
        iconWrap:
          "bg-info-100 text-info-600 dark:bg-info-900/30 dark:text-info-400",
      },
      danger: {
        icon: AlertTriangle,
        badge: "alert" as BadgeVariant,
        iconWrap:
          "bg-alert-100 text-alert-700 dark:bg-alert-900/30 dark:text-alert-400",
      },
      critical: {
        icon: AlertCircle,
        badge: "alert" as BadgeVariant,
        iconWrap:
          "bg-alert-100 text-alert-700 dark:bg-alert-900/30 dark:text-alert-400",
      },
    };
  }, []);

  return (
    <div className="space-y-4 sm:space-y-6">
      <div className="flex flex-col gap-2 sm:flex-row sm:items-center sm:justify-between sm:gap-3">
        <div>
          <h1 className="text-xl font-semibold text-gray-900 dark:text-zinc-100 sm:text-2xl">
            Operations Dashboard
          </h1>
          <p className="text-sm text-gray-500 dark:text-zinc-400">
            {new Date().toLocaleDateString("en-US", {
              weekday: "long",
              year: "numeric",
              month: "long",
              day: "numeric",
            })}
          </p>
        </div>
        <div className="flex flex-wrap items-center gap-2 text-xs text-gray-500 dark:text-zinc-400">
          <Badge variant="outline" className="text-[10px] sm:text-xs">
            Scope: {scope.label}
          </Badge>
          {scope.radiusKm ? (
            <Badge variant="outline" className="text-[10px] sm:text-xs">
              {scope.radiusKm} km radius
            </Badge>
          ) : null}
          {scope.source === "user" && isAuthority && !isSuperAdmin && (
            <span className="flex items-center gap-1 text-[11px] text-warning-600">
              <Compass className="h-3.5 w-3.5" /> Using your notify radius
            </span>
          )}
          {scope.source === "none" && (
            <span className="flex items-center gap-1 text-[11px] text-warning-600">
              <AlertCircle className="h-3.5 w-3.5" /> Location required for
              scoping
            </span>
          )}
        </div>
      </div>

      {devicesLoading ? (
        <div className="grid grid-cols-2 gap-3 sm:gap-4 lg:grid-cols-4">
          {Array.from({ length: 4 }).map((_, i) => (
            <Skeleton key={i} className="h-20 sm:h-24" />
          ))}
        </div>
      ) : (
        <div className="grid grid-cols-1 gap-3 sm:gap-4 lg:grid-cols-2">
          {kpis.map((item) => (
            <Card key={item.label}>
              <CardContent className="flex items-center gap-3 p-3 sm:gap-4 sm:p-5">
                <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl bg-gray-100 dark:bg-zinc-800 sm:h-12 sm:w-12">
                  {item.icon}
                </div>
                <div className="min-w-0">
                  <p className="truncate text-xs text-gray-500 dark:text-zinc-400 sm:text-sm">
                    {item.label}
                  </p>
                  <p className="text-xl font-semibold text-gray-900 dark:text-zinc-100 sm:text-2xl">
                    {item.value}
                  </p>
                </div>
              </CardContent>
            </Card>
          ))}
        </div>
      )}

      <div className="flex flex-col gap-2 sm:flex-row sm:flex-wrap sm:items-center sm:justify-between sm:gap-3">
        <div className="w-full overflow-x-auto scrollbar-none sm:w-auto">
          <SegmentedControl
            options={statusOptions}
            value={statusFilter}
            onChange={setStatusFilter}
            size="sm"
          />
        </div>
        <div className="w-full overflow-x-auto scrollbar-none sm:w-auto">
          <SegmentedControl
            options={severityOptions}
            value={severityFilter}
            onChange={setSeverityFilter}
            size="sm"
          />
        </div>
      </div>

      <div className="grid gap-4 lg:grid-cols-3">
        <div className="space-y-4 lg:col-span-2">
          <Card>
            <CardHeader className="px-3 pb-2 sm:px-6">
              <CardTitle className="flex items-center gap-2 text-sm sm:text-base">
                <Activity className="h-4 w-4 text-primary-600 sm:h-5 sm:w-5" />{" "}
                Device Snapshot
              </CardTitle>
            </CardHeader>
            <CardContent>
              {filteredDevices.length === 0 ? (
                <div className="flex flex-col items-center py-8 text-sm text-gray-500 dark:text-zinc-400">
                  <AlertCircle className="h-8 w-8 text-gray-400" />
                  <p className="mt-3">No devices match the current filters</p>
                </div>
              ) : (
                <div className="divide-y divide-gray-100 dark:divide-zinc-800">
                  {filteredDevices.slice(0, 10).map(({ device, reading }) => {
                    const delta = waterDeltas[device.device_id];
                    const statusVariant: BadgeVariant =
                      device.status === "active"
                        ? "success"
                        : device.status === "maintenance"
                          ? "warning"
                          : "outline";
                    const lastSeen = reading?.timestamp || device.last_seen_at;
                    const waterSurfaceDistance =
                      getWaterSurfaceDistance(reading);
                    return (
                      <div
                        key={device.id}
                        className="flex items-center gap-3 py-2.5 sm:gap-4 sm:py-3"
                      >
                        <div className="hidden h-10 w-10 items-center justify-center rounded-lg bg-gray-50 dark:bg-zinc-800 sm:flex">
                          <Radio className="h-4 w-4 text-gray-500" />
                        </div>
                        <div className="min-w-0 flex-1">
                          <div className="flex flex-wrap items-center gap-1.5 sm:gap-2">
                            <p className="truncate text-xs font-semibold text-gray-900 dark:text-zinc-100 sm:text-sm">
                              {device.device_id}
                            </p>
                            <Badge variant={statusVariant}>
                              {device.status}
                            </Badge>
                            {reading?.alert_severity && (
                              <Badge
                                variant={
                                  getSeverityColor(
                                    reading.alert_severity,
                                  ) as BadgeVariant
                                }
                              >
                                {reading.alert_severity}
                              </Badge>
                            )}
                          </div>
                          <p className="mt-1 text-xs text-gray-500 dark:text-zinc-400">
                            {lastSeen
                              ? `Last update ${formatRelativeTime(lastSeen)}`
                              : "No recent reading"}
                          </p>
                        </div>
                        <div className="text-right">
                          <p className="text-sm font-semibold text-gray-900 dark:text-zinc-100">
                            {waterSurfaceDistance != null
                              ? `${waterSurfaceDistance.toFixed(2)} m`
                              : "N/A"}
                          </p>
                          {delta != null && Math.abs(delta) > 0.001 && (
                            <div className="flex items-center justify-end gap-1 text-xs">
                              {delta < 0 ? (
                                <TrendingDown className="h-3.5 w-3.5 text-warning-500" />
                              ) : (
                                <TrendingUp className="h-3.5 w-3.5 text-info-600" />
                              )}
                              <span
                                className={
                                  delta < 0
                                    ? "text-warning-600"
                                    : "text-info-600"
                                }
                              >
                                {delta > 0 ? "+" : ""}
                                {delta.toFixed(2)} m
                              </span>
                            </div>
                          )}
                        </div>
                      </div>
                    );
                  })}
                </div>
              )}
            </CardContent>
          </Card>

          <Card>
            <CardHeader className="pb-2">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <CardTitle className="flex items-center gap-2">
                  <Waves className="h-5 w-5 text-info-600" /> Sensor Trend
                  Explorer
                </CardTitle>
                <Button
                  type="button"
                  variant="outline"
                  size="sm"
                  onClick={onExportCsv}
                  disabled={!focusDeviceId || exportRows.length === 0}
                >
                  <Download className="h-3.5 w-3.5" /> Export CSV
                </Button>
              </div>
              <div className="mt-2 grid gap-2">
                <SegmentedControl
                  options={RANGE_PRESET_OPTIONS}
                  value={rangePreset}
                  onChange={onRangePresetChange}
                  size="sm"
                  className="w-fit"
                />
                <div className="grid gap-2 lg:grid-cols-2">
                <Select
                  value={focusDeviceId}
                  onChange={(e) => setFocusDeviceId(e.target.value)}
                  className="h-8 text-xs"
                  disabled={focusOptions.length === 0}
                >
                  {focusOptions.length === 0 ? (
                    <option value="">No devices in scope</option>
                  ) : (
                    focusOptions.map((deviceId) => (
                      <option key={deviceId} value={deviceId}>
                        {deviceId}
                      </option>
                    ))
                  )}
                </Select>
                <div className="grid gap-2 sm:grid-cols-[110px_1fr]">
                  <Select
                    value={String(timeSliceMinutes)}
                    onChange={(e) => onSliceMinutesChange(e.target.value)}
                    className="h-8 text-xs"
                  >
                    {TIME_SLICE_OPTIONS.map((option) => (
                      <option key={option.value} value={option.value}>
                        Slice: {option.label}
                      </option>
                    ))}
                  </Select>
                  <Input
                    type="number"
                    min={1}
                    max={MAX_SLICE_SAMPLES}
                    step={1}
                    value={sliceSampleLimit}
                    onChange={(e) => onSliceSampleLimitChange(e.target.value)}
                    className="h-8 text-xs"
                    aria-label="Slice sample limit"
                  />
                </div>
                  {rangePreset === "custom" ? (
                    <>
                      <Input
                        type="datetime-local"
                        value={rangeStartLocal}
                        onChange={(e) => onRangeStartChange(e.target.value)}
                        className="h-8 text-xs"
                        aria-label="Range start"
                      />
                      <Input
                        type="datetime-local"
                        value={rangeEndLocal}
                        onChange={(e) => onRangeEndChange(e.target.value)}
                        max={clampedEndLocal}
                        className="h-8 text-xs"
                        aria-label="Range end"
                      />
                    </>
                  ) : (
                    <div className="rounded-md border border-gray-200 bg-gray-50 px-3 py-2 text-[11px] text-gray-600 dark:border-zinc-700 dark:bg-zinc-800/60 dark:text-zinc-300 lg:col-span-2">
                      {rangePreset === "daily"
                        ? "Daily preset: last 24 hours"
                        : "Monthly preset: last 30 days"}
                    </div>
                  )}
                </div>
              </div>
              <p className="mt-2 text-[11px] text-gray-500 dark:text-zinc-400">
                Max boundary: {sliceSampleLimit} slices x {timeSliceMinutes} min.
                End time is auto-clamped to keep query size safe.
              </p>
              <div className="mt-2 w-full overflow-x-auto scrollbar-none">
                <SegmentedControl
                  options={TREND_VIEW_OPTIONS}
                  value={trendView}
                  onChange={setTrendView}
                  size="sm"
                />
              </div>
            </CardHeader>
            <CardContent>
              {focusLoading ? (
                <Skeleton className="h-56" />
              ) : hasTrendData ? (
                <div className="h-56">
                  <ResponsiveContainer width="100%" height="100%">
                    <ComposedChart
                      data={trendChart}
                      margin={{ top: 5, right: 5, left: -20, bottom: 0 }}
                    >
                      <defs>
                        <linearGradient
                          id="waterTrend"
                          x1="0"
                          y1="0"
                          x2="0"
                          y2="1"
                        >
                          <stop
                            offset="5%"
                            stopColor="#3b82f6"
                            stopOpacity={0.3}
                          />
                          <stop
                            offset="95%"
                            stopColor="#3b82f6"
                            stopOpacity={0}
                          />
                        </linearGradient>
                      </defs>
                      <CartesianGrid strokeDasharray="3 3" stroke="#e5e7eb" />
                      <XAxis
                        dataKey="time"
                        tick={{ fontSize: 10 }}
                        interval="preserveStartEnd"
                        stroke="#9ca3af"
                      />

                      {trendView === "water" && (
                        <YAxis
                          yAxisId="water"
                          tick={{ fontSize: 10 }}
                          stroke="#9ca3af"
                          tickFormatter={(v: number) => `${v} m`}
                        />
                      )}

                      {trendView === "temperature_humidity" && (
                        <>
                          <YAxis
                            yAxisId="temperature"
                            tick={{ fontSize: 10 }}
                            stroke="#9ca3af"
                            tickFormatter={(v: number) => `${v}°C`}
                          />
                          <YAxis
                            yAxisId="humidity"
                            orientation="right"
                            tick={{ fontSize: 10 }}
                            stroke="#9ca3af"
                            tickFormatter={(v: number) => `${v}%`}
                          />
                        </>
                      )}

                      {trendView === "pressure" && (
                        <YAxis
                          yAxisId="pressure"
                          tick={{ fontSize: 10 }}
                          stroke="#9ca3af"
                          tickFormatter={(v: number) => `${v} hPa`}
                        />
                      )}

                      {trendView === "combined" && (
                        <>
                          <YAxis
                            yAxisId="pressure"
                            tick={{ fontSize: 10 }}
                            stroke="#9ca3af"
                            tickFormatter={(v: number) => `${v} hPa`}
                          />
                          <YAxis
                            yAxisId="temp_humidity"
                            orientation="right"
                            tick={{ fontSize: 10 }}
                            stroke="#9ca3af"
                            tickFormatter={(v: number) => `${v}`}
                          />
                          <YAxis yAxisId="water" hide domain={["auto", "auto"]} />
                        </>
                      )}

                      <Tooltip
                        contentStyle={{
                          backgroundColor: "white",
                          border: "1px solid #e5e7eb",
                          borderRadius: "6px",
                          fontSize: "12px",
                        }}
                        labelFormatter={(_, payload) => {
                          const timestamp =
                            payload &&
                            payload[0] &&
                            typeof payload[0].payload?.timestamp === "string"
                              ? payload[0].payload.timestamp
                              : null;
                          return timestamp
                            ? new Date(timestamp).toLocaleString()
                            : "N/A";
                        }}
                        formatter={(value, _name, item) => {
                          const dataKey =
                            typeof item.dataKey === "string"
                              ? item.dataKey
                              : String(item.dataKey);
                          const label =
                            TREND_METRIC_META[dataKey]?.label ?? dataKey;
                          return [formatMetricValue(value, dataKey), label];
                        }}
                      />
                      <Legend wrapperStyle={{ fontSize: "11px" }} />

                      {trendView === "water" && (
                        <Area
                          yAxisId="water"
                          type="monotone"
                          dataKey="water_surface_distance"
                          stroke="#3b82f6"
                          strokeWidth={2}
                          fillOpacity={1}
                          fill="url(#waterTrend)"
                          connectNulls
                        />
                      )}

                      {trendView === "temperature_humidity" && (
                        <>
                          <Line
                            yAxisId="temperature"
                            type="monotone"
                            dataKey="temperature_a"
                            stroke="#f59e0b"
                            strokeWidth={2}
                            dot={false}
                            connectNulls
                          />
                          <Line
                            yAxisId="temperature"
                            type="monotone"
                            dataKey="temperature_b"
                            stroke="#fb923c"
                            strokeWidth={2}
                            dot={false}
                            connectNulls
                          />
                          <Line
                            yAxisId="humidity"
                            type="monotone"
                            dataKey="humidity_a"
                            stroke="#06b6d4"
                            strokeWidth={2}
                            dot={false}
                            connectNulls
                          />
                          <Line
                            yAxisId="humidity"
                            type="monotone"
                            dataKey="humidity_b"
                            stroke="#0ea5e9"
                            strokeWidth={2}
                            dot={false}
                            connectNulls
                          />
                        </>
                      )}

                      {trendView === "pressure" && (
                        <Line
                          yAxisId="pressure"
                          type="monotone"
                          dataKey="pressure"
                          stroke="#8b5cf6"
                          strokeWidth={2}
                          dot={false}
                          connectNulls
                        />
                      )}

                      {trendView === "combined" && (
                        <>
                          <Area
                            yAxisId="water"
                            type="monotone"
                            dataKey="water_surface_distance"
                            stroke="#3b82f6"
                            strokeWidth={1.75}
                            fillOpacity={0.35}
                            fill="url(#waterTrend)"
                            connectNulls
                          />
                          <Line
                            yAxisId="pressure"
                            type="monotone"
                            dataKey="pressure"
                            stroke="#8b5cf6"
                            strokeWidth={2}
                            dot={false}
                            connectNulls
                          />
                          <Line
                            yAxisId="temp_humidity"
                            type="monotone"
                            dataKey="temperature_avg"
                            stroke="#f59e0b"
                            strokeWidth={2}
                            dot={false}
                            connectNulls
                          />
                          <Line
                            yAxisId="temp_humidity"
                            type="monotone"
                            dataKey="humidity_avg"
                            stroke="#06b6d4"
                            strokeWidth={2}
                            dot={false}
                            connectNulls
                          />
                        </>
                      )}
                    </ComposedChart>
                  </ResponsiveContainer>
                </div>
              ) : (
                <div className="flex flex-col items-center py-8 text-sm text-gray-500 dark:text-zinc-400">
                  <AlertCircle className="h-8 w-8 text-gray-400" />
                  <p className="mt-3">{trendEmptyMessage}</p>
                </div>
              )}
              {focusDevice && (
                <div className="mt-4 flex flex-wrap items-center justify-between gap-2 rounded-lg bg-gray-50 px-3 py-2 text-xs text-gray-600 dark:bg-zinc-800 dark:text-zinc-300">
                  <span>Focus: {focusDevice.device.device_id}</span>
                  <span>
                    Latest:{" "}
                    {getWaterSurfaceDistance(focusDevice.reading) != null
                      ? `${getWaterSurfaceDistance(focusDevice.reading)!.toFixed(2)} m`
                      : "N/A"}
                  </span>
                  <span>
                    Slices: {trendChart.length} ({trendSampleCount} samples)
                  </span>
                  <span>
                    Window: {rangeStartDate?.toLocaleString() ?? "--"} -{" "}
                    {rangeEndDate?.toLocaleString() ?? "--"}
                  </span>
                </div>
              )}
            </CardContent>
          </Card>
        </div>

        <div className="space-y-4">
          <Card>
            <CardHeader className="px-3 pb-2 sm:px-6">
              <CardTitle className="flex items-center gap-2 text-sm sm:text-base">
                <AlertTriangle className="h-4 w-4 text-alert-600 sm:h-5 sm:w-5" />{" "}
                Active Alerts
              </CardTitle>
            </CardHeader>
            <CardContent className="px-3 sm:px-6">
              {filteredAlerts.length === 0 ? (
                <div className="flex flex-col items-center py-8 text-sm text-gray-500 dark:text-zinc-400">
                  <CheckCircle className="h-8 w-8 text-success-500" />
                  <p className="mt-3">No active alerts</p>
                </div>
              ) : (
                <div className="space-y-3">
                  {filteredAlerts.slice(0, 6).map(({ device, reading }) => {
                    const severity = reading?.alert_severity || "info";
                    const meta =
                      severityMeta[severity as keyof typeof severityMeta] ??
                      severityMeta.info;
                    const SeverityIcon = meta.icon;
                    return (
                      <div
                        key={device.id}
                        className="flex items-start gap-2.5 rounded-lg border border-gray-100 p-2.5 dark:border-zinc-800 sm:gap-3 sm:p-3"
                      >
                        <div
                          className={`hidden h-9 w-9 items-center justify-center rounded-full sm:flex ${meta.iconWrap}`}
                        >
                          <SeverityIcon className="h-4 w-4" />
                        </div>
                        <div className="min-w-0 flex-1">
                          <div className="flex items-center justify-between gap-2">
                            <p className="truncate text-sm font-semibold text-gray-900 dark:text-zinc-100">
                              {device.device_id}
                            </p>
                            <Badge variant={meta.badge}>{severity}</Badge>
                          </div>
                          <p className="mt-1 text-xs text-gray-500 dark:text-zinc-400">
                            Water surface distance{" "}
                            {getWaterSurfaceDistance(reading) != null
                              ? `${getWaterSurfaceDistance(reading)!.toFixed(2)} m`
                              : "N/A"}
                          </p>
                          <p className="mt-1 text-[11px] text-gray-400">
                            {reading?.timestamp
                              ? formatRelativeTime(reading.timestamp)
                              : "No recent reading"}
                          </p>
                        </div>
                      </div>
                    );
                  })}
                </div>
              )}
            </CardContent>
          </Card>

          {isAuthority && (
            <Card>
              <CardHeader className="pb-2">
                <CardTitle className="flex items-center gap-2">
                  <Shield className="h-5 w-5 text-primary-600" /> Response Queue
                </CardTitle>
              </CardHeader>
              <CardContent>
                {responseQueue.length === 0 ? (
                  <div className="flex flex-col items-center py-6 text-sm text-gray-500 dark:text-zinc-400">
                    <CheckCircle className="h-7 w-7 text-success-500" />
                    <p className="mt-2">No active responses</p>
                  </div>
                ) : (
                  <div className="space-y-2">
                    {responseQueue.map((emergency) => {
                      const statusColor = getStatusColor(
                        emergency.status,
                      ) as BadgeVariant;
                      return (
                        <Link
                          key={emergency.id}
                          to={`/emergencies/${emergency.id}`}
                          className="flex items-start gap-2.5 rounded-lg border border-gray-100 p-2.5 text-left transition-colors hover:bg-gray-50 dark:border-zinc-800 dark:hover:bg-zinc-800/50 sm:gap-3 sm:p-3"
                        >
                          <div className="flex h-9 w-9 items-center justify-center rounded-full bg-primary-50 dark:bg-primary-900/30">
                            <AlertCircle className="h-4 w-4 text-primary-600" />
                          </div>
                          <div className="min-w-0 flex-1">
                            <div className="flex items-center justify-between gap-2">
                              <p className="truncate text-sm font-semibold text-gray-900 dark:text-zinc-100">
                                {EMERGENCY_TYPE_LABELS[emergency.type]}
                              </p>
                              <Badge variant={statusColor} dot>
                                {STATUS_LABELS[emergency.status]}
                              </Badge>
                            </div>
                            <p className="mt-1 text-xs text-gray-500 dark:text-zinc-400">
                              {emergency.number_of_people} people impacted
                            </p>
                            <p className="mt-1 text-[11px] text-gray-400">
                              {formatRelativeTime(emergency.created_at)}
                            </p>
                          </div>
                        </Link>
                      );
                    })}
                  </div>
                )}
              </CardContent>
            </Card>
          )}

          <Card>
            <CardHeader className="pb-2">
              <CardTitle className="flex items-center gap-2">
                <MapPin className="h-5 w-5 text-info-600" /> Quick Actions
              </CardTitle>
            </CardHeader>
            <CardContent className="space-y-2">
              <Link
                to="/map"
                className={buttonVariants({
                  variant: "outline",
                  className: "w-full justify-between",
                })}
              >
                Open Live Map
                <MapPin className="h-4 w-4" />
              </Link>
              <Link
                to="/dashboard"
                className={buttonVariants({
                  variant: "outline",
                  className: "w-full justify-between",
                })}
              >
                Weather Dashboard
                <CloudSun className="h-4 w-4" />
              </Link>
            </CardContent>
          </Card>
        </div>
      </div>
    </div>
  );
}
