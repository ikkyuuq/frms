import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import "./index.css";
import App from "./App";

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <App />
  </StrictMode>,
);

requestAnimationFrame(() => {
  // Remove static splash only after first paint to avoid white flashes on slow devices.
  const splash = document.getElementById("boot-splash");
  if (splash) {
    splash.remove();
  }
});
