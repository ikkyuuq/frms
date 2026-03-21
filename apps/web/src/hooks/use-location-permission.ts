import { useEffect, useRef } from "react";
import { useAuth } from "./use-auth";
import { userService } from "@/services/user";

export function useLocationPermission() {
  const { user, refreshUser } = useAuth();
  // One prompt per mount/session to avoid repeatedly interrupting navigation.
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
            // Refresh is required because role-based scope decisions read
            // location from the cached user profile.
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
          // Force a fresh GPS fix for emergency-radius features.
          enableHighAccuracy: true,
          timeout: 10000,
          maximumAge: 0,
        }
      );
    };

    requestLocation();
  }, [refreshUser, user]);
}
