/**
 * @fileoverview Notification bell icon with unread count badge.
 *
 * Polls the notification service every 30 seconds for the current unread count
 * and renders a badge when there are unread notifications. Links to the full
 * notifications page.
 */

import { useQuery } from "@tanstack/react-query";
import { Bell } from "lucide-react";
import { Link } from "react-router";
import { notificationService } from "@/services/notification";

/**
 * Renders a bell icon linking to `/notifications` with a red badge showing the
 * current unread notification count (capped at "99+").
 */
export function NotificationBell() {
  const { data } = useQuery({
    queryKey: ["notifications", "unread-count"],
    queryFn: notificationService.getUnreadCount,
    refetchInterval: 30000,
  });

  const count = data?.unread_count ?? 0;

  return (
    <Link
      to="/notifications"
      className="relative rounded-lg p-2 text-gray-500 hover:bg-gray-100 dark:text-zinc-400 dark:hover:bg-zinc-800"
    >
      <Bell className="h-5 w-5" />
      {count > 0 && (
        <span className="absolute -top-0.5 -right-0.5 flex h-4 min-w-4 items-center justify-center rounded-full bg-alert-600 px-1 text-[10px] font-bold text-white">
          {count > 99 ? "99+" : count}
        </span>
      )}
    </Link>
  );
}
