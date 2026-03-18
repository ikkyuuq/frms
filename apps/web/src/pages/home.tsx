import { useEffect, useMemo, useRef, useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { Link } from "react-router";
import { deviceService } from "@/services/device";
import { emergencyService } from "@/services/emergency";
import { authorityService } from "@/services/authority";
import { useDeviceReadingsRealtime } from "@/hooks/use-realtime";
import { useAuth } from "@/hooks/use-auth";
import { hasRole } from "@/types/user";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Skeleton } from "@/components/ui/skeleton";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { Select } from "@/components/ui/select";
import { buttonVariants } from "@/components/ui/button";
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
  AreaChart,
  CartesianGrid,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from "recharts";

type ScopeSource = "global" | "authority" | "user" | "none";
type StatusFilter = "all" | "active" | "inactive" | "maintenance";
type SeverityFilter = "all" | "critical" | "danger" | "info";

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
  return reading?.water_surface_distance ?? reading?.water_level;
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
  const isSuperAdmin = user?.role === "admin";
  const isAdminAuthority = user?.role === "responder_admin";
  const isAuthority = hasRole(user, "responder");
  const [statusFilter, setStatusFilter] = useState<StatusFilter>("all");
  const [severityFilter, setSeverityFilter] = useState<SeverityFilter>("all");
  const [focusDeviceId, setFocusDeviceId] = useState("");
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
    return devicesWithReadings
      .filter(({ reading }) => getWaterSurfaceDistance(reading) != null)
      .sort(
        (a, b) =>
          (getWaterSurfaceDistance(a.reading) ?? Number.POSITIVE_INFINITY) -
          (getWaterSurfaceDistance(b.reading) ?? Number.POSITIVE_INFINITY),
      )
      .slice(0, 8)
      .map(({ device }) => device.device_id);
  }, [devicesWithReadings]);

  useEffect(() => {
    if (focusOptions.length === 0) {
      if (focusDeviceId) setFocusDeviceId("");
      return;
    }
    if (!focusDeviceId || !focusOptions.includes(focusDeviceId)) {
      setFocusDeviceId(focusOptions[0]);
    }
  }, [focusDeviceId, focusOptions]);

  const { data: focusReadings, isLoading: focusLoading } = useQuery({
    queryKey: ["device-readings", focusDeviceId, "24h"],
    queryFn: () => deviceService.getReadings(focusDeviceId, 24),
    enabled: !!focusDeviceId,
  });

  const focusDevice = devicesWithReadings.find(
    (item) => item.device.device_id === focusDeviceId,
  );

  const focusChart = useMemo(() => {
    return (
      focusReadings
        ?.filter((reading) => getWaterSurfaceDistance(reading) != null)
        .slice()
        .reverse()
        .map((reading) => ({
          time: new Date(reading.timestamp).toLocaleTimeString([], {
            hour: "2-digit",
            minute: "2-digit",
          }),
          water_surface_distance: getWaterSurfaceDistance(reading),
        })) ?? []
    );
  }, [focusReadings]);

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
                  <Waves className="h-5 w-5 text-info-600" /> Water Surface
                  Distance Trend
                </CardTitle>
                <Select
                  value={focusDeviceId}
                  onChange={(e) => setFocusDeviceId(e.target.value)}
                  className="h-8 text-xs"
                  disabled={focusOptions.length === 0}
                >
                  {focusOptions.length === 0 ? (
                      <option value="">No distance data</option>
                  ) : (
                    focusOptions.map((deviceId) => (
                      <option key={deviceId} value={deviceId}>
                        {deviceId}
                      </option>
                    ))
                  )}
                </Select>
              </div>
            </CardHeader>
            <CardContent>
              {focusLoading ? (
                <Skeleton className="h-48" />
              ) : focusChart.length > 1 ? (
                <div className="h-48">
                  <ResponsiveContainer width="100%" height="100%">
                    <AreaChart
                      data={focusChart}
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
                      <YAxis
                        tick={{ fontSize: 10 }}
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
                      <Area
                        type="monotone"
                        dataKey="water_surface_distance"
                        stroke="#3b82f6"
                        strokeWidth={2}
                        fillOpacity={1}
                        fill="url(#waterTrend)"
                      />
                    </AreaChart>
                  </ResponsiveContainer>
                </div>
              ) : (
                <div className="flex flex-col items-center py-8 text-sm text-gray-500 dark:text-zinc-400">
                  <AlertCircle className="h-8 w-8 text-gray-400" />
                  <p className="mt-3">
                    No water surface distance history available
                  </p>
                </div>
              )}
              {focusDevice && (
                <div className="mt-4 flex items-center justify-between rounded-lg bg-gray-50 px-3 py-2 text-xs text-gray-600 dark:bg-zinc-800 dark:text-zinc-300">
                  <span>Focus: {focusDevice.device.device_id}</span>
                  <span>
                    Latest:{" "}
                    {getWaterSurfaceDistance(focusDevice.reading) != null
                      ? `${getWaterSurfaceDistance(focusDevice.reading)!.toFixed(2)} m`
                      : "N/A"}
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
