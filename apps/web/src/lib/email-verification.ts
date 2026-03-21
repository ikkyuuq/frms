import type { User as FirebaseUser } from "firebase/auth";

const TRUSTED_SOCIAL_PROVIDERS = new Set(["google.com", "facebook.com", "apple.com"]);

export function requiresEmailVerification(user: FirebaseUser | null): boolean {
  if (!user?.email || user.emailVerified) {
    return false;
  }

  const providerIds = user.providerData.map((provider) => provider.providerId);

  if (providerIds.includes("phone")) {
    return false;
  }

  const hasTrustedSocialProvider = providerIds.some((providerId) =>
    TRUSTED_SOCIAL_PROVIDERS.has(providerId),
  );

  if (hasTrustedSocialProvider) {
    // Mirrors backend auth policy so web gating stays consistent with server
    // identity_verified decisions.
    return false;
  }

  // Password-based accounts are the only flow that must verify email ownership.
  return true;
}
