export function requestStagingEmailAuth(auth, createAccount, { email, password }, redirectTo) {
  const credentials = { email: email.trim(), password };
  return createAccount
    ? auth.signUp({ ...credentials, options: { emailRedirectTo: redirectTo } })
    : auth.signInWithPassword(credentials);
}

export function requestStagingGoogleAuth(auth, redirectTo) {
  return auth.signInWithOAuth({ provider: "google", options: { redirectTo } });
}
