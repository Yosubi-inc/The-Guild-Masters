# The Guild Masters

The Guild Masters is a quest-themed marketplace and companion app to The Tavern. This repository is the Yosubi-owned fork of [`madcowg/The-Guild-Masters`](https://github.com/madcowg/The-Guild-Masters). Its current code supports a local-only demo and optional Supabase-backed flows; neither the presence of backend source nor historical live-test notes prove the fork's current deployment state.

## Local development

From `app/`, run `npm ci`, then `npm run dev`. For checks, run `npm test` and `npm run build`. CI runs those checks without Supabase or Stripe credentials. The generated `app/dist/` output is ignored. The committed root `index.html` is a separate release artifact; do not overwrite it as part of an ordinary build or review.

Without `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`, the frontend uses its local prototype path. Backend source and manual setup instructions are in `server/README.md`; applying migrations, configuring providers, deploying functions, and enabling payments are separate human-controlled operations. Never put Supabase secret/service-role or Stripe secret keys in frontend environment files.

## Source of truth

- `CONTEXT.md`: repository identity, checks, and execution boundaries.
- Session and plan state: the `yosubi-agent-platform` agentctl database (`agentctl plan resume-context <planId>`); the former status file is archived at `docs/archive/STATUS-archive.md`.
- `CLAUDE.md`: established Guild game rules and visual language. `docs/HANDOFF_HISTORY.md`: dated development history. Read the current-state note in `CLAUDE.md` before relying on old deployment claims.
- `docs/MODULAR_MARKETPLACE_BOUNDARIES.md`: this product's current-to-target modular boundaries.
- the Yosubi Master (repository copy `docs/product-platform/YOSUBI_MASTER.md` in `yosubi-agent-platform`; the Notion page is only an index): cross-product direction. This repo remains authoritative for its own existing behavior.

The target is a tenant-isolated, white-label marketplace composition, not a customer-specific fork. Guild-specific quests, progression, Tavern, and flavor capabilities should become optional modules over a neutral marketplace core. This is a target architecture, not a claim that tenant isolation or module installation is implemented here today.

## Staging

The [staging site](https://yosubi-inc.github.io/The-Guild-Masters/) builds from `dev` using GitHub Pages and a dedicated Supabase project. It supports email and password accounts with email confirmation, plus Google OAuth when the staging provider is configured. The board accepts F/E barter quests.

Supabase’s built-in staging mailer confirms email signups for Supabase organization team addresses. Confirming other addresses requires a custom SMTP provider.

The Pages workflow reads the staging URL and publishable key from GitHub Actions variables. Database migrations and staging policy are applied separately. `server/staging/barter_only.sql` is specific to the dedicated staging database and blocks paid postings and ID uploads there. The SQL regression test at `server/supabase/tests/barter_quest.sql` uses temporary fixtures in a transaction and rolls them back.
