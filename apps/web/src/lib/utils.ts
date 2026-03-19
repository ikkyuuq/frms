/**
 * @file General-purpose utility functions for the FRMS web dashboard.
 *
 * Includes className merging, time / temperature / coordinate formatters,
 * and status-to-color mapping helpers used across UI components.
 */

import { type ClassValue, clsx } from "clsx";
import { twMerge } from "tailwind-merge";

/**
 * Merge Tailwind CSS class names, deduplicating conflicts via `tailwind-merge`.
 *
 * @param inputs - Any number of class values accepted by `clsx`.
 * @returns A single deduplicated className string.
 */
export function cn(...inputs: ClassValue[]) {
  return twMerge(clsx(inputs));
}

/**
 * Format a date as a human-readable relative time string (e.g. "5m ago", "2h ago").
 *
 * @param date - An ISO date string or `Date` object.
 * @returns A relative time label, falling back to `toLocaleDateString` for
 *          dates older than 7 days.
 */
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
  return d.toLocaleDateString();
}

/**
 * Format a temperature value with a degree symbol.
 *
 * @param temp - Temperature in degrees Celsius.
 * @returns A formatted string (e.g. `"27°C"`).
 */
export function formatTemperature(temp: number): string {
  return `${Math.round(temp)}°C`;
}

/**
 * Convert a wind direction in degrees to a 16-point compass abbreviation.
 *
 * @param degrees - Wind direction in degrees (0–360).
 * @returns A compass direction string (e.g. `"N"`, `"NE"`, `"SW"`).
 */
export function formatWindDirection(degrees: number): string {
  const directions = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"];
  const index = Math.round(degrees / 45) % 8;
  return directions[index];
}

/**
 * Map an emergency or response status to a semantic UI color token.
 *
 * @param status - The status string (e.g. `"pending"`, `"on_scene"`, `"resolved"`).
 * @returns One of `"warning"`, `"info"`, `"success"`, or `"alert"`.
 */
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

/**
 * Map a flood severity level to a semantic UI color token.
 *
 * @param severity - The severity string (`"critical"`, `"danger"`, `"warning"`, `"info"`).
 * @returns One of `"alert"`, `"warning"`, or `"info"`.
 */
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

/**
 * Format a latitude/longitude pair for display.
 *
 * @param lat - Latitude in decimal degrees.
 * @param lng - Longitude in decimal degrees.
 * @returns A formatted coordinate string (e.g. `"3.0782, 101.5527"`).
 */
export function formatCoordinate(lat: number, lng: number): string {
  return `${lat.toFixed(4)}, ${lng.toFixed(4)}`;
}
