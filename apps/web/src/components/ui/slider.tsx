import { cn } from "@/lib/utils";

interface SliderProps {
  value: number;
  min: number;
  max: number;
  step?: number;
  onChange: (value: number) => void;
  className?: string;
}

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
        // Overlay fill mirrors value for themes where native range track styling is inconsistent.
        style={{ width: `${pct}%` }}
      />
    </div>
  );
}
