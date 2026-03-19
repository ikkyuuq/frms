/**
 * @fileoverview Range slider component with min/max labels and current value display.
 *
 * Wraps a native `<input type="range">` with custom styling and displays the
 * minimum, current, and maximum values below the track. The current value is
 * highlighted in the primary color.
 */

import { cn } from "@/lib/utils";

/** Props for the {@link Slider} component. */
interface SliderProps {
  /** Current numeric value. */
  value: number;
  /** Minimum allowed value. */
  min: number;
  /** Maximum allowed value. */
  max: number;
  /** Step increment. Defaults to `1`. */
  step?: number;
  /** Callback fired with the new value when the user drags the slider. */
  onChange: (value: number) => void;
  /** Additional CSS classes applied to the outer container. */
  className?: string;
}

/**
 * Range slider with visual track fill and min/current/max labels.
 *
 * @param props - {@link SliderProps}
 */
export function Slider({ value, min, max, step = 1, onChange, className }: SliderProps) {
  const pct = ((value - min) / (max - min)) * 100;
  return (
    <div className={cn("relative w-full", className)}>
      <input
        type="range"
        min={min}
        max={max}
        step={step}
        value={value}
        onChange={(e) => onChange(Number(e.target.value))}
        className="w-full cursor-pointer accent-primary-600"
      />
      <div className="mt-1 flex justify-between text-xs text-gray-400">
        <span>{min} km</span>
        <span className="font-medium text-primary-600">{value} km</span>
        <span>{max} km</span>
      </div>
      <div
        className="pointer-events-none absolute top-0 left-0 h-1.5 rounded-full bg-primary-500"
        style={{ width: `${pct}%` }}
      />
    </div>
  );
}
