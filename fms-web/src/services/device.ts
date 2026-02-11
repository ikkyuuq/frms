import { apiFetch } from "@/config/api";
import type { Device, DeviceReading } from "@/types/device";

export const deviceService = {
  list: () => apiFetch<Device[]>("/devices"),
  get: (id: string) => apiFetch<Device>(`/devices/${id}`),
  getReadings: (deviceId: string, limit = 50) =>
    apiFetch<DeviceReading[]>(
      `/devices/${deviceId}/readings?limit=${limit}`,
    ),
  getLatestReading: (deviceId: string) =>
    apiFetch<DeviceReading>(`/devices/${deviceId}/readings/latest`),
};
