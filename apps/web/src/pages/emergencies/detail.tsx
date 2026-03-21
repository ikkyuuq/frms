import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { useParams, useNavigate } from "react-router";
import { emergencyService } from "@/services/emergency";
import { teamService } from "@/services/team";
import { authorityService } from "@/services/authority";
import { useEmergencyRealtime } from "@/hooks/use-realtime";
import { useAuth } from "@/hooks/use-auth";
import { hasRole } from "@/types/user";
import { Card, CardContent, CardHeader } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Select } from "@/components/ui/select";
import { Skeleton } from "@/components/ui/skeleton";
import { Timeline, StepIndicator } from "@/components/ui/timeline";
import { PanelStat } from "@/components/ui/panel";
import type { BadgeVariant } from "@/components/ui/badge";
import {
  ArrowLeft,
  CheckCircle,
  UserPlus,
  MapPin,
  Users,
  Loader2,
  Shield,
  Building2,
  Check,
  X,
  AlertCircle,
  Calendar,
  Clock,
  Phone,
  MessageSquare,
  Activity,
  Navigation,
} from "lucide-react";
// FileText import removed - was unused
import {
  STATUS_LABELS,
  EMERGENCY_TYPE_LABELS,
  TERMINAL_STATUSES,
} from "@/types/emergency";
import type { EmergencyStatus } from "@/types/emergency";
import {
  formatRelativeTime,
  getStatusColor,
  formatCoordinate,
} from "@/lib/utils";
import { useState, useMemo } from "react";
import { cn } from "@/lib/utils";

/**
 * Emergency Detail Page
 *
 * Server workflow (migration 004 - multi-team):
 *   pending → accepted → assigned → dispatched → resolved
 *
 * Role actions:
 *   - responder_admin / admin:
 *       Accept (pending→accepted), Assign team(s) (accepted→assigned),
 *       Cancel acceptance (accepted→pending)
 *   - responder (team lead):
 *       Accept assignment (assigned→dispatched), Reject assignment,
 *       Resolve (dispatched→resolved)
 */
