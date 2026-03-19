/**
 * @fileoverview Badge component for status, severity, and informational indicators.
 *
 * Provides semantic color variants (alert, warning, success, info, etc.) via
 * `class-variance-authority`. Optionally renders a leading dot indicator for
 * compact status displays.
 */

import { cva, type VariantProps } from "class-variance-authority";
import { cn } from "@/lib/utils";

/** Available visual variants for the {@link Badge} component. */
type BadgeVariant = "default" | "alert" | "warning" | "success" | "info" | "outline";

const badgeVariants = cva(
  "inline-flex items-center gap-1.5 rounded-full px-2.5 py-0.5 text-xs font-medium transition-colors",
  {
    variants: {
      variant: {
        default: "bg-primary-100 text-primary-700 dark:bg-primary-900/30 dark:text-primary-400",
        alert: "bg-alert-100 text-alert-700 dark:bg-alert-900/30 dark:text-alert-400",
        warning: "bg-warning-100 text-warning-700 dark:bg-warning-900/30 dark:text-warning-400",
        success: "bg-success-100 text-success-700 dark:bg-success-900/30 dark:text-success-400",
        info: "bg-info-100 text-info-700 dark:bg-info-900/30 dark:text-info-400",
        outline: "border border-gray-300 text-gray-700 dark:border-zinc-600 dark:text-zinc-300",
      },
    },
    defaultVariants: { variant: "default" },
  },
);

/** Props for the {@link Badge} component. */
interface BadgeProps
  extends React.HTMLAttributes<HTMLDivElement>,
    VariantProps<typeof badgeVariants> {
  /** When `true`, renders a small colored dot before the children. */
  dot?: boolean;
  /** Custom CSS color class for the dot. Defaults to the variant's mapped color. */
  dotColor?: string;
}

function Badge({ className, variant, dot, dotColor, children, ...props }: BadgeProps) {
  const variantColorMap: Record<BadgeVariant, string> = {
    default: "bg-primary-500",
    alert: "bg-alert-500",
    warning: "bg-warning-500",
    success: "bg-success-500",
    info: "bg-info-500",
    outline: "bg-gray-400",
  };

  return (
    <div className={cn(badgeVariants({ variant }), className)} {...props}>
      {dot && (
        <span
          className={cn("h-1.5 w-1.5 rounded-full", dotColor || variantColorMap[variant || "default"])}
        />
      )}
      {children}
    </div>
  );
}

export { Badge };
export type { BadgeVariant };
