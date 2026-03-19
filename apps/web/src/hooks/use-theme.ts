/**
 * @file Dark/light theme toggle hook.
 *
 * Persists the user's preference to `localStorage` and falls back to the
 * system `prefers-color-scheme` media query. Toggles the `dark` class on
 * `<html>` for Tailwind CSS dark-mode support.
 */

import { useState, useEffect, useCallback } from "react";

/**
 * Hook that manages dark/light theme state.
 *
 * @returns An object with:
 * - `dark` — whether dark mode is currently active.
 * - `toggle` — callback to switch between dark and light mode.
 */
export function useTheme() {
  const [dark, setDark] = useState(() => {
    const saved = localStorage.getItem("theme");
    if (saved) return saved === "dark";
    return window.matchMedia("(prefers-color-scheme: dark)").matches;
  });

  useEffect(() => {
    document.documentElement.classList.toggle("dark", dark);
    localStorage.setItem("theme", dark ? "dark" : "light");
  }, [dark]);

  const toggle = useCallback(() => setDark((d) => !d), []);

  return { dark, toggle };
}