export default function EmergencyDetailPage() {
  const { id } = useParams<{ id: string }>();
  const navigate = useNavigate();
  const { user } = useAuth();
  const qc = useQueryClient();
  const [actionNote, setActionNote] = useState("");
  const [selectedTeamId, setSelectedTeamId] = useState("");
  const [selectedActionTeamId, setSelectedActionTeamId] = useState("");
  const [selectedAuthorityId, setSelectedAuthorityId] = useState("");
  const [rejectReason, setRejectReason] = useState("");
  const [showRejectForm, setShowRejectForm] = useState(false);
  const [resolveNotes, setResolveNotes] = useState("");

  const rtData = useEmergencyRealtime(id);
  const { data: emergency, isLoading } = useQuery({
    queryKey: ["emergency", id],
    queryFn: () => emergencyService.get(id!),
    enabled: !!id,
  });

  // Prefer RTDB snapshot for near-real-time status transitions while keeping
  // REST query as a reliable fallback.
  const em = rtData ?? emergency;
  const isAuthority = hasRole(user, "responder");
  const isAdmin = hasRole(user, "responder_admin");
  const isSuperAdmin = hasRole(user, "admin");

  const { data: myAuthority } = useQuery({
    queryKey: ["authority-mine"],
    queryFn: () => authorityService.getMine(),
    enabled: isAdmin && !isSuperAdmin,
  });

  const { data: authorities } = useQuery({
    queryKey: ["authorities"],
    queryFn: authorityService.list,
    enabled: isSuperAdmin,
  });

  const { data: teams } = useQuery({
    queryKey: ["teams"],
    queryFn: teamService.list,
    enabled: isAdmin,
  });

  const adminTeams = teams?.filter(
    (t) => isSuperAdmin || t.authority_id === myAuthority?.id,
  );

  const isMyAuthority =
    !!em?.authority_id &&
    (isSuperAdmin || (!!myAuthority && em.authority_id === myAuthority.id));

  // Check if the current user is a team lead (responder only).
  // responder_admin can only accept emergencies and assign teams, not act as team lead.
  const isMemberAuthority =
    user?.role === "responder";
  const isTeamLead = useMemo(() => {
    const hasAssignments = (em?.team_assignments?.length ?? 0) > 0;
    if (!hasAssignments || !isMemberAuthority) return false;
    // NOTE: This is an optimistic UI gate. Actual team-lead authorization is
    // enforced server-side on accept/reject/resolve endpoints.
    // The server validates actual team membership on the backend
    return true;
  }, [em, isMemberAuthority]);

  const actionableAssignments = useMemo(
    () =>
      (em?.team_assignments ?? []).filter(
        (ta) => ta.status === "pending" || ta.status === "accepted",
      ),
    [em?.team_assignments],
  );
  // Default to the first actionable assignment to keep one-click actions usable
  // while still allowing manual team selection when multiple teams are involved.
  const actionTeamId = selectedActionTeamId || actionableAssignments[0]?.team_id || "";
  const requiresTeamSelection = actionableAssignments.length > 1;

  const invalidate = () => {
    // Invalidate both detail and listing views to keep board + drawer states aligned.
    qc.invalidateQueries({ queryKey: ["emergency", id] });
    qc.invalidateQueries({ queryKey: ["emergencies"] });
  };

  const authorityIdForAccept = isSuperAdmin
    ? selectedAuthorityId
    : myAuthority?.id;

  // --- Admin actions ---

  const acceptAsAuthority = useMutation({
    mutationFn: () => {
      if (!authorityIdForAccept)
        return Promise.reject(new Error("authority_id is required"));
      return emergencyService.acceptAsAuthority(id!, authorityIdForAccept);
    },
    onSuccess: invalidate,
  });

  const assignTeam = useMutation({
    mutationFn: () => emergencyService.assignTeam(id!, selectedTeamId),
    onSuccess: async () => {
      const trimmed = actionNote.trim();
      if (trimmed) {
        // Notes are appended as explicit timeline events for post-incident audits.
        await emergencyService.addNote(id!, trimmed);
        setActionNote("");
      }
      invalidate();
      setSelectedTeamId("");
    },
  });

  const cancelAcceptance = useMutation({
    mutationFn: () => emergencyService.cancelAcceptance(id!),
    onSuccess: invalidate,
  });

  // --- Team lead actions ---

  const teamAccept = useMutation({
    mutationFn: () => {
      if (!actionTeamId) {
        return Promise.reject(new Error("No assigned team found for this emergency"));
      }
      return emergencyService.teamAccept(id!, actionTeamId);
    },
    onSuccess: invalidate,
  });

  const teamReject = useMutation({
    mutationFn: () => {
      if (!actionTeamId) {
        return Promise.reject(new Error("No assigned team found for this emergency"));
      }
      return emergencyService.teamReject(id!, actionTeamId, rejectReason);
    },
    onSuccess: () => {
      setRejectReason("");
      setShowRejectForm(false);
      invalidate();
    },
  });

  const resolve = useMutation({
    mutationFn: () => emergencyService.resolve(id!, resolveNotes || undefined),
    onSuccess: invalidate,
  });

  // --- Workflow progress ---

  const WORKFLOW_STEPS = [
    { label: "Reported", description: "Emergency reported" },
    { label: "Accepted", description: "Authority assigned" },
    { label: "Assigned", description: "Team(s) assigned" },
    { label: "Dispatched", description: "Team accepted" },
    { label: "Resolved", description: "Complete" },
  ];

  const getCurrentStep = (): number => {
    if (!em) return 0;
    const map: Record<string, number> = {
      pending: 0,
      accepted: 1,
      assigned: 2,
      dispatched: 3,
      resolved: 4,
    };
    return map[em.status] ?? 0;
  };

  // --- Timeline ---

  const timelineItems = useMemo(() => {
    if (!em) return [];

    type ItemStatus = "completed" | "current" | "pending" | "error";

    const items: Array<{
      id: string;
      title: string;
      description?: string;
      timestamp: string;
      icon: React.ReactNode;
      status: ItemStatus;
    }> = [];

    const statusIndex = (s: EmergencyStatus): number => {
      const order: EmergencyStatus[] = [
        "pending",
        "accepted",
        "assigned",
        "dispatched",
        "resolved",
      ];
      return order.indexOf(s);
    };
    const currentIdx = statusIndex(em.status);

    // 1. Created
    items.push({
      id: "created",
      title: "Emergency Reported",
      description: em.message || "Emergency reported via system",
      timestamp: formatRelativeTime(em.created_at),
      icon: <AlertCircle className="h-4 w-4" />,
      status: "completed",
    });

    // 2. Accepted
    if (currentIdx >= 1) {
      const authorityLabel =
        em.authority_name ||
        (isMyAuthority ? myAuthority?.name || "Your Authority" : "Authority");
      items.push({
        id: "accepted",
        title: "Accepted by Authority",
        description: authorityLabel,
        timestamp: em.accepted_at ? formatRelativeTime(em.accepted_at) : "",
        icon: <Building2 className="h-4 w-4" />,
        status: currentIdx === 1 ? "current" : "completed",
      });
    }

    // 3. Assigned
    if (currentIdx >= 2) {
      const teamNames = (em.team_assignments ?? []).map((ta) => ta.team_name || "Team").join(", ");
      const teamLabel = teamNames || "Response team assigned";
      items.push({
        id: "assigned",
        title: "Team Assigned",
        description: teamLabel,
        timestamp: em.assigned_at ? formatRelativeTime(em.assigned_at) : "",
        icon: <Shield className="h-4 w-4" />,
        status: currentIdx === 2 ? "current" : "completed",
      });
    }

    // 3b. Team assignment statuses (rejected teams)
    for (const ta of em.team_assignments ?? []) {
      if (ta.status === "rejected" && ta.rejected_at) {
        items.push({
          id: `rejected-${ta.team_id}`,
          title: `${ta.team_name || "Team"} Rejected`,
          description: ta.rejection_reason || "Rejected by team lead",
          timestamp: formatRelativeTime(ta.rejected_at),
          icon: <X className="h-4 w-4" />,
          status: "error",
        });
      }
    }

    // 4. Dispatched (first team accepted)
    if (currentIdx >= 3) {
      const acceptedTeams = (em.team_assignments ?? []).filter(
        (ta) => ta.status === "accepted",
      );
      const firstAccepted = acceptedTeams[0];
      items.push({
        id: "dispatched",
        title: "Team Dispatched",
        description: acceptedTeams.length > 0
          ? `${acceptedTeams.map((t) => t.team_name || "Team").join(", ")} accepted`
          : "Team accepted and dispatched",
        timestamp: em.dispatched_at
          ? formatRelativeTime(em.dispatched_at)
          : firstAccepted?.accepted_at
            ? formatRelativeTime(firstAccepted.accepted_at)
            : "",
        icon: <Navigation className="h-4 w-4" />,
        status: currentIdx === 3 ? "current" : "completed",
      });
    }

    // 5. Resolved
    if (currentIdx >= 4) {
      items.push({
        id: "resolved",
        title: "Emergency Resolved",
        description: em.resolution_notes || "Emergency successfully resolved",
        timestamp: em.resolved_at ? formatRelativeTime(em.resolved_at) : "",
        icon: <CheckCircle className="h-4 w-4" />,
        status: "completed",
      });
    }

    // Cancelled / expired
    if (em.status === "cancelled") {
      items.push({
        id: "cancelled",
        title: "Emergency Cancelled",
        description: "",
        timestamp: formatRelativeTime(em.updated_at),
        icon: <X className="h-4 w-4" />,
        status: "error",
      });
    }
    if (em.status === "expired") {
      items.push({
        id: "expired",
        title: "Emergency Expired",
        description: "",
        timestamp: formatRelativeTime(em.expires_at),
        icon: <Clock className="h-4 w-4" />,
        status: "error",
      });
    }

    return items;
  }, [em, isMyAuthority, myAuthority]);

  // --- Note events from event log ---

  const noteEvents = useMemo(() => {
    if (!em?.events) return [];
    return em.events
      .filter(
        (event) =>
          event.event_type === "note_added" &&
          typeof event.metadata?.note === "string",
      )
      .sort(
        (a, b) =>
          new Date(b.created_at).getTime() - new Date(a.created_at).getTime(),
      );
  }, [em]);

  // --- Requester contact ---

  const requesterName = em?.requester_name || "Requester";
  const requesterPhone = useMemo(() => {
    if (!em?.requester_phone) return "";
    if (em.requester_phone.startsWith("+")) return em.requester_phone;
    if (em.requester_country_code) {
      const code = em.requester_country_code.startsWith("+")
        ? em.requester_country_code
        : `+${em.requester_country_code}`;
      return `${code}${em.requester_phone}`;
    }
    return em.requester_phone;
  }, [em]);

  // --- Loading / Not Found ---

  if (isLoading) {
    return (
      <div className="mx-auto max-w-4xl space-y-4">
        <Skeleton className="h-10 w-32" />
        <div className="grid gap-4 lg:grid-cols-3">
          <div className="lg:col-span-2 space-y-4">
            <Skeleton className="h-48" />
            <Skeleton className="h-64" />
          </div>
          <div className="space-y-4">
            <Skeleton className="h-32" />
            <Skeleton className="h-48" />
          </div>
        </div>
      </div>
    );
  }

  if (!em) {
    return (
      <div className="mx-auto max-w-4xl flex flex-col items-center py-12">
        <div className="flex h-16 w-16 items-center justify-center rounded-full bg-gray-100 dark:bg-zinc-800">
          <AlertCircle className="h-8 w-8 text-gray-400 dark:text-zinc-500" />
        </div>
        <p className="mt-4 text-sm font-medium text-gray-900 dark:text-zinc-100">
          Emergency not found
        </p>
      </div>
    );
  }

  const statusColor = getStatusColor(em.status) as BadgeVariant;
  const isTerminal = TERMINAL_STATUSES.includes(em.status);
  const isPending = em.status === "pending";
  const isAccepted = em.status === "accepted";
  const isAssigned = em.status === "assigned";
  const isDispatched = em.status === "dispatched";
  const currentStep = getCurrentStep();

  return (
    <div className="mx-auto max-w-5xl space-y-3 sm:space-y-4">
      {/* Back Button */}
      <div className="flex items-center gap-2 sm:gap-4">
        <Button
          variant="ghost"
          size="sm"
          onClick={() => navigate("/emergencies")}
          className="px-2 sm:px-3"
        >
          <ArrowLeft className="mr-1 h-4 w-4 sm:mr-2" />
          <span className="hidden sm:inline">Back to Emergencies</span>
          <span className="sm:hidden">Back</span>
        </Button>
        <div className="flex-1" />
        <div className="flex items-center gap-1.5 text-[10px] text-gray-500 dark:text-zinc-400 sm:gap-2 sm:text-xs">
          <Activity className="h-3 w-3 sm:h-3.5 sm:w-3.5" />
          <span>Live</span>
        </div>
      </div>

      <div className="grid gap-3 sm:gap-4 lg:grid-cols-3">
        {/* Main Content */}
        <div className="lg:col-span-2 space-y-3 sm:space-y-4">
          {/* Header Card */}
          <Card className="overflow-hidden">
            <div
              className={cn(
                "h-1 w-full sm:h-1.5",
                em.priority === "critical"
                  ? "bg-alert-500"
                  : isPending
                    ? "bg-warning-500"
                    : em.status === "resolved"
                      ? "bg-success-500"
                      : "bg-primary-500",
              )}
            />
            <CardContent className="p-3 sm:p-5">
              <div className="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between sm:gap-4">
                <div className="flex-1 min-w-0">
                  <div className="flex items-center gap-2 flex-wrap">
                    <h1 className="text-base font-bold text-gray-900 dark:text-zinc-100 sm:text-xl">
                      {EMERGENCY_TYPE_LABELS[em.type]}
                    </h1>
                    <Badge variant={statusColor} dot>
                      {STATUS_LABELS[em.status]}
                    </Badge>
                    {em.priority === "critical" && (
                      <Badge variant="alert" className="text-[10px]">
                        Critical
                      </Badge>
                    )}
                  </div>
                  <p className="mt-1 text-xs text-gray-500 dark:text-zinc-400 sm:mt-2 sm:text-sm">
                    Reported {formatRelativeTime(em.created_at)} • Expires{" "}
                    {new Date(em.expires_at).toLocaleTimeString([], {
                      hour: "2-digit",
                      minute: "2-digit",
                    })}
                  </p>
                </div>
                <div className="flex items-center gap-3 rounded-xl bg-gray-50 px-3 py-2 dark:bg-zinc-800 sm:px-4 sm:py-3">
                  <div className="flex h-8 w-8 items-center justify-center rounded-lg bg-primary-100 dark:bg-primary-900/20 sm:h-10 sm:w-10">
                    <Users className="h-4 w-4 text-primary-600 sm:h-5 sm:w-5" />
                  </div>
                  <div>
                    <p className="text-xl font-bold text-gray-900 dark:text-zinc-100 sm:text-2xl">
                      {em.number_of_people}
                    </p>
                    <p className="text-[10px] text-gray-500 dark:text-zinc-400 sm:text-xs">
                      people affected
                    </p>
                  </div>
                </div>
              </div>

              {/* Message */}
              {em.message && (
                <div className="mt-3 rounded-lg bg-gray-50 p-2.5 dark:bg-zinc-800 sm:mt-4 sm:p-3">
                  <p className="text-xs text-gray-700 dark:text-zinc-300 sm:text-sm">
                    <span className="font-medium">Message:</span> {em.message}
                  </p>
                </div>
              )}
            </CardContent>
          </Card>

          {/* Workflow Progress */}
          {!isTerminal && (
            <Card>
              <CardHeader className="px-3 py-3 sm:px-6 sm:py-4">
                <h2 className="text-xs font-semibold sm:text-sm">
                  Response Workflow
                </h2>
              </CardHeader>
              <CardContent className="px-3 pt-0 pb-4 sm:px-6 sm:pb-5">
                <StepIndicator
                  steps={WORKFLOW_STEPS}
                  currentStep={currentStep}
                />
              </CardContent>
            </Card>
          )}

          {/* Timeline */}
          <Card>
            <CardHeader className="px-3 py-3 sm:px-6 sm:py-4">
              <h2 className="text-xs font-semibold sm:text-sm">Timeline</h2>
            </CardHeader>
            <CardContent className="px-3 pt-0 sm:px-6">
              <Timeline items={timelineItems} />
            </CardContent>
          </Card>

          {/* Notes */}
          <Card>
            <CardHeader className="px-3 py-3 sm:px-6 sm:py-4">
              <h2 className="flex items-center gap-2 text-xs font-semibold sm:text-sm">
                <MessageSquare className="h-3.5 w-3.5 text-gray-400 sm:h-4 sm:w-4" />
                Notes & Activity
              </h2>
            </CardHeader>
            <CardContent className="px-3 pt-0 space-y-3 sm:px-6">
              {isAuthority && !isTerminal && (
                <div className="rounded-md border border-dashed border-gray-200 p-3 text-xs text-gray-500 dark:border-zinc-800 dark:text-zinc-400">
                  Add responder notes during &quot;Assign Response Team&quot;.
                </div>
              )}

              <div className="space-y-3">
                {noteEvents.length === 0 ? (
                  <div className="text-xs text-gray-500 dark:text-zinc-400">
                    No authority notes yet.
                  </div>
                ) : (
                  noteEvents.map((event) => (
                    <div key={event.id} className="flex gap-3">
                      <div className="flex h-8 w-8 shrink-0 items-center justify-center rounded-full bg-primary-100 dark:bg-primary-900/20">
                        <MessageSquare className="h-4 w-4 text-primary-600" />
                      </div>
                      <div>
                        <p className="text-sm text-gray-900 dark:text-zinc-100">
                          {String(event.metadata?.note)}
                        </p>
                        <p className="text-xs text-gray-500 dark:text-zinc-400">
                          {formatRelativeTime(event.created_at)}
                        </p>
                      </div>
                    </div>
                  ))
                )}
              </div>
            </CardContent>
          </Card>
        </div>

        {/* Sidebar */}
        <div className="space-y-3 sm:space-y-4">
          {/* Details Card */}
          <Card>
            <CardHeader className="px-3 py-3 border-b sm:px-6 sm:py-4">
              <h2 className="text-xs font-semibold sm:text-sm">Details</h2>
            </CardHeader>
            <CardContent className="p-3 space-y-3 sm:p-4 sm:space-y-4">
              <div className="space-y-3">
                <PanelStat
                  label="Location"
                  value={formatCoordinate(
                    em.location.latitude,
                    em.location.longitude,
                  )}
                  icon={<MapPin className="h-4 w-4 text-gray-400" />}
                />
                <PanelStat
                  label="Reported On"
                  value={new Date(em.created_at).toLocaleDateString()}
                  icon={<Calendar className="h-4 w-4 text-gray-400" />}
                />
                <PanelStat
                  label="Time Elapsed"
                  value={formatRelativeTime(em.created_at)}
                  icon={<Clock className="h-4 w-4 text-gray-400" />}
                />
              </div>

              {em.authority_id && (
                <div className="border-t pt-3">
                  <PanelStat
                    label="Assigned Authority"
                    value={
                      em.authority_name ||
                      (isMyAuthority
                        ? myAuthority?.name || "Your Authority"
                        : "External Authority")
                    }
                    icon={
                      <Building2
                        className={cn(
                          "h-4 w-4",
                          isMyAuthority ? "text-primary-600" : "text-gray-400",
                        )}
                      />
                    }
                  />
                </div>
              )}

              {em.team_assignments && em.team_assignments.length > 0 && (
                <div className="border-t pt-3 space-y-2">
                  <p className="text-xs font-medium text-gray-500 dark:text-zinc-400 flex items-center gap-1.5">
                    <Shield className="h-3.5 w-3.5 text-info-600" />
                    Assigned Teams
                  </p>
                  {em.team_assignments.map((ta) => (
                    <div
                      key={ta.team_id}
                      className="flex items-center justify-between gap-2 rounded-md border px-2.5 py-1.5 text-xs"
                    >
                      <span className="font-medium text-gray-900 dark:text-zinc-100 truncate">
                        {ta.team_name || "Team"}
                      </span>
                      <Badge
                        variant={
                          ta.status === "accepted"
                            ? "success"
                            : ta.status === "rejected"
                              ? "alert"
                              : "default"
                        }
                        className="text-[10px] shrink-0"
                      >
                        {ta.status === "accepted"
                          ? "Accepted"
                          : ta.status === "rejected"
                            ? "Rejected"
                            : "Pending"}
                      </Badge>
                    </div>
                  ))}
                  {em.team_assignments.some(
                    (ta) => ta.status === "rejected" && ta.rejection_reason,
                  ) && (
                    <div className="rounded-md bg-alert-50 dark:bg-alert-900/10 p-2 text-xs text-alert-700 dark:text-alert-400">
                      {em.team_assignments
                        .filter((ta) => ta.status === "rejected" && ta.rejection_reason)
                        .map((ta) => (
                          <p key={ta.team_id}>
                            <strong>{ta.team_name}:</strong> {ta.rejection_reason}
                          </p>
                        ))}
                    </div>
                  )}
                </div>
              )}
            </CardContent>
          </Card>

          {/* Requester Contact */}
          {requesterPhone && (
            <Card>
              <CardHeader className="px-3 py-3 border-b sm:px-6 sm:py-4">
                <h2 className="text-xs font-semibold sm:text-sm">
                  Requester Contact
                </h2>
              </CardHeader>
              <CardContent className="p-3 space-y-3 sm:p-4">
                <PanelStat
                  label="Name"
                  value={requesterName}
                  icon={<Users className="h-4 w-4 text-gray-400" />}
                />
                <a
                  href={`tel:${requesterPhone}`}
                  className="inline-flex w-full items-center justify-center rounded-md border border-primary-200 bg-primary-50 px-3 py-2 text-xs font-medium text-primary-700 hover:bg-primary-100"
                >
                  <Phone className="mr-2 h-4 w-4" />
                  Call {requesterPhone}
                </a>
              </CardContent>
            </Card>
          )}

          {/* ============================================================ */}
          {/* RESPONSE ACTIONS                                             */}
          {/* ============================================================ */}
          {!isTerminal && isAuthority && (
            <Card className="border-primary-200 dark:border-primary-800">
              <CardHeader className="px-3 py-3 border-b bg-primary-50/50 dark:bg-primary-900/10 sm:px-6 sm:py-4">
                <h2 className="text-xs font-semibold text-primary-900 dark:text-primary-100 sm:text-sm">
                  Response Actions
                </h2>
              </CardHeader>
              <CardContent className="p-3 space-y-3 sm:p-4 sm:space-y-4">
                {/* ---------------------------------------------------- */}
                {/* ADMIN: Accept pending emergency for authority         */}
                {/* ---------------------------------------------------- */}
                {isAdmin && isPending && (
                  <div className="space-y-2">
                    <p className="text-sm font-medium text-gray-900 dark:text-zinc-100">
                      Accept Emergency
                    </p>
                    <p className="text-xs text-gray-500 dark:text-zinc-400">
                      Assign to{" "}
                      {isSuperAdmin
                        ? "selected authority"
                        : myAuthority?.name || "your authority"}
                    </p>
                    {isSuperAdmin && (
                      <Select
                        value={selectedAuthorityId}
                        onChange={(e) => setSelectedAuthorityId(e.target.value)}
                        className="h-9 text-sm"
                      >
                        <option value="">Select an authority...</option>
                        {authorities?.map((auth) => (
                          <option key={auth.id} value={auth.id}>
                            {auth.name}
                          </option>
                        ))}
                      </Select>
                    )}
                    <Button
                      onClick={() => acceptAsAuthority.mutate()}
                      disabled={
                        acceptAsAuthority.isPending || !authorityIdForAccept
                      }
                      className="w-full"
                      size="sm"
                    >
                      {acceptAsAuthority.isPending ? (
                        <Loader2 className="h-4 w-4 animate-spin mr-1" />
                      ) : (
                        <Check className="h-4 w-4 mr-1" />
                      )}
                      Accept Emergency
                    </Button>
                    {acceptAsAuthority.isError && (
                      <p className="text-xs text-alert-600">
                        {(acceptAsAuthority.error as Error).message}
                      </p>
                    )}
                  </div>
                )}

                {/* ---------------------------------------------------- */}
                {/* ADMIN: Assign team(s) — available on accepted,        */}
                {/* assigned, and dispatched states                       */}
                {/* ---------------------------------------------------- */}
                {isAdmin &&
                  (isAccepted || isAssigned || isDispatched) &&
                  isMyAuthority && (
                  <div className="space-y-2">
                    <p className="text-sm font-medium text-gray-900 dark:text-zinc-100">
                      {isAccepted
                        ? "Assign Response Team"
                        : "Assign Additional Team"}
                    </p>
                    <Select
                      value={selectedTeamId}
                      onChange={(e) => setSelectedTeamId(e.target.value)}
                      className="h-9 text-sm"
                    >
                      <option value="">Select a team...</option>
                      {adminTeams
                        ?.filter(
                          (t) =>
                            !em.team_assignments?.some(
                              (ta) => ta.team_id === t.id,
                            ),
                        )
                        .map((t) => (
                          <option key={t.id} value={t.id}>
                            {t.name} ({t.member_count} members)
                          </option>
                        ))}
                    </Select>
                    <div className="flex gap-2">
                      <Button
                        onClick={() => assignTeam.mutate()}
                        disabled={!selectedTeamId || assignTeam.isPending}
                        size="sm"
                        className="flex-1"
                      >
                        {assignTeam.isPending ? (
                          <Loader2 className="h-4 w-4 animate-spin mr-1" />
                        ) : (
                          <UserPlus className="h-4 w-4 mr-1" />
                        )}
                        Assign
                      </Button>
                      {isAccepted && (
                        <Button
                          variant="outline"
                          onClick={() => {
                            if (
                              confirm(
                                "Cancel acceptance? Emergency will return to pending.",
                              )
                            )
                              cancelAcceptance.mutate();
                          }}
                          disabled={cancelAcceptance.isPending}
                          size="sm"
                          className="border-alert-300 text-alert-600"
                        >
                          {cancelAcceptance.isPending ? (
                            <Loader2 className="h-4 w-4 animate-spin" />
                          ) : (
                            <X className="h-4 w-4" />
                          )}
                        </Button>
                      )}
                    </div>
                    <div className="space-y-2">
                      <label className="text-xs font-medium text-gray-500 dark:text-zinc-400">
                        Optional responder note
                      </label>
                      <textarea
                        value={actionNote}
                        onChange={(e) => setActionNote(e.target.value)}
                        placeholder="e.g. Prepare pumps, prioritize children, bring medical kit"
                        className="min-h-[72px] w-full rounded-md border border-gray-200 bg-white p-2 text-xs text-gray-700 focus:outline-none focus:ring-2 focus:ring-primary-500 dark:border-zinc-800 dark:bg-zinc-900 dark:text-zinc-200"
                      />
                    </div>
                    {assignTeam.isError && (
                      <p className="text-xs text-alert-600">
                        {(assignTeam.error as Error).message}
                      </p>
                    )}
                  </div>
                )}

                {/* ---------------------------------------------------- */}
                {/* TEAM LEAD: Accept or Reject assignment                */}
                {/* Status is "assigned" — team lead must accept/reject   */}
                {/* ---------------------------------------------------- */}
                {isAssigned && isTeamLead && (
                  <div className="space-y-2">
                    <p className="text-sm font-medium text-gray-900 dark:text-zinc-100">
                      Team Assignment
                    </p>
                    <p className="text-xs text-gray-500 dark:text-zinc-400">
                      Your team has been assigned to this emergency.
                      {(em.team_assignments?.length ?? 0) > 0 && (
                        <>
                          {" "}
                          Team:{" "}
                          <strong>
                            {em.team_assignments!
                              .map((ta) => ta.team_name || "Team")
                              .join(", ")}
                          </strong>
                        </>
                      )}
                    </p>

                    {requiresTeamSelection && (
                      <Select
                        value={actionTeamId}
                        onChange={(e) => setSelectedActionTeamId(e.target.value)}
                        className="h-9 text-sm"
                      >
                        {actionableAssignments.map((ta) => (
                          <option key={ta.team_id} value={ta.team_id}>
                            {ta.team_name || "Team"}
                          </option>
                        ))}
                      </Select>
                    )}

                    {!showRejectForm ? (
                      <div className="flex gap-2">
                        <Button
                          onClick={() => teamAccept.mutate()}
                          disabled={teamAccept.isPending}
                          className="flex-1"
                          size="sm"
                        >
                          {teamAccept.isPending ? (
                            <Loader2 className="h-4 w-4 animate-spin mr-1" />
                          ) : (
                            <Check className="h-4 w-4 mr-1" />
                          )}
                          Accept & Dispatch
                        </Button>
                        <Button
                          variant="outline"
                          onClick={() => setShowRejectForm(true)}
                          size="sm"
                          className="border-alert-300 text-alert-600"
                        >
                          <X className="h-4 w-4 mr-1" />
                          Reject
                        </Button>
                      </div>
                    ) : (
                      <div className="space-y-2">
                        <textarea
                          value={rejectReason}
                          onChange={(e) => setRejectReason(e.target.value)}
                          placeholder="Reason for rejecting (required)"
                          className="min-h-[60px] w-full rounded-md border border-gray-200 bg-white p-2 text-xs text-gray-700 focus:outline-none focus:ring-2 focus:ring-alert-500 dark:border-zinc-800 dark:bg-zinc-900 dark:text-zinc-200"
                        />
                        <div className="flex gap-2">
                          <Button
                            variant="outline"
                            onClick={() => teamReject.mutate()}
                            disabled={
                              teamReject.isPending || !rejectReason.trim()
                            }
                            size="sm"
                            className="flex-1 border-alert-300 text-alert-600"
                          >
                            {teamReject.isPending ? (
                              <Loader2 className="h-4 w-4 animate-spin mr-1" />
                            ) : (
                              <X className="h-4 w-4 mr-1" />
                            )}
                            Confirm Reject
                          </Button>
                          <Button
                            variant="outline"
                            size="sm"
                            onClick={() => {
                              setShowRejectForm(false);
                              setRejectReason("");
                            }}
                          >
                            Cancel
                          </Button>
                        </div>
                      </div>
                    )}

                    {teamAccept.isError && (
                      <p className="text-xs text-alert-600">
                        {(teamAccept.error as Error).message}
                      </p>
                    )}
                    {teamReject.isError && (
                      <p className="text-xs text-alert-600">
                        {(teamReject.error as Error).message}
                      </p>
                    )}
                  </div>
                )}

                {/* ---------------------------------------------------- */}
                {/* TEAM LEAD: Resolve (dispatched → resolved)            */}
                {/* ---------------------------------------------------- */}
                {isDispatched && isTeamLead && (
                  <div className="space-y-2">
                    <p className="text-sm font-medium text-gray-900 dark:text-zinc-100">
                      Resolve Emergency
                    </p>
                    <p className="text-xs text-gray-500 dark:text-zinc-400">
                      Mark this emergency as resolved once the situation is
                      under control.
                    </p>
                    <textarea
                      value={resolveNotes}
                      onChange={(e) => setResolveNotes(e.target.value)}
                      placeholder="Resolution notes (optional)"
                      className="min-h-[60px] w-full rounded-md border border-gray-200 bg-white p-2 text-xs text-gray-700 focus:outline-none focus:ring-2 focus:ring-success-500 dark:border-zinc-800 dark:bg-zinc-900 dark:text-zinc-200"
                    />
                    <Button
                      onClick={() => resolve.mutate()}
                      disabled={resolve.isPending}
                      className="w-full border-success-300 text-success-700 hover:bg-success-50"
                      variant="outline"
                      size="sm"
                    >
                      {resolve.isPending ? (
                        <Loader2 className="h-4 w-4 animate-spin mr-1" />
                      ) : (
                        <CheckCircle className="h-4 w-4 mr-1" />
                      )}
                      Resolve Emergency
                    </Button>
                    {resolve.isError && (
                      <p className="text-xs text-alert-600">
                        {(resolve.error as Error).message}
                      </p>
                    )}
                  </div>
                )}
              </CardContent>
            </Card>
          )}

          {/* Status Summary */}
          <Card>
            <CardContent className="p-3 sm:p-4">
              <div className="flex items-center gap-3">
                {isPending ? (
                  <div className="flex h-10 w-10 items-center justify-center rounded-full bg-warning-100">
                    <AlertCircle className="h-5 w-5 text-warning-600" />
                  </div>
                ) : isAccepted ? (
                  <div className="flex h-10 w-10 items-center justify-center rounded-full bg-info-100">
                    <CheckCircle className="h-5 w-5 text-info-600" />
                  </div>
                ) : em.status === "resolved" ? (
                  <div className="flex h-10 w-10 items-center justify-center rounded-full bg-success-100">
                    <CheckCircle className="h-5 w-5 text-success-600" />
                  </div>
                ) : (
                  <div className="flex h-10 w-10 items-center justify-center rounded-full bg-gray-100">
                    <Activity className="h-5 w-5 text-gray-600 dark:text-zinc-400" />
                  </div>
                )}
                <div>
                  <p className="text-xs font-semibold text-gray-900 dark:text-zinc-100 sm:text-sm">
                    {STATUS_LABELS[em.status]}
                  </p>
                  <p className="text-[10px] text-gray-500 dark:text-zinc-400 sm:text-xs">
                    {isPending && "Awaiting authority response"}
                    {isAccepted && "Ready for team assignment"}
                    {isAssigned && "Awaiting team lead acceptance"}
                    {isDispatched && "Team dispatched - active response"}
                    {em.status === "resolved" && "Emergency resolved"}
                    {em.status === "expired" && "Emergency expired"}
                    {em.status === "cancelled" && "Emergency cancelled"}
                  </p>
                </div>
              </div>
            </CardContent>
          </Card>

          {/* Quick Actions */}
          {requesterPhone && (
            <div className="flex gap-2">
              <a href={`tel:${requesterPhone}`} className="flex-1">
                <Button variant="outline" size="sm" className="w-full">
                  <Phone className="h-4 w-4 mr-1" />
                  Call Requester
                </Button>
              </a>
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
