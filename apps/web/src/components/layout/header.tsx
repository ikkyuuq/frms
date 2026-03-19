/**
 * @fileoverview Top header bar displayed across all authenticated pages.
 *
 * Contains the mobile hamburger menu trigger, push notification prompt,
 * dark/light theme toggle, notification bell with unread badge, user
 * avatar with display name and role, and a sign-out button.
 */

import { useAuth } from "@/hooks/use-auth";
import { useFCM } from "@/hooks/use-fcm";
import { NotificationBell } from "@/components/notification/notification-bell";
import { LogOut, Moon, Sun, BellRing, Menu } from "lucide-react";
import { useTheme } from "@/hooks/use-theme";

/** Props for the {@link Header} component. */
interface HeaderProps {
  /**
   * Callback fired when the mobile hamburger button is pressed.
   * When omitted the hamburger button is not rendered (desktop sidebar layout).
   */
  onMenuClick?: () => void;
}

/**
 * Sticky top header bar with user controls and navigation triggers.
 *
 * @param props - {@link HeaderProps}
 */
export function Header({ onMenuClick }: HeaderProps) {
  const { user, signOut } = useAuth();
  const { dark, toggle } = useTheme();
  const { permissionState, requestPermission, isSupported } = useFCM();

  return (
    <header className="sticky top-0 z-20 flex h-14 items-center justify-between border-b border-gray-200 bg-white/80 px-3 backdrop-blur dark:border-zinc-700 dark:bg-zinc-900/80 sm:h-16 sm:px-4 md:px-6">
      <div className="flex items-center gap-2">
        {/* Hamburger — mobile only */}
        {onMenuClick && (
          <button
            onClick={onMenuClick}
            className="rounded-lg p-2 text-gray-500 hover:bg-gray-100 dark:text-zinc-400 dark:hover:bg-zinc-800 md:hidden"
            aria-label="Open menu"
          >
            <Menu className="h-5 w-5" />
          </button>
        )}

        {/* Push notification prompt — hidden on very small screens */}
        {isSupported && permissionState === "default" && (
          <button
            onClick={requestPermission}
            className="hidden items-center gap-2 rounded-lg bg-primary-50 px-3 py-1.5 text-xs font-medium text-primary-700 hover:bg-primary-100 dark:bg-primary-900/20 dark:text-primary-400 dark:hover:bg-primary-900/30 sm:flex"
          >
            <BellRing className="h-3.5 w-3.5" />
            Enable push notifications
          </button>
        )}
      </div>

      <div className="flex items-center gap-1 sm:gap-2">
        <button
          onClick={toggle}
          className="rounded-lg p-2 text-gray-500 hover:bg-gray-100 dark:text-zinc-400 dark:hover:bg-zinc-800"
          aria-label="Toggle theme"
        >
          {dark ? <Sun className="h-5 w-5" /> : <Moon className="h-5 w-5" />}
        </button>

        <NotificationBell />

        <div className="ml-1 flex items-center gap-2 border-l border-gray-200 pl-2 dark:border-zinc-700 sm:ml-2 sm:gap-3 sm:pl-4">
          {user?.photo_url ? (
            <img
              src={user.photo_url}
              alt=""
              className="h-7 w-7 rounded-full object-cover sm:h-8 sm:w-8"
            />
          ) : (
            <div className="flex h-7 w-7 items-center justify-center rounded-full bg-primary-100 text-xs font-medium text-primary-700 dark:bg-primary-900/30 dark:text-primary-400 sm:h-8 sm:w-8 sm:text-sm">
              {user?.display_name?.[0]?.toUpperCase() || "U"}
            </div>
          )}
          {/* User name — hidden on small screens */}
          <div className="hidden lg:block">
            <p className="text-sm font-medium text-gray-900 dark:text-zinc-100">
              {user?.display_name || "User"}
            </p>
            <p className="text-xs text-gray-500 dark:text-zinc-400">
              {user?.role?.replace("_", " ")}
            </p>
          </div>
          <button
            onClick={signOut}
            className="rounded-lg p-2 text-gray-400 hover:bg-gray-100 hover:text-alert-600 dark:hover:bg-zinc-800"
            title="Sign out"
          >
            <LogOut className="h-4 w-4" />
          </button>
        </div>
      </div>
    </header>
  );
}
