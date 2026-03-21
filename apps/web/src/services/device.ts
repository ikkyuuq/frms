import { apiFetch } from "@/config/api";
import type { Device, DeviceReading } from "@/types/device";

type ReadingQueryOptions = {
  limit?: number;
  startTime?: string;
  endTime?: string;
  sliceMinutes?: number;
  samples?: number;
};

function buildReadingQuery(params: ReadingQueryOptions) {
  const query = new URLSearchParams();

  if (params.limit != null) {
    query.set("limit", String(params.limit));
  }
  if (params.startTime) {
    query.set("start_time", params.startTime);
  }
  if (params.endTime) {
    query.set("end_time", params.endTime);
  }
  if (params.sliceMinutes != null) {
    // Slice controls server-side aggregation windows used by trend charts.
    query.set("slice_minutes", String(params.sliceMinutes));
  }
  if (params.samples != null) {
    query.set("samples", String(params.samples));
  }

  const queryString = query.toString();
  return queryString ? `?${queryString}` : "";
}

export const deviceService = {
  list: () => apiFetch<Device[]>("/devices"),
  get: (id: string) => apiFetch<Device>(`/devices/${id}`),
  // Defaults to 50 rows to keep chart hydration fast on initial page load.
  getReadings: (deviceId: string, limitOrOptions: number | ReadingQueryOptions = 50) => {
    // Backward-compatible overload lets older callers pass a simple limit while
    // newer dashboards can request time-bounded slices.
    const query =
      typeof limitOrOptions === "number"
        ? buildReadingQuery({ limit: limitOrOptions })
        : buildReadingQuery(limitOrOptions);

    return apiFetch<DeviceReading[]>(`/devices/${deviceId}/readings${query}`);
  },
  getLatestReading: (deviceId: string) =>
    apiFetch<DeviceReading>(`/devices/${deviceId}/readings/latest`),
};
