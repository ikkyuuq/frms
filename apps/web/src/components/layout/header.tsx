import { useAuth } from "@/hooks/use-auth";
import { useFCM } from "@/hooks/use-fcm";
import { NotificationBell } from "@/components/notification/notification-bell";
import { LogOut, Moon, Sun, BellRing } from "lucide-react";
import { useTheme } from "@/hooks/use-theme";

export function Header() {
  const { user, signOut } = useAuth();
  const { dark, toggle } = useTheme();
  const { permissionState, requestPermission, isSupported } = useFCM();

  return (
    <header className="sticky top-0 z-20 flex h-16 items-center justify-between border-b border-gray-200 bg-white/80 px-6 backdrop-blur dark:border-zinc-700 dark:bg-zinc-900/80">
      {/* Push notification prompt */}
      <div>
        {isSupported && permissionState === "default" && (
          <button
            onClick={requestPermission}
            className="flex items-center gap-2 rounded-lg bg-primary-50 px-3 py-1.5 text-xs font-medium text-primary-700 hover:bg-primary-100 dark:bg-primary-900/20 dark:text-primary-400 dark:hover:bg-primary-900/30"
          >
            <BellRing className="h-3.5 w-3.5" />
            Enable push notifications
          </button>
        )}
      </div>
      <div className="flex items-center gap-2">
        <button
          onClick={toggle}
          className="rounded-lg p-2 text-gray-500 hover:bg-gray-100 dark:text-zinc-400 dark:hover:bg-zinc-800"
        >
          {dark ? <Sun className="h-5 w-5" /> : <Moon className="h-5 w-5" />}
        </button>

        <NotificationBell />

        <div className="ml-2 flex items-center gap-3 border-l border-gray-200 pl-4 dark:border-zinc-700">
          {user?.photo_url ? (
            <img
              src={user.photo_url}
              alt=""
              className="h-8 w-8 rounded-full object-cover"
            />
          ) : (
            <div className="flex h-8 w-8 items-center justify-center rounded-full bg-primary-100 text-sm font-medium text-primary-700 dark:bg-primary-900/30 dark:text-primary-400">
              {user?.display_name?.[0]?.toUpperCase() || "U"}
            </div>
          )}
          <div className="hidden sm:block">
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
