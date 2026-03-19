/**
 * @fileoverview Card container component and composable sub-components.
 *
 * Provides `Card`, `CardHeader`, `CardTitle`, `CardDescription`, and `CardContent`
 * primitives that follow a consistent visual pattern with rounded borders,
 * subtle shadows, and dark-mode support. Designed to be composed freely within
 * page layouts.
 */

import { forwardRef, type HTMLAttributes } from "react";
import { cn } from "@/lib/utils";

/** Outer card container with rounded border, background, and shadow. */
const Card = forwardRef<HTMLDivElement, HTMLAttributes<HTMLDivElement>>(
  ({ className, ...props }, ref) => (
    <div
      ref={ref}
      className={cn(
        "rounded-xl border border-gray-200 bg-white shadow-sm dark:border-zinc-700 dark:bg-zinc-900",
        className,
      )}
      {...props}
    />
  ),
);
Card.displayName = "Card";

/** Card header section with vertical spacing for title and description. */
const CardHeader = forwardRef<HTMLDivElement, HTMLAttributes<HTMLDivElement>>(
  ({ className, ...props }, ref) => (
    <div ref={ref} className={cn("flex flex-col gap-1.5 p-6", className)} {...props} />
  ),
);
CardHeader.displayName = "CardHeader";

/** Card title rendered as an `<h3>` element. */
const CardTitle = forwardRef<HTMLHeadingElement, HTMLAttributes<HTMLHeadingElement>>(
  ({ className, ...props }, ref) => (
    <h3 ref={ref} className={cn("text-lg font-semibold leading-none", className)} {...props} />
  ),
);
CardTitle.displayName = "CardTitle";

/** Card description rendered as a muted `<p>` element. */
const CardDescription = forwardRef<HTMLParagraphElement, HTMLAttributes<HTMLParagraphElement>>(
  ({ className, ...props }, ref) => (
    <p ref={ref} className={cn("text-sm text-gray-500 dark:text-zinc-400", className)} {...props} />
  ),
);
CardDescription.displayName = "CardDescription";

/** Card body content area with top padding removed to sit flush under the header. */
const CardContent = forwardRef<HTMLDivElement, HTMLAttributes<HTMLDivElement>>(
  ({ className, ...props }, ref) => (
    <div ref={ref} className={cn("p-6 pt-0", className)} {...props} />
  ),
);
CardContent.displayName = "CardContent";

export { Card, CardHeader, CardTitle, CardDescription, CardContent };
