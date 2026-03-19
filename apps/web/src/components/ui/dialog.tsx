/**
 * @fileoverview Modal dialog component with mobile bottom-sheet and desktop centered styles.
 *
 * Renders a modal overlay that closes on Escape key or backdrop click. On mobile
 * the dialog slides up from the bottom with a drag indicator; on desktop it
 * centers with a max-width constraint. Body scroll is locked while open.
 */

import { useEffect, useRef, type ReactNode } from "react";
import { cn } from "@/lib/utils";
import { X } from "lucide-react";

/** Props for the {@link Dialog} component. */
interface DialogProps {
  /** Controls whether the dialog is visible. */
  open: boolean;
  /** Callback fired when the dialog should close (backdrop click, Escape, close button). */
  onClose: () => void;
  /** Dialog body content. */
  children: ReactNode;
  /** Additional CSS classes applied to the dialog panel. */
  className?: string;
}

/**
 * Modal dialog with responsive bottom-sheet (mobile) / centered card (desktop) layout.
 *
 * @param props - {@link DialogProps}
 */
export function Dialog({ open, onClose, children, className }: DialogProps) {
  const overlayRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    const handleEsc = (e: KeyboardEvent) => {
      if (e.key === "Escape") onClose();
    };
    if (open) {
      document.addEventListener("keydown", handleEsc);
      document.body.style.overflow = "hidden";
    }
    return () => {
      document.removeEventListener("keydown", handleEsc);
      document.body.style.overflow = "";
    };
  }, [open, onClose]);

  if (!open) return null;

  return (
    <div
      ref={overlayRef}
      className="fixed inset-0 z-50 flex items-end justify-center bg-black/50 sm:items-center"
      onClick={(e) => {
        if (e.target === overlayRef.current) onClose();
      }}
    >
      <div
        className={cn(
          "relative flex max-h-[90dvh] w-full flex-col overflow-hidden bg-white shadow-xl dark:bg-zinc-900",
          // Mobile: bottom sheet style with rounded top corners
          "rounded-t-2xl sm:rounded-xl",
          // Desktop: constrain width
          "sm:max-w-lg sm:mx-4",
          className,
        )}
      >
        {/* Drag indicator for mobile */}
        <div className="flex justify-center pt-2 sm:hidden">
          <div className="h-1 w-8 rounded-full bg-gray-300 dark:bg-zinc-600" />
        </div>

        {/* Close button */}
        <button
          onClick={onClose}
          className="absolute right-3 top-3 z-10 rounded-lg p-1.5 text-gray-400 hover:bg-gray-100 hover:text-gray-600 dark:hover:bg-zinc-800 dark:hover:text-zinc-300 sm:right-4 sm:top-4"
        >
          <X className="h-5 w-5" />
        </button>

        {/* Scrollable content */}
        <div className="flex-1 overflow-y-auto p-4 pt-3 sm:p-6">{children}</div>
      </div>
    </div>
  );
}

/** Section header rendered inside a {@link Dialog}, with right-padding for the close button. */
export function DialogHeader({
  children,
  className,
}: {
  children: ReactNode;
  className?: string;
}) {
  return <div className={cn("mb-4 pr-8", className)}>{children}</div>;
}

/** Title element within a {@link DialogHeader}. */
export function DialogTitle({
  children,
  className,
}: {
  children: ReactNode;
  className?: string;
}) {
  return (
    <h2
      className={cn(
        "text-lg font-semibold text-gray-900 dark:text-zinc-100",
        className,
      )}
    >
      {children}
    </h2>
  );
}
