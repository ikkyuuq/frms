/// <reference types="vite/client" />

declare module "react-map-gl/mapbox" {
  import type { ComponentType, RefObject } from "react";
  import type { Map } from "mapbox-gl";

  export interface ViewState {
    longitude: number;
    latitude: number;
    zoom: number;
    bearing?: number;
    pitch?: number;
    padding?: { top: number; bottom: number; left: number; right: number };
  }

  export interface MapRef {
    getMap(): Map;
    flyTo(options: {
      center: [number, number];
      zoom?: number;
      duration?: number;
    }): void;
  }

  export interface MapProps {
    ref?: RefObject<MapRef | null>;
    initialViewState?: Partial<ViewState>;
    mapboxAccessToken?: string;
    mapStyle?: string;
    style?: React.CSSProperties;
    children?: React.ReactNode;
    onClick?: (e: { lngLat: { lng: number; lat: number } }) => void;
  }

  export interface MarkerProps {
    longitude: number;
    latitude: number;
    anchor?: string;
    children?: React.ReactNode;
    onClick?: (e: { originalEvent: MouseEvent }) => void;
  }

  export interface SourceProps {
    id: string;
    type: string;
    tiles?: string[];
    tileSize?: number;
    children?: React.ReactNode;
  }

  export interface LayerProps {
    id: string;
    type: string;
    paint?: Record<string, unknown>;
  }

  export interface NavigationControlProps {
    position?: string;
  }

  const MapGL: ComponentType<MapProps>;
  export const Marker: ComponentType<MarkerProps>;
  export const Source: ComponentType<SourceProps>;
  export const Layer: ComponentType<LayerProps>;
  export const NavigationControl: ComponentType<NavigationControlProps>;
  export default MapGL;
}
