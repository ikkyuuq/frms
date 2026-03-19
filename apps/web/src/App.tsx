/**
 * @file Root application component for the FRMS web dashboard.
 *
 * Sets up the global provider hierarchy (auth, React Query, routing, FCM, error boundary)
 * and defines the route tree. Authenticated routes are wrapped in {@link AuthGuard} and
 * {@link AppLayout}; role-based sub-guards protect responder and admin sections.
 */

import { BrowserRouter, Routes, Route } from "react-router";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { AuthContext, useAuthProvider } from "@/hooks/use-auth";
import { FCMProvider } from "@/hooks/use-fcm";
import { AuthGuard } from "@/components/auth/auth-guard";
import { AppLayout } from "@/components/layout/app-layout";
import { ErrorBoundary } from "@/components/ui/error-boundary";

import LoginPage from "@/pages/login";
import HomePage from "@/pages/home";
import MapPage from "@/pages/map";
import DashboardPage from "@/pages/dashboard";
import NotificationsPage from "@/pages/notifications";
import ProfilePage from "@/pages/profile";
import EmergencyListPage from "@/pages/emergencies/index";
import EmergencyDetailPage from "@/pages/emergencies/detail";
import TeamListPage from "@/pages/teams/index";
import TeamDetailPage from "@/pages/teams/detail";
import AdminUsersPage from "@/pages/admin/users";
import AdminAuthoritiesPage from "@/pages/admin/authorities";
import AdminAuthorityDetailPage from "@/pages/admin/authority-detail";
import NotFoundPage from "@/pages/not-found";

/** Shared React Query client — 30 s stale time, 30 min GC, no refetch on focus. */
const queryClient = new QueryClient({
  defaultOptions: {
    queries: {
      staleTime: 30_000,
      gcTime: 30 * 60_000,
      retry: 1,
      refetchOnWindowFocus: false,
    },
    mutations: {
      retry: 0,
    },
  },
});

/** Route tree — public login page, authenticated layout routes, and a 404 catch-all. */
function AppRoutes() {
  return (
    <Routes>
      <Route path="/login" element={<LoginPage />} />
      <Route
        element={
          <AuthGuard>
            <AppLayout />
          </AuthGuard>
        }
      >
        <Route index element={<HomePage />} />
        <Route path="map" element={<MapPage />} />
        <Route path="dashboard" element={<DashboardPage />} />
        <Route path="notifications" element={<NotificationsPage />} />
        <Route path="profile" element={<ProfilePage />} />
        <Route
          path="emergencies"
          element={
            <AuthGuard minRole="responder">
              <EmergencyListPage />
            </AuthGuard>
          }
        />
        <Route
          path="emergencies/:id"
          element={
            <AuthGuard minRole="responder">
              <EmergencyDetailPage />
            </AuthGuard>
          }
        />
        <Route
          path="teams"
          element={
            <AuthGuard minRole="responder_admin">
              <TeamListPage />
            </AuthGuard>
          }
        />
        <Route
          path="teams/:id"
          element={
            <AuthGuard minRole="responder_admin">
              <TeamDetailPage />
            </AuthGuard>
          }
        />
        <Route
          path="admin/users"
          element={
            <AuthGuard minRole="admin">
              <AdminUsersPage />
            </AuthGuard>
          }
        />
        <Route
          path="admin/authorities"
          element={
            <AuthGuard minRole="admin">
              <AdminAuthoritiesPage />
            </AuthGuard>
          }
        />
        <Route
          path="admin/authorities/:id"
          element={
            <AuthGuard minRole="admin">
              <AdminAuthorityDetailPage />
            </AuthGuard>
          }
        />
      </Route>
      <Route path="*" element={<NotFoundPage />} />
    </Routes>
  );
}

/** Root component — wires up Auth, QueryClient, Router, FCM, and ErrorBoundary providers. */
export default function App() {
  const authValue = useAuthProvider();

  return (
    <AuthContext.Provider value={authValue}>
      <QueryClientProvider client={queryClient}>
        <BrowserRouter>
          <FCMProvider>
            <ErrorBoundary>
              <AppRoutes />
            </ErrorBoundary>
          </FCMProvider>
        </BrowserRouter>
      </QueryClientProvider>
    </AuthContext.Provider>
  );
}
