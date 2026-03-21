import { Navigate } from "react-router";
import { useAuth } from "@/hooks/use-auth";
import type { UserRole } from "@/types/user";
import { hasRole } from "@/types/user";
import { Loader2 } from "lucide-react";
import { requiresEmailVerification } from "@/lib/email-verification";

interface AuthGuardProps {
  children: React.ReactNode;
  minRole?: UserRole;
}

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
    // Keep unverified users inside login flow so verification actions stay visible.
    return <Navigate to="/login" replace />;
  }

  if (minRole && !hasRole(user, minRole)) {
    // Redirect to home (not login) because user is authenticated but unauthorized.
    return <Navigate to="/" replace />;
  }

  return <>{children}</>;
}
