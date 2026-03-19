/**
 * @fileoverview Side panel / detail drawer component with mobile bottom-sheet layout.
 *
 * Provides a floating side panel (left or right aligned) that renders as a
 * bottom sheet on mobile. Includes optional header with title, subtitle, close
 * button, and action buttons. Also exports `PanelSection`, `PanelStat`, and
 * `PanelAlert` sub-components for structured content inside the panel.
 */

import {
  forwardRef,
  useEffect,
  type HTMLAttributes,
  type ReactNode,
} from "react";
import { cn } from "@/lib/utils";
import { X } from "lucide-react";

/** Props for the {@link Panel} component. */
interface PanelProps extends Omit<HTMLAttributes<HTMLDivElement>, "title"> {
  /** Side of the screen the panel appears on (desktop only). Defaults to `"right"`. */
  position?: "left" | "right";
  /** Panel width preset. Defaults to `"md"` (320px). */
  width?: "sm" | "md" | "lg" | "xl";
  /** Callback fired when the close button is pressed. Hides the close button when omitted. */
  onClose?: () => void;
  /** Panel header title text or element. */
  title?: ReactNode;
  /** Secondary subtitle displayed below the title. */
  subtitle?: ReactNode;
  /** Additional action buttons rendered next to the close button in the header. */
  headerActions?: ReactNode;
  /** When `true`, shows a centered spinner instead of children. */
  loading?: boolean;
  /**
   * When `true` (default), the panel floats absolutely over the content.
   * When `false`, the panel fills its parent container.
   */
  floating?: boolean;
}

const widthMap = {
  sm: "sm:w-72",
  md: "sm:w-80",
  lg: "sm:w-96",
  xl: "sm:w-[28rem]",
};

const Panel = forwardRef<HTMLDivElement, PanelProps>(
  (
    {
      className,
      position = "right",
      width = "md",
      onClose,
      title,
      subtitle,
      headerActions,
      loading,
      floating = true,
      children,
      ...props
    },
    ref,
  ) => {
    // Lock body scroll on mobile when panel is open and floating
    useEffect(() => {
      if (!floating) return;
      const mql = window.matchMedia("(max-width: 639px)");
      if (mql.matches) {
        document.body.style.overflow = "hidden";
        return () => {
          document.body.style.overflow = "";
        };
      }
    }, [floating]);

    return (
      <div
        ref={ref}
        className={cn(
          "flex flex-col overflow-hidden border-gray-200 bg-white shadow-xl dark:border-zinc-700 dark:bg-zinc-900",
          // Mobile: bottom sheet that fills width
          // Desktop: floating side panel with fixed width
          widthMap[width],
          floating
            ? cn(
                // Mobile: bottom sheet
                "fixed inset-x-0 bottom-0 z-20 max-h-[70dvh] w-full rounded-t-2xl border-t sm:relative sm:inset-auto sm:rounded-xl sm:border",
                // Desktop: absolute positioned panel
                position === "left"
                  ? "sm:absolute sm:left-4 sm:top-4 sm:z-10 sm:max-h-[calc(100vh-6rem)]"
                  : "sm:absolute sm:right-4 sm:top-4 sm:z-10 sm:max-h-[calc(100vh-6rem)]",
              )
            : "h-full rounded-xl border",
          className,
        )}
        {...props}
      >
        {/* Mobile drag indicator */}
        {floating && (
          <div className="flex justify-center pt-2 sm:hidden">
            <div className="h-1 w-8 rounded-full bg-gray-300 dark:bg-zinc-600" />
          </div>
        )}
        {/* Header */}
        {(title || onClose || headerActions) && (
          <div className="flex items-start justify-between gap-2 border-b border-gray-100 px-4 py-3 dark:border-zinc-800 sm:p-4">
            <div className="min-w-0 flex-1">
              {title && (
                <h3 className="truncate text-sm font-semibold text-gray-900 dark:text-zinc-100">
                  {title}
                </h3>
              )}
              {subtitle && (
                <p className="mt-0.5 truncate text-xs text-gray-500 dark:text-zinc-400">
                  {subtitle}
                </p>
              )}
            </div>
            <div className="flex shrink-0 items-center gap-1">
              {headerActions}
              {onClose && (
                <button
                  onClick={onClose}
                  className="rounded-md p-1.5 text-gray-400 transition-colors hover:bg-gray-100 hover:text-gray-600 dark:hover:bg-zinc-800 dark:hover:text-zinc-300"
                  aria-label="Close panel"
                >
                  <X className="h-4 w-4" />
                </button>
              )}
            </div>
          </div>
        )}

        {/* Content */}
        <div className="flex-1 overflow-y-auto p-3 sm:p-4">
          {loading ? (
            <div className="flex items-center justify-center py-8">
              <div className="h-6 w-6 animate-spin rounded-full border-2 border-primary-500 border-t-transparent" />
            </div>
          ) : (
            children
          )}
        </div>
      </div>
    );
  },
);
Panel.displayName = "Panel";

