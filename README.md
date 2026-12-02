# YouTube Transcript Summarizer

Summarize the recent videos of your favorite YouTube channels with Claude, from
a local web app.

- **React + shadcn/ui frontend** (Vite) talking to a **FastAPI backend**
- Manage multiple channels in the UI — added channels are verified on YouTube
- Lists a channel's recent **uploads and live VODs** (Shorts are excluded) via
  [yt-dlp](https://github.com/yt-dlp/yt-dlp) — **no YouTube API key needed**
- Fetches transcripts through yt-dlp's caption download (the channel's uploaded captions preferred, YouTube's auto-generated ones as fallback) and shows which of the two each video used
- Select videos → see an **exact input token count** (Anthropic's free
  `count_tokens` endpoint) and a **cost estimate** → nothing is billed until
  you explicitly approve
- Watch per-video progress while summaries are generated, then browse them
  with rendered Markdown and stored transcripts
- Choose the **model family (Fable, Opus, Sonnet or Haiku), effort and output cap per prompt**, and per question in the Ask tab — a family always runs on its newest model, so a new Claude model needs no configuration
- **Settings in the UI**, stored in the database and applied without a restart — no config file to maintain
- Give a prompt an **entity kind and stance labels** (coin + bullish/bearish,
  product + recommend/avoid, …) and every video also yields **structured
  mentions**: entity, stance, confidence, quote and timestamp. The Mentions tab
  shows the current stance per entity, flags changes, and links each quote to
  the exact second in the video
- **Search** transcripts and summaries (SQLite FTS5) with highlighted snippets
  that link into the video where the words were spoken
- **Ask** a question across many videos: the mentions, summaries and matching
  transcript excerpts in the chosen period are sent to Claude, and the answer
  cites the videos it used — with the same estimate-then-approve flow
- Everything is stored in **SQLite** — videos are never processed twice

## Architecture

```
frontend/  Vite + React + TypeScript + Tailwind + shadcn/ui   (dev server :5173)
backend/   FastAPI + uvicorn                                  (API server :8642)
           ├── app/            REST API, estimate store, job worker
           └── yt_summarizer/  domain modules (yt-dlp, transcripts, Claude, SQLite)
```

In development the Vite dev server proxies `/api/*` to the backend, so the browser only talks to `localhost:5173`. Always-on, the backend also serves the built frontend, so a single process on `:8642` does both.

## Requirements

- Python 3.11+ (3.15 tested), from [pyenv](https://github.com/pyenv/pyenv) unless you pass `PYTHON=/path/to/python3` to `make`
- Node.js 20+ and [pnpm](https://pnpm.io/installation) 10+ (the frontend's
  package manager; `corepack enable pnpm` works too)
- An Anthropic API key ([platform.claude.com](https://platform.claude.com/))

## Setup

```bash
git clone <this repo> && cd yt-summarizer

make install              # creates .venv, installs backend + frontend deps

mkdir -p "${XDG_CONFIG_HOME:-$HOME/.config}/yt-summarizer"
cp backend/.env.example "${XDG_CONFIG_HOME:-$HOME/.config}/yt-summarizer/.env"    # then put your ANTHROPIC_API_KEY in it
chmod 600 "${XDG_CONFIG_HOME:-$HOME/.config}/yt-summarizer/.env"
```

There is no config file. Settings, channels and prompts are managed in the UI
and stored in the database, which the backend creates on its first start at
`~/.local/share/yt-summarizer/videos.db` (honouring `$XDG_DATA_HOME`); the
checkout is never written to.

Secrets go in `~/.config/yt-summarizer/.env` (honouring `$XDG_CONFIG_HOME`); a
`backend/.env` is still picked up as a fallback.

## Running

For development, two processes, one terminal each:

```bash
make backend    # uvicorn on http://localhost:8642 (API docs at /docs)
make frontend   # Vite on http://localhost:5173 — open this in your browser
```

To run the backend on another port, pass the same `PORT=…` to both, so the frontend forwards `/api` to it.

### Always-on (Linux, e.g. a Raspberry Pi)

```bash
make install-service    # creates .venv, builds the frontend, installs and starts a systemd user service
```

The app is then at `http://<this-machine-ip>:8642`. It starts at boot, without a login (the target enables lingering for your user), and restarts if it crashes. It uses the XDG directories of the shell that ran `make install-service`, since the systemd user manager sets none. It listens on all interfaces; use `make install-service HOST=127.0.0.1` to keep it on this machine, or `PORT=…` for another port.

`make status`, `make logs`, `make restart` and `make stop` manage it, and `make uninstall-service` removes it. To update, `git pull`, then `make install-service` again, with the same `HOST` and `PORT`: it rebuilds the `.venv` with pyenv's current `python3`, rebuilds the frontend and restarts the service. Do the same after changing pyenv's Python version, before removing the old one, since the `.venv` links to the exact version it was built with.

## Usage

1. **Add channels** — "Channels", enter an `@handle`, `UC…` channel ID, or channel URL. Switch channels with the dropdown.
2. **Select videos** — the *Videos* tab lists recent videos with their real publish dates (shown in your local time), already-summarized ones marked. Tick the ones you want (the header checkbox selects all new); ticking an already-summarized video redoes it.
3. **Estimate (free)** — "Estimate cost" fetches transcripts and counts input tokens server-side with Anthropic's free endpoint. Each video shows whether its transcript was uploaded by the channel or auto-generated by YouTube. Videos without transcripts are skipped and shown as such.
4. **Summarize (billed)** — the "Summarize" button shows the estimated total. Only after clicking it are transcripts sent to Claude — exactly the ones you saw in the estimate.
5. **Watch progress** — each video goes queued → summarizing → done/failed; actual cost per video is shown when finished.
6. **Browse summaries** — the *Summaries* tab renders each summary's Markdown, with model/prompt/cost/token badges, a badge for the transcript's source (uploaded or auto-generated) and the stored transcript on demand. "Show stats" splits the output into thinking and response tokens and shows how much of the output cap was used, the assumed output against the actual, and the duration — use it to tune the prompt's effort, max output and est. output.

## Settings

Everything is edited in the UI and stored in the database: channels, prompts and email recipients in their own dialogs, the global settings in "Settings". A save applies at once, without a restart.

| Setting | Purpose |
| --- | --- |
| Models and prices | $/1M input and output tokens for each model family — used for every cost estimate and for the daily budget |
| Videos listed per channel | How many recent videos/lives to list |
| Seconds between YouTube requests | Minimum pause between YouTube requests |
| Transcript languages | Preferred transcript languages, in order; falls back to the original-language auto captions |
| Cookies file | Optional Netscape-format cookies file for higher rate limits |
| Ask: max context / est. output / max output | Context sent with a question, assumed answer length for the estimate, and hard cap on thinking plus answer |
| Summarize new videos automatically | Turn the background monitor on |
| Schedule | 5-field cron expression for when to check, in the **server's local time** (default `0 * * * *` — every hour on the hour) |
| Also check when the server starts | Run one catch-up cycle at startup (on by default) |
| Videos checked per channel / ignore videos older than | How far back each cycle looks |
| Daily budget | Hard spend cap per UTC day across all channels |
| Email sender / subject prefix | Sender address (on a domain verified at Resend) and subject prefix of the digest email |

**Models.** A prompt or a question chooses a family — Fable, Opus, Sonnet or Haiku — and always runs on the newest model of that family. The list comes from Anthropic's Models API (it needs your API key; without it the models known to this version are offered), is refreshed every few hours, and "Check for new models" in Settings refreshes it on demand. Anthropic's API does not report prices, so they are a setting: when a family moves to a new model the app asks you to check its price, and keeps using the old one until you save.

Each prompt carries its own model family, effort and output cap, set in "Prompts". A prompt without a model cannot run, nor one without an effort when its model takes one (Haiku takes none). The output cap covers thinking plus response; raise it when you raise the effort.

Secrets live in `~/.config/yt-summarizer/.env` (or `backend/.env` as a
fallback) — `ANTHROPIC_API_KEY` and, for digests, `RESEND_API_KEY` — never in
the database.

## Data & migrating

The database lives at `~/.local/share/yt-summarizer/videos.db` (following the
XDG Base Directory spec; relocate it with `$XDG_DATA_HOME`).

**Upgrading from a version with a `config.yaml`.** The file in `~/.config/yt-summarizer/` (or where `$YT_SUMMARIZER_CONFIG` points) is read on the first start: its settings and prompts are imported into the database, and prompts that named a model id move to its family. After that it is no longer needed and can be deleted. If it set `database:` to another location, the backend refuses to start until the database is moved to the XDG location (or `$XDG_DATA_HOME` points at it) and that line is removed.

The schema is upgraded automatically on the next backend start (a `channels`
table and a `channel_id` column are added).

## How it works

1. yt-dlp lists the channel's `/videos` and `/streams` tabs (flat extraction —
   two cheap requests, no API key). Shorts live in a separate tab and are never
   fetched. The flat listing only carries approximate dates, so they are
   upgraded to exact publish times from the channel's RSS feed (one more cheap
   request covering the ~15 newest videos); already-processed videos reuse the
   exact date stored in the database. Anything still approximate is marked with
   a "~". All times are sent as UTC and rendered in the viewer's local time.
2. The list is diffed against the SQLite database so already-summarized videos are marked; they can still be ticked to redo them (reusing the stored transcript).
3. The estimate endpoint fetches each video's exact metadata and transcript,
   and computes the *exact* input token count with Anthropic's free
   `count_tokens` endpoint. The fetched transcripts are kept server-side,
   keyed by the estimate.
4. Approving creates a job from that stored estimate — what you approved is
   exactly what is billed. Each transcript is sent to Claude (streaming, so
   long transcripts don't hit HTTP timeouts); actual token usage and cost are
   stored with the result. The frontend polls the job status once per second.
5. `video_summaries` table: `video_id` (unique), `title`, `url`,
   `published_at`, `transcript`, `transcript_source`, `prompt_name`, `model`, `ai_response`,
   `tokens_input`, `tokens_output`, `cost_usd`, `processed_at`, `channel_id`.

## Troubleshooting

- **"Skipped. This video has no transcript."** — the video has no captions (disabled by the uploader, or not yet generated for a very recent upload/live). Skipped videos stay new and can be retried later.
- **"YouTube is rate limiting requests (HTTP 429)"** — YouTube is throttling requests from your IP. Requests are already paced ("Seconds between YouTube requests" in Settings, default 2 s) and retried once after a 20 s backoff; when the 429 persists, the remaining videos in the batch are skipped so the throttling isn't made worse. Wait a few minutes and rerun the estimate — already-summarized videos reuse their stored transcript and cost no YouTube requests. If it keeps happening, raise that pause or set a cookies file in Settings (logged-in requests get higher limits).
- **No videos found / yt-dlp errors** — YouTube changes its site regularly;
  update with `.venv/bin/pip install -U yt-dlp`.
- **"Anthropic rejected the API key" (HTTP 502)** — check that `~/.config/yt-summarizer/.env` exists and contains a valid `ANTHROPIC_API_KEY`.
- **"Another job is running" (HTTP 409)** — only one job runs at a time; wait for it to finish.
- **"This estimate expired" (HTTP 410)** — estimates are kept in memory and consumed on approval; after a backend restart just run the estimate again.
- **Costs look wrong** — the prices in Settings drive the cost math; keep them
  in sync with the official pricing page.
- **Redo a video** — in the *Videos* tab, tick an already-summarized video (its status flips to "Redo") and run the estimate as usual. The stored transcript is reused, and the new summary overwrites the old one.
