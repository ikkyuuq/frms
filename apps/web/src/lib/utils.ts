import { type ClassValue, clsx } from "clsx";
import { twMerge } from "tailwind-merge";

export function cn(...inputs: ClassValue[]) {
  // twMerge resolves Tailwind class conflicts after conditional composition.
  return twMerge(clsx(inputs));
}

export function formatRelativeTime(date: string | Date): string {
  const now = new Date();
  const d = new Date(date);
  const diffMs = now.getTime() - d.getTime();
  const diffMin = Math.floor(diffMs / 60000);
  const diffHr = Math.floor(diffMin / 60);
  const diffDay = Math.floor(diffHr / 24);

  if (diffMin < 1) return "Just now";
  if (diffMin < 60) return `${diffMin}m ago`;
  if (diffHr < 24) return `${diffHr}h ago`;
  if (diffDay < 7) return `${diffDay}d ago`;
  // Fall back to locale date for older events to keep labels compact in tables.
  return d.toLocaleDateString();
}

export function formatTemperature(temp: number): string {
  return `${Math.round(temp)}°C`;
}

export function formatWindDirection(degrees: number): string {
  const directions = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"];
  const index = Math.round(degrees / 45) % 8;
  return directions[index];
}

export function getStatusColor(status: string): string {
  switch (status) {
    case "pending":
      return "warning";
    case "accepted":
      return "info";
    case "assigned":
      return "info";
    case "dispatched":
      return "info";
    case "on_scene":
      // Backward-compatible status from older emergency lifecycle versions.
      return "success";
    case "resolved":
      return "success";
    case "expired":
      return "alert";
    case "cancelled":
      return "alert";
    default:
      return "info";
  }
}

export function getSeverityColor(severity: string): string {
  switch (severity) {
    case "critical":
      return "alert";
    case "danger":
      return "alert";
    case "warning":
      return "warning";
    case "info":
      return "info";
    default:
      return "info";
  }
}

export function formatCoordinate(lat: number, lng: number): string {
  return `${lat.toFixed(4)}, ${lng.toFixed(4)}`;
}
