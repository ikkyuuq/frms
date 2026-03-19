/**
 * @fileoverview Toggle switch component for boolean on/off controls.
 *
 * Renders an accessible button with `role="switch"` and `aria-checked` attribute.
 * Displays an animated knob that slides between the off and on positions.
 */

import { cn } from "@/lib/utils";

/** Props for the {@link Switch} component. */
interface SwitchProps {
  /** Whether the switch is in the on position. */
  checked: boolean;
  /** Callback fired with the new checked state when toggled. */
  onChange: (checked: boolean) => void;
  /** When `true`, the switch is non-interactive and visually muted. */
  disabled?: boolean;
  /** Additional CSS classes applied to the switch track. */
  className?: string;
}

/**
 * Accessible toggle switch with animated knob.
 *
 * @param props - {@link SwitchProps}
 */
export function Switch({ checked, onChange, disabled, className }: SwitchProps) {
  return (
    <button
      type="button"
      role="switch"
      aria-checked={checked}
      disabled={disabled}
      onClick={() => onChange(!checked)}
      className={cn(
        "relative inline-flex h-6 w-11 shrink-0 cursor-pointer rounded-full border-2 border-transparent transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary-500 disabled:cursor-not-allowed disabled:opacity-50",
        checked ? "bg-primary-600" : "bg-gray-300 dark:bg-zinc-600",
        className,
      )}
    >
      <span
        className={cn(
          "pointer-events-none block h-5 w-5 rounded-full bg-white shadow-sm transition-transform",
          checked ? "translate-x-5" : "translate-x-0",
        )}
      />
    </button>
  );
}
