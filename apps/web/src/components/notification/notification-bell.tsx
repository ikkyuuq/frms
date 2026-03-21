import { useQuery } from "@tanstack/react-query";
import { Bell } from "lucide-react";
import { Link } from "react-router";
import { notificationService } from "@/services/notification";

export function NotificationBell() {
  const { data } = useQuery({
    queryKey: ["notifications", "unread-count"],
    queryFn: notificationService.getUnreadCount,
    // Polling keeps the bell badge current even when notifications arrive from
    // background channels outside the current page lifecycle.
    refetchInterval: 30000,
  });

  const count = data?.unread_count ?? 0;

  return (
    <Link
      to="/notifications"
      // Keep this as a link (not button) so keyboard navigation/history behave
      // like other route transitions.
      className="relative rounded-lg p-2 text-gray-500 hover:bg-gray-100 dark:text-zinc-400 dark:hover:bg-zinc-800"
    >
      <Bell className="h-5 w-5" />
      {count > 0 && (
        <span className="absolute -top-0.5 -right-0.5 flex h-4 min-w-4 items-center justify-center rounded-full bg-alert-600 px-1 text-[10px] font-bold text-white">
          {/* Cap keeps badge compact on narrow headers. */}
          {count > 99 ? "99+" : count}
        </span>
      )}
    </Link>
  );
}
