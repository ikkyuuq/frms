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
  FileText,
  Phone,
  MessageSquare,
  Activity,
} from "lucide-react";
import { STATUS_LABELS, EMERGENCY_TYPE_LABELS } from "@/types/emergency";
import { formatRelativeTime, getStatusColor, formatCoordinate } from "@/lib/utils";
import { useState, useMemo } from "react";
import { cn } from "@/lib/utils";

export default function EmergencyDetailPage() {
  const { id } = useParams<{ id: string }>();
  const navigate = useNavigate();
  const { user } = useAuth();
  const qc = useQueryClient();
  const [actionNote, setActionNote] = useState("");
  const [selectedTeamId, setSelectedTeamId] = useState("");
  const [selectedAuthorityId, setSelectedAuthorityId] = useState("");

  const rtData = useEmergencyRealtime(id);
  const { data: emergency, isLoading } = useQuery({
    queryKey: ["emergency", id],
    queryFn: () => emergencyService.get(id!),
    enabled: !!id,
  });

  const em = rtData ?? emergency;
  const isAuthority = hasRole(user, "member_authority");
  const isAdmin = hasRole(user, "admin_authority");
  const isSuperAdmin = hasRole(user, "super_admin");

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

  const myTeams = teams?.filter(t => isSuperAdmin || t.authority_id === myAuthority?.id);
  const isMyAuthority = em?.authority_id && (isSuperAdmin || (myAuthority && em.authority_id === myAuthority.id));

  const invalidate = () => {
    qc.invalidateQueries({ queryKey: ["emergency", id] });
    qc.invalidateQueries({ queryKey: ["emergencies"] });
  };

  const authorityIdForAccept = isSuperAdmin ? selectedAuthorityId : myAuthority?.id;

  const acceptAsAuthority = useMutation({
    mutationFn: () => {
      if (!authorityIdForAccept) {
        return Promise.reject(new Error("authority_id is required"));
      }
      return emergencyService.acceptAsAuthority(id!, authorityIdForAccept);
    },
    onSuccess: invalidate,
  });

  const assignTeam = useMutation({
    mutationFn: () => emergencyService.assignTeam(id!, selectedTeamId),
    onSuccess: async () => {
      const trimmed = actionNote.trim();
      if (trimmed) {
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

  const updateOnScene = useMutation({
    mutationFn: () => emergencyService.updateStatus(id!, "on_scene"),
    onSuccess: invalidate,
  });

  const resolve = useMutation({
    mutationFn: () => emergencyService.resolve(id!),
    onSuccess: invalidate,
  });

  // Generate timeline items from emergency data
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
    }> = [
        {
          id: "created",
          title: "Emergency Reported",
          description: em.message || "Emergency reported via system",
          timestamp: formatRelativeTime(em.created_at),
          icon: <AlertCircle className="h-4 w-4" />,
          status: "completed" as const,
        },
      ];

    if (em.status !== "pending" && em.authority_id) {
      items.push({
        id: "accepted",
        title: "Accepted by Authority",
        description: isMyAuthority ? "Accepted by your authority" : "Accepted by another authority",
        timestamp: "",
        icon: <Building2 className="h-4 w-4" />,
        status: "completed" as const,
      });
    }

    if (em.accepted_by_team) {
      items.push({
        id: "assigned",
        title: "Team Assigned",
        description: "Response team assigned to emergency",
        timestamp: "",
        icon: <Shield className="h-4 w-4" />,
        status: "completed" as const,
      });
    }

    if (["on_scene", "resolved"].includes(em.status)) {
      items.push({
        id: "on_scene",
        title: "Team On Scene",
        description: "Response team arrived at location",
        timestamp: "",
        icon: <MapPin className="h-4 w-4" />,
        status: em.status === "on_scene" ? ("current" as const) : ("completed" as const),
      });
    }

    if (em.status === "resolved") {
      items.push({
        id: "resolved",
        title: "Emergency Resolved",
        description: em.resolution_notes || "Emergency successfully resolved",
        timestamp: "",
        icon: <CheckCircle className="h-4 w-4" />,
        status: "completed" as const,
      });
    }

    return items;
  }, [em, isMyAuthority]);

  // Get workflow steps
  const getCurrentStep = () => {
    if (!em) return 0;
    if (em.status === "pending") return 0;
    if (em.status === "accepted" && !em.accepted_by_team) return 1;
    if (em.accepted_by_team && em.status !== "on_scene") return 2;
    if (em.status === "on_scene") return 3;
    if (em.status === "resolved") return 4;
    return 0;
  };

  const workflowSteps = [
    { label: "Reported", description: "Emergency reported" },
    { label: "Accepted", description: "Authority assigned" },
    { label: "Assigned", description: "Team assigned" },
    { label: "On Scene", description: "Team arrived" },
    { label: "Resolved", description: "Complete" },
  ];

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

  if (!em) return (
    <div className="mx-auto max-w-4xl flex flex-col items-center py-12">
      <div className="flex h-16 w-16 items-center justify-center rounded-full bg-gray-100 dark:bg-zinc-800">
        <AlertCircle className="h-8 w-8 text-gray-400 dark:text-zinc-500" />
      </div>
      <p className="mt-4 text-sm font-medium text-gray-900 dark:text-zinc-100">Emergency not found</p>
    </div>
  );

  const statusColor = getStatusColor(em.status) as BadgeVariant;
  const isTerminal = ["resolved", "expired", "cancelled"].includes(em.status);
  const isPending = em.status === "pending";
  const isAccepted = em.status === "accepted";
  const currentStep = getCurrentStep();
  const noteEvents = (em.events || [])
    .filter((event) => event.event_type === "note_added" && typeof event.metadata?.note === "string")
    .sort((a, b) => new Date(b.created_at).getTime() - new Date(a.created_at).getTime());
  const requesterName = em.requester_name || "Requester";
  const requesterPhone = (() => {
    if (!em.requester_phone) return "";
    if (em.requester_phone.startsWith("+")) return em.requester_phone;
    if (em.requester_country_code) {
      const code = em.requester_country_code.startsWith("+")
        ? em.requester_country_code
        : `+${em.requester_country_code}`;
      return `${code}${em.requester_phone}`;
    }
    return em.requester_phone;
  })();

  return (
    <div className="mx-auto max-w-5xl space-y-4">
      {/* Back Button */}
      <div className="flex items-center gap-4">
        <Button variant="ghost" size="sm" onClick={() => navigate("/emergencies")}>
          <ArrowLeft className="mr-2 h-4 w-4" />
          Back to Emergencies
        </Button>
        <div className="flex-1" />
        <div className="flex items-center gap-2 text-xs text-gray-500 dark:text-zinc-400">
          <Activity className="h-3.5 w-3.5" />
          <span>Live updates</span>
        </div>
      </div>

      <div className="grid gap-4 lg:grid-cols-3">
        {/* Main Content */}
        <div className="lg:col-span-2 space-y-4">
          {/* Header Card */}
          <Card className="overflow-hidden">
            <div className={cn(
              "h-1.5 w-full",
              em.priority === "critical" ? "bg-alert-500" :
                em.status === "pending" ? "bg-warning-500" :
                  em.status === "resolved" ? "bg-success-500" :
                    "bg-primary-500"
            )} />
            <CardContent className="p-5">
              <div className="flex items-start justify-between gap-4">
                <div className="flex-1 min-w-0">
                  <div className="flex items-center gap-2 flex-wrap">
                    <h1 className="text-xl font-bold text-gray-900 dark:text-zinc-100">
                      {EMERGENCY_TYPE_LABELS[em.type]}
                    </h1>
                    <Badge variant={statusColor} dot>
                      {STATUS_LABELS[em.status]}
                    </Badge>
                    {em.priority === "critical" && (
                      <Badge variant="alert" className="text-[10px]">Critical Priority</Badge>
                    )}
                  </div>
                  <p className="mt-2 text-sm text-gray-500 dark:text-zinc-400">
                    Reported {formatRelativeTime(em.created_at)} • Expires {new Date(em.expires_at).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })}
                  </p>
                </div>
                <div className="flex items-center gap-3 rounded-xl bg-gray-50 px-4 py-3 dark:bg-zinc-800">
                  <div className="flex h-10 w-10 items-center justify-center rounded-lg bg-primary-100 dark:bg-primary-900/20">
                    <Users className="h-5 w-5 text-primary-600" />
                  </div>
                  <div>
                    <p className="text-2xl font-bold text-gray-900 dark:text-zinc-100">{em.number_of_people}</p>
                    <p className="text-xs text-gray-500 dark:text-zinc-400">people affected</p>
                  </div>
                </div>
              </div>

              {/* Message */}
              {em.message && (
                <div className="mt-4 rounded-lg bg-gray-50 p-3 dark:bg-zinc-800">
                  <p className="text-sm text-gray-700 dark:text-zinc-300">
                    <span className="font-medium">Message:</span> {em.message}
                  </p>
                </div>
              )}
            </CardContent>
          </Card>

          {/* Workflow Progress */}
          {!isTerminal && (
            <Card>
              <CardHeader className="py-4">
                <h2 className="text-sm font-semibold">Response Workflow</h2>
              </CardHeader>
              <CardContent className="pt-0 pb-5">
                <StepIndicator steps={workflowSteps} currentStep={currentStep} />
              </CardContent>
            </Card>
          )}

          {/* Timeline */}
          <Card>
            <CardHeader className="py-4">
              <h2 className="text-sm font-semibold">Timeline</h2>
            </CardHeader>
            <CardContent className="pt-0">
              <Timeline items={timelineItems} />
            </CardContent>
          </Card>

          {/* Notes */}
          <Card>
            <CardHeader className="py-4">
              <h2 className="text-sm font-semibold flex items-center gap-2">
                <MessageSquare className="h-4 w-4 text-gray-400" />
                Notes & Activity
              </h2>
            </CardHeader>
            <CardContent className="pt-0 space-y-3">
              {isAuthority && !isTerminal && (
                <div className="rounded-md border border-dashed border-gray-200 p-3 text-xs text-gray-500 dark:border-zinc-800 dark:text-zinc-400">
                  Add responder notes during “Assign Response Team”.
                </div>
              )}

              {/* Mock notes - would come from real data */}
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
                        <p className="text-xs text-gray-500 dark:text-zinc-400">{formatRelativeTime(event.created_at)}</p>
                      </div>
                    </div>
                  ))
                )}
              </div>
            </CardContent>
          </Card>
        </div>

        {/* Sidebar */}
        <div className="space-y-4">
          {/* Details Card */}
          <Card>
            <CardHeader className="py-4 border-b">
              <h2 className="text-sm font-semibold">Details</h2>
            </CardHeader>
            <CardContent className="p-4 space-y-4">
              <div className="space-y-3">
                <PanelStat
                  label="Location"
                  value={formatCoordinate(em.location.latitude, em.location.longitude)}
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
                    value={isMyAuthority ? (myAuthority?.name || "Your Authority") : "External Authority"}
                    icon={<Building2 className={cn("h-4 w-4", isMyAuthority ? "text-primary-600" : "text-gray-400")} />}
                  />
                </div>
              )}

              {em.accepted_by_team && (
                <div className="border-t pt-3">
                  <PanelStat
                    label="Response Team"
                    value="Team Assigned"
                    icon={<Shield className="h-4 w-4 text-info-600" />}
                  />
                </div>
              )}
            </CardContent>
          </Card>

          {requesterPhone && (
            <Card>
              <CardHeader className="py-4 border-b">
                <h2 className="text-sm font-semibold">Requester Contact</h2>
              </CardHeader>
              <CardContent className="p-4 space-y-3">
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

          {/* Actions Card */}
          {!isTerminal && isAuthority && (
            <Card className="border-primary-200 dark:border-primary-800">
              <CardHeader className="py-4 border-b bg-primary-50/50 dark:bg-primary-900/10">
                <h2 className="text-sm font-semibold text-primary-900 dark:text-primary-100">Response Actions</h2>
              </CardHeader>
              <CardContent className="p-4 space-y-4">
                {/* Accept */}
                {isAdmin && isPending && (
                  <div className="space-y-2">
                    <p className="text-sm font-medium text-gray-900 dark:text-zinc-100">Accept Emergency</p>
                    <p className="text-xs text-gray-500 dark:text-zinc-400">
                      Assign to {isSuperAdmin ? "selected authority" : (myAuthority?.name || "your authority")}
                    </p>
                    {isSuperAdmin && (
                      <Select
                        value={selectedAuthorityId}
                        onChange={(e) => setSelectedAuthorityId(e.target.value)}
                        className="h-9 text-sm"
                      >
                        <option value="">Select an authority...</option>
                        {authorities?.map((auth) => (
                          <option key={auth.id} value={auth.id}>{auth.name}</option>
                        ))}
                      </Select>
                    )}
                    <Button
                      onClick={() => acceptAsAuthority.mutate()}
                      disabled={acceptAsAuthority.isPending || !authorityIdForAccept}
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
                  </div>
                )}

                {/* Assign Team */}
                {isAdmin && isAccepted && isMyAuthority && !em.accepted_by_team && (
                  <div className="space-y-2">
                    <p className="text-sm font-medium text-gray-900 dark:text-zinc-100">Assign Response Team</p>
                    <Select
                      value={selectedTeamId}
                      onChange={(e) => setSelectedTeamId(e.target.value)}
                      className="h-9 text-sm"
                    >
                      <option value="">Select a team...</option>
                      {myTeams?.map((t) => (
                        <option key={t.id} value={t.id}>{t.name} ({t.member_count} members)</option>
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
                      <Button
                        variant="outline"
                        onClick={() => { if (confirm("Cancel acceptance?")) cancelAcceptance.mutate(); }}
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
                    </div>
                    <div className="space-y-2">
                      <label className="text-xs font-medium text-gray-500 dark:text-zinc-400">Optional responder note</label>
                      <textarea
                        value={actionNote}
                        onChange={(e) => setActionNote(e.target.value)}
                        placeholder="e.g. Prepare pumps, prioritize children, bring medical kit"
                        className="min-h-[72px] w-full rounded-md border border-gray-200 bg-white p-2 text-xs text-gray-700 focus:outline-none focus:ring-2 focus:ring-primary-500 dark:border-zinc-800 dark:bg-zinc-900 dark:text-zinc-200"
                      />
                    </div>
                  </div>
                )}

                {/* Progress Actions */}
                {(isAccepted || em.status === "assigned" || em.status === "on_scene") && isMyAuthority && (
                  <div className="space-y-2 pt-2 border-t">
                    <p className="text-xs font-semibold uppercase tracking-wider text-gray-500 dark:text-zinc-400">Update Status</p>
                    <div className="grid grid-cols-2 gap-2">
                      {em.status === "assigned" && (
                        <Button
                          size="sm"
                          onClick={() => updateOnScene.mutate()}
                          disabled={updateOnScene.isPending}
                        >
                          {updateOnScene.isPending ? (
                            <Loader2 className="h-4 w-4 animate-spin mr-1" />
                          ) : (
                            <MapPin className="h-4 w-4 mr-1" />
                          )}
                          On Scene
                        </Button>
                      )}
                      <Button
                        size="sm"
                        variant="outline"
                        onClick={() => resolve.mutate()}
                        disabled={resolve.isPending}
                        className="border-success-300 text-success-700 hover:bg-success-50"
                      >
                        {resolve.isPending ? (
                          <Loader2 className="h-4 w-4 animate-spin mr-1" />
                        ) : (
                          <CheckCircle className="h-4 w-4 mr-1" />
                        )}
                        Resolve
                      </Button>
                    </div>
                  </div>
                )}
              </CardContent>
            </Card>
          )}

          {/* Status Summary */}
          <Card>
            <CardContent className="p-4">
              <div className="flex items-center gap-3">
                {em.status === "pending" ? (
                  <div className="flex h-10 w-10 items-center justify-center rounded-full bg-warning-100">
                    <AlertCircle className="h-5 w-5 text-warning-600" />
                  </div>
                ) : em.status === "accepted" ? (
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
                  <p className="font-semibold text-sm text-gray-900 dark:text-zinc-100">{STATUS_LABELS[em.status]}</p>
                  <p className="text-xs text-gray-500 dark:text-zinc-400">
                    {em.status === "pending" && "Awaiting authority response"}
                    {em.status === "accepted" && "Ready for team assignment"}
                    {em.status === "assigned" && "Team assigned"}
                    {em.status === "on_scene" && "Team at location"}
                    {em.status === "resolved" && "Emergency resolved"}
                  </p>
                </div>
              </div>
            </CardContent>
          </Card>

          {/* Quick Actions */}
          <div className="flex gap-2">
            <Button variant="outline" size="sm" className="flex-1">
              <Phone className="h-4 w-4 mr-1" />
              Contact
            </Button>
            <Button variant="outline" size="sm" className="flex-1">
              <FileText className="h-4 w-4 mr-1" />
              Report
            </Button>
          </div>
        </div>
      </div>
    </div>
  );
}
