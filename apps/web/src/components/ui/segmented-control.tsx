import { cn } from "@/lib/utils";

interface SegmentedControlOption<T extends string> {
  value: T;
  label: string;
  icon?: React.ReactNode;
  badge?: number;
}

interface SegmentedControlProps<T extends string> {
  options: SegmentedControlOption<T>[];
  value: T;
  onChange: (value: T) => void;
  size?: "sm" | "md";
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
        // Horizontal overflow keeps filters usable on narrow screens without
        // wrapping labels into unreadable multi-line chips.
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
              // Zero badges are hidden intentionally to reduce visual noise.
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

interface FilterChipProps {
  label: string;
  active?: boolean;
  onClick?: () => void;
  count?: number;
  icon?: React.ReactNode;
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