/** Props for the {@link PanelSection} sub-component. */
interface PanelSectionProps extends Omit<
  HTMLAttributes<HTMLDivElement>,
  "title"
> {
  /** Section header title (rendered as uppercase tracking-wider text). */
  title?: ReactNode;
  /** Optional icon rendered before the title. */
  icon?: ReactNode;
  /** Reserved for future collapsible behavior. */
  collapsible?: boolean;
  /** Reserved for future collapsible behavior. */
  defaultOpen?: boolean;
}

const PanelSection = forwardRef<HTMLDivElement, PanelSectionProps>(
  ({ className, title, icon, children, ...props }, ref) => {
    return (
      <div
        ref={ref}
        className={cn(
          "space-y-2 border-b border-gray-100 pb-3 last:border-0 dark:border-zinc-800 sm:space-y-3 sm:pb-4",
          className,
        )}
        {...props}
      >
        {title && (
          <div className="flex items-center gap-2">
            {icon && <span className="text-gray-400">{icon}</span>}
            <h4 className="text-xs font-semibold uppercase tracking-wider text-gray-500 dark:text-zinc-400">
              {title}
            </h4>
          </div>
        )}
        {children}
      </div>
    );
  },
);
PanelSection.displayName = "PanelSection";

/** Props for the {@link PanelStat} sub-component. */
interface PanelStatProps {
  /** Label describing the statistic. */
  label: string;
  /** The primary value to display (string or element). */
  value: ReactNode;
  /** Optional icon rendered in a rounded container next to the value. */
  icon?: ReactNode;
  /** Trend direction indicator. */
  trend?: "up" | "down" | "neutral";
  /** Textual description of the trend (e.g. "+5%"). */
  trendValue?: string;
}

function PanelStat({ label, value, icon, trend, trendValue }: PanelStatProps) {
  return (
    <div className="flex items-center gap-2 sm:gap-3">
      {icon && (
        <div className="flex h-7 w-7 shrink-0 items-center justify-center rounded-lg bg-gray-50 dark:bg-zinc-800 sm:h-8 sm:w-8">
          {icon}
        </div>
      )}
      <div className="min-w-0 flex-1">
        <p className="text-[11px] text-gray-500 dark:text-zinc-400 sm:text-xs">
          {label}
        </p>
        <div className="flex items-center gap-2">
          <p className="text-sm font-medium text-gray-900 dark:text-zinc-100 sm:text-base">
            {value}
          </p>
          {trend && trendValue && (
            <span
              className={cn(
                "text-[10px]",
                trend === "up" && "text-success-600",
                trend === "down" && "text-alert-600",
                trend === "neutral" && "text-gray-500",
              )}
            >
              {trend === "up" && "↑"}
              {trend === "down" && "↓"}
              {trend === "neutral" && "→"} {trendValue}
            </span>
          )}
        </div>
      </div>
    </div>
  );
}

/** Props for the {@link PanelAlert} sub-component. */
interface PanelAlertProps {
  /** Visual severity of the alert. Defaults to `"info"`. */
  variant?: "info" | "warning" | "success" | "error";
  /** Optional bold title rendered above the children. */
  title?: string;
  /** Alert body content. */
  children: ReactNode;
  /** Optional icon rendered to the left of the content. */
  icon?: ReactNode;
}

const alertVariants = {
  info: "bg-info-50 border-info-200 text-info-800 dark:bg-info-900/20 dark:border-info-800 dark:text-info-300",
  warning:
    "bg-warning-50 border-warning-200 text-warning-800 dark:bg-warning-900/20 dark:border-warning-800 dark:text-warning-300",
  success:
    "bg-success-50 border-success-200 text-success-800 dark:bg-success-900/20 dark:border-success-800 dark:text-success-300",
  error:
    "bg-alert-50 border-alert-200 text-alert-800 dark:bg-alert-900/20 dark:border-alert-800 dark:text-alert-300",
};

function PanelAlert({
  variant = "info",
  title,
  children,
  icon,
}: PanelAlertProps) {
  return (
    <div className={cn("rounded-lg border p-3", alertVariants[variant])}>
      <div className="flex items-start gap-2">
        {icon && <span className="mt-0.5 shrink-0">{icon}</span>}
        <div className="flex-1">
          {title && <p className="font-medium text-sm">{title}</p>}
          <div className={cn("text-sm", title && "mt-0.5")}>{children}</div>
        </div>
      </div>
    </div>
  );
}

export { Panel, PanelSection, PanelStat, PanelAlert };
