/**
 * @fileoverview Main application layout shell that composes the sidebar, header,
 * mobile bottom navigation, and page content area.
 *
 * Provides a responsive layout with a collapsible desktop sidebar that doubles as
 * a slide-over overlay on mobile. Automatically requests the browser geolocation
 * permission and resets the mobile sidebar on route changes.
 */

import { useState, useEffect } from "react";
import { Outlet, useLocation } from "react-router";
import { Sidebar } from "./sidebar";
import { Header } from "./header";
import { MobileNav } from "./mobile-nav";
import { cn } from "@/lib/utils";
import { useLocationPermission } from "@/hooks/use-location-permission";

/**
 * Root layout component rendered inside the authenticated route tree.
 *
 * Layout structure (desktop):
 * ```
 * ┌──────────┬────────────────────────────┐
 * │  Sidebar │  Header                    │
 * │          ├────────────────────────────┤
 * │          │  <Outlet /> (main content) │
 * └──────────┴────────────────────────────┘
 * ```
 *
 * On mobile the sidebar becomes a full-screen overlay toggled by the header
 * hamburger button, and a fixed bottom navigation bar replaces it.
 */
export function AppLayout() {
  const [collapsed, setCollapsed] = useState(false);
  const [mobileOpen, setMobileOpen] = useState(false);
  const location = useLocation();

  useLocationPermission();

  // Close mobile sidebar on route change
  useEffect(() => {
    setMobileOpen(false);
  }, [location.pathname]);

  // Prevent body scroll when mobile sidebar is open
  useEffect(() => {
    if (mobileOpen) {
      document.body.style.overflow = "hidden";
    } else {
      document.body.style.overflow = "";
    }
    return () => {
      document.body.style.overflow = "";
    };
  }, [mobileOpen]);

  return (
    <div className="min-h-screen bg-gray-50 dark:bg-zinc-950">
      {/* Mobile overlay */}
      {mobileOpen && (
        <div
          className="fixed inset-0 z-40 bg-black/50 md:hidden"
          onClick={() => setMobileOpen(false)}
        />
      )}

      {/* Sidebar — hidden on mobile, shown as overlay when mobileOpen */}
      <div
        className={cn(
          "fixed inset-y-0 left-0 z-50 transition-transform duration-200 md:translate-x-0",
          mobileOpen ? "translate-x-0" : "-translate-x-full",
        )}
      >
        <Sidebar
          collapsed={collapsed}
          onToggle={() => setCollapsed(!collapsed)}
          onMobileClose={() => setMobileOpen(false)}
        />
      </div>

      {/* Main content */}
      <div
        className={cn(
          "transition-all duration-200",
          // On mobile: no margin (sidebar is overlay)
          // On md+: margin matches sidebar width
          "ml-0 md:ml-60",
          collapsed && "md:ml-16",
        )}
      >
        <Header onMenuClick={() => setMobileOpen(true)} />
        <main className="p-3 pb-20 sm:p-4 md:p-6 md:pb-6">
          <Outlet />
        </main>
      </div>

      {/* Mobile bottom navigation */}
      <MobileNav />
    </div>
  );
}
