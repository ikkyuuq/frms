import { useState } from "react";
import { Outlet } from "react-router";
import { Sidebar } from "./sidebar";
import { Header } from "./header";
import { cn } from "@/lib/utils";
import { useLocationPermission } from "@/hooks/use-location-permission";

export function AppLayout() {
  const [collapsed, setCollapsed] = useState(false);

  useLocationPermission();

  return (
    <div className="min-h-screen bg-gray-50 dark:bg-zinc-950">
      <Sidebar collapsed={collapsed} onToggle={() => setCollapsed(!collapsed)} />
      <div className={cn("transition-all duration-200", collapsed ? "ml-16" : "ml-60")}>
        <Header />
        <main className="p-6">
          <Outlet />
        </main>
      </div>
    </div>
  );
}
