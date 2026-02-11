import { defineConfig, loadEnv } from "vite";
import react from "@vitejs/plugin-react";
import tailwindcss from "@tailwindcss/vite";
import path from "path";
import fs from "fs";
import dotenv from "dotenv";

// Load root .env file (from parent directory)
const rootEnvPath = path.resolve(__dirname, "../../.env");
if (fs.existsSync(rootEnvPath)) {
  dotenv.config({ path: rootEnvPath });
}

// Plugin to process service worker template with env variables
const serviceWorkerPlugin = () => ({
  name: "service-worker-env",
  writeBundle() {
    // Read the service worker file
    const swPath = path.resolve(__dirname, "public/firebase-messaging-sw.js");
    if (!fs.existsSync(swPath)) return;

    let content = fs.readFileSync(swPath, "utf-8");

    // Replace placeholders with env values
    const envVars = {
      __FIREBASE_API_KEY__: process.env.VITE_FIREBASE_API_KEY,
      __FIREBASE_AUTH_DOMAIN__: process.env.VITE_FIREBASE_AUTH_DOMAIN,
      __FIREBASE_PROJECT_ID__: process.env.VITE_FIREBASE_PROJECT_ID,
      __FIREBASE_STORAGE_BUCKET__: process.env.VITE_FIREBASE_STORAGE_BUCKET,
      __FIREBASE_MESSAGING_SENDER_ID__: process.env.VITE_FIREBASE_MESSAGING_SENDER_ID,
      __FIREBASE_APP_ID__: process.env.VITE_FIREBASE_APP_ID,
    };

    Object.entries(envVars).forEach(([key, value]) => {
      if (value) {
        content = content.replace(new RegExp(key, "g"), value);
      }
    });

    // Write to dist
    const distPath = path.resolve(__dirname, "dist/firebase-messaging-sw.js");
    fs.writeFileSync(distPath, content);
  },
});

export default defineConfig(({ mode }) => {
  // Load root .env file explicitly with VITE_ prefix
  const rootEnv = loadEnv(mode, path.resolve(__dirname, "../.."), "VITE_");
  
  return {
    plugins: [react(), tailwindcss(), serviceWorkerPlugin()],
    resolve: {
      alias: {
        "@": path.resolve(__dirname, "./src"),
      },
    },
    // Expose env variables to client
    define: {
      __FIREBASE_API_KEY__: JSON.stringify(rootEnv.VITE_FIREBASE_API_KEY || process.env.VITE_FIREBASE_API_KEY),
      __FIREBASE_AUTH_DOMAIN__: JSON.stringify(rootEnv.VITE_FIREBASE_AUTH_DOMAIN || process.env.VITE_FIREBASE_AUTH_DOMAIN),
      __FIREBASE_PROJECT_ID__: JSON.stringify(rootEnv.VITE_FIREBASE_PROJECT_ID || process.env.VITE_FIREBASE_PROJECT_ID),
      __FIREBASE_STORAGE_BUCKET__: JSON.stringify(rootEnv.VITE_FIREBASE_STORAGE_BUCKET || process.env.VITE_FIREBASE_STORAGE_BUCKET),
      __FIREBASE_MESSAGING_SENDER_ID__: JSON.stringify(rootEnv.VITE_FIREBASE_MESSAGING_SENDER_ID || process.env.VITE_FIREBASE_MESSAGING_SENDER_ID),
      __FIREBASE_APP_ID__: JSON.stringify(rootEnv.VITE_FIREBASE_APP_ID || process.env.VITE_FIREBASE_APP_ID),
    },
  };
});
