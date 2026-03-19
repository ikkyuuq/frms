/**
 * @file Email verification flow utilities.
 *
 * Determines whether a Firebase user needs to complete email verification
 * based on their linked authentication providers. Trusted social providers
 * (Google, Facebook, Apple) and phone auth are exempt from verification.
 */

import type { User as FirebaseUser } from "firebase/auth";

/** Social identity providers whose email is considered pre-verified. */
const TRUSTED_SOCIAL_PROVIDERS = new Set(["google.com", "facebook.com", "apple.com"]);

/**
 * Determine whether the given Firebase user must verify their email address.
 *
 * Returns `false` when:
 * - The user has no email, or the email is already verified.
 * - The user signed in via phone authentication.
 * - The user linked a trusted social provider (Google, Facebook, Apple).
 *
 * @param user - A Firebase `User` object, or `null` if signed out.
 * @returns `true` if email verification is required before proceeding.
 */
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
    return false;
  }

  return true;
}
