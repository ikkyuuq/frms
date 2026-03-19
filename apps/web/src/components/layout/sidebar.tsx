/**
 * @fileoverview Desktop sidebar navigation component.
 *
 * Renders a vertical list of navigation links filtered by the authenticated user's
 * role. Supports a collapsed (icon-only) mode on desktop and acts as a full-width
 * slide-over panel on mobile. Includes a settings link and a collapse toggle at
 * the bottom.
 */

import { NavLink } from "react-router";
import { cn } from "@/lib/utils";
import { useAuth } from "@/hooks/use-auth";
import { hasRole } from "@/types/user";
import {
  Home,
  Map,
  CloudSun,
  AlertTriangle,
  Shield,
  Users,
  Settings,
  ChevronLeft,
  Building2,
  X,
} from "lucide-react";

/** Props for the {@link Sidebar} component. */
interface SidebarProps {
  /** Whether the sidebar is in collapsed (icon-only) mode on desktop. */
  collapsed: boolean;
  /** Callback to toggle the collapsed state. */
  onToggle: () => void;
  /** Callback to close the mobile overlay sidebar. */
  onMobileClose?: () => void;
}

const navItems = [
  { to: "/", icon: Home, label: "Dashboard", minRole: null },
  { to: "/map", icon: Map, label: "Map", minRole: null },
  { to: "/dashboard", icon: CloudSun, label: "Weather", minRole: null },
  {
    to: "/emergencies",
    icon: AlertTriangle,
    label: "Emergencies",
    minRole: "responder" as const,
  },
  {
    to: "/teams",
    icon: Shield,
    label: "Teams",
    minRole: "responder_admin" as const,
  },
  {
    to: "/admin/authorities",
    icon: Building2,
    label: "Authorities",
    minRole: "admin" as const,
  },
  {
    to: "/admin/users",
    icon: Users,
    label: "Users",
    minRole: "admin" as const,
  },
];

export function Sidebar({ collapsed, onToggle, onMobileClose }: SidebarProps) {
  const { user } = useAuth();

  return (
    <aside
      className={cn(
        "flex h-full flex-col border-r border-gray-200 bg-white transition-all duration-200 dark:border-zinc-700 dark:bg-zinc-900",
        collapsed ? "w-16" : "w-60",
        // On mobile, always show full width (not collapsed)
        "max-md:w-60",
      )}
    >
      {/* Logo */}
      <div className="flex h-16 items-center justify-between border-b border-gray-200 px-4 dark:border-zinc-700">
        <div className="flex items-center gap-3">
          <img src="/frms-logo.svg" alt="FRMS" className="h-9 w-9 shrink-0 rounded-lg" />
          {(!collapsed) && (
            <span
              className={cn(
                "text-lg font-semibold text-gray-900 dark:text-zinc-100",
                collapsed && "hidden md:hidden",
                !collapsed && "block",
                // Always show on mobile overlay
                "max-md:block",
              )}
            >
              FRMS
            </span>
          )}
        </div>
        {/* Mobile close button */}
        {onMobileClose && (
          <button
            onClick={onMobileClose}
            className="rounded-lg p-1.5 text-gray-400 hover:bg-gray-100 dark:hover:bg-zinc-800 md:hidden"
          >
            <X className="h-5 w-5" />
          </button>
        )}
      </div>

      {/* Nav */}
      <nav className="flex-1 space-y-1 overflow-y-auto p-3">
        {navItems
          .filter((item) => !item.minRole || hasRole(user, item.minRole))
          .map((item) => (
            <NavLink
              key={item.to}
              to={item.to}
              end={item.to === "/"}
              onClick={onMobileClose}
              className={({ isActive }) =>
                cn(
                  "flex items-center gap-3 rounded-lg px-3 py-2.5 text-sm font-medium transition-colors",
                  isActive
                    ? "bg-primary-50 text-primary-700 dark:bg-primary-900/20 dark:text-primary-400"
                    : "text-gray-600 hover:bg-gray-100 dark:text-zinc-400 dark:hover:bg-zinc-800",
                  collapsed && "md:justify-center md:px-0",
                )
              }
            >
              <item.icon className="h-5 w-5 shrink-0" />
              <span
                className={cn(
                  collapsed && "md:hidden",
                  // Always show label on mobile
                  "max-md:inline",
                )}
              >
                {item.label}
              </span>
            </NavLink>
          ))}
      </nav>

      {/* Settings + Collapse */}
      <div className="border-t border-gray-200 p-3 dark:border-zinc-700">
        <NavLink
          to="/profile"
          onClick={onMobileClose}
          className={({ isActive }) =>
            cn(
              "flex items-center gap-3 rounded-lg px-3 py-2.5 text-sm font-medium transition-colors",
              isActive
                ? "bg-primary-50 text-primary-700 dark:bg-primary-900/20 dark:text-primary-400"
                : "text-gray-600 hover:bg-gray-100 dark:text-zinc-400 dark:hover:bg-zinc-800",
              collapsed && "md:justify-center md:px-0",
            )
          }
        >
          <Settings className="h-5 w-5 shrink-0" />
          <span className={cn(collapsed && "md:hidden", "max-md:inline")}>
            Settings
          </span>
        </NavLink>
        {/* Collapse toggle — hidden on mobile */}
        <button
          onClick={onToggle}
          className="mt-1 hidden w-full items-center justify-center gap-3 rounded-lg px-3 py-2 text-gray-400 hover:bg-gray-100 dark:hover:bg-zinc-800 md:flex"
        >
          <ChevronLeft
            className={cn(
              "h-5 w-5 transition-transform",
              collapsed && "rotate-180",
            )}
          />
        </button>
      </div>
    </aside>
  );
}
