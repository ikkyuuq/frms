/**
 * @fileoverview Notifications list page showing all alerts and system messages.
 *
 * Fetches the user's notification feed and renders each notification as a card
 * with severity icon, message body, timestamp, and read/unread indicator.
 * Supports marking individual notifications as read (on click) and a
 * "Mark all read" bulk action. Unread notifications have a left border accent.
 */

import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { notificationService } from "@/services/notification";
import { Card, CardContent } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Badge } from "@/components/ui/badge";
import { Skeleton } from "@/components/ui/skeleton";
import {
  Bell,
  CheckCheck,
  AlertCircle,
  AlertTriangle,
  Info,
  CheckCircle,
} from "lucide-react";
import { formatRelativeTime, getSeverityColor } from "@/lib/utils";

/** Page listing all user notifications with read/unread management. */
export default function NotificationsPage() {
  const qc = useQueryClient();
  const { data: notifications, isLoading } = useQuery({
    queryKey: ["notifications"],
    queryFn: notificationService.list,
  });

  const markAllRead = useMutation({
    mutationFn: notificationService.markAllRead,
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["notifications"] });
      qc.invalidateQueries({ queryKey: ["notifications", "unread-count"] });
    },
  });

  const markRead = useMutation({
    mutationFn: (id: string) => notificationService.markRead(id),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["notifications"] });
      qc.invalidateQueries({ queryKey: ["notifications", "unread-count"] });
    },
  });

  function severityIcon(severity: string) {
    switch (severity) {
      case "critical":
      case "danger":
        return <AlertCircle className="h-5 w-5 text-alert-600" />;
      case "warning":
        return <AlertTriangle className="h-5 w-5 text-warning-600" />;
      case "info":
        return <Info className="h-5 w-5 text-info-600" />;
      default:
        return <CheckCircle className="h-5 w-5 text-success-600" />;
    }
  }

  return (
    <div className="space-y-6">
      <div className="flex items-center justify-between gap-2">
        <h1 className="text-xl font-semibold text-gray-900 dark:text-zinc-100 sm:text-2xl">
          Notifications
        </h1>
        <Button
          variant="ghost"
          size="sm"
          className="shrink-0"
          onClick={() => markAllRead.mutate()}
        >
          <CheckCheck className="mr-1 h-4 w-4" />
          <span className="hidden sm:inline">Mark all read</span>
          <span className="sm:hidden">Read all</span>
        </Button>
      </div>

      {isLoading ? (
        <div className="space-y-3">
          {Array.from({ length: 5 }).map((_, i) => (
            <Skeleton key={i} className="h-20" />
          ))}
        </div>
      ) : !notifications?.length ? (
        <div className="flex flex-col items-center justify-center py-12 text-gray-400 sm:py-20">
          <Bell className="mb-3 h-10 w-10 sm:h-12 sm:w-12" />
          <p className="text-lg font-medium">No notifications</p>
          <p className="text-sm">You&apos;re all caught up!</p>
        </div>
      ) : (
        <div className="space-y-2 sm:space-y-3">
          {notifications.map((n) => (
            <Card
              key={n.id}
              className={`cursor-pointer transition-colors hover:bg-gray-50 dark:hover:bg-zinc-800/50 ${!n.is_read ? "border-l-4 border-l-primary-500" : ""}`}
              onClick={() => !n.is_read && markRead.mutate(n.id)}
            >
              <CardContent className="flex items-start gap-2.5 p-3 sm:gap-4 sm:p-4">
                <div className="mt-0.5 shrink-0">
                  {severityIcon(n.alert?.severity ?? "info")}
                </div>
                <div className="min-w-0 flex-1">
                  <div className="flex items-center gap-1.5 sm:gap-2">
                    <p
                      className={`text-xs sm:text-sm ${!n.is_read ? "font-semibold" : "font-medium"}`}
                    >
                      {n.alert?.event ?? "Notification"}
                    </p>
                    {!n.is_read && (
                      <span className="h-2 w-2 rounded-full bg-primary-500" />
                    )}
                  </div>
                  <p className="mt-0.5 line-clamp-2 text-xs text-gray-600 dark:text-zinc-400 sm:text-sm">
                    {n.alert?.message ?? ""}
                  </p>
                  <div className="mt-1 flex flex-wrap items-center gap-1.5 sm:mt-1.5 sm:gap-2">
                    <Badge
                      variant={
                        getSeverityColor(n.alert?.severity ?? "info") as
                          | "alert"
                          | "warning"
                          | "info"
                          | "success"
                      }
                    >
                      {n.alert?.severity}
                    </Badge>
                    <span className="text-xs text-gray-400">
                      {formatRelativeTime(n.created_at)}
                    </span>
                  </div>
                </div>
              </CardContent>
            </Card>
          ))}
        </div>
      )}
    </div>
  );
}
