import { useState } from "react";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { useAuth } from "@/hooks/use-auth";
import { userService } from "@/services/user";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Switch } from "@/components/ui/switch";
import { Slider } from "@/components/ui/slider";
import { Badge } from "@/components/ui/badge";
import { Mail, Phone, Bell, Radar, LogOut, Shield, RefreshCw } from "lucide-react";
import { useFCM } from "@/hooks/use-fcm";

export default function ProfilePage() {
  const { user, signOut } = useAuth();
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

  const [radius, setRadius] = useState(settings?.notify_radius ?? user?.notify_radius_km ?? 10);

  const updateNotifs = useMutation({
    mutationFn: userService.updateNotifications,
    onSuccess: () => qc.invalidateQueries({ queryKey: ["user-settings"] }),
  });

  const updateRadius = useMutation({
    mutationFn: (val: number) => userService.updateNotifyRadius(val),
    onSuccess: () => qc.invalidateQueries({ queryKey: ["user-settings"] }),
  });

  if (!user) return null;

  return (
    <div className="mx-auto max-w-2xl space-y-6">
      <h1 className="text-2xl font-semibold text-gray-900 dark:text-zinc-100">Profile</h1>

      {/* User info */}
      <Card>
        <CardContent className="flex items-center gap-4 p-6">
          {user.photo_url ? (
            <img
              src={user.photo_url}
              alt=""
              className="h-16 w-16 rounded-full object-cover"
            />
          ) : (
            <div className="flex h-16 w-16 items-center justify-center rounded-full bg-primary-100 text-xl font-semibold text-primary-700 dark:bg-primary-900/30 dark:text-primary-400">
              {user.display_name?.[0]?.toUpperCase() || "U"}
            </div>
          )}
          <div className="flex-1">
            <div className="flex items-center gap-2">
              <h2 className="text-lg font-semibold text-gray-900 dark:text-zinc-100">{user.display_name}</h2>
              <Badge variant={user.verified ? "success" : "warning"}>
                {user.verified ? "Verified" : "Unverified"}
              </Badge>
            </div>
            <div className="mt-1 flex items-center gap-2 text-sm text-gray-500 dark:text-zinc-400">
              <Shield className="h-3.5 w-3.5" />
              {user.role.replace(/_/g, " ")}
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
            <Mail className="h-5 w-5 text-gray-400" />
            <div>
              <p className="text-sm font-medium">{user.email}</p>
              <p className="text-xs text-gray-400">Email</p>
            </div>
          </div>
          <div className="flex items-center gap-3">
            <Phone className="h-5 w-5 text-gray-400" />
            <div>
              <p className="text-sm font-medium">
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
              ["push_enabled", "Push Notifications", "Receive alerts on your device"],
              ["email_enabled", "Email Notifications", "Receive updates via email"],
              ["sms_enabled", "SMS Notifications", "Receive alerts via text"],
            ] as const
          ).map(([key, label, desc]) => (
            <div key={key} className="flex items-center justify-between">
              <div>
                <p className="text-sm font-medium">{label}</p>
                <p className="text-xs text-gray-400">{desc}</p>
              </div>
              <Switch
                checked={settings?.notifications?.[key] ?? user[key]}
                onChange={(val) =>
                  updateNotifs.mutate({
                    push_enabled: key === "push_enabled" ? val : (settings?.notifications?.push_enabled ?? user.push_enabled),
                    email_enabled: key === "email_enabled" ? val : (settings?.notifications?.email_enabled ?? user.email_enabled),
                    sms_enabled: key === "sms_enabled" ? val : (settings?.notifications?.sms_enabled ?? user.sms_enabled),
                  })
                }
              />
            </div>
          ))}
          
          {/* FCM Token Management */}
          {isSupported && (
            <div className="mt-4 border-t pt-4">
              <div className="flex items-center justify-between">
                <div>
                  <p className="text-sm font-medium">Push Notification Token</p>
                  <p className="text-xs text-gray-400">
                    {isRegistered ? "Active" : "Not registered"} {currentToken && `(${currentToken})`}
                  </p>
                </div>
                <Button
                  variant="outline"
                  size="sm"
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
                Click "Re-register" if you&apos;re not receiving push notifications after database changes.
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
        <CardContent className="p-4">
          <Button variant="destructive" onClick={signOut} className="w-full">
            <LogOut className="mr-2 h-4 w-4" />
            Sign Out
          </Button>
        </CardContent>
      </Card>
    </div>
  );
}
