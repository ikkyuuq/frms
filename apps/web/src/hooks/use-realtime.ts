import { useEffect, useState } from "react";
import { ref, onValue, query, orderByKey, limitToLast } from "firebase/database";
import { db } from "@/config/firebase";
import type { Emergency } from "@/types/emergency";
import type { DeviceReading } from "@/types/device";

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
