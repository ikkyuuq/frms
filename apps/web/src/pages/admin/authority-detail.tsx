import { useState, useCallback } from "react";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { useParams, Link } from "react-router";
import { authorityService } from "@/services/authority";
import MapGL, { Marker, NavigationControl } from "react-map-gl/mapbox";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Badge } from "@/components/ui/badge";
import { DEFAULT_CENTER, MAPBOX_TOKEN } from "@/config/constants";
import {
  Building2,
  Loader2,
  ArrowLeft,
  Shield,
  Save,
  UserCheck,
  UserX,
  MapPin,
} from "lucide-react";
import type { Authority } from "@/types/authority";
import "mapbox-gl/dist/mapbox-gl.css";

export default function AdminAuthorityDetailPage() {
  const { id } = useParams<{ id: string }>();
  const qc = useQueryClient();
  const [adminUserId, setAdminUserId] = useState("");
  const [isEditing, setIsEditing] = useState(false);
  const [editForm, setEditForm] = useState<Partial<Authority>>({});
  const [locationPickerOpen, setLocationPickerOpen] = useState(false);

  const handleMapPick = useCallback(
    (event: { lngLat: { lat: number; lng: number } }) => {
      setEditForm((prev) => ({
        ...prev,
        center_latitude: event.lngLat.lat,
        center_longitude: event.lngLat.lng,
      }));
    },
    [],
  );

  const { data: authority, isLoading } = useQuery({
    queryKey: ["authority", id],
    queryFn: () => authorityService.get(id!),
    // Route param may be absent briefly during router transitions.
    enabled: !!id,
  });

  const updateAuthority = useMutation({
    mutationFn: () => authorityService.update(id!, editForm),
    onSuccess: () => {
      // Refresh both detail and list views so badges/counts stay in sync.
      qc.invalidateQueries({ queryKey: ["authority", id] });
      qc.invalidateQueries({ queryKey: ["authorities"] });
      setIsEditing(false);
    },
  });

  const assignAdmin = useMutation({
    mutationFn: () => authorityService.assignAdmin(id!, adminUserId),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["authority", id] });
      // Keep typed ID transient so operators do not accidentally reassign twice.
      setAdminUserId("");
    },
  });

  const removeAdmin = useMutation({
    mutationFn: () => authorityService.removeAdmin(id!),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["authority", id] });
    },
  });

  if (isLoading) {
    return (
      <div className="mx-auto max-w-3xl space-y-6">
        <div className="h-8 w-48 animate-pulse rounded bg-gray-200" />
        <div className="h-64 animate-pulse rounded bg-gray-200" />
      </div>
    );
  }

  if (!authority) {
    return (
      <div className="mx-auto max-w-3xl flex flex-col items-center py-12">
        <div className="flex h-16 w-16 items-center justify-center rounded-full bg-gray-100 dark:bg-zinc-800">
          <Building2 className="h-8 w-8 text-gray-400 dark:text-zinc-500" />
        </div>
        <p className="mt-4 text-sm font-medium text-gray-900 dark:text-zinc-100">
          Authority not found
        </p>
      </div>
    );
  }

  return (
    <div className="mx-auto max-w-3xl space-y-6">
      <div className="flex items-center gap-4">
        <Link to="/admin/authorities">
          <Button variant="outline" size="sm">
            <ArrowLeft className="mr-2 h-4 w-4" />
            Back
          </Button>
        </Link>
        <h1 className="text-2xl font-semibold text-gray-900 dark:text-zinc-100">
          {authority.name}
        </h1>
        <Badge variant={authority.is_active ? "success" : "outline"}>
          {authority.is_active ? "Active" : "Inactive"}
        </Badge>
      </div>

      {/* Authority Details */}
      <Card>
        <CardHeader>
          <CardTitle className="flex items-center gap-2">
            <Building2 className="h-5 w-5 text-primary-600" />
            Authority Details
            {!isEditing && (
              <Button
                variant="outline"
                size="sm"
                className="ml-auto"
                onClick={() => {
                  setEditForm(authority);
                  setLocationPickerOpen(false);
                  setIsEditing(true);
                }}
              >
                Edit
              </Button>
            )}
          </CardTitle>
        </CardHeader>
        <CardContent>
          {isEditing ? (
            <form
              onSubmit={(e) => {
                e.preventDefault();
                updateAuthority.mutate();
              }}
              className="space-y-4"
            >
              <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
                <div>
                  <label className="mb-1 block text-sm font-medium">Name</label>
                  <Input
                    value={editForm.name || ""}
                    onChange={(e) =>
                      setEditForm({ ...editForm, name: e.target.value })
                    }
                    required
                  />
                </div>
                <div>
                  <label className="mb-1 block text-sm font-medium">
                    Description
                  </label>
                  <Input
                    value={editForm.description || ""}
                    onChange={(e) =>
                      setEditForm({ ...editForm, description: e.target.value })
                    }
                  />
                </div>
                <div>
                  <label className="mb-1 block text-sm font-medium">
                    Response Radius (km)
                  </label>
                  <Input
                    type="number"
                    value={editForm.response_radius_km || 50}
                    onChange={(e) =>
                      setEditForm({
                        ...editForm,
                        response_radius_km: Number(e.target.value),
                      })
                    }
                  />
                </div>
                <div className="space-y-2 sm:col-span-2">
                  <div className="flex items-center justify-between">
                    <label className="block text-sm font-medium">Center Location</label>
                    <Button
                      type="button"
                      size="sm"
                      variant="outline"
                      onClick={() => setLocationPickerOpen((v) => !v)}
                    >
                      {locationPickerOpen ? "Hide Map" : "Pick on Map"}
                    </Button>
                  </div>

                  {locationPickerOpen && (
                    <div className="overflow-hidden rounded-lg border border-gray-200">
                      <MapGL
                        initialViewState={{
                          longitude: editForm.center_longitude ?? DEFAULT_CENTER.lng,
                          latitude: editForm.center_latitude ?? DEFAULT_CENTER.lat,
                          zoom: 10,
                        }}
                        mapboxAccessToken={MAPBOX_TOKEN}
                        mapStyle="mapbox://styles/mapbox/light-v11"
                        style={{ width: "100%", height: 260 }}
                        onClick={handleMapPick}
                      >
                        {/* Picking from map avoids precision issues from manual
                            coordinate entry and keeps center/radius aligned. */}
                        <NavigationControl position="bottom-right" />
                        {editForm.center_latitude != null &&
                          editForm.center_longitude != null && (
                            <Marker
                              longitude={editForm.center_longitude}
                              latitude={editForm.center_latitude}
                              anchor="bottom"
                            >
                              <MapPin className="h-8 w-8 text-primary-600 drop-shadow" />
                            </Marker>
                          )}
                      </MapGL>
                    </div>
                  )}

                  {editForm.center_latitude != null &&
                  editForm.center_longitude != null ? (
                    <div className="rounded-md border border-gray-200 bg-gray-50 px-3 py-2 text-xs text-gray-700">
                      {editForm.center_latitude.toFixed(6)}, {" "}
                      {editForm.center_longitude.toFixed(6)}
                    </div>
                  ) : (
                    <div className="rounded-md border border-dashed border-gray-300 px-3 py-2 text-xs text-gray-500">
                      No center location selected.
                    </div>
                  )}
                </div>
                <div>
                  <label className="mb-1 block text-sm font-medium">
                    Contact Email
                  </label>
                  <Input
                    type="email"
                    value={editForm.contact_email || ""}
                    onChange={(e) =>
                      setEditForm({
                        ...editForm,
                        contact_email: e.target.value,
                      })
                    }
                  />
                </div>
                <div>
                  <label className="mb-1 block text-sm font-medium">
                    Contact Phone
                  </label>
                  <Input
                    value={editForm.contact_phone || ""}
                    onChange={(e) =>
                      setEditForm({
                        ...editForm,
                        contact_phone: e.target.value,
                      })
                    }
                  />
                </div>
              </div>
              <div className="flex items-center gap-3">
                <Button type="submit" disabled={updateAuthority.isPending}>
                  {updateAuthority.isPending && (
                    <Loader2 className="mr-2 h-4 w-4 animate-spin" />
                  )}
                  <Save className="mr-2 h-4 w-4" />
                  Save Changes
                </Button>
                <Button
                  type="button"
                  variant="outline"
                  onClick={() => {
                    // Cancel exits edit mode without mutating cached authority data.
                    // Query cache remains source of truth until Save succeeds.
                    setIsEditing(false);
                    setLocationPickerOpen(false);
                  }}
                >
                  Cancel
                </Button>
              </div>
            </form>
          ) : (
            <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
              <div>
                <p className="text-sm text-gray-500 dark:text-zinc-400">
                  Description
                </p>
                <p className="font-medium text-gray-900 dark:text-zinc-100">
                  {authority.description || "—"}
                </p>
              </div>
              <div>
                <p className="text-sm text-gray-500 dark:text-zinc-400">
                  Response Radius
                </p>
                <p className="font-medium text-gray-900 dark:text-zinc-100">
                  {authority.response_radius_km} km
                </p>
              </div>
              <div>
                <p className="text-sm text-gray-500 dark:text-zinc-400">
                  Center Location
                </p>
                <p className="font-medium text-gray-900 dark:text-zinc-100">
                  {authority.center_latitude != null && authority.center_longitude != null
                    ? `${authority.center_latitude.toFixed(4)}, ${authority.center_longitude.toFixed(4)}`
                    : "Not set"}
                </p>
              </div>
              <div>
                <p className="text-sm text-gray-500 dark:text-zinc-400">
                  Contact
                </p>
                <p className="font-medium text-gray-900 dark:text-zinc-100">
                  {authority.contact_email || authority.contact_phone || "—"}
                </p>
              </div>
            </div>
          )}
        </CardContent>
      </Card>

      {/* Admin Assignment */}
      <Card>
        <CardHeader>
          <CardTitle className="flex items-center gap-2">
            <Shield className="h-5 w-5 text-primary-600" />
            Responder Admin
          </CardTitle>
        </CardHeader>
        <CardContent>
          {authority.admin_user_id ? (
            <div className="space-y-4">
              <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
                <div className="flex items-center gap-3">
                  <UserCheck className="h-5 w-5 shrink-0 text-success-600" />
                  <div className="min-w-0">
                    <p className="font-medium text-gray-900 dark:text-zinc-100">
                      Admin Assigned
                    </p>
                    <p className="text-sm text-gray-500 dark:text-zinc-400 break-all">
                      User ID: {authority.admin_user_id}
                    </p>
                  </div>
                </div>
                <Button
                  variant="outline"
                  size="sm"
                  className="w-full sm:w-auto text-alert-600 hover:bg-alert-50"
                  onClick={() => removeAdmin.mutate()}
                  disabled={removeAdmin.isPending}
                >
                  {removeAdmin.isPending && (
                    <Loader2 className="mr-2 h-4 w-4 animate-spin" />
                  )}
                  <UserX className="mr-2 h-4 w-4" />
                  Remove Admin
                </Button>
              </div>
              <div className="border-t pt-4">
                <p className="mb-2 text-sm font-medium">Reassign Admin</p>
                <form
                  onSubmit={(e) => {
                    e.preventDefault();
                    assignAdmin.mutate();
                  }}
                  className="flex items-center gap-2"
                >
                  <Input
                    // API expects backend user UUID for reassignment.
                    placeholder="Enter new admin user ID"
                    value={adminUserId}
                    onChange={(e) => setAdminUserId(e.target.value)}
                    className="flex-1"
                  />
                  <Button
                    type="submit"
                    disabled={assignAdmin.isPending || !adminUserId}
                  >
                    {assignAdmin.isPending && (
                      <Loader2 className="mr-2 h-4 w-4 animate-spin" />
                    )}
                    Assign
                  </Button>
                </form>
              </div>
            </div>
          ) : (
            <div className="space-y-4">
              <p className="text-sm text-gray-500 dark:text-zinc-400">
                No admin assigned to this authority
              </p>
              <form
                onSubmit={(e) => {
                  e.preventDefault();
                  assignAdmin.mutate();
                }}
                className="flex items-center gap-2"
              >
                <Input
                  placeholder="Enter admin user ID"
                  value={adminUserId}
                  onChange={(e) => setAdminUserId(e.target.value)}
                  className="flex-1"
                />
                <Button
                  type="submit"
                  disabled={assignAdmin.isPending || !adminUserId}
                >
                  {assignAdmin.isPending && (
                    <Loader2 className="mr-2 h-4 w-4 animate-spin" />
                  )}
                  Assign Admin
                </Button>
              </form>
            </div>
          )}
        </CardContent>
      </Card>
    </div>
  );
}
