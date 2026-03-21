import { Link } from "react-router";

export default function NotFoundPage() {
  return (
    <div className="flex min-h-screen flex-col items-center justify-center gap-4 p-8">
      <h1 className="text-4xl font-bold text-gray-900 dark:text-zinc-100">
        404
      </h1>
      <p className="text-gray-500 dark:text-zinc-400">
        Page not found
      </p>
      <Link
        to="/"
        // Home is the safest universal recovery route for all role types.
        className="rounded-lg bg-blue-600 px-4 py-2 text-sm font-medium text-white hover:bg-blue-700"
      >
        Go home
      </Link>
    </div>
  );
}
