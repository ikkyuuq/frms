export interface ApiResponse<T> {
  success: boolean;
  message: string;
  // data is omitted/nullable for some error-like success responses in legacy endpoints.
  data: T;
}
