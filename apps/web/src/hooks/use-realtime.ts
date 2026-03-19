/**
 * @file Firebase Realtime Database subscription hooks for live data.
 *
 * Each hook subscribes to a specific database path and returns reactive state
 * that updates in real time. Subscriptions are automatically cleaned up on
 * unmount.
 */

import { useEffect, useState } from "react";
import { ref, onValue, query, orderByKey, limitToLast } from "firebase/database";
import { db } from "@/config/firebase";
import type { Emergency } from "@/types/emergency";
import type { DeviceReading } from "@/types/device";

/**
 * Subscribe to live updates for a single emergency.
 *
 * Listens at `emergencies/{emergencyId}/info` in the Realtime Database.
 *
 * @param emergencyId - The emergency document ID, or `undefined` to skip.
 * @returns The current {@link Emergency} data, or `null` if unavailable.
 */
export function useEmergencyRealtime(emergencyId: string | undefined) {
  const [data, setData] = useState<Emergency | null>(null);

  useEffect(() => {
    if (!emergencyId) return;
    const dbRef = ref(db, `emergencies/${emergencyId}/info`);
    const unsub = onValue(dbRef, (snapshot) => {
      const val = snapshot.val();
      setData(val ? (val as Emergency) : null);
    });
    return () => unsub();
  }, [emergencyId]);

  return data;
}

/**
 * Subscribe to live updates for the most recent 100 emergencies.
 *
 * Listens at the `emergencies` path, ordered by key and limited to the
 * last 100 entries. Each entry's `info` child is extracted.
 *
 * @returns A record mapping emergency IDs to their {@link Emergency} data.
 */
export function useAllEmergenciesRealtime() {
  const [data, setData] = useState<Record<string, Emergency>>({});

  useEffect(() => {
    const dbRef = query(ref(db, "emergencies"), orderByKey(), limitToLast(100));
    const unsub = onValue(dbRef, (snapshot) => {
      const val = snapshot.val();
      if (!val) {
        setData({});
        return;
      }
      const result: Record<string, Emergency> = {};
      for (const [id, entry] of Object.entries(val)) {
        const info = (entry as Record<string, unknown>)?.info;
        if (info) result[id] = info as Emergency;
      }
      setData(result);
    });
    return () => unsub();
  }, []);

  return data;
}

/**
 * Subscribe to live sensor readings from IoT monitoring devices.
 *
 * Listens at the `devices` path, ordered by key and limited to the
 * last 200 entries. Each device's `latest` child is extracted.
 *
 * @returns A record mapping device IDs to their latest {@link DeviceReading}.
 */
export function useDeviceReadingsRealtime() {
  const [data, setData] = useState<Record<string, DeviceReading>>({});

  useEffect(() => {
    const dbRef = query(ref(db, "devices"), orderByKey(), limitToLast(200));
    const unsub = onValue(dbRef, (snapshot) => {
      const val = snapshot.val();
      if (!val) {
        setData({});
        return;
      }
      const result: Record<string, DeviceReading> = {};
      for (const [deviceId, entry] of Object.entries(val)) {
        const latest = (entry as Record<string, unknown>)?.latest;
        if (latest) result[deviceId] = latest as DeviceReading;
      }
      setData(result);
    });
    return () => unsub();
  }, []);

  return data;
}
