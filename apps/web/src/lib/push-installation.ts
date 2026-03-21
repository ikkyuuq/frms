const INSTALLATION_ID_KEY = "fms_push_installation_id_v1";
let inMemoryInstallationId: string | null = null;

function generateInstallationId(): string {
  if (typeof crypto !== "undefined" && typeof crypto.randomUUID === "function") {
    return crypto.randomUUID();
  }

  return `${Date.now()}-${Math.random().toString(36).slice(2, 12)}`;
}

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
    // Fallback keeps identifier stable for this session when storage is blocked.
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
