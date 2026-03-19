/**
 * @file Application entry point for the FRMS (Flood Risk Monitoring System) web dashboard.
 *
 * Mounts the React application into the DOM with StrictMode enabled,
 * then removes the static boot-splash element on the first animation frame
 * to avoid a flash of unstyled content.
 */

import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import "./index.css";
import App from "./App";

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <App />
  </StrictMode>,
);

/** Remove the static HTML boot-splash screen after React has painted. */
requestAnimationFrame(() => {
  const splash = document.getElementById("boot-splash");
  if (splash) {
    splash.remove();
  }
});
