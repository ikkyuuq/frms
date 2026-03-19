/**
 * @file Geolocation permission hook for the FRMS dashboard.
 *
 * Automatically requests the user's geolocation once after login (if not
 * already stored) and persists the coordinates to the backend via
 * {@link userService.updateLocation}.
 */

import { useEffect, useRef } from "react";
import { useAuth } from "./use-auth";
import { userService } from "@/services/user";

/**
 * Hook that requests browser geolocation permission and sends the user's
 * coordinates to the backend.
 *
 * Behaviour:
 * - Fires once per session (guarded by a `useRef` flag).
 * - Skips when the user already has `latitude`/`longitude` set.
 * - Uses high-accuracy mode with a 10-second timeout.
 * - Silently ignores denial / unsupported browsers.
 */
export function useLocationPermission() {
  const { user, refreshUser } = useAuth();
  const hasRequestedRef = useRef(false);

  useEffect(() => {
    if (
      !user ||
      hasRequestedRef.current ||
      (user.latitude != null && user.longitude != null)
    ) {
      return;
    }

    const requestLocation = async () => {
      if (!navigator.geolocation) {
        console.warn("Geolocation is not supported by this browser");
        return;
      }

      hasRequestedRef.current = true;

      navigator.geolocation.getCurrentPosition(
        async (position) => {
          const { latitude, longitude } = position.coords;
          try {
            await userService.updateLocation(latitude, longitude);
            await refreshUser();
            console.log("Location updated successfully:", { latitude, longitude });
          } catch (error) {
            console.error("Failed to update location:", error);
          }
        },
        (error) => {
          console.warn("Location permission denied or error:", error.message);
        },
        {
          enableHighAccuracy: true,
          timeout: 10000,
          maximumAge: 0,
        }
      );
    };

    requestLocation();
  }, [refreshUser, user]);
}
