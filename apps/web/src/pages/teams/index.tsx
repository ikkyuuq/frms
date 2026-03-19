/**
 * @fileoverview Teams list page for managing response teams.
 *
 * Displays all teams accessible to the current user with member counts and
 * active/inactive status badges. Admin users (responder_admin, admin) can create
 * new teams via a dialog form that includes authority selection, team name,
 * description, and contact email. Teams are linked to their detail pages.
 */

import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { Link } from "react-router";
import { teamService } from "@/services/team";
import { authorityService } from "@/services/authority";
import { useAuth } from "@/hooks/use-auth";
import { hasRole } from "@/types/user";
import { Card, CardContent } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Select } from "@/components/ui/select";
import { Dialog, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Skeleton } from "@/components/ui/skeleton";
import {
  Shield,
  Users,
  Plus,
  ArrowRight,
  Loader2,
  Building2,
} from "lucide-react";
import type { CreateTeamPayload } from "@/types/team";
import { useState } from "react";

/**
 * Team list page with optional team creation dialog.
 *
 * Filters authorities based on user role (super admin sees all, responder_admin
 * sees only their managed authorities). Renders teams in a responsive card grid.
 */
export default function TeamListPage() {
  const { user } = useAuth();
  const qc = useQueryClient();
  const isSuperAdmin = hasRole(user, "admin");
  const isAdmin = hasRole(user, "responder_admin");
  const [showCreate, setShowCreate] = useState(false);
  const [form, setForm] = useState<CreateTeamPayload>({
    name: "",
    description: "",
    contact_email: "",
    authority_id: "",
  });

  const { data: allAuthorities } = useQuery({
    queryKey: ["authorities"],
    queryFn: authorityService.list,
    enabled: isSuperAdmin,
  });

  const { data: managedAuthorities } = useQuery({
    queryKey: ["authorities", "mine-all"],
    queryFn: authorityService.getMineAll,
    enabled: isAdmin && !isSuperAdmin,
  });

  const availableAuthorities = isSuperAdmin
    ? allAuthorities || []
    : managedAuthorities || [];
  const selectableAuthorities = availableAuthorities.filter((authority) => authority.is_active);

  const { data: teams, isLoading } = useQuery({
    queryKey: ["teams"],
    queryFn: teamService.list,
  });

  const visibleTeams = teams;

  const createTeam = useMutation({
    mutationFn: () => {
      if (!form.authority_id) {
        return Promise.reject(new Error("Please select an authority"));
      }

      const payload = {
        ...form,
        authority_id: form.authority_id,
      };

      return teamService.create(payload);
    },
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["teams"] });
      setShowCreate(false);
      setForm({ name: "", description: "", contact_email: "", authority_id: "" });
    },
  });

  return (
    <div className="space-y-6">
      <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
        <div className="min-w-0">
          <h1 className="text-xl font-semibold text-gray-900 dark:text-zinc-100 sm:text-2xl">
            Teams
          </h1>
          {isAdmin && !isSuperAdmin && selectableAuthorities.length > 0 && (
            <p className="mt-1 flex items-center gap-1 text-sm text-gray-500 dark:text-zinc-400">
              <Building2 className="h-4 w-4 shrink-0" />
              <span className="truncate">
                Managed authorities: {selectableAuthorities.map((authority) => authority.name).join(", ")}
              </span>
            </p>
          )}
        </div>
        {isAdmin && selectableAuthorities.length > 0 && (
          <Button
            onClick={() => setShowCreate(true)}
            className="w-full shrink-0 sm:w-auto"
          >
            <Plus className="h-4 w-4" /> Create Team
          </Button>
        )}
      </div>

      {/* Create Team Dialog */}
      <Dialog open={showCreate} onClose={() => setShowCreate(false)}>
        <DialogHeader>
          <DialogTitle>Create New Team</DialogTitle>
        </DialogHeader>
        <div className="space-y-4">
          {isAdmin && !isSuperAdmin && selectableAuthorities.length > 0 && (
            <div className="rounded-lg bg-primary-50 p-3 text-sm">
              <p className="flex items-center gap-1 text-primary-700">
                <Building2 className="h-4 w-4" />
                Select one of your managed authorities for this team.
              </p>
            </div>
          )}
          <div>
            <label className="mb-1 block text-sm font-medium">Authority</label>
            <Select
              value={form.authority_id || ""}
              onChange={(e) => setForm({ ...form, authority_id: e.target.value })}
              className="h-10"
            >
              <option value="">Select an authority...</option>
              {selectableAuthorities.map((authority) => (
                <option key={authority.id} value={authority.id}>
                  {authority.name}
                </option>
              ))}
            </Select>
          </div>
          <div>
            <label className="mb-1 block text-sm font-medium">Team Name</label>
            <Input
              placeholder="e.g., Response Team Alpha"
              value={form.name}
              onChange={(e) => setForm({ ...form, name: e.target.value })}
            />
          </div>
          <div>
            <label className="mb-1 block text-sm font-medium">
              Description
            </label>
            <Input
              placeholder="Brief description..."
              value={form.description}
              onChange={(e) =>
                setForm({ ...form, description: e.target.value })
              }
            />
          </div>
          <div>
            <label className="mb-1 block text-sm font-medium">
              Contact Email
            </label>
            <Input
              type="email"
              placeholder="team@example.com"
              value={form.contact_email}
              onChange={(e) =>
                setForm({ ...form, contact_email: e.target.value })
              }
            />
          </div>
          <div className="flex items-center gap-2 pt-4">
            <Button
              onClick={() => createTeam.mutate()}
              disabled={createTeam.isPending || !form.name || !form.authority_id}
            >
              {createTeam.isPending && (
                <Loader2 className="mr-2 h-4 w-4 animate-spin" />
              )}
              Create Team
            </Button>
            <Button variant="outline" onClick={() => setShowCreate(false)}>
              Cancel
            </Button>
          </div>
          {createTeam.isError && (
            <p className="text-xs text-alert-600">{(createTeam.error as Error).message}</p>
          )}
        </div>
      </Dialog>

      {isLoading ? (
        <div className="grid grid-cols-1 gap-3 sm:gap-4 md:grid-cols-2">
          {Array.from({ length: 4 }).map((_, i) => (
            <Skeleton key={i} className="h-32 sm:h-40" />
          ))}
        </div>
      ) : !visibleTeams?.length ? (
        <div className="flex flex-col items-center py-12 sm:py-20">
          <div className="flex h-16 w-16 items-center justify-center rounded-full bg-gray-100 dark:bg-zinc-800">
            <Shield className="h-8 w-8 text-gray-400 dark:text-zinc-500" />
          </div>
          <p className="mt-4 text-sm font-medium text-gray-900 dark:text-zinc-100">
            No teams found
          </p>
          {isAdmin && selectableAuthorities.length === 0 && (
            <p className="mt-2 text-center text-sm text-gray-500 dark:text-zinc-400">
              You need authority assignments before creating teams
            </p>
          )}
        </div>
      ) : (
        <div className="grid grid-cols-1 gap-3 sm:gap-4 md:grid-cols-2">
          {visibleTeams.map((team) => (
            <Link key={team.id} to={`/teams/${team.id}`}>
              <Card className="group transition-shadow hover:shadow-md">
                <CardContent className="p-3 sm:p-5">
                  <div className="flex items-start justify-between gap-2">
                    <div className="min-w-0 flex-1">
                      <div className="flex flex-wrap items-center gap-1.5 sm:gap-2">
                        <h3 className="text-sm font-semibold text-gray-900 dark:text-zinc-100 sm:text-base">
                          {team.name}
                        </h3>
                        <Badge variant={team.is_active ? "success" : "outline"}>
                          {team.is_active ? "Active" : "Inactive"}
                        </Badge>
                      </div>
                      {team.description && (
                        <p className="mt-1 line-clamp-2 text-xs text-gray-500 dark:text-zinc-400 sm:text-sm">
                          {team.description}
                        </p>
                      )}
                      <div className="mt-2 flex items-center gap-4 text-xs text-gray-500 sm:mt-3 sm:text-sm">
                        <span className="flex items-center gap-1">
                          <Users className="h-3.5 w-3.5 sm:h-4 sm:w-4" />{" "}
                          {team.member_count} members
                        </span>
                      </div>
                    </div>
                    <ArrowRight className="h-4 w-4 shrink-0 text-gray-400 transition-transform group-hover:translate-x-1" />
                  </div>
                </CardContent>
              </Card>
            </Link>
          ))}
        </div>
      )}
    </div>
  );
}
