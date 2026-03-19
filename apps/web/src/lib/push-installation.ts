/**
 * @file Push notification device installation ID management.
 *
 * Generates and persists a unique installation identifier used to correlate
 * FCM tokens with a specific browser/device instance on the backend.
 */

/** localStorage key for the persisted installation ID. */
const INSTALLATION_ID_KEY = "fms_push_installation_id_v1";

/** In-memory cache used as fallback when localStorage is unavailable. */
let inMemoryInstallationId: string | null = null;

/**
 * Generate a cryptographically random installation ID, falling back to a
 * timestamp-based ID when `crypto.randomUUID` is unavailable.
 */
function generateInstallationId(): string {
  if (typeof crypto !== "undefined" && typeof crypto.randomUUID === "function") {
    return crypto.randomUUID();
  }

  return `${Date.now()}-${Math.random().toString(36).slice(2, 12)}`;
}

/**
 * Retrieve or create a stable push-notification installation ID.
 *
 * Tries `localStorage` first; falls back to an in-memory value when storage
 * is restricted (e.g. private browsing, privacy settings). The ID is
 * deterministic across the session so the backend can de-duplicate tokens.
 *
 * @returns A unique installation identifier string.
 */
export function getPushInstallationId(): string {
  try {
    const existing = localStorage.getItem(INSTALLATION_ID_KEY);
    if (existing && existing.length > 0) {
      inMemoryInstallationId = existing;
      return existing;
    }
  } catch {
    // Storage can fail in privacy-restricted contexts.
  }

  if (inMemoryInstallationId && inMemoryInstallationId.length > 0) {
    return inMemoryInstallationId;
  }

  const installationId = generateInstallationId();
  inMemoryInstallationId = installationId;

  try {
    localStorage.setItem(INSTALLATION_ID_KEY, installationId);
  } catch {
    // Best-effort persistence only.
  }

  return installationId;
}
