/**
 * @fileoverview Mobile bottom navigation bar shown on screens below the `md` breakpoint.
 *
 * Displays up to {@link MAX_ITEMS} navigation links filtered by the current user's role.
 * Includes iOS safe-area inset padding for devices with a bottom notch/gesture bar.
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
  Bell,
  User,
} from "lucide-react";
import type { UserRole } from "@/types/user";

/** Definition of a single item in the mobile bottom navigation. */
interface NavItem {
  /** Route path the item links to. */
  to: string;
  /** Lucide icon component rendered above the label. */
  icon: typeof Home;
  /** Short text label displayed below the icon. */
  label: string;
  /** Minimum role required to show this item, or `null` for public items. */
  minRole: UserRole | null;
}

const navItems: NavItem[] = [
  { to: "/", icon: Home, label: "Home", minRole: null },
  { to: "/map", icon: Map, label: "Map", minRole: null },
  { to: "/dashboard", icon: CloudSun, label: "Weather", minRole: null },
  {
    to: "/emergencies",
    icon: AlertTriangle,
    label: "Emergencies",
    minRole: "responder",
  },
  { to: "/teams", icon: Shield, label: "Teams", minRole: "responder_admin" },
  { to: "/notifications", icon: Bell, label: "Alerts", minRole: null },
  { to: "/profile", icon: User, label: "Profile", minRole: null },
];

// Maximum items we display on the bottom nav to prevent overflow
const MAX_ITEMS = 5;

export function MobileNav() {
  const { user } = useAuth();

  const visibleItems = navItems
    .filter((item) => !item.minRole || hasRole(user, item.minRole))
    .slice(0, MAX_ITEMS);

  return (
    <nav className="fixed inset-x-0 bottom-0 z-30 border-t border-gray-200 bg-white/95 backdrop-blur dark:border-zinc-700 dark:bg-zinc-900/95 md:hidden">
      <div className="flex items-stretch justify-around">
        {visibleItems.map((item) => (
          <NavLink
            key={item.to}
            to={item.to}
            end={item.to === "/"}
            className={({ isActive }) =>
              cn(
                "flex min-w-0 flex-1 flex-col items-center gap-0.5 px-1 py-2 text-[10px] font-medium transition-colors",
                isActive
                  ? "text-primary-600 dark:text-primary-400"
                  : "text-gray-500 dark:text-zinc-400",
              )
            }
          >
            {({ isActive }) => (
              <>
                <div
                  className={cn(
                    "flex h-7 w-7 items-center justify-center rounded-lg transition-colors",
                    isActive &&
                      "bg-primary-50 dark:bg-primary-900/20",
                  )}
                >
                  <item.icon className="h-4.5 w-4.5" />
                </div>
                <span className="truncate">{item.label}</span>
              </>
            )}
          </NavLink>
        ))}
      </div>
      {/* Safe area padding for iOS notch devices */}
      <div className="h-[env(safe-area-inset-bottom)]" />
    </nav>
  );
}
