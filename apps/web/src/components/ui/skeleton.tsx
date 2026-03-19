/**
 * @fileoverview Skeleton loading placeholder component.
 *
 * Renders an animated pulsing rectangle used as a content placeholder while data
 * is loading. Accepts standard div attributes and custom className for sizing.
 */

import { cn } from "@/lib/utils";

/**
 * Animated loading skeleton. Apply width/height via `className` (e.g. `"h-8 w-48"`).
 */
export function Skeleton({ className, ...props }: React.HTMLAttributes<HTMLDivElement>) {
  return (
    <div
      className={cn("animate-pulse rounded-lg bg-gray-200 dark:bg-zinc-700", className)}
      {...props}
    />
  );
}
