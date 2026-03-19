/**
 * Generic API response and error types for the FRMS backend.
 *
 * All backend endpoints return a uniform envelope shape so the client
 * can handle success/failure consistently regardless of the concrete
 * data payload.
 */

/**
 * Standard envelope returned by every FRMS API endpoint.
 *
 * @typeParam T - The shape of the business-logic payload on success.
 */
export interface ApiResponse<T> {
  /** Whether the request completed successfully. */
  success: boolean;

  /** Human-readable status message (e.g. validation error details). */
  message: string;

  /** The domain payload; may be `null` or an empty object on errors. */
  data: T;
}
