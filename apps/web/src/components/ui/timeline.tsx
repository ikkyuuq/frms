/**
 * @fileoverview Timeline and step-indicator components for displaying event histories and workflow progress.
 *
 * `Timeline` renders a vertical list of events connected by a line, with status-aware
 * dot/icon styling (completed, current, pending, error). `StepIndicator` renders a
 * horizontal numbered step bar for multi-stage workflows.
 */

import { cn } from "@/lib/utils";
import type { ReactNode } from "react";

/** A single event item in a {@link Timeline}. */
interface TimelineItem {
  /** Unique identifier for the timeline entry. */
  id: string;
  /** Short event title. */
  title: string;
  /** Optional extended description. */
  description?: string;
  /** Human-readable timestamp string. */
  timestamp: string;
  /** Optional custom icon replacing the default dot. */
  icon?: ReactNode;
  /** Status controlling the dot and connector colors. Defaults to `"pending"`. */
  status?: "completed" | "current" | "pending" | "error";
  /** Reserved for future color overrides. */
  color?: "default" | "primary" | "success" | "warning" | "alert";
}

/** Props for the {@link Timeline} component. */
interface TimelineProps {
  /** Ordered array of timeline event items. */
  items: TimelineItem[];
  /** Additional CSS classes applied to the outer container. */
  className?: string;
}

const statusStyles = {
  completed: {
    dot: "bg-success-500",
    line: "bg-success-200",
    icon: "text-success-600",
  },
  current: {
    dot: "bg-primary-500 ring-4 ring-primary-100",
    line: "bg-gray-200",
    icon: "text-primary-600",
  },
  pending: {
    dot: "bg-gray-300",
    line: "bg-gray-200",
    icon: "text-gray-400",
  },
  error: {
    dot: "bg-alert-500",
    line: "bg-alert-200",
    icon: "text-alert-600",
  },
};

export function Timeline({ items, className }: TimelineProps) {
  return (
    <div className={cn("space-y-0", className)}>
      {items.map((item, index) => {
        const isLast = index === items.length - 1;
        const status = item.status || "pending";
        const styles = statusStyles[status];

        return (
          <div key={item.id} className="relative flex gap-4 pb-6 last:pb-0">
            {/* Line connector */}
            {!isLast && (
              <div
                className={cn(
                  "absolute left-[11px] top-6 h-[calc(100%-24px)] w-0.5",
                  styles.line,
                )}
              />
            )}

            {/* Dot/Icon */}
            <div className="relative z-10 flex shrink-0">
              {item.icon ? (
                <div
                  className={cn(
                    "flex h-6 w-6 items-center justify-center rounded-full",
                    status === "completed" && "bg-success-100",
                    status === "current" && "bg-primary-100",
                    status === "pending" && "bg-gray-100",
                    status === "error" && "bg-alert-100",
                  )}
                >
                  <span className={cn("h-4 w-4", styles.icon)}>
                    {item.icon}
                  </span>
                </div>
              ) : (
                <div className={cn("h-6 w-6 rounded-full", styles.dot)} />
              )}
            </div>

            {/* Content */}
            <div className="flex-1 pt-0.5">
              <div className="flex items-start justify-between gap-2">
                <h4
                  className={cn(
                    "text-sm font-medium",
                    status === "pending" && "text-gray-500",
                    status !== "pending" && "text-gray-900 dark:text-zinc-100",
                  )}
                >
                  {item.title}
                </h4>
                <span className="shrink-0 text-xs text-gray-400">
                  {item.timestamp}
                </span>
              </div>
              {item.description && (
                <p className="mt-0.5 text-xs text-gray-500 dark:text-zinc-400">
                  {item.description}
                </p>
              )}
            </div>
          </div>
        );
      })}
    </div>
  );
}

/** Props for the {@link StepIndicator} component. */
interface StepIndicatorProps {
  /** Ordered list of step definitions. */
  steps: { label: string; description?: string }[];
  /** Zero-based index of the currently active step. */
  currentStep: number;
  /** Additional CSS classes applied to the outer container. */
  className?: string;
}

export function StepIndicator({
  steps,
  currentStep,
  className,
}: StepIndicatorProps) {
  return (
    <div className={cn("w-full", className)}>
      {/* Scrollable wrapper for mobile when there are many steps */}
      <div className="overflow-x-auto scrollbar-none -mx-1 px-1">
        <div
          className="flex items-start"
          style={{ minWidth: `${steps.length * 4.5}rem` }}
        >
          {steps.map((step, index) => {
            const isCompleted = index < currentStep;
            const isCurrent = index === currentStep;
            const isPending = index > currentStep;

            return (
              <div
                key={index}
                className="relative flex flex-1 flex-col items-center"
              >
                {/* Connector line */}
                {index < steps.length - 1 && (
                  <div
                    className={cn(
                      "absolute left-1/2 top-3 h-0.5 w-full",
                      isCompleted ? "bg-success-500" : "bg-gray-200",
                    )}
                  />
                )}

                {/* Step circle */}
                <div
                  className={cn(
                    "relative z-10 flex h-5 w-5 items-center justify-center rounded-full text-[10px] font-bold transition-colors sm:h-6 sm:w-6 sm:text-xs",
                    isCompleted && "bg-success-500 text-white",
                    isCurrent &&
                      "bg-primary-600 text-white ring-2 ring-primary-100 sm:ring-4",
                    isPending && "bg-gray-200 text-gray-500",
                  )}
                >
                  {isCompleted ? (
                    <svg
                      className="h-3 w-3 sm:h-4 sm:w-4"
                      fill="none"
                      viewBox="0 0 24 24"
                      stroke="currentColor"
                    >
                      <path
                        strokeLinecap="round"
                        strokeLinejoin="round"
                        strokeWidth={2}
                        d="M5 13l4 4L19 7"
                      />
                    </svg>
                  ) : (
                    index + 1
                  )}
                </div>

                {/* Label */}
                <div className="mt-1.5 text-center sm:mt-2">
                  <p
                    className={cn(
                      "text-[10px] font-medium sm:text-xs",
                      isCompleted && "text-success-700",
                      isCurrent && "text-primary-700",
                      isPending && "text-gray-500",
                    )}
                  >
                    {step.label}
                  </p>
                  {step.description && (
                    <p className="mt-0.5 hidden text-[10px] text-gray-400 sm:block">
                      {step.description}
                    </p>
                  )}
                </div>
              </div>
            );
          })}
        </div>
      </div>
    </div>
  );
}
