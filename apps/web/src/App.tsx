import { BrowserRouter, Routes, Route } from "react-router";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { AuthContext, useAuthProvider } from "@/hooks/use-auth";
import { useFCM } from "@/hooks/use-fcm";
import { AuthGuard } from "@/components/auth/auth-guard";
import { AppLayout } from "@/components/layout/app-layout";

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

function FCMProvider({ children }: { children: React.ReactNode }) {
  useFCM();
  return <>{children}</>;
}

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
            <AuthGuard minRole="member_authority">
              <EmergencyListPage />
            </AuthGuard>
          }
        />
        <Route
          path="emergencies/:id"
          element={
            <AuthGuard minRole="member_authority">
              <EmergencyDetailPage />
            </AuthGuard>
          }
        />
        <Route
          path="teams"
          element={
            <AuthGuard minRole="admin_authority">
              <TeamListPage />
            </AuthGuard>
          }
        />
        <Route
          path="teams/:id"
          element={
            <AuthGuard minRole="admin_authority">
              <TeamDetailPage />
            </AuthGuard>
          }
        />
        <Route
          path="admin/users"
          element={
            <AuthGuard minRole="super_admin">
              <AdminUsersPage />
            </AuthGuard>
          }
        />
        <Route
          path="admin/authorities"
          element={
            <AuthGuard minRole="super_admin">
              <AdminAuthoritiesPage />
            </AuthGuard>
          }
        />
        <Route
          path="admin/authorities/:id"
          element={
            <AuthGuard minRole="super_admin">
              <AdminAuthorityDetailPage />
            </AuthGuard>
          }
        />
      </Route>
    </Routes>
  );
}

export default function App() {
  const authValue = useAuthProvider();

  return (
    <AuthContext.Provider value={authValue}>
      <QueryClientProvider client={queryClient}>
        <BrowserRouter>
          <FCMProvider>
            <AppRoutes />
          </FCMProvider>
        </BrowserRouter>
      </QueryClientProvider>
    </AuthContext.Provider>
  );
}
