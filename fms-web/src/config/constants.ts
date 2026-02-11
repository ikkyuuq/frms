export const API_BASE_URL =
  import.meta.env.VITE_API_BASE_URL || "https://fms.thekittipongpras.work";

// Mapbox Access Token
export const MAPBOX_TOKEN = import.meta.env.VITE_MAPBOX_TOKEN;

// 13.661563, 100.613973 THAI
// 3.078155, 101.552719 MY
export const DEFAULT_CENTER = { lat: 3.078155, lng: 101.552719 };
export const DEFAULT_ZOOM = 15;
