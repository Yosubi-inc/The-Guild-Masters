import React, { useState } from "react";
import { stagingGoogleAvailable } from "../supabaseClient.js";
import { requestStagingEmailAuth, requestStagingGoogleAuth } from "./stagingAuth.js";

export function StagingSignIn({ auth }) {
  const [createAccount, setCreateAccount] = useState(false);
  const [pending, setPending] = useState(false);
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");
  const redirectTo = window.location.origin + window.location.pathname;

  async function submitEmail(event) {
    event.preventDefault();
    const fields = new FormData(event.currentTarget);
    setPending(true);
    setError("");
    setNotice("");
    try {
      const { data, error } = await requestStagingEmailAuth(auth, createAccount, {
        email: fields.get("email"),
        password: fields.get("password"),
      }, redirectTo);
      if (error) {
        setError(error.code === "email_address_not_authorized"
          ? "Staging can only send confirmation email to approved addresses."
          : error.message);
      } else if (createAccount && !data.session) {
        setNotice("Check your email for a confirmation link.");
      }
    } catch {
      setError("Could not reach staging. Please try again.");
    } finally {
      setPending(false);
    }
  }

  async function submitGoogle() {
    setPending(true);
    setError("");
    setNotice("");
    try {
      if (!(await stagingGoogleAvailable())) {
        setError("Google sign-up is awaiting setup on staging.");
        setPending(false);
        return;
      }
      const { error } = await requestStagingGoogleAuth(auth, redirectTo);
      if (!error) return;
      setError(error.message);
    } catch {
      setError("Could not connect to Google. Please try again.");
    }
    setPending(false);
  }

  return (
    <>
      <form className="set-grid" onSubmit={submitEmail}>
        <label>
          Email
          <input className="field" name="email" type="email" autoComplete="username" required />
        </label>
        <label>
          Password
          <input
            key={createAccount ? "new-password" : "current-password"}
            className="field"
            name="password"
            type="password"
            autoComplete={createAccount ? "new-password" : "current-password"}
            minLength={createAccount ? 8 : undefined}
            required
          />
        </label>
        <button className="btn gold" type="submit" disabled={pending}>
          {createAccount ? "Create staging account" : "Sign in to staging"}
        </button>
        <button
          className="btn ghost"
          type="button"
          disabled={pending}
          onClick={() => {
            setCreateAccount(!createAccount);
            setError("");
            setNotice("");
          }}
        >
          {createAccount ? "Back to sign in" : "Create an account"}
        </button>
        <button className="btn ghost" type="button" disabled={pending} onClick={submitGoogle}>
          {createAccount ? "Sign up with Google" : "Continue with Google"}
        </button>
      </form>
      {error && <p role="alert" className="fine">{error}</p>}
      {notice && <p role="status" className="fine">{notice}</p>}
    </>
  );
}
