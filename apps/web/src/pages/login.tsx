import { useEffect, useRef, useState } from "react";
import { Navigate, useNavigate } from "react-router";
import { useAuth } from "@/hooks/use-auth";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Loader2, Droplets } from "lucide-react";
import {
  RecaptchaVerifier,
  type ConfirmationResult,
  sendEmailVerification,
  updateProfile,
} from "firebase/auth";
import { auth } from "@/config/firebase";
import { requiresEmailVerification } from "@/lib/email-verification";

const COUNTRY_CODES = ["+1", "+44", "+91", "+86", "+81", "+66", "+60"];

export default function LoginPage() {
  const {
    user,
    firebaseUser,
    loading,
    error,
    signInWithGoogle,
    signInWithFacebook,
    signInWithEmail,
    registerWithEmail,
    startPhoneSignIn,
    confirmPhoneCode,
    signOut,
  } = useAuth();
  const navigate = useNavigate();
  const [authMethod, setAuthMethod] = useState<"email" | "phone">("email");
  const [mode, setMode] = useState<"login" | "register">("login");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [displayName, setDisplayName] = useState("");
  const [countryCode, setCountryCode] = useState("+66");
  const [phone, setPhone] = useState("");
  const [otp, setOtp] = useState("");
  const [confirmation, setConfirmation] = useState<ConfirmationResult | null>(null);
  const [verificationMessage, setVerificationMessage] = useState<string | null>(null);
  const recaptchaRef = useRef<HTMLDivElement | null>(null);
  const recaptchaVerifierRef = useRef<RecaptchaVerifier | null>(null);

  const shouldBlockForVerification = requiresEmailVerification(firebaseUser);

  useEffect(() => {
    if (!recaptchaVerifierRef.current && recaptchaRef.current) {
      // ReCAPTCHA verifier must be singleton per page lifecycle; recreating it
      // on every submit leaks widgets and can break phone auth flows.
      recaptchaVerifierRef.current = new RecaptchaVerifier(auth, recaptchaRef.current, {
        size: "invisible",
      });
      recaptchaVerifierRef.current.render().catch(() => undefined);
    }

    return () => {
      recaptchaVerifierRef.current?.clear();
      recaptchaVerifierRef.current = null;
    };
  }, []);

  useEffect(() => {
    if (authMethod === "email") {
      // Dropping phone flow state prevents stale OTP sessions when user switches
      // back from phone to email sign-in.
      setConfirmation(null);
      setOtp("");
    }
  }, [authMethod]);

  useEffect(() => {
    if (mode === "register" && authMethod === "phone") {
      // Phone registration is disabled because backend onboarding currently
      // depends on verified email fields for profile initialization.
      setAuthMethod("email");
    }
  }, [mode, authMethod]);

  const handleEmailSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (mode === "login") {
      await signInWithEmail(email, password);
    } else {
      await registerWithEmail(email, password);
      if (auth.currentUser) {
        if (displayName.trim()) {
          await updateProfile(auth.currentUser, { displayName: displayName.trim() });
        }
        await sendEmailVerification(auth.currentUser);
      }
    }
  };

  const handleResendVerification = async () => {
    if (!firebaseUser) return;
    try {
      await sendEmailVerification(firebaseUser);
      setVerificationMessage("Verification email sent. Please check your inbox.");
    } catch (err) {
      setVerificationMessage(
        err instanceof Error ? err.message : "Failed to send verification email",
      );
    }
  };

  const handleCheckVerification = async () => {
    if (!firebaseUser) return;
    await firebaseUser.reload();
    // Re-evaluate against fresh auth state; firebaseUser in memory can be stale
    // until reload completes.
    if (!requiresEmailVerification(firebaseUser)) {
      navigate("/");
      return;
    }
    setVerificationMessage("Email not verified yet. Please try again.");
  };

  const handlePhoneSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!recaptchaVerifierRef.current) return;
    if (!confirmation) {
      const result = await startPhoneSignIn(
        // Normalize whitespace because users often paste formatted local numbers.
        `${countryCode}${phone}`.replace(/\s/g, ""),
        recaptchaVerifierRef.current,
      );
      // Keep confirmation result in state so OTP verification can survive rerenders.
      setConfirmation(result);
      return;
    }
    await confirmPhoneCode(confirmation, otp);
  };

  if (user && !shouldBlockForVerification) {
    return <Navigate to="/" replace />;
  }

  return (
    <div className="relative min-h-screen overflow-hidden bg-[#f6f7fb] text-gray-900 dark:bg-[#0b0c10] dark:text-gray-100">
      <div className="pointer-events-none absolute -left-32 top-0 h-80 w-80 rounded-full bg-gradient-to-br from-primary-200/60 via-primary-100/30 to-transparent blur-3xl dark:from-primary-700/40 dark:via-primary-900/20" />
      <div className="pointer-events-none absolute right-0 top-1/3 h-96 w-96 rounded-full bg-gradient-to-br from-info-200/60 via-info-100/20 to-transparent blur-[120px] dark:from-info-700/30 dark:via-info-900/10" />
      <div className="pointer-events-none absolute bottom-[-12rem] left-1/3 h-[28rem] w-[28rem] rounded-full bg-gradient-to-br from-emerald-200/60 via-white/0 to-transparent blur-[140px] dark:from-emerald-700/20" />

      <div className="relative z-10 mx-auto flex min-h-screen w-full max-w-6xl flex-col items-center justify-center gap-10 px-6 py-12 lg:flex-row">
        <div className="w-full max-w-xl space-y-6 text-center lg:text-left">
          <div className="inline-flex items-center gap-2 rounded-full border border-white/60 bg-white/70 px-4 py-1 text-xs font-semibold uppercase tracking-[0.2em] text-gray-600 shadow-sm dark:border-white/10 dark:bg-white/5 dark:text-gray-300">
            Live readiness suite
          </div>
          <h1 className="text-4xl font-semibold leading-tight tracking-tight text-gray-900 dark:text-white sm:text-5xl">
            Flood Monitoring System
          </h1>
          <p className="text-lg text-gray-600 dark:text-gray-300">
            A unified command view for alerts, response teams, and critical telemetry. Sign in to
            start managing real-time events.
          </p>
          <div className="grid gap-3 text-sm text-gray-500 dark:text-gray-400 sm:grid-cols-2">
            <div className="rounded-2xl border border-white/70 bg-white/70 p-4 shadow-sm backdrop-blur dark:border-white/10 dark:bg-white/5">
              Smart incident routing
            </div>
            <div className="rounded-2xl border border-white/70 bg-white/70 p-4 shadow-sm backdrop-blur dark:border-white/10 dark:bg-white/5">
              Verified response teams
            </div>
            <div className="rounded-2xl border border-white/70 bg-white/70 p-4 shadow-sm backdrop-blur dark:border-white/10 dark:bg-white/5">
              Always-on sensor network
            </div>
            <div className="rounded-2xl border border-white/70 bg-white/70 p-4 shadow-sm backdrop-blur dark:border-white/10 dark:bg-white/5">
              Command-ready analytics
            </div>
          </div>
        </div>

        <div className="w-full max-w-md rounded-3xl border border-white/70 bg-white/80 p-6 shadow-[0_30px_80px_-40px_rgba(15,23,42,0.45)] backdrop-blur-xl dark:border-white/10 dark:bg-white/5">
          <div className="flex items-center gap-4">
            <div className="flex h-12 w-12 items-center justify-center rounded-2xl bg-primary-100 text-primary-700 dark:bg-primary-900/40 dark:text-primary-200">
              <Droplets className="h-6 w-6" />
            </div>
            <div>
              <p className="text-sm font-semibold uppercase tracking-[0.18em] text-gray-500 dark:text-gray-400">
                Secure Access
              </p>
              <h2 className="text-2xl font-semibold">Sign in</h2>
            </div>
          </div>

          {mode === "login" ? (
            <div className="mt-6 space-y-3">
              <Button
                variant="outline"
                className="h-12 w-full justify-center gap-3 rounded-xl border-white/70 bg-white/90 text-gray-800 shadow-sm hover:bg-white dark:border-white/15 dark:bg-white/5 dark:text-white"
                onClick={signInWithGoogle}
                disabled={loading}
              >
                {loading ? (
                  <Loader2 className="h-4 w-4 animate-spin" />
                ) : (
                  <svg className="h-4 w-4" viewBox="0 0 24 24">
                    <path
                      d="M22.56 12.25c0-.78-.07-1.53-.2-2.25H12v4.26h5.92a5.06 5.06 0 01-2.2 3.32v2.77h3.57c2.08-1.92 3.28-4.74 3.28-8.1z"
                      fill="#4285F4"
                    />
                    <path
                      d="M12 23c2.97 0 5.46-.98 7.28-2.66l-3.57-2.77c-.98.66-2.23 1.06-3.71 1.06-2.86 0-5.29-1.93-6.16-4.53H2.18v2.84C3.99 20.53 7.7 23 12 23z"
                      fill="#34A853"
                    />
                    <path
                      d="M5.84 14.09c-.22-.66-.35-1.36-.35-2.09s.13-1.43.35-2.09V7.07H2.18C1.43 8.55 1 10.22 1 12s.43 3.45 1.18 4.93l2.85-2.22.81-.62z"
                      fill="#FBBC05"
                    />
                    <path
                      d="M12 5.38c1.62 0 3.06.56 4.21 1.64l3.15-3.15C17.45 2.09 14.97 1 12 1 7.7 1 3.99 3.47 2.18 7.07l3.66 2.84c.87-2.6 3.3-4.53 6.16-4.53z"
                      fill="#EA4335"
                    />
                  </svg>
                )}
                Continue with Google
              </Button>
              <Button
                variant="outline"
                className="h-12 w-full justify-center gap-3 rounded-xl border-white/70 bg-white/90 text-gray-800 shadow-sm hover:bg-white dark:border-white/15 dark:bg-white/5 dark:text-white"
                onClick={signInWithFacebook}
                disabled={loading}
              >
                {loading ? (
                  <Loader2 className="h-4 w-4 animate-spin" />
                ) : (
                  <svg className="h-4 w-4" viewBox="0 0 24 24" fill="none">
                    <path
                      d="M13.5 8.5h2.5V5.5h-2.5c-2.2 0-4 1.8-4 4v2H7v3h2.5v6h3v-6H15l.5-3h-3V9.5c0-.6.4-1 1-1z"
                      fill="#1877F2"
                    />
                  </svg>
                )}
                Continue with Facebook
              </Button>
            </div>
          ) : (
            <div className="mt-6 rounded-2xl border border-white/70 bg-white/70 px-4 py-3 text-center text-sm text-gray-600 dark:border-white/10 dark:bg-white/5 dark:text-gray-300">
              Registration uses email and password only.
            </div>
          )}

          <div className="relative my-6">
            <div className="absolute inset-0 flex items-center">
              <span className="w-full border-t border-gray-200/80 dark:border-white/10" />
            </div>
            <div className="relative flex justify-center text-xs uppercase">
              <span className="bg-white/80 px-2 text-gray-500 dark:bg-[#0b0c10] dark:text-gray-400">
                {mode === "login" ? "or continue with" : "continue with"}
              </span>
            </div>
          </div>

          {mode === "login" ? (
            <div className="flex items-center gap-2 rounded-full border border-white/70 bg-white/70 p-1 text-sm dark:border-white/10 dark:bg-white/5">
              <button
                type="button"
                onClick={() => setAuthMethod("email")}
                className={`flex-1 rounded-full px-4 py-2 font-medium transition ${
                  authMethod === "email"
                    ? "bg-white text-gray-900 shadow-sm dark:bg-white/10 dark:text-white"
                    : "text-gray-500 dark:text-gray-400"
                }`}
              >
                Email
              </button>
              <button
                type="button"
                onClick={() => setAuthMethod("phone")}
                className={`flex-1 rounded-full px-4 py-2 font-medium transition ${
                  authMethod === "phone"
                    ? "bg-white text-gray-900 shadow-sm dark:bg-white/10 dark:text-white"
                    : "text-gray-500 dark:text-gray-400"
                }`}
              >
                Phone
              </button>
            </div>
          ) : (
            <div className="rounded-2xl border border-white/70 bg-white/70 px-4 py-3 text-center text-sm text-gray-600 dark:border-white/10 dark:bg-white/5 dark:text-gray-300">
              Registration uses email and password only.
            </div>
          )}

          {shouldBlockForVerification ? (
            <div className="mt-6 space-y-4">
              <div className="rounded-2xl border border-white/70 bg-white/70 p-4 text-sm text-gray-600 dark:border-white/10 dark:bg-white/5 dark:text-gray-300">
                We sent a verification email to{" "}
                <span className="font-semibold">{firebaseUser?.email ?? "your email"}</span>.
                Verify your email to continue into the platform.
              </div>
              <Button
                type="button"
                className="h-12 w-full rounded-xl"
                onClick={handleCheckVerification}
                disabled={loading}
              >
                I have verified my email
              </Button>
              <Button
                type="button"
                variant="outline"
                className="h-12 w-full rounded-xl"
                onClick={handleResendVerification}
                disabled={loading}
              >
                Resend verification email
              </Button>
              <Button
                type="button"
                variant="ghost"
                className="h-12 w-full rounded-xl text-gray-600 hover:text-gray-800 dark:text-gray-300"
                onClick={async () => {
                  // Hard sign-out clears partially verified sessions before user
                  // switches accounts.
                  await signOut();
                  setMode("login");
                  setAuthMethod("email");
                }}
                disabled={loading}
              >
                Use a different account
              </Button>
              {verificationMessage && (
                <p className="text-center text-xs text-gray-500 dark:text-gray-400">
                  {verificationMessage}
                </p>
              )}
            </div>
          ) : authMethod === "email" ? (
            <form onSubmit={handleEmailSubmit} className="mt-5 space-y-4">
              {mode === "register" && (
                <Input
                  type="text"
                  placeholder="Full name"
                  value={displayName}
                  onChange={(e) => setDisplayName(e.target.value)}
                  required
                  className="h-12 rounded-xl border-gray-200/80 bg-white/90 focus-visible:ring-primary-300 dark:border-white/10 dark:bg-white/5"
                />
              )}
              <Input
                type="email"
                placeholder="Email address"
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                required
                className="h-12 rounded-xl border-gray-200/80 bg-white/90 focus-visible:ring-primary-300 dark:border-white/10 dark:bg-white/5"
              />
              <Input
                type="password"
                placeholder="Password"
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                required
                minLength={6}
                className="h-12 rounded-xl border-gray-200/80 bg-white/90 focus-visible:ring-primary-300 dark:border-white/10 dark:bg-white/5"
              />
              <Button type="submit" className="h-12 w-full rounded-xl" disabled={loading}>
                {loading && <Loader2 className="h-4 w-4 animate-spin" />}
                {mode === "login" ? "Sign In" : "Create Account"}
              </Button>
              <p className="text-center text-sm text-gray-500 dark:text-gray-400">
                {mode === "login" ? "New here?" : "Already have an account?"} {""}
                <button
                  type="button"
                  onClick={() => setMode(mode === "login" ? "register" : "login")}
                  className="font-semibold text-primary-600 hover:text-primary-700 dark:text-primary-300"
                >
                  {mode === "login" ? "Create one" : "Sign in"}
                </button>
              </p>
            </form>
          ) : (
            <form onSubmit={handlePhoneSubmit} className="mt-5 space-y-4">
              <div className="flex gap-2">
                <select
                  value={countryCode}
                  onChange={(e) => setCountryCode(e.target.value)}
                  className="h-12 w-24 rounded-xl border border-gray-200/80 bg-white/90 px-3 text-sm font-medium text-gray-700 focus:outline-none focus:ring-2 focus:ring-primary-300 dark:border-white/10 dark:bg-white/5 dark:text-gray-200"
                >
                  {COUNTRY_CODES.map((code) => (
                    <option key={code} value={code}>
                      {code}
                    </option>
                  ))}
                </select>
                <Input
                  type="tel"
                  placeholder="Phone number"
                  value={phone}
                  onChange={(e) => setPhone(e.target.value)}
                  required
                  disabled={!!confirmation}
                  className="h-12 flex-1 rounded-xl border-gray-200/80 bg-white/90 focus-visible:ring-primary-300 disabled:opacity-70 dark:border-white/10 dark:bg-white/5"
                />
              </div>

              {confirmation ? (
                <Input
                  type="text"
                  placeholder="Verification code"
                  value={otp}
                  onChange={(e) => setOtp(e.target.value)}
                  required
                  className="h-12 rounded-xl border-gray-200/80 bg-white/90 focus-visible:ring-primary-300 dark:border-white/10 dark:bg-white/5"
                />
              ) : null}

              <Button type="submit" className="h-12 w-full rounded-xl" disabled={loading}>
                {loading && <Loader2 className="h-4 w-4 animate-spin" />}
                {confirmation ? "Verify Code" : "Send Code"}
              </Button>

              {confirmation ? (
                <button
                  type="button"
                  onClick={() => {
                    setConfirmation(null);
                    setOtp("");
                  }}
                  className="w-full text-sm font-medium text-primary-600 hover:text-primary-700 dark:text-primary-300"
                >
                  Edit phone number
                </button>
              ) : (
                <p className="text-center text-xs text-gray-500 dark:text-gray-400">
                  We will text a verification code to confirm your number.
                </p>
              )}
            </form>
          )}

          {error && <p className="mt-4 text-center text-sm text-alert-600">{error}</p>}
          <div ref={recaptchaRef} className="invisible" />
        </div>
      </div>
    </div>
  );
}
