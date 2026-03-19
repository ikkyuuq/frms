/**
 * @file API client configuration for the FRMS backend.
 *
 * Provides a typed {@link apiFetch} wrapper around the native `fetch` API that
 * automatically attaches the current Firebase ID token as a Bearer header and
 * enforces a 30-second timeout.
 */

import { auth } from "./firebase";
import { API_BASE_URL } from "./constants";

/**
 * Retrieves the current Firebase user's ID token, or `null` if unauthenticated.
 */
async function getToken(): Promise<string | null> {
  const user = auth.currentUser;
  if (!user) return null;
  return user.getIdToken();
}

/**
 * Typed fetch wrapper for the FRMS REST API (v1).
 *
 * Automatically:
 * - Injects the Firebase Bearer token when available
 * - Sets `Content-Type: application/json`
 * - Enforces a 30-second abort timeout
 * - Parses the `{ success, message, data }` envelope and throws on errors
 *
 * @typeParam T - Expected shape of `response.data`.
 * @param path  - API path relative to `/api/v1` (e.g. `"/emergencies"`).
 * @param options - Standard `fetch` options (method, body, headers, etc.).
 * @returns The parsed `data` field cast to `T`.
 * @throws {Error} If the HTTP status is not OK, `success` is false, or the
 *         response body is not valid JSON.
 */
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

  const text = await res.text();
  let json: { success: boolean; message?: string; data?: unknown };
  try {
    json = JSON.parse(text);
  } catch {
    throw new Error(`Unexpected response from server (status ${res.status})`);
  }

  if (!res.ok || !json.success) {
    throw new Error(json.message || `API error ${res.status}`);
  }

  return json.data as T;
}
