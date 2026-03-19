/**
 * @file Application-wide constants and environment variable bindings.
 *
 * All values are resolved at build time from Vite environment variables
 * (`VITE_*`). Falls back to safe defaults where noted.
 */

/** Base URL for the FRMS REST API. Empty string means same-origin (proxied). */
export const API_BASE_URL =
  import.meta.env.VITE_API_BASE_URL || "";

/** Mapbox GL JS access token for rendering map tiles. */
export const MAPBOX_TOKEN = import.meta.env.VITE_MAPBOX_TOKEN;

/** Default map centre — Kuala Lumpur, Malaysia (3.078155, 101.552719). */
export const DEFAULT_CENTER = { lat: 3.078155, lng: 101.552719 };

/** Default map zoom level on initial load. */
export const DEFAULT_ZOOM = 15;
