/**
 * Device service for the FRMS web dashboard.
 *
 * Provides read access to the IoT sensor device registry and their
 * time-series readings. Supports flexible querying of historical
 * readings with time-range, sampling, and limit parameters.
 */

import { apiFetch } from "@/config/api";
import type { Device, DeviceReading } from "@/types/device";

/**
 * Options for querying device readings.
 *
 * All fields are optional. When omitted the backend applies sensible
 * defaults (typically the most recent readings in ascending order).
 */
type ReadingQueryOptions = {
  /** Maximum number of readings to return. */
  limit?: number;

  /** ISO-8601 lower bound (inclusive) for the time range. */
  startTime?: string;

  /** ISO-8601 upper bound (inclusive) for the time range. */
  endTime?: string;

  /**
   * Aggregate readings into fixed-duration slices (minutes).
   *
   * Useful for down-sampling large time ranges for chart rendering.
   */
  sliceMinutes?: number;

  /**
   * Minimum number of raw samples per slice (used with `sliceMinutes`).
   *
   * Slices with fewer samples are omitted from the result.
   */
  samples?: number;
};

/**
 * Build a query-string fragment from reading query options.
 *
 * @param params - The query options.
 * @returns A URL-encoded query string prefixed with `?`, or an empty
 *   string if no options were provided.
 */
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
    query.set("slice_minutes", String(params.sliceMinutes));
  }
  if (params.samples != null) {
    query.set("samples", String(params.samples));
  }

  const queryString = query.toString();
  return queryString ? `?${queryString}` : "";
}

export const deviceService = {
  /**
   * List all registered sensor devices.
   *
   * @returns Array of {@link Device} objects.
   */
  list: () => apiFetch<Device[]>("/devices"),

  /**
   * Retrieve a single device by its record ID.
   *
   * @param id - Device record UUID.
   * @returns The device record.
   */
  get: (id: string) => apiFetch<Device>(`/devices/${id}`),

  /**
   * Retrieve historical readings for a device.
   *
   * Accepts either a simple numeric limit or a full
   * {@link ReadingQueryOptions} object for time-range and
   * down-sampling control.
   *
   * @param deviceId - Hardware device ID.
   * @param limitOrOptions - Maximum count or query options (default: 50).
   * @returns Array of {@link DeviceReading} objects.
   */
  getReadings: (deviceId: string, limitOrOptions: number | ReadingQueryOptions = 50) => {
    const query =
      typeof limitOrOptions === "number"
        ? buildReadingQuery({ limit: limitOrOptions })
        : buildReadingQuery(limitOrOptions);

    return apiFetch<DeviceReading[]>(`/devices/${deviceId}/readings${query}`);
  },

  /**
   * Retrieve the single most recent reading for a device.
   *
   * @param deviceId - Hardware device ID.
   * @returns The latest {@link DeviceReading}.
   */
  getLatestReading: (deviceId: string) =>
    apiFetch<DeviceReading>(`/devices/${deviceId}/readings/latest`),
};
