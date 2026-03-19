/**
 * @fileoverview Route protection component that guards authenticated and role-restricted routes.
 *
 * Enforces authentication by redirecting unauthenticated users to `/login`.
 * Optionally enforces a minimum {@link UserRole} via the `minRole` prop, redirecting
 * unauthorized users to `/`. Also blocks access if the user's Firebase email
 * has not been verified.
 */

import { Navigate } from "react-router";
import { useAuth } from "@/hooks/use-auth";
import type { UserRole } from "@/types/user";
import { hasRole } from "@/types/user";
import { Loader2 } from "lucide-react";
import { requiresEmailVerification } from "@/lib/email-verification";

/** Props for the {@link AuthGuard} component. */
interface AuthGuardProps {
  /** The child elements to render when the user is authorized. */
  children: React.ReactNode;
  /**
   * Minimum role required to access the wrapped route.
   * When omitted, only authentication (not role) is checked.
   */
  minRole?: UserRole;
}

/**
 * Protects child routes by enforcing authentication, email verification, and
 * optional role-based access control.
 *
 * - Shows a centered spinner while auth state is loading.
 * - Redirects to `/login` if the user is not authenticated or email is unverified.
 * - Redirects to `/` if the user lacks the required `minRole`.
 * - Renders `children` only when all checks pass.
 *
 * @param props - {@link AuthGuardProps}
 */
export function AuthGuard({ children, minRole }: AuthGuardProps) {
  const { user, loading, firebaseUser } = useAuth();

  if (loading) {
    return (
      <div className="flex h-screen items-center justify-center">
        <Loader2 className="h-8 w-8 animate-spin text-primary-600" />
      </div>
    );
  }

  if (!user) return <Navigate to="/login" replace />;

  if (requiresEmailVerification(firebaseUser)) {
    return <Navigate to="/login" replace />;
  }

  if (minRole && !hasRole(user, minRole)) {
    return <Navigate to="/" replace />;
  }

  return <>{children}</>;
}
