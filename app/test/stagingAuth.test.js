import assert from "node:assert/strict";
import test from "node:test";
import { requestStagingEmailAuth, requestStagingGoogleAuth } from "../src/auth/stagingAuth.js";

const stagingUrl = "https://yosubi-inc.github.io/The-Guild-Masters/";

test("staging email signup sends the confirmation link back to the app", async () => {
  const auth = {
    signUp: async (options) => {
      assert.deepEqual(options, {
        email: "member@example.com",
        password: "test-password",
        options: { emailRedirectTo: stagingUrl },
      });
      return { data: { session: null }, error: null };
    },
  };
  assert.deepEqual(
    await requestStagingEmailAuth(auth, true, {
      email: " member@example.com ", password: "test-password",
    }, stagingUrl),
    { data: { session: null }, error: null },
  );
});

test("existing staging members still sign in with their password", async () => {
  const auth = {
    signInWithPassword: async (credentials) => {
      assert.deepEqual(credentials, { email: "member@example.com", password: "test-password" });
      return { data: { session: { user: { id: "staging-member" } } }, error: null };
    },
  };
  const { data } = await requestStagingEmailAuth(auth, false, {
    email: "member@example.com", password: "test-password",
  }, stagingUrl);
  assert.equal(data.session.user.id, "staging-member");
});

test("Google sign-in requests only the standard Supabase OAuth flow", async () => {
  const auth = {
    signInWithOAuth: async (options) => {
      assert.deepEqual(options, { provider: "google", options: { redirectTo: stagingUrl } });
      return { data: { provider: "google" }, error: null };
    },
  };
  const { data } = await requestStagingGoogleAuth(auth, stagingUrl);
  assert.equal(data.provider, "google");
});
