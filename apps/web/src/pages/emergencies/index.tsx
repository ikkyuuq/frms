/**
 * @fileoverview Emergencies list page showing all reported flood emergencies.
 *
 * Displays summary statistics (pending, active, resolved, total) and a filterable
 * list of emergency cards. Supports filtering by status via a segmented control.
 * Emergencies auto-refresh every 10 seconds. Cards show type, priority badge,
 * people affected, elapsed time, and authority assignment tags.
 */

import { useQuery } from "@tanstack/react-query";
import { useState, useMemo } from "react";
import { Link } from "react-router";
import { emergencyService } from "@/services/emergency";
import { authorityService } from "@/services/authority";
import { useAuth } from "@/hooks/use-auth";
import { hasRole } from "@/types/user";
import { Card, CardContent } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Skeleton } from "@/components/ui/skeleton";
import { SegmentedControl } from "@/components/ui/segmented-control";
import type { BadgeVariant } from "@/components/ui/badge";
import {
  AlertTriangle,
  Clock,
  Users,
  Building2,
  Globe,
  Navigation,
  Shield,
  Activity,
  CheckCircle,
  AlertCircle,
  Filter,
  MoreHorizontal,
} from "lucide-react";
import type { Emergency, EmergencyStatus } from "@/types/emergency";
import { STATUS_LABELS, EMERGENCY_TYPE_LABELS } from "@/types/emergency";
import { formatRelativeTime, getStatusColor } from "@/lib/utils";
import { cn } from "@/lib/utils";

const STATUS_FILTERS: {
  value: EmergencyStatus | "all";
  label: string;
  color: "default" | "warning" | "info" | "success";
}[] = [
  { value: "all", label: "All", color: "default" },
  { value: "pending", label: "Pending", color: "warning" },
  { value: "accepted", label: "Accepted", color: "info" },
  { value: "assigned", label: "Assigned", color: "info" },
  { value: "dispatched", label: "Dispatched", color: "info" },

  { value: "resolved", label: "Resolved", color: "success" },
];

/**
 * Emergency list page with stats, status filters, and a responsive card grid.
 */
