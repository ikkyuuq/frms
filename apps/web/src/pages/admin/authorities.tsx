/**
 * @fileoverview Super admin page for managing flood response authorities.
 *
 * Lists all authorities with their status, location, radius, and team count.
 * Provides an inline creation form with a map-based location picker for setting
 * the authority's center coordinates and response radius. Supports deleting
 * authorities and navigating to individual authority detail pages.
 */

import { useState, useCallback } from "react";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { authorityService } from "@/services/authority";
import MapGL, {
  Marker,
  NavigationControl,
} from "react-map-gl/mapbox";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Badge } from "@/components/ui/badge";
import { Building2, Loader2, Plus, MapPin, Users, Trash2 } from "lucide-react";
import { Link } from "react-router";
import { MAPBOX_TOKEN, DEFAULT_CENTER } from "@/config/constants";
import type { Authority } from "@/types/authority";
import "mapbox-gl/dist/mapbox-gl.css";

/**
 * Admin authority management page.
 *
 * Displays a list of all authorities and a creation form with fields for name,
 * description, response radius, center location (map picker), and contact info.
 */
export default function AdminAuthoritiesPage() {
  const qc = useQueryClient();
  const [showCreate, setShowCreate] = useState(false);
  const [newAuthority, setNewAuthority] = useState({
    name: "",
    description: "",
    response_radius_km: 50,
    center_latitude: undefined as number | undefined,
    center_longitude: undefined as number | undefined,
    contact_email: "",
    contact_phone: "",
  });
  const [locationPickerOpen, setLocationPickerOpen] = useState(false);

  const handleAuthorityMapClick = useCallback((event: { lngLat: { lat: number; lng: number } }) => {
    setNewAuthority((prev) => ({
      ...prev,
      center_latitude: event.lngLat.lat,
      center_longitude: event.lngLat.lng,
    }));
  }, []);

  const { data: authorities, isLoading } = useQuery({
    queryKey: ["authorities"],
    queryFn: () => authorityService.list(),
  });

  const createAuthority = useMutation({
    mutationFn: () => authorityService.create(newAuthority),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["authorities"] });
      setShowCreate(false);
      setNewAuthority({
        name: "",
        description: "",
        response_radius_km: 50,
        center_latitude: undefined,
        center_longitude: undefined,
        contact_email: "",
        contact_phone: "",
      });
      setLocationPickerOpen(false);
    },
  });

  const deleteAuthority = useMutation({
    mutationFn: (id: string) => authorityService.delete(id),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["authorities"] });
    },
  });

  return (
    <div className="mx-auto max-w-4xl space-y-6">
      <div className="flex items-center justify-between">
        <h1 className="text-2xl font-semibold text-gray-900 dark:text-zinc-100">
          Authority Management
        </h1>
        <Button onClick={() => setShowCreate(!showCreate)}>
          <Plus className="mr-2 h-4 w-4" />
          {showCreate ? "Cancel" : "Create Authority"}
        </Button>
      </div>

      {/* Create Authority Form */}
      {showCreate && (
        <Card>
          <CardHeader>
            <CardTitle className="flex items-center gap-2">
              <Building2 className="h-5 w-5 text-primary-600" />
              Create New Authority
            </CardTitle>
          </CardHeader>
          <CardContent>
            <form
              onSubmit={(e) => {
                e.preventDefault();
                createAuthority.mutate();
              }}
              className="space-y-4"
            >
              <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
                <div>
                  <label className="mb-1 block text-sm font-medium">
                    Name *
                  </label>
                  <Input
                    placeholder="Authority name"
                    value={newAuthority.name}
                    onChange={(e) =>
                      setNewAuthority({ ...newAuthority, name: e.target.value })
                    }
                    required
                  />
                </div>
                <div>
                  <label className="mb-1 block text-sm font-medium">
                    Description
                  </label>
                  <Input
                    placeholder="Brief description"
                    value={newAuthority.description}
                    onChange={(e) =>
                      setNewAuthority({
                        ...newAuthority,
                        description: e.target.value,
                      })
                    }
                  />
                </div>
                <div>
                  <label className="mb-1 block text-sm font-medium">
                    Response Radius (km)
                  </label>
                  <Input
                    type="number"
                    value={newAuthority.response_radius_km}
                    onChange={(e) =>
                      setNewAuthority({
                        ...newAuthority,
                        response_radius_km: Number(e.target.value),
                      })
                    }
                  />
                </div>
                <div className="sm:col-span-2 space-y-2">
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
                          longitude: newAuthority.center_longitude ?? DEFAULT_CENTER.lng,
                          latitude: newAuthority.center_latitude ?? DEFAULT_CENTER.lat,
                          zoom: 10,
                        }}
                        mapboxAccessToken={MAPBOX_TOKEN}
                        mapStyle="mapbox://styles/mapbox/light-v11"
                        style={{ width: "100%", height: 260 }}
                        onClick={handleAuthorityMapClick}
                      >
                        <NavigationControl position="bottom-right" />
                        {newAuthority.center_latitude != null &&
                          newAuthority.center_longitude != null && (
                            <Marker
                              longitude={newAuthority.center_longitude}
                              latitude={newAuthority.center_latitude}
                              anchor="bottom"
                            >
                              <MapPin className="h-8 w-8 text-primary-600 drop-shadow" />
                            </Marker>
                          )}
                      </MapGL>
                    </div>
                  )}

                  {newAuthority.center_latitude != null &&
                  newAuthority.center_longitude != null ? (
                    <div className="rounded-md border border-gray-200 bg-gray-50 px-3 py-2 text-xs text-gray-700">
                      {newAuthority.center_latitude.toFixed(6)}, {" "}
                      {newAuthority.center_longitude.toFixed(6)}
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
                    placeholder="authority@example.com"
                    value={newAuthority.contact_email}
                    onChange={(e) =>
                      setNewAuthority({
                        ...newAuthority,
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
                    placeholder="Phone number"
                    value={newAuthority.contact_phone}
                    onChange={(e) =>
                      setNewAuthority({
                        ...newAuthority,
                        contact_phone: e.target.value,
                      })
                    }
                  />
                </div>
              </div>
              <div className="flex items-center gap-3">
                <Button
                  type="submit"
                  disabled={createAuthority.isPending || !newAuthority.name}
                >
                  {createAuthority.isPending && (
                    <Loader2 className="mr-2 h-4 w-4 animate-spin" />
                  )}
                  Create Authority
                </Button>
                {createAuthority.isError && (
                  <p className="text-sm text-alert-600">
                    {(createAuthority.error as Error).message}
                  </p>
                )}
              </div>
            </form>
          </CardContent>
        </Card>
      )}

      {/* Authorities List */}
      {isLoading ? (
        <div className="space-y-4">
          {[1, 2, 3].map((i) => (
            <Card key={i}>
              <CardContent className="h-24 animate-pulse bg-gray-100" />
            </Card>
          ))}
        </div>
      ) : authorities && authorities.length > 0 ? (
        <div className="space-y-4">
          {authorities.map((authority: Authority) => (
            <Card key={authority.id}>
              <CardContent className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-4 p-4 sm:p-6">
                <div className="flex-1 space-y-1">
                  <div className="flex flex-wrap items-center gap-2">
                    <Building2 className="h-5 w-5 shrink-0 text-primary-600" />
                    <h3 className="font-semibold">{authority.name}</h3>
                    <Badge
                      variant={authority.is_active ? "success" : "outline"}
                    >
                      {authority.is_active ? "Active" : "Inactive"}
                    </Badge>
                  </div>
                  <p className="text-sm text-gray-500 dark:text-zinc-400">
                    {authority.description || "No description"}
                  </p>
                  <div className="flex flex-wrap items-center gap-4 text-xs text-gray-400 dark:text-zinc-500">
                    {authority.center_latitude != null &&
                      authority.center_longitude != null && (
                        <span className="flex items-center gap-1">
                          <MapPin className="h-3 w-3" />
                          {authority.center_latitude.toFixed(4)},{" "}
                          {authority.center_longitude.toFixed(4)}
                        </span>
                      )}
                    <span>{authority.response_radius_km}km radius</span>
                    <span className="flex items-center gap-1">
                      <Users className="h-3 w-3" />
                      {authority.team_count || 0} teams
                    </span>
                  </div>
                </div>
                <div className="flex w-full sm:w-auto items-center gap-2 pt-2 sm:pt-0">
                  <Link
                    to={`/admin/authorities/${authority.id}`}
                    className="flex-1 sm:flex-none"
                  >
                    <Button
                      variant="outline"
                      size="sm"
                      className="w-full sm:w-auto"
                    >
                      Manage
                    </Button>
                  </Link>
                  <Button
                    variant="outline"
                    size="sm"
                    className="flex-1 sm:flex-none w-full sm:w-auto text-alert-600 hover:bg-alert-50"
                    onClick={() => deleteAuthority.mutate(authority.id)}
                    disabled={deleteAuthority.isPending}
                  >
                    <Trash2 className="h-4 w-4" />
                  </Button>
                </div>
              </CardContent>
            </Card>
          ))}
        </div>
      ) : (
        <Card className="border-dashed">
          <CardContent className="flex flex-col items-center py-12">
            <div className="flex h-16 w-16 items-center justify-center rounded-full bg-gray-100 dark:bg-zinc-800">
              <Building2 className="h-8 w-8 text-gray-400 dark:text-zinc-500" />
            </div>
            <p className="mt-4 text-sm font-medium text-gray-900 dark:text-zinc-100">
              No authorities created yet
            </p>
            <p className="text-sm text-gray-500 dark:text-zinc-400">
              Click "Create Authority" to add one
            </p>
          </CardContent>
        </Card>
      )}
    </div>
  );
}
