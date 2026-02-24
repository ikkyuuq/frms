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

export default function TeamListPage() {
  const { user } = useAuth();
  const qc = useQueryClient();
  const isSuperAdmin = hasRole(user, "super_admin");
  const isAdmin = hasRole(user, "admin_authority");
  const [showCreate, setShowCreate] = useState(false);
  const [form, setForm] = useState<CreateTeamPayload>({
    name: "",
    description: "",
    contact_email: "",
  });

  // Fetch authority for admin users
  const { data: myAuthority } = useQuery({
    queryKey: ["authority-mine"],
    queryFn: () => authorityService.getMine(),
    enabled: isAdmin && !isSuperAdmin,
  });

  const { data: teams, isLoading } = useQuery({
    queryKey: ["teams"],
    queryFn: teamService.list,
  });

  // Filter teams for authority admin - only show teams under their authority
  const visibleTeams = isSuperAdmin
    ? teams
    : teams?.filter(
        (t) =>
          isSuperAdmin ||
          (isAdmin && myAuthority && t.authority_id === myAuthority.id),
      );

  const createTeam = useMutation({
    mutationFn: () => {
      // For authority admin, automatically set the authority_id
      const payload =
        isAdmin && !isSuperAdmin && myAuthority
          ? { ...form, authority_id: myAuthority.id }
          : form;
      return teamService.create(payload);
    },
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["teams"] });
      setShowCreate(false);
      setForm({ name: "", description: "", contact_email: "" });
    },
  });

  return (
    <div className="space-y-6">
      <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
        <div className="min-w-0">
          <h1 className="text-xl font-semibold text-gray-900 dark:text-zinc-100 sm:text-2xl">
            Teams
          </h1>
          {isAdmin && !isSuperAdmin && myAuthority && (
            <p className="mt-1 flex items-center gap-1 text-sm text-gray-500 dark:text-zinc-400">
              <Building2 className="h-4 w-4 shrink-0" />
              <span className="truncate">
                Under authority: {myAuthority.name}
              </span>
            </p>
          )}
        </div>
        {(isSuperAdmin || (isAdmin && myAuthority)) && (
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
          {isAdmin && !isSuperAdmin && myAuthority && (
            <div className="rounded-lg bg-primary-50 p-3 text-sm">
              <p className="flex items-center gap-1 text-primary-700">
                <Building2 className="h-4 w-4" />
                This team will be created under:{" "}
                <strong>{myAuthority.name}</strong>
              </p>
            </div>
          )}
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
              disabled={createTeam.isPending || !form.name}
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
          {isAdmin && !isSuperAdmin && !myAuthority && (
            <p className="mt-2 text-center text-sm text-gray-500 dark:text-zinc-400">
              You need to be assigned to an authority first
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
