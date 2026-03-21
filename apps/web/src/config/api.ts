import { auth } from "./firebase";
import { API_BASE_URL } from "./constants";

async function getToken(): Promise<string | null> {
  const user = auth.currentUser;
  if (!user) return null;
  // Let Firebase SDK decide refresh timing; forcing refresh on every request
  // would add latency and extra auth traffic.
  return user.getIdToken();
}

export async function apiFetch<T>(
  path: string,
  options: RequestInit = {},
): Promise<T> {
  const token = await getToken();
  const headers: Record<string, string> = {
    "Content-Type": "application/json",
    ...(options.headers as Record<string, string>),
  };
  if (token) headers["Authorization"] = `Bearer ${token}`;

  const controller = new AbortController();
  // Frontend timeout is intentionally shorter than most infra timeouts so the UI
  // can recover quickly instead of waiting for hung connections.
  const timeout = setTimeout(() => controller.abort(), 30000);

  let res: Response;
  try {
    res = await fetch(`${API_BASE_URL}/api/v1${path}`, {
      ...options,
      headers,
      signal: controller.signal,
    });
  } finally {
    clearTimeout(timeout);
  }

  // Parse from text first so we can surface a stable error when gateways return
  // HTML/plain responses during outages.
  const text = await res.text();
  let json: { success: boolean; message?: string; data?: unknown };
  try {
    json = JSON.parse(text);
  } catch {
    throw new Error(`Unexpected response from server (status ${res.status})`);
  }

  if (!res.ok || !json.success) {
    // Backend wraps domain failures in 200 responses with success=false.
    throw new Error(json.message || `API error ${res.status}`);
  }

  return json.data as T;
}
