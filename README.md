# SkillSwap — Zero-Money Skill-Swap Board

A lightweight community board where people trade 30-minute micro-skills (e.g. basic video editing help for guitar chord lessons or language practice) with **no payments involved**.

## What's included

- `index.html` — the full front-end (vanilla HTML/CSS/JS + Supabase JS CDN). Works as a local demo out of the box; connect Supabase to go live.
- `supabase-schema.sql` — Postgres schema, RLS policies, trigger, and realtime setup for Supabase.

## Features

- Browse/search/filter skill-swap listings (category + format)
- Post a swap (what you offer / what you want, 30-minute micro-skill)
- Sign in with email magic link (Supabase Auth; Google OAuth can be enabled in Supabase)
- Send a swap request with your offer, proposed time, and a note
- Inbox for incoming/outgoing requests with accept/decline/complete actions
- Per-request messaging to coordinate details (Supabase Realtime)
- Paste a Google Meet / Zoom / Jitsi link once a swap is accepted
- Demo mode: when Supabase isn't configured, the board shows sample listings and stores actions in localStorage so you can try the UI

## 1) Database Schema (Supabase)

Run `supabase-schema.sql` in the Supabase SQL Editor. It creates:

- `profiles` — `id` (matches auth user), `display_name`, `location`, `timezone`, `swaps_completed`, `created_at` (auto-created on signup via trigger)
- `swaps` — listing fields (`category`, `format`, `offering`, `offering_details`, `seeking`, `seeking_details`, `availability`, `is_active`, `created_at`) + `user_id`
- `swap_requests` — `swap_id`, `requester_id`, `your_offer`, `proposed_slot`, `note`, `status` (`pending|accepted|declined|completed`), `meeting_link`, `created_at`
- `messages` — `request_id`, `sender_id`, `body`, `created_at`

It also creates a `swaps_with_profile` view used by the front end.

## 2) Auth & Row-Level Security (RLS)

- **Auth:** enable Email (magic link) in Supabase Dashboard > Authentication > Providers. (Optional) enable Google OAuth.
- **RLS:** enabled on all tables. Policies:
  - `profiles`: readable by everyone; users can insert/update their own row
  - `swaps`: anyone can read active swaps; owners can insert/update/delete their own
  - `swap_requests`: only the listing owner and requester can view/update; authenticated users can create requests for themselves
  - `messages`: only the two participants of the request can read/send

## 3) Wire up the front end

In `index.html`, set the `CONFIG` values near the bottom:

```js
const CONFIG = {
  SUPABASE_URL: "https://YOUR_PROJECT_ID.supabase.co",
  SUPABASE_ANON_KEY: "YOUR_SUPABASE_ANON_KEY",
  REDIRECT_TO: window.location.origin + window.location.pathname
};
```

Find these in Supabase Dashboard > Project Settings > API.

Notes:
- The front end uses `@supabase/supabase-js@2` from the CDN.
- Realtime is subscribed on `swap_requests` and `messages` so proposals and replies appear without refreshing. Make sure the tables are added to the `supabase_realtime` publication (the SQL does this) and that Realtime is enabled in your Supabase project.
- For 30-minute sessions, once a request is **accepted** the participants can paste a Google Meet, Zoom, or free Jitsi Meet link into the request thread.

## 4) Hosting

This is a static site (one HTML file). Deploy anywhere:

- **Vercel:** import the repo/folder, framework "Other", output is the folder containing `index.html`.
- **Netlify:** drag-and-drop the folder or connect the repo (publish directory = the folder).
- **Cloudflare Pages:** connect the repo, no build command, output directory = the folder.
- **GitHub Pages:** push and enable Pages.

For magic-link auth to work, add your deployed URL to Supabase Dashboard > Authentication > URL Configuration (Site URL / Redirect URLs).

## Local demo

Open `index.html` in a browser (or serve it locally). Without Supabase configured it runs in demo mode with sample listings and localStorage-backed actions.
