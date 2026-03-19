/**
 * @fileoverview React error boundary for catching unhandled render errors.
 *
 * Prevents the entire application from crashing by catching errors thrown during
 * child component rendering. Displays either a custom `fallback` or a default
 * error UI with a "Try again" button that resets the error state.
 */

import { Component, type ReactNode } from "react";

/** Props for the {@link ErrorBoundary} component. */
interface Props {
  /** Content wrapped by the error boundary. */
  children: ReactNode;
  /** Optional custom fallback UI shown when an error is caught. */
  fallback?: ReactNode;
}

/** Internal state tracking whether an error has been captured. */
interface State {
  hasError: boolean;
  error: Error | null;
}

/**
 * Class-based error boundary that catches rendering errors in its child tree.
 *
 * @example
 * ```tsx
 * <ErrorBoundary fallback={<p>Something broke</p>}>
 *   <UnstableComponent />
 * </ErrorBoundary>
 * ```
 */
export class ErrorBoundary extends Component<Props, State> {
  constructor(props: Props) {
    super(props);
    this.state = { hasError: false, error: null };
  }

  static getDerivedStateFromError(error: Error): State {
    return { hasError: true, error };
  }

  render() {
    if (this.state.hasError) {
      if (this.props.fallback) return this.props.fallback;
      return (
        <div className="flex min-h-[50vh] flex-col items-center justify-center gap-4 p-8">
          <h2 className="text-xl font-semibold text-gray-900 dark:text-zinc-100">
            Something went wrong
          </h2>
          <p className="text-sm text-gray-500 dark:text-zinc-400">
            {this.state.error?.message || "An unexpected error occurred"}
          </p>
          <button
            onClick={() => this.setState({ hasError: false, error: null })}
            className="rounded-lg bg-blue-600 px-4 py-2 text-sm font-medium text-white hover:bg-blue-700"
          >
            Try again
          </button>
        </div>
      );
    }
    return this.props.children;
  }
}
