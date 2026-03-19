/**
 * @fileoverview Segmented control and filter chip components for tab-like switching.
 *
 * `SegmentedControl` renders a horizontal pill-bar of mutually exclusive options
 * with an active indicator. `FilterChip` renders a single toggleable chip with
 * optional count badge, useful for inline filter rows.
 */

import { cn } from "@/lib/utils";

/** A single option within a {@link SegmentedControl}. */
interface SegmentedControlOption<T extends string> {
  /** The value this option represents. */
  value: T;
  /** Display label for the option. */
  label: string;
  /** Optional leading icon. */
  icon?: React.ReactNode;
  /** Optional numeric badge displayed after the label. */
  badge?: number;
}

/** Props for the {@link SegmentedControl} component. */
interface SegmentedControlProps<T extends string> {
  /** Array of options to render as segments. */
  options: SegmentedControlOption<T>[];
  /** Currently selected value. */
  value: T;
  /** Callback fired when a different option is selected. */
  onChange: (value: T) => void;
  /** Size preset. Defaults to `"md"`. */
  size?: "sm" | "md";
  /** Additional CSS classes applied to the outer container. */
  className?: string;
}

export function SegmentedControl<T extends string>({
  options,
  value,
  onChange,
  size = "md",
  className,
}: SegmentedControlProps<T>) {
  const sizeClasses = {
    sm: "p-0.5 text-xs",
    md: "p-1 text-sm",
  };

  const buttonClasses = {
    sm: "px-2 py-1",
    md: "px-3 py-1.5",
  };

  return (
    <div
      className={cn(
        "inline-flex max-w-full overflow-x-auto rounded-lg bg-gray-100 scrollbar-none dark:bg-zinc-800",
        sizeClasses[size],
        className,
      )}
    >
      {options.map((option) => {
        const isActive = value === option.value;
        return (
          <button
            key={option.value}
            onClick={() => onChange(option.value)}
            className={cn(
              "flex shrink-0 items-center gap-1.5 whitespace-nowrap rounded-md font-medium transition-all",
              buttonClasses[size],
              isActive
                ? "bg-white text-gray-900 shadow-sm dark:bg-zinc-700 dark:text-zinc-100"
                : "text-gray-600 hover:text-gray-900 dark:text-zinc-400 dark:hover:text-zinc-200",
            )}
          >
            {option.icon && <span className="shrink-0">{option.icon}</span>}
            <span>{option.label}</span>
            {option.badge !== undefined && option.badge > 0 && (
              <span
                className={cn(
                  "rounded-full px-1.5 py-0 text-[10px] font-semibold",
                  isActive
                    ? "bg-primary-100 text-primary-700 dark:bg-primary-900/30 dark:text-primary-400"
                    : "bg-gray-200 text-gray-600 dark:bg-zinc-700 dark:text-zinc-400",
                )}
              >
                {option.badge}
              </span>
            )}
          </button>
        );
      })}
    </div>
  );
}

/** Props for the {@link FilterChip} component. */
interface FilterChipProps {
  /** Chip display label. */
  label: string;
  /** Whether the chip is in an active (selected) state. */
  active?: boolean;
  /** Click handler for toggling the chip. */
  onClick?: () => void;
  /** Optional count badge. */
  count?: number;
  /** Optional leading icon. */
  icon?: React.ReactNode;
  /** Color theme for active state styling. */
  color?: "default" | "primary" | "warning" | "alert" | "success" | "info";
}

export function FilterChip({
  label,
  active,
  onClick,
  count,
  icon,
  color = "default",
}: FilterChipProps) {
  const colorClasses = {
    default: {
      active: "bg-primary-50 text-primary-700 border-primary-200",
      inactive: "bg-white text-gray-600 hover:bg-gray-50 border-gray-200",
    },
    primary: {
      active: "bg-primary-50 text-primary-700 border-primary-200",
      inactive: "bg-white text-gray-600 hover:bg-gray-50 border-gray-200",
    },
    warning: {
      active: "bg-warning-50 text-warning-700 border-warning-200",
      inactive: "bg-white text-gray-600 hover:bg-gray-50 border-gray-200",
    },
    alert: {
      active: "bg-alert-50 text-alert-700 border-alert-200",
      inactive: "bg-white text-gray-600 hover:bg-gray-50 border-gray-200",
    },
    success: {
      active: "bg-success-50 text-success-700 border-success-200",
      inactive: "bg-white text-gray-600 hover:bg-gray-50 border-gray-200",
    },
    info: {
      active: "bg-info-50 text-info-700 border-info-200",
      inactive: "bg-white text-gray-600 hover:bg-gray-50 border-gray-200",
    },
  };

  return (
    <button
      onClick={onClick}
      className={cn(
        "flex items-center gap-1.5 rounded-md px-2.5 py-1.5 text-xs font-medium border transition-colors",
        active ? colorClasses[color].active : colorClasses[color].inactive,
      )}
    >
      {icon && <span className="shrink-0">{icon}</span>}
      <span>{label}</span>
      {count !== undefined && (
        <span
          className={cn(
            "rounded px-1 py-0 text-[10px]",
            active
              ? color === "default" || color === "primary"
                ? "bg-primary-100"
                : color === "warning"
                  ? "bg-warning-100"
                  : color === "alert"
                    ? "bg-alert-100"
                    : color === "success"
                      ? "bg-success-100"
                      : "bg-info-100"
              : "bg-gray-100",
          )}
        >
          {count}
        </span>
      )}
    </button>
  );
}
