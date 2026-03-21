import { cn } from "@/lib/utils";

export function Skeleton({ className, ...props }: React.HTMLAttributes<HTMLDivElement>) {
  return (
    <div
      // Neutral pulse placeholder reduces layout shift while async data loads.
      className={cn("animate-pulse rounded-lg bg-gray-200 dark:bg-zinc-700", className)}
      {...props}
    />
  );
}
