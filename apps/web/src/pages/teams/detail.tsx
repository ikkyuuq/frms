/**
 * @fileoverview Team detail page showing team info and member management.
 *
 * Displays team metadata (name, description, contact info, member count) and a
 * member list with role management. Admin users can add members by UUID, change
 * member roles (member/lead), and remove members. All mutations are optimistic
 * with query invalidation on success.
 */

import { useState } from "react";
import { useParams, Link } from "react-router";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { teamService } from "@/services/team";

import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Select } from "@/components/ui/select";
import { Dialog, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Skeleton } from "@/components/ui/skeleton";
import {
  ArrowLeft,
  Users,
  Mail,
  Phone,
  UserPlus,
  Trash2,
  Loader2,
  Shield,
} from "lucide-react";

/**
 * Team detail page with member management.
 *
 * Shows team info card and a member list where admins can:
 * - Add new members by user UUID with role selection
 * - Change existing member roles (member <-> lead)
 * - Remove members from the team
 */
export default function TeamDetailPage() {
  const { id } = useParams<{ id: string }>();
  const qc = useQueryClient();
  const [showAdd, setShowAdd] = useState(false);
  const [newUserId, setNewUserId] = useState("");
  const [newRole, setNewRole] = useState("member");

  const { data: team, isLoading: teamLoading } = useQuery({
    queryKey: ["team", id],
    queryFn: () => teamService.get(id!),
    enabled: !!id,
  });

  const { data: members, isLoading: membersLoading } = useQuery({
    queryKey: ["team-members", id],
    queryFn: () => teamService.getMembers(id!),
    enabled: !!id,
  });

  const addMember = useMutation({
    mutationFn: () => teamService.addMember(id!, newUserId, newRole),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["team-members", id] });
      setShowAdd(false);
      setNewUserId("");
      setNewRole("member");
    },
  });

  const removeMember = useMutation({
    mutationFn: (userId: string) => teamService.removeMember(id!, userId),
    onSuccess: () => qc.invalidateQueries({ queryKey: ["team-members", id] }),
  });

  const updateRole = useMutation({
    mutationFn: ({ userId, role }: { userId: string; role: string }) =>
      teamService.updateMemberRole(id!, userId, role),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["team-members", id] });
      qc.invalidateQueries({ queryKey: ["team", id] });
    },
    onError: (error: any) => {
      console.error("Failed to update role:", error);
      alert(`Failed to update role: ${error.message || "Unknown error"}`);
    },
  });

  if (teamLoading) {
    return (
      <div className="space-y-4">
        <Skeleton className="h-8 w-48" />
        <Skeleton className="h-48" />
      </div>
    );
  }

  if (!team)
    return (
      <div className="flex flex-col items-center py-12">
        <div className="flex h-16 w-16 items-center justify-center rounded-full bg-gray-100 dark:bg-zinc-800">
          <Shield className="h-8 w-8 text-gray-400 dark:text-zinc-500" />
        </div>
        <p className="mt-4 text-sm font-medium text-gray-900 dark:text-zinc-100">
          Team not found
        </p>
      </div>
    );

  return (
    <div className="mx-auto max-w-3xl space-y-6">
      <Link
        to="/teams"
        className="inline-flex items-center gap-1 text-xs text-gray-500 hover:text-gray-700 dark:text-zinc-400 dark:hover:text-zinc-300 sm:text-sm"
      >
        <ArrowLeft className="h-4 w-4" /> Back to teams
      </Link>

      {/* Team info */}
      <Card>
        <CardHeader>
          <div className="flex flex-wrap items-center justify-between gap-2">
            <CardTitle className="flex items-center gap-2 text-sm sm:text-base">
              <Shield className="h-5 w-5 shrink-0 text-primary-600" />
              {team.name}
            </CardTitle>
            <Badge variant={team.is_active ? "success" : "outline"}>
              {team.is_active ? "Active" : "Inactive"}
            </Badge>
          </div>
        </CardHeader>
        <CardContent className="grid grid-cols-1 gap-3 sm:grid-cols-2 sm:gap-4">
          {team.description && (
            <p className="col-span-full text-sm text-gray-500 dark:text-zinc-400">
              {team.description}
            </p>
          )}
          <div className="flex items-center gap-2 text-xs sm:text-sm">
            <Users className="h-4 w-4 shrink-0 text-gray-400" />
            {team.member_count} members
          </div>
          {team.contact_email && (
            <div className="flex items-center gap-2 text-xs sm:text-sm">
              <Mail className="h-4 w-4 shrink-0 text-gray-400" />
              <span className="truncate">{team.contact_email}</span>
            </div>
          )}
          {team.contact_phone && (
            <div className="flex items-center gap-2 text-xs sm:text-sm">
              <Phone className="h-4 w-4 shrink-0 text-gray-400" />
              <span className="truncate">{team.contact_phone}</span>
            </div>
          )}
        </CardContent>
      </Card>

      {/* Members */}
      <Card>
        <CardHeader>
          <div className="flex items-center justify-between gap-2">
            <CardTitle className="text-sm sm:text-base">Members</CardTitle>
            <Button
              size="sm"
              className="shrink-0"
              onClick={() => setShowAdd(true)}
            >
              <UserPlus className="h-4 w-4" /> Add
            </Button>
          </div>
        </CardHeader>
        <CardContent>
          {membersLoading ? (
            <div className="space-y-2">
              {Array.from({ length: 3 }).map((_, i) => (
                <Skeleton key={i} className="h-14" />
              ))}
            </div>
          ) : !members?.length ? (
            <p className="py-8 text-center text-gray-400">No members yet</p>
          ) : (
            <div className="divide-y divide-gray-100 dark:divide-zinc-800">
              {members.map((m) => (
                <div
                  key={m.id}
                  className="flex flex-col gap-2 py-3 sm:flex-row sm:items-center sm:gap-3"
                >
                  <div className="flex items-center gap-2.5 sm:gap-3 sm:flex-1 min-w-0">
                    <div className="flex h-8 w-8 shrink-0 items-center justify-center rounded-full bg-primary-100 text-xs font-medium text-primary-700 dark:bg-primary-900/30 dark:text-primary-400 sm:h-9 sm:w-9 sm:text-sm">
                      {m.user?.display_name?.[0]?.toUpperCase() || "?"}
                    </div>
                    <div className="min-w-0 flex-1">
                      <p className="truncate text-sm font-medium text-gray-900 dark:text-zinc-100">
                        {m.user?.display_name || m.user_id}
                      </p>
                      <p className="truncate text-xs text-gray-400 dark:text-zinc-500">
                        {m.user?.email}
                      </p>
                    </div>
                  </div>
                  <div className="flex items-center gap-2 pl-10 sm:pl-0">
                    <Select
                      value={m.role}
                      onChange={(e) => {
                        const newRole = e.target.value;
                        if (newRole !== m.role) {
                          updateRole.mutate({
                            userId: m.user_id,
                            role: newRole,
                          });
                        }
                      }}
                      disabled={updateRole.isPending}
                      className="w-24 sm:w-28"
                    >
                      <option value="member">Member</option>
                      <option value="lead">Lead</option>
                    </Select>
                    <Button
                      variant="ghost"
                      size="icon"
                      className="shrink-0 text-alert-500 hover:text-alert-700"
                      onClick={() => {
                        if (confirm("Remove this member?"))
                          removeMember.mutate(m.user_id);
                      }}
                    >
                      <Trash2 className="h-4 w-4" />
                    </Button>
                  </div>
                </div>
              ))}
            </div>
          )}
        </CardContent>
      </Card>

      {/* Add member dialog */}
      <Dialog open={showAdd} onClose={() => setShowAdd(false)}>
        <DialogHeader>
          <DialogTitle>Add Member</DialogTitle>
        </DialogHeader>
        <form
          onSubmit={(e) => {
            e.preventDefault();
            addMember.mutate();
          }}
          className="space-y-4"
        >
          <Input
            placeholder="User UUID"
            value={newUserId}
            onChange={(e) => setNewUserId(e.target.value)}
            required
          />
          <Select value={newRole} onChange={(e) => setNewRole(e.target.value)}>
            <option value="member">Member</option>
            <option value="lead">Lead</option>
          </Select>
          <div className="flex justify-end gap-2">
            <Button
              variant="outline"
              type="button"
              onClick={() => setShowAdd(false)}
            >
              Cancel
            </Button>
            <Button type="submit" disabled={addMember.isPending}>
              {addMember.isPending && (
                <Loader2 className="h-4 w-4 animate-spin" />
              )}
              Add
            </Button>
          </div>
        </form>
      </Dialog>
    </div>
  );
}
