const INSTALLATION_ID_KEY = "fms_push_installation_id_v1";

function generateInstallationId(): string {
  if (typeof crypto !== "undefined" && typeof crypto.randomUUID === "function") {
    return crypto.randomUUID();
  }

  return `${Date.now()}-${Math.random().toString(36).slice(2, 12)}`;
}

export function getPushInstallationId(): string {
  const existing = localStorage.getItem(INSTALLATION_ID_KEY);
  if (existing && existing.length > 0) {
    return existing;
  }

  const installationId = generateInstallationId();
  localStorage.setItem(INSTALLATION_ID_KEY, installationId);
  return installationId;
}
