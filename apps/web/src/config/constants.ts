export const API_BASE_URL =
  // Empty string intentionally means same-origin API (useful behind reverse proxy).
  import.meta.env.VITE_API_BASE_URL || "";

// Mapbox Access Token
export const MAPBOX_TOKEN = import.meta.env.VITE_MAPBOX_TOKEN;

// Default center is used for first render before user/authority scope is resolved.
export const DEFAULT_CENTER = { lat: 3.078155, lng: 101.552719 };
export const DEFAULT_ZOOM = 15;
