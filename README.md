# YT-Downloader — Setup Guide

A menu-driven PowerShell script that downloads audio and video using
[yt-dlp](https://github.com/yt-dlp/yt-dlp) running inside Docker. No Python,
no ffmpeg, nothing installed on Windows itself — the entire engine lives in a
daily-rebuilt container image, so when a site breaks things, one `docker pull`
fixes it.

**It is not YouTube-only** (any *cough* *cough*). The URL you paste goes straight
to yt-dlp, which ships **1,755 extractors** in the current image — Vimeo,
SoundCloud, Bandcamp, Twitch, archive.org, and most of the rest. Anything
`yt-dlp --list-extractors` names will work:

```powershell
docker run --rm jauderho/yt-dlp:latest --list-extractors
```

YouTube is simply what the *failure diagnosis* is tuned for, since that's where
the interesting failures live (see [403 and 429](#403-and-429-are-opposite-problems)).
Everything else downloads exactly the same way.

```
Windows ── PowerShell script (menu UI)
              └── Docker Desktop (WSL2)
                     └── jauderho/yt-dlp image  ←  yt-dlp + ffmpeg, rebuilt daily
```

---

## Demo

<p align="center">
  <img src="screenshots/demo.gif" alt="Walkthrough: menu, format picker, a real download completing, then a failed download showing the diagnosis and retry prompt" width="732">
</p>

A real session, captured frame by frame from the console — menu, format picker, a
320 kbps download completing, then a deliberate failure so you can see the
diagnosis and the retry prompt it produces.

## Screenshots

| | |
|:--:|:--:|
| <img src="screenshots/01-main-menu.png" alt="Main menu, showing Docker status and how long ago the engine was updated" width="420"> | <img src="screenshots/02-quality-menu.png" alt="Format picker: audio or video, then bitrate" width="420"> |
| **Main menu** — engine freshness is on the banner | **Format picker** — audio/video, then quality |
| <img src="screenshots/03-download.png" alt="A download completing, with transcode, metadata and thumbnail steps" width="420"> | <img src="screenshots/04-failure-retry.png" alt="A failed download: boxed warning naming the cause, then a retry prompt" width="420"> |
| **Downloading** — transcode, metadata, thumbnail | **A failure** — named cause, and only the retries that can actually work |

Note the last one: the video is unavailable, so "Retry now" is not offered at all.
For a stale-image 403 it would be offered *and* preselected. See
[403 and 429 are opposite problems](#403-and-429-are-opposite-problems).

---

## Prerequisites

| Component | What for | Link |
|---|---|---|
| Windows 10/11 with WSL2 | VM backend for Docker | built-in |
| Docker Desktop | runs the yt-dlp container | [docker.com/products/docker-desktop](https://www.docker.com/products/docker-desktop/) |
| PowerShell 5.1+ | ships with Windows | built-in |
| `YT-Downloader.ps1` | the menu script | (this repo / your copy) |

---

## 1. Install Docker Desktop

```powershell
winget install Docker.DockerDesktop
```

Or download from [docker.com/products/docker-desktop](https://www.docker.com/products/docker-desktop/).

- Launch it once and let it finish setup (WSL2 backend is the default — keep it).
- Optional: Settings → General → **"Start Docker Desktop when you sign in"**.
  If you skip this, the script starts Docker for you when needed.

Verify:

```powershell
docker version    # must show BOTH "Client" and "Server" sections
```

## 2. Pull the yt-dlp image

```powershell
docker pull jauderho/yt-dlp:latest
```

- Image: [hub.docker.com/r/jauderho/yt-dlp](https://hub.docker.com/r/jauderho/yt-dlp)
- Dockerfile source: [github.com/jauderho/dockerfiles](https://github.com/jauderho/dockerfiles/tree/main/yt-dlp)
- Contains yt-dlp + ffmpeg on Alpine, rebuilt daily against the latest
  [yt-dlp release](https://github.com/yt-dlp/yt-dlp/releases).

(The script's menu option 3 does this same pull — this is your "fix it" button
whenever downloads start failing.)

## 3. Install the script

1. Save `YT-Downloader.ps1` somewhere permanent, e.g. `C:\Users\<you>\Desktop\Scripts\`.
2. Allow local scripts (one-time):

```powershell
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
```

3. Test it:

```powershell
& "C:\Users\<you>\Desktop\Scripts\YT-Downloader.ps1"
```

You should get the boxed menu. If Docker is stopped, the script starts it and
waits — first boot takes ~30 s.

## 4. Add the `yt` command (optional but recommended)

Make the script callable from any terminal:

```powershell
if (-not (Test-Path $PROFILE)) { New-Item -Path $PROFILE -Type File -Force | Out-Null }
notepad $PROFILE
```

Add this line (fix the path), save:

```powershell
function yt { & "C:\Users\<you>\Desktop\Scripts\YT-Downloader.ps1" }
```

Reload and run:

```powershell
. $PROFILE
yt
```

> Profiles are per-host: the PS 5.1 console, PowerShell 7, and VS Code's
> terminal each read a different `$PROFILE`. Add the function to each you use,
> or put it in `$PROFILE.CurrentUserAllHosts`.

## 5. Optional: cookies (age-gated / members-only / stubborn bot walls)

Not needed for normal public videos. When required:

1. Install a cookie exporter, e.g.
   [Get cookies.txt LOCALLY](https://chromewebstore.google.com/detail/get-cookiestxt-locally/cclelndahbckbenkjhflpdbgdldlbecc)
   (Chrome).
2. Log into YouTube — **use a throwaway Google account**, not your main one.
3. Export and save as `C:\Users\<you>\cookies.txt`.

The script auto-detects the file and switches to authenticated mode (shown in
the banner). Delete the file to go back to anonymous.

---

## Usage

```powershell
yt
```

Menu options: download a URL (audio 320/256/192 kbps MP3, best-native audio, or
video best/1080p/720p/480p), change save folder (Explorer picker), update the
yt-dlp image, engine info, **retry last URL**, **temporary cookies**, quit.
Downloads land in `~\downloads` by default. Config lives at the top of the
script (`$Image`, `$SaveDir`, `$CookiesFile`).

**Retry last URL** re-runs the previous link at the previous quality without
re-pasting either — for when the fix was somewhere else (adding cookies, turning
the VPN off, waiting out a rate limit) and you just want the same download again.

**Sign in / cookies** gives you two ways to authenticate, neither of which
persists past the session:

**1. Sign in with Firefox.** Opens a blank, throwaway Firefox profile at YouTube.
You sign in with a burner account and close the window; the script reads the
session straight from that profile and deletes the whole profile on quit. Your
password goes into Firefox, never into this script.

Firefox specifically, because its `cookies.sqlite` isn't OS-encrypted — see the
note below on why Chromium browsers can't be used this way. Install it with
`winget install Mozilla.Firefox` if you haven't got it; the option tells you so
if it's missing.

> **Close the Firefox window, don't kill it.** Firefox buffers cookies in a
> write-ahead log and flushes them to the database on a clean exit. Force-killing
> it leaves your login in the log where yt-dlp can't read it. The script detects
> this case and tells you rather than failing silently.

**2. Load a cookies.txt** you exported with a browser extension. It's copied to a
file under `%TEMP%`, used for every download while the script is open, then
overwritten with random bytes and deleted when you quit. Your `~\cookies.txt` is
never written, so no session token is left in a predictable path.

Either way the banner shows which mode is active, and a bot wall offers this
directly from the retry prompt.

> Cookies cannot be *generated* — they are a real signed-in Google session, so
> they have to come from a browser you are logged into. The temporary option just
> means they don't outlive the session.

<details>
<summary>Why there's no <code>--cookies-from-browser</code> option</summary>

yt-dlp can read cookies straight out of a browser profile, which would skip the
manual export. It isn't offered here because it doesn't work from a container on
Windows. Mounting a Chrome profile read-only and asking for it gives:

```
Extracting cookies from chrome
Extracted 0 cookies from chrome (85 could not be decrypted)
WARNING: unknown cookie version: "b'v20'"
```

Two things are in the way. Chromium on Windows encrypts its cookie store with
**DPAPI**, bound to your Windows account, which a Linux container cannot unwrap.
And since Chrome 127 the store uses **app-bound encryption** (`v20`), where the
key is tied to the Chrome binary itself — that one defeats `--cookies-from-browser`
even running natively on Windows, not just from a container.

A cookies.txt browser extension sidesteps both, because it runs *inside* Chrome
and reads cookies through the extension API, with no decryption involved. Hence
the manual export.

Firefox is the exception — its `cookies.sqlite` isn't OS-encrypted. The same test
against a Firefox profile returns:

```
Extracting cookies from firefox
Extracted 0 cookies from firefox
```

No decryption error: the store was read, it was simply empty (that profile had
never signed in). That is why **Sign in with Firefox** is the option that exists,
and the Chromium ones aren't.

</details>

The banner shows an `Engine` line with how long ago you last pulled the image —
green up to a week, amber past that, red past two weeks.

### When a download fails

You get a boxed warning naming the actual cause, yt-dlp's own error text, and a
prompt whose options follow the diagnosis rather than offering a blind "try
again":

```
  ╔════════════════════════════════════════════════════════╗
  ║  ✗  FAILED - 403 Forbidden (stale image)               ║
  ╚════════════════════════════════════════════════════════╝
   ERROR: unable to download video data: HTTP Error 403: Forbidden

   ✗ yt-dlp exited 1
     403 Forbidden - this is NOT your IP. Do not switch VPN.
     ...

   What now?
    [1] Update image, then retry  recommended · fixes most 403s
    [2] Retry now  same image, will likely fail again
    [3] Back to menu
```

What's offered changes with the failure:

| Failure | Default action | Retry offered? |
|---|---|---|
| 403 / extractor / unrecognized | **Update image, then retry** | yes, but flagged as likely to fail |
| 429 / bot wall | **Back to menu** | yes, flagged **NOT recommended** — retrying makes a 429 worse |
| Disk or Docker problem | Back to menu | yes, neutral — fix the problem, then retry |
| Age-gated / private / region-locked | Back to menu | **no** — no number of retries can succeed |

---

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `error during connect: ... dockerDesktopLinuxEngine` | Docker engine not running | run `yt` (auto-starts it) or launch Docker Desktop |
| `400 Bad Request` / downloads suddenly fail everywhere | YouTube changed their API | menu option 3 (`docker pull`) |
| **`HTTP Error 403: Forbidden`** *(YouTube)* | **your local image is stale** — YouTube rotated its player JS and this yt-dlp can no longer sign media URLs | **menu option 3 (`docker pull`).** *Not* an IP problem — see below |
| `HTTP Error 403: Forbidden` *(any other site)* | either a stale image **or** a genuine IP block — many sites refuse datacenter ranges | update the image first; if that fails, retry **without** the VPN |
| `HTTP Error 429: Too Many Requests` | your IP *is* rate-limited | wait 30–60 min **without retrying**, or change exit node / use a hotspot |
| **`Sign in to confirm you're not a bot`** | **a bot wall, not a rate limit** — YouTube wants a signed-in session | **`cookies.txt` from a throwaway account.** Changing country does *not* fix this — see below |
| `Sign in to confirm your age` | age-gated video | needs `cookies.txt` from a logged-in throwaway account; IP changes don't help |
| `yt` not recognized | function not in `$PROFILE`, or profile blocked | step 4; check `Get-ExecutionPolicy` isn't `Restricted` |
| Parse errors with `â` garbage in them | script file got re-encoded | current script is pure ASCII and immune; re-download it |
| `Is a directory: '/cookies.txt'` | mounting a cookies file that doesn't exist | the current script guards against this; delete any bogus `cookies.txt` *folder* in `%USERPROFILE%` |
| `vmmemWSL` eating RAM in Task Manager | that *is* Docker's WSL2 VM | normal; quit Docker Desktop + `wsl --shutdown` to reclaim, or cap it in `~\.wslconfig` |

**Rate-limit etiquette:** the script bakes in `--sleep-requests`/`--sleep-interval`
throttling. Don't remove it, and don't retry failures in a tight loop — that's
how an IP gets flagged in the first place.

### 403 and 429 are opposite problems

They look alike (both stop the download) and have contradictory fixes, so it's
worth keeping them straight:

| | `403 Forbidden` | `429` / bot wall |
|---|---|---|
| What it means | the media URL's signature is wrong | YouTube is throttling *you* |
| Cause | stale yt-dlp — YouTube rotated its player JS | IP reputation |
| Fix | `docker pull` (menu option 3) | wait, or change exit node |
| Does changing IP help? | **No** | Yes |

A 403 is a **signing** failure, not an access one: yt-dlp must run YouTube's
obfuscated JS to solve the `n` challenge and sign the `googlevideo.com` URL.
When your build can't solve the current challenge it produces a badly signed
URL, and googlevideo rejects it no matter who asks. Rotating VPN exit nodes
cannot fix this, and switching *mid-download* makes it worse — signed URLs are
bound to session context, so changing IP in flight invalidates the URL and
produces fresh 403s.

One detail that hides this: **small range requests still succeed on a bad
signature.** A short probe can return `200` while the full file returns `403`,
so a broken build can look like throttling or a bot wall when it has actually
been failing from byte one.

**Watch the `Engine` line in the banner.** It shows how long ago you pulled.
"Rebuilt daily" is the upstream *intent* — in practice the `latest` tag can
itself lag by a week, and `docker run` always serves your **local** cache, so
an image you pulled two months ago stays two months old until you pull again.

### Why country-hopping doesn't beat a bot wall

A 429 and a bot wall look similar and get conflated constantly, but only one of
them is about your address:

| | `429 Too Many Requests` | `Sign in to confirm you're not a bot` |
|---|---|---|
| What it means | too many requests from this IP | YouTube wants a signed-in session |
| Does a different IP help? | yes | **usually not** |
| Fix | wait, or change exit node | `cookies.txt` |

The reason switching countries fails is that **every commercial VPN exit is a
datacenter range**, and YouTube scores those alike wherever they terminate.
Moving from a flagged datacenter IP in one country to a flagged datacenter IP in
another is not a meaningfully different address to it — what it is checking is
residential versus datacenter, not geography. The script now separates the two
failures and leads with cookies for the bot wall.

When a bot wall is detected, the retry prompt now leads with **"Load temporary
cookies, then retry"** and preselects it, because that is the fix. You get a file
picker, the cookies are used for that session only, and they are shredded on quit.

In order of what actually works:

1. **`cookies.txt` from a logged-in throwaway account** (setup section above).
   This is the real fix, not the last resort.
2. **VPN off entirely, or tether to your phone.** A genuine residential IP beats
   any exit node you can rent.
3. **Wait 30–60 minutes without retrying.** Retrying into a wall reinforces it.

### …but only on YouTube

Everything above is about YouTube, where a 403 means a bad signature and your IP
is irrelevant. **Most other sites are the opposite.** Vimeo, for instance,
refuses datacenter ranges outright:

```
ERROR: [vimeo] ...: Got HTTP Error 403 ... If you are using a data center IP
or VPN/proxy, your IP may be blocked
```

That is a real IP block, and "don't switch your VPN" would be exactly the wrong
advice. The script checks the URL and the extractor name, so a non-YouTube 403
gets told that a VPN exit may genuinely be the cause and is worth dropping —
while a YouTube 403 still gets told the opposite.

---

## Notes

- **320 kbps reality check:** YouTube's source audio is ~128–160 kbps Opus.
  A 320 kbps MP3 is transcoded *up* from that — it can't sound better than the
  source. The "Best native" menu option keeps the original stream untouched
  and is the best quality-per-byte choice if you don't specifically need MP3.
- **Where things live:** yt-dlp is never installed on Windows. It exists only
  inside the Docker image, stored in Docker Desktop's WSL2 VM. The only thing
  touching your filesystem is the downloads folder (bind mount).
- **Security:** the container is `--rm` (destroyed after each run), the cookies
  file is mounted read-only, and URLs are passed as single argv entries (no
  shell injection surface). Cookies grant your full YouTube session to the
  tool — hence the throwaway-account advice.

## Links

- yt-dlp: <https://github.com/yt-dlp/yt-dlp>
- yt-dlp releases: <https://github.com/yt-dlp/yt-dlp/releases>
- yt-dlp FAQ (cookies): <https://github.com/yt-dlp/yt-dlp/wiki/FAQ>
- Docker image: <https://hub.docker.com/r/jauderho/yt-dlp>
- Image Dockerfiles: <https://github.com/jauderho/dockerfiles/tree/main/yt-dlp>
- Docker Desktop: <https://www.docker.com/products/docker-desktop/>
- GUI alternative (Parabolic): <https://github.com/NickvisionApps/Parabolic>

---

## Development

`Install-YTDownloader.ps1` is the source of truth — it carries `YT-Downloader.ps1`
inside a single-quoted here-string. Edit the installer, then regenerate:

```powershell
powershell -ExecutionPolicy Bypass -File tools\Build-Downloader.ps1
```

Then run the tests:

```powershell
powershell -ExecutionPolicy Bypass -File tests\Test-NoDrift.ps1
powershell -ExecutionPolicy Bypass -File tests\Test-Classification.ps1
powershell -ExecutionPolicy Bypass -File tests\Test-RetryPrompt.ps1
```

| Test | Asserts |
|---|---|
| `Test-NoDrift` | the committed script matches the installer's here-string, both are pure ASCII, both parse |
| `Test-Classification` | the shipped regex chain sorts 18 real yt-dlp errors into the right failure kind, including regressions where a recovered `WARNING` must not outrank the fatal `ERROR` |
| `Test-RetryPrompt` | the retry prompt offers no retry where one cannot work, preselects the pull for a stale image, and flags retry as not recommended for a 429 or bot wall |

`Test-Classification` scrapes the regexes out of the installer rather than
copying them, so the cases always run against what actually ships.

## Credits

This is a thin wrapper. The actual work belongs to:

- **[yt-dlp](https://github.com/yt-dlp/yt-dlp)** — the downloader and extractor
  doing all of the heavy lifting, including the JS challenge solving that this
  README's 403 section is entirely about. (Unlicense)
- **[jauderho/yt-dlp](https://github.com/jauderho/dockerfiles/tree/main/yt-dlp)**
  — the Alpine image that bundles yt-dlp + ffmpeg and rebuilds against upstream
  releases, which is what makes "just `docker pull`" a working fix.
- **[ffmpeg](https://ffmpeg.org/)** — audio extraction, transcoding, remuxing.

No code from any of those projects is vendored or modified here. This repo only
orchestrates the published container image from PowerShell.

## License

[MIT](LICENSE) — use it however you like, no warranty.

The license covers **this wrapper only**. yt-dlp, ffmpeg and the container image
carry their own licenses. What you download with it is your responsibility and is
subject to YouTube's Terms of Service and to your local law.