export default function EmergencyListPage() {
  const { user } = useAuth();
  const isSuperAdmin = hasRole(user, "admin");
  const isAdmin = hasRole(user, "responder_admin");
  const [filter, setFilter] = useState<EmergencyStatus | "all">("all");

  const { data: myAuthority } = useQuery({
    queryKey: ["authority-mine"],
    queryFn: () => authorityService.getMine(),
    enabled: isAdmin && !isSuperAdmin,
  });

  const { data: emergencies, isLoading } = useQuery({
    queryKey: ["emergencies"],
    queryFn: emergencyService.list,
    refetchInterval: 10000,
  });

  const filteredEmergencies = useMemo(() => {
    return emergencies?.filter((e) => {
      if (filter !== "all" && e.status !== filter) return false;
      return true;
    });
  }, [emergencies, filter]);

  const stats = useMemo(() => {
    if (!emergencies) return { pending: 0, active: 0, total: 0, resolved: 0 };

    return {
      pending: emergencies.filter((e) => e.status === "pending").length,
      active: emergencies.filter((e) =>
        ["accepted", "assigned", "dispatched"].includes(e.status),
      ).length,
      total: emergencies.length,
      resolved: emergencies.filter((e) => e.status === "resolved").length,
    };
  }, [emergencies]);

  // Prepare filter options with counts for SegmentedControl
  const filterOptions = useMemo(() => {
    return STATUS_FILTERS.map((status) => ({
      value: status.value,
      label: status.label,
      badge:
        emergencies?.filter(
          (e) => status.value === "all" || e.status === status.value,
        ).length || 0,
    }));
  }, [emergencies]);

  return (
    <div className="space-y-5">
      {/* Header */}
      <div className="flex items-center justify-between gap-3">
        <div className="min-w-0">
          <h1 className="text-xl font-bold text-gray-900 dark:text-zinc-100 sm:text-2xl">
            Emergencies
          </h1>
          {isAdmin && !isSuperAdmin && myAuthority && (
            <p className="mt-1 text-sm text-gray-500 dark:text-zinc-400 flex items-center gap-1.5">
              <Building2 className="h-4 w-4" />
              {myAuthority.name}
            </p>
          )}
        </div>
        <div className="flex items-center gap-2 text-sm text-gray-500 dark:text-zinc-400">
          <Activity className="h-4 w-4" />
          <span>Live updates</span>
        </div>
      </div>

      {/* Stats Cards */}
      <div className="grid grid-cols-2 gap-2 sm:gap-3 md:grid-cols-4">
        <Card className="border-l-4 border-l-warning-500 dark:border-l-warning-400">
          <CardContent className="flex items-center gap-2 p-3 sm:gap-3 sm:p-4">
            <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-warning-100 dark:bg-warning-900/20 sm:h-12 sm:w-12">
              <AlertTriangle className="h-4 w-4 text-warning-600 dark:text-warning-400 sm:h-6 sm:w-6" />
            </div>
            <div>
              <p className="text-xl font-bold text-gray-900 dark:text-zinc-100 sm:text-2xl">
                {stats.pending}
              </p>
              <p className="text-[10px] font-medium text-gray-500 dark:text-zinc-400 sm:text-xs">
                Pending
              </p>
            </div>
          </CardContent>
        </Card>

        <Card className="border-l-4 border-l-primary-500 dark:border-l-primary-400">
          <CardContent className="flex items-center gap-2 p-3 sm:gap-3 sm:p-4">
            <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-primary-100 dark:bg-primary-900/20 sm:h-12 sm:w-12">
              <Navigation className="h-4 w-4 text-primary-600 dark:text-primary-400 sm:h-6 sm:w-6" />
            </div>
            <div>
              <p className="text-xl font-bold text-gray-900 dark:text-zinc-100 sm:text-2xl">
                {stats.active}
              </p>
              <p className="text-[10px] font-medium text-gray-500 dark:text-zinc-400 sm:text-xs">
                Active
              </p>
            </div>
          </CardContent>
        </Card>

        <Card className="border-l-4 border-l-success-500 dark:border-l-success-400">
          <CardContent className="flex items-center gap-2 p-3 sm:gap-3 sm:p-4">
            <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-success-100 dark:bg-success-900/20 sm:h-12 sm:w-12">
              <CheckCircle className="h-4 w-4 text-success-600 dark:text-success-400 sm:h-6 sm:w-6" />
            </div>
            <div>
              <p className="text-xl font-bold text-gray-900 dark:text-zinc-100 sm:text-2xl">
                {stats.resolved}
              </p>
              <p className="text-[10px] font-medium text-gray-500 dark:text-zinc-400 sm:text-xs">
                Resolved
              </p>
            </div>
          </CardContent>
        </Card>

        <Card className="border-l-4 border-l-gray-400 dark:border-l-zinc-500">
          <CardContent className="flex items-center gap-2 p-3 sm:gap-3 sm:p-4">
            <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-gray-100 dark:bg-zinc-800 sm:h-12 sm:w-12">
              <Activity className="h-4 w-4 text-gray-600 dark:text-zinc-400 sm:h-6 sm:w-6" />
            </div>
            <div>
              <p className="text-xl font-bold text-gray-900 dark:text-zinc-100 sm:text-2xl">
                {stats.total}
              </p>
              <p className="text-[10px] font-medium text-gray-500 dark:text-zinc-400 sm:text-xs">
                Total
              </p>
            </div>
          </CardContent>
        </Card>
      </div>

      {/* Filters */}
      <div className="flex flex-col gap-2 sm:flex-row sm:flex-wrap sm:items-center sm:justify-between sm:gap-3">
        <div className="w-full overflow-x-auto scrollbar-none sm:w-auto">
          <SegmentedControl
            options={filterOptions}
            value={filter}
            onChange={(val) => setFilter(val as EmergencyStatus | "all")}
            size="sm"
          />
        </div>
        <div className="flex items-center gap-2 text-xs text-gray-500 dark:text-zinc-400 sm:text-sm">
          <Filter className="h-3.5 w-3.5 sm:h-4 sm:w-4" />
          <span>{filteredEmergencies?.length || 0} results</span>
        </div>
      </div>

      {/* List */}
      {isLoading ? (
        <div className="grid gap-3 md:grid-cols-2">
          {[1, 2, 3, 4].map((i) => (
            <Card key={i}>
              <CardContent className="p-4">
                <div className="flex gap-3">
                  <Skeleton className="h-12 w-12 rounded-xl" />
                  <div className="flex-1 space-y-2">
                    <Skeleton className="h-4 w-40" />
                    <Skeleton className="h-3 w-24" />
                  </div>
                </div>
              </CardContent>
            </Card>
          ))}
        </div>
      ) : !filteredEmergencies?.length ? (
        <Card className="border-dashed">
          <CardContent className="flex flex-col items-center py-12">
            <div className="flex h-16 w-16 items-center justify-center rounded-full bg-gray-100 dark:bg-zinc-800">
              <AlertCircle className="h-8 w-8 text-gray-400 dark:text-zinc-500" />
            </div>
            <p className="mt-4 text-sm font-medium text-gray-900 dark:text-zinc-100">
              No emergencies found
            </p>
            <p className="text-sm text-gray-500 dark:text-zinc-400">
              Try adjusting your filters
            </p>
          </CardContent>
        </Card>
      ) : (
        <div className="grid gap-2 sm:gap-3 md:grid-cols-2">
          {filteredEmergencies.map((emergency) => {
            const isMyAuth = !!(
              emergency.authority_id &&
              (isSuperAdmin ||
                (myAuthority && emergency.authority_id === myAuthority.id))
            );
            return (
              <EmergencyListItem
                key={emergency.id}
                emergency={emergency}
                isMyAuthority={isMyAuth}
              />
            );
          })}
        </div>
      )}
    </div>
  );
}

