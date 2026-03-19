/**
 * @fileoverview User profile and settings page.
 *
 * Displays user identity (avatar, name, role, verification status), contact
 * information, notification preferences (push and email toggles), FCM token
 * management, notification radius slider, and a sign-out button. Settings are
 * persisted via the user service API.
 */

import { useEffect, useState } from "react";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { useAuth } from "@/hooks/use-auth";
import { userService } from "@/services/user";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Switch } from "@/components/ui/switch";
import { Slider } from "@/components/ui/slider";
import { Badge } from "@/components/ui/badge";
import {
  Mail,
  Phone,
  Bell,
  Radar,
  LogOut,
  Shield,
  RefreshCw,
  Fingerprint,
} from "lucide-react";
import { useFCM } from "@/hooks/use-fcm";

/** User profile and notification settings page. */
export default function ProfilePage() {
  const { user, firebaseUser, signOut } = useAuth();
  const qc = useQueryClient();
  const { reRegister, isRegistered, currentToken, isSupported } = useFCM();
  const [isReRegistering, setIsReRegistering] = useState(false);

  const handleReRegister = async () => {
    setIsReRegistering(true);
    await reRegister();
    setIsReRegistering(false);
  };

  const { data: settings } = useQuery({
    queryKey: ["user-settings"],
    queryFn: userService.getSettings,
  });

  const [radius, setRadius] = useState(
    settings?.notify_radius ?? user?.notify_radius_km ?? 10,
  );

  useEffect(() => {
    if (settings?.notify_radius !== undefined) {
      setRadius(settings.notify_radius);
      return;
    }

    if (user?.notify_radius_km !== undefined) {
      setRadius(user.notify_radius_km);
    }
  }, [settings?.notify_radius, user?.notify_radius_km]);

  const updateNotifs = useMutation({
    mutationFn: userService.updateNotifications,
    onSuccess: () => qc.invalidateQueries({ queryKey: ["user-settings"] }),
  });

  const updateRadius = useMutation({
    mutationFn: (val: number) => userService.updateNotifyRadius(val),
    onSuccess: () => qc.invalidateQueries({ queryKey: ["user-settings"] }),
  });

  if (!user) return null;

  const hasEmail = !!(settings?.email || user.email);
  const isEmailVerified = settings?.email_verified ?? firebaseUser?.emailVerified ?? user.verified;
  const canUseEmailNotifications = hasEmail && isEmailVerified;
  const emailNotificationDescription = !hasEmail
    ? "Add an email address to enable email alerts"
    : !isEmailVerified
      ? "Verify your email address to enable email alerts"
      : "Receive updates via email";
  const displayEmail = settings?.email || user.email || "Not set";

  return (
    <div className="mx-auto max-w-2xl space-y-6">
      <h1 className="text-xl font-semibold text-gray-900 dark:text-zinc-100 sm:text-2xl">
        Profile
      </h1>

      {/* User info */}
      <Card>
        <CardContent className="flex items-center gap-3 p-4 sm:gap-4 sm:p-6">
          {user.photo_url ? (
            <img
              src={user.photo_url}
              alt=""
              className="h-12 w-12 rounded-full object-cover sm:h-16 sm:w-16"
            />
          ) : (
            <div className="flex h-12 w-12 items-center justify-center rounded-full bg-primary-100 text-lg font-semibold text-primary-700 dark:bg-primary-900/30 dark:text-primary-400 sm:h-16 sm:w-16 sm:text-xl">
              {user.display_name?.[0]?.toUpperCase() || "U"}
            </div>
          )}
          <div className="min-w-0 flex-1">
            <div className="flex flex-wrap items-center gap-1.5 sm:gap-2">
              <h2 className="text-base font-semibold text-gray-900 dark:text-zinc-100 sm:text-lg">
                {user.display_name}
              </h2>
              <Badge variant={user.verified ? "success" : "warning"}>
                {user.verified ? "Verified" : "Unverified"}
              </Badge>
            </div>
            <div className="mt-1 flex items-center gap-2 text-xs text-gray-500 dark:text-zinc-400 sm:text-sm">
              <Shield className="h-3.5 w-3.5 shrink-0" />
              {user.role.replace(/_/g, " ")}
            </div>
            <div className="mt-2 flex items-center gap-2 text-xs text-gray-500 dark:text-zinc-400">
              <Fingerprint className="h-3.5 w-3.5 shrink-0" />
              <span className="truncate">{settings?.user_id || user.id}</span>
            </div>
          </div>
        </CardContent>
      </Card>

      {/* Contact */}
      <Card>
        <CardHeader>
          <CardTitle>Contact Information</CardTitle>
        </CardHeader>
        <CardContent className="space-y-4">
          <div className="flex items-center gap-3">
            <Mail className="h-5 w-5 shrink-0 text-gray-400" />
            <div className="min-w-0">
              <p className="truncate text-sm font-medium">{displayEmail}</p>
              <p className="text-xs text-gray-400">Email</p>
            </div>
          </div>
          <div className="flex items-center gap-3">
            <Phone className="h-5 w-5 shrink-0 text-gray-400" />
            <div className="min-w-0">
              <p className="truncate text-sm font-medium">
                {user.phone_number
                  ? `${user.country_code || ""} ${user.phone_number}`
                  : "Not set"}
              </p>
              <p className="text-xs text-gray-400">Phone</p>
            </div>
          </div>
        </CardContent>
      </Card>

      {/* Notifications */}
      <Card>
        <CardHeader>
          <CardTitle className="flex items-center gap-2">
            <Bell className="h-5 w-5" />
            Notification Preferences
          </CardTitle>
        </CardHeader>
        <CardContent className="space-y-4">
          {(
            [
              [
                "push_enabled",
                "Push Notifications",
                "Receive alerts on your device",
                false,
              ],
              [
                "email_enabled",
                "Email Notifications",
                emailNotificationDescription,
                !canUseEmailNotifications,
              ],
            ] as const
          ).map(([key, label, desc, disabled]) => (
            <div key={key} className="flex items-center justify-between gap-3">
              <div className="min-w-0">
                <p className="text-sm font-medium">{label}</p>
                <p className="text-xs text-gray-400">{desc}</p>
              </div>
              <Switch
                checked={
                  key === "email_enabled"
                    ? canUseEmailNotifications &&
                      (settings?.notifications?.email_enabled ?? user.email_enabled)
                    : (settings?.notifications?.push_enabled ?? user.push_enabled)
                }
                disabled={disabled || updateNotifs.isPending}
                onChange={(val) =>
                  updateNotifs.mutate({
                    push_enabled:
                      key === "push_enabled"
                        ? val
                        : (settings?.notifications?.push_enabled ??
                          user.push_enabled),
                    email_enabled:
                      key === "email_enabled"
                        ? val
                        : (settings?.notifications?.email_enabled ??
                          user.email_enabled),
                  })
                }
              />
            </div>
          ))}

          {/* FCM Token Management */}
          {isSupported && (
            <div className="mt-4 border-t pt-4">
              <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
                <div className="min-w-0">
                  <p className="text-sm font-medium">Push Notification Token</p>
                  <p className="truncate text-xs text-gray-400">
                    {isRegistered ? "Active" : "Not registered"}
                    {currentToken && ` (${currentToken.slice(0, 20)}...)`}
                  </p>
                </div>
                <Button
                  variant="outline"
                  size="sm"
                  className="w-full shrink-0 sm:w-auto"
                  onClick={handleReRegister}
                  disabled={isReRegistering}
                >
                  {isReRegistering ? (
                    <RefreshCw className="mr-2 h-4 w-4 animate-spin" />
                  ) : (
                    <RefreshCw className="mr-2 h-4 w-4" />
                  )}
                  Re-register
                </Button>
              </div>
              <p className="mt-2 text-xs text-gray-500">
                Click &quot;Re-register&quot; if you&apos;re not receiving push
                notifications after database changes.
              </p>
            </div>
          )}
        </CardContent>
      </Card>

      {/* Location alerts */}
      <Card>
        <CardHeader>
          <CardTitle className="flex items-center gap-2">
            <Radar className="h-5 w-5" />
            Notification Radius
          </CardTitle>
        </CardHeader>
        <CardContent>
          <Slider
            value={radius}
            min={1}
            max={50}
            onChange={(val) => setRadius(val)}
          />
          <Button
            size="sm"
            className="mt-3"
            onClick={() => updateRadius.mutate(radius)}
            disabled={updateRadius.isPending}
          >
            Save Radius
          </Button>
        </CardContent>
      </Card>

      {/* Sign out */}
      <Card>
        <CardContent className="p-3 sm:p-4">
          <Button variant="destructive" onClick={signOut} className="w-full">
            <LogOut className="mr-2 h-4 w-4" />
            Sign Out
          </Button>
        </CardContent>
      </Card>
    </div>
  );
}
