import { useState } from "react";
import { useMutation } from "@tanstack/react-query";
import { userService } from "@/services/user";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Select } from "@/components/ui/select";
import { Badge } from "@/components/ui/badge";
import { ShieldCheck, Loader2, CheckCircle } from "lucide-react";
import type { UserRole } from "@/types/user";

export default function AdminUsersPage() {
  const [userId, setUserId] = useState("");
  const [role, setRole] = useState<UserRole>("responder");
  const [success, setSuccess] = useState(false);

  const assignRole = useMutation({
    mutationFn: () => userService.assignRole(userId, role),
    onSuccess: () => {
      // Auto-hide success badge to avoid stale confirmation after subsequent edits.
      setSuccess(true);
      setTimeout(() => setSuccess(false), 3000);
    },
  });

  return (
    <div className="mx-auto max-w-2xl space-y-6">
      <h1 className="text-2xl font-semibold text-gray-900 dark:text-zinc-100">
        User Management
      </h1>

      <Card>
        <CardHeader>
          <CardTitle className="flex items-center gap-2">
            <ShieldCheck className="h-5 w-5 text-primary-600" />
            Assign Role
          </CardTitle>
        </CardHeader>
        <CardContent>
          <form
            onSubmit={(e) => {
              e.preventDefault();
              assignRole.mutate();
            }}
            className="space-y-4"
          >
            <div>
              <label className="mb-1 block text-sm font-medium">User ID</label>
              <Input
                // Current admin API expects backend UUID, not email lookup.
                placeholder="Enter user UUID"
                value={userId}
                onChange={(e) => setUserId(e.target.value)}
                required
              />
            </div>
            <div>
              <label className="mb-1 block text-sm font-medium">Role</label>
              <Select
                value={role}
                onChange={(e) => setRole(e.target.value as UserRole)}
              >
                {/* Keep options explicit (instead of generated) so display order
                    matches privilege escalation semantics in the UI copy below. */}
                <option value="user">User</option>
                <option value="responder">Responder</option>
                <option value="responder_admin">Responder Admin</option>
                <option value="admin">Admin</option>
              </Select>
            </div>
            <div className="flex flex-col sm:flex-row sm:items-center gap-3">
              <Button
                type="submit"
                className="w-full sm:w-auto"
                disabled={assignRole.isPending || !userId}
              >
                {assignRole.isPending && (
                  <Loader2 className="mr-2 h-4 w-4 animate-spin" />
                )}
                Assign Role
              </Button>
              {success && (
                <Badge variant="success" className="w-fit">
                  <CheckCircle className="mr-1 h-3 w-3" /> Updated
                </Badge>
              )}
              {assignRole.isError && (
                <p className="text-sm text-alert-600">
                  {(assignRole.error as Error).message}
                </p>
              )}
            </div>
          </form>

          <div className="mt-6 rounded-lg border border-gray-100 p-4 dark:border-zinc-800">
            <h3 className="mb-3 sm:mb-2 text-sm font-medium">Role Hierarchy</h3>
            <div className="space-y-3 sm:space-y-2 text-sm text-gray-500 dark:text-zinc-400">
              <div className="flex flex-col sm:flex-row sm:items-center gap-1.5 sm:gap-2">
                <Badge variant="outline" className="w-fit shrink-0">
                  user
                </Badge>
                <span>Basic user — trigger emergencies, view data</span>
              </div>
              <div className="flex flex-col sm:flex-row sm:items-center gap-1.5 sm:gap-2">
                <Badge variant="info" className="w-fit shrink-0">
                  responder
                </Badge>
                <span>Field responder — accept, update status, resolve</span>
              </div>
              <div className="flex flex-col sm:flex-row sm:items-center gap-1.5 sm:gap-2">
                <Badge variant="default" className="w-fit shrink-0">
                  responder_admin
                </Badge>
                <span>Team admin — assign, dispatch, manage teams</span>
              </div>
              <div className="flex flex-col sm:flex-row sm:items-center gap-1.5 sm:gap-2">
                <Badge variant="warning" className="w-fit shrink-0">
                  admin
                </Badge>
                <span>System admin — create/delete teams, assign roles</span>
              </div>
            </div>
          </div>
        </CardContent>
      </Card>
    </div>
  );
}