/** Single emergency card in the list with status badge, priority indicator, and authority tags. */
function EmergencyListItem({
  emergency,
  isMyAuthority,
}: {
  emergency: Emergency;
  isMyAuthority: boolean;
}) {
  const statusColor = getStatusColor(emergency.status) as BadgeVariant;
  const isPending = emergency.status === "pending";
  const isCritical = emergency.priority === "critical";

  return (
    <Link to={`/emergencies/${emergency.id}`} className="group">
      <Card
        className={cn(
          "transition-all hover:shadow-md",
          isCritical && "border-alert-300 ring-1 ring-alert-100",
        )}
      >
        <CardContent className="p-3 sm:p-4">
          <div className="flex items-start gap-3 sm:gap-4">
            {/* Status Icon */}
            <div
              className={cn(
                "flex h-10 w-10 shrink-0 items-center justify-center rounded-xl sm:h-12 sm:w-12",
                isPending
                  ? "bg-warning-100"
                  : isMyAuthority
                    ? "bg-primary-100"
                    : "bg-gray-100",
              )}
            >
              {isPending ? (
                <AlertTriangle className="h-5 w-5 text-warning-600 sm:h-6 sm:w-6" />
              ) : isMyAuthority ? (
                <Shield className="h-5 w-5 text-primary-600 sm:h-6 sm:w-6" />
              ) : (
                <Activity className="h-5 w-5 text-gray-600 sm:h-6 sm:w-6" />
              )}
            </div>

            {/* Content */}
            <div className="min-w-0 flex-1">
              <div className="flex items-start justify-between gap-2">
                <div className="flex items-center gap-2 flex-wrap">
                  <h3 className="text-xs font-semibold text-gray-900 dark:text-zinc-100 sm:text-sm">
                    {EMERGENCY_TYPE_LABELS[emergency.type]}
                  </h3>
                  {isCritical && (
                    <Badge variant="alert" className="text-[10px]">
                      Critical
                    </Badge>
                  )}
                </div>
                <Badge variant={statusColor} dot className="text-[10px]">
                  {STATUS_LABELS[emergency.status]}
                </Badge>
              </div>

              <div className="mt-1 flex flex-wrap items-center gap-2 text-[10px] text-gray-500 dark:text-zinc-400 sm:mt-1.5 sm:gap-3 sm:text-xs">
                <span className="flex items-center gap-1">
                  <Clock className="h-3 w-3 sm:h-3.5 sm:w-3.5" />
                  {formatRelativeTime(emergency.created_at)}
                </span>
                <span className="flex items-center gap-1">
                  <Users className="h-3 w-3 sm:h-3.5 sm:w-3.5" />
                  {emergency.number_of_people} people
                </span>
              </div>

              {/* Tags */}
              <div className="mt-2 flex flex-wrap items-center gap-1 sm:mt-3 sm:gap-1.5">
                {isPending && (
                  <span className="inline-flex items-center gap-1 rounded-full bg-warning-50 px-2 py-0.5 text-[10px] font-medium text-warning-700">
                    <Globe className="h-3 w-3" />
                    All Authorities
                  </span>
                )}

                {isMyAuthority && !isPending && (
                  <span className="inline-flex items-center gap-1 rounded-full bg-primary-50 px-2 py-0.5 text-[10px] font-medium text-primary-700">
                    <Building2 className="h-3 w-3" />
                    Your Authority
                  </span>
                )}

                {emergency.message && (
                  <span className="inline-flex items-center gap-1 rounded-full bg-gray-50 dark:bg-zinc-800 px-2 py-0.5 text-[10px] font-medium text-gray-600 dark:text-zinc-400">
                    Has message
                  </span>
                )}
              </div>
            </div>

            {/* Arrow */}
            <div className="hidden h-8 w-8 shrink-0 items-center justify-center rounded-full bg-gray-50 opacity-0 transition-opacity group-hover:opacity-100 dark:bg-zinc-800 sm:flex">
              <MoreHorizontal className="h-4 w-4 text-gray-400 dark:text-zinc-500" />
            </div>
          </div>
        </CardContent>
      </Card>
    </Link>
  );
}
