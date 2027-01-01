# Beginner's Guide — Netlify One-Click Kit

Written so that even a first-time computer user can follow it **exactly as shown on screen**. Hard words are explained in parentheses.
Korean guide: [사용설명서.md](./사용설명서.md). Short overview: [README.en.md](./README.en.md).

> **What is this tool?** Netlify = a service that **publishes your website to the internet**.
> This kit lets you use it **with no commands: you press buttons in a window**. (The window text is Korean; this guide gives each button's Korean label.)

> **Fastest path:** double-click `시작하기.bat` → the window installs what is missing and opens the login page → press one button.

---

## 📑 Table of Contents
1. [5 words to know first](#1-5-words-to-know-first)
2. [What the screen looks like (preview)](#2-what-the-screen-looks-like-preview)
3. [Prerequisites & required programs](#3-prerequisites--required-programs)
4. [Download & unblock](#4-download--unblock)
5. [How to install (one-time)](#5-how-to-install-one-time)
6. [How to run · how to choose menu items](#6-how-to-run--how-to-choose-menu-items)
7. [Log in (connect account, incl. sign-up)](#7-log-in-connect-account-incl-sign-up)
8. [Practice deploy with the sample site (1-minute success)](#8-practice-deploy-with-the-sample-site-1-minute-success)
9. [Prepare your site · deploy your folder](#9-prepare-your-site--deploy-your-folder)
10. [Full workflow](#10-full-workflow)
11. [How to uninstall](#11-how-to-uninstall)
12. [When a problem or error happens](#12-when-a-problem-or-error-happens-dont-panic)
13. [File / doc / data locations](#13-file--doc--data-locations)
14. [Command reference](#14-command-reference)
15. [FAQ](#15-faq)
16. [License · Copyright · Commercial use](#16-license--copyright--commercial-use)

---

## 1. 5 words to know first

Don't panic if you see unfamiliar words. These five are enough.

- **Node.js** = a supporting program like a car **engine**. The Netlify tool needs it to run. Install it **once**.
- **Black window (console/terminal)** = a window where you tell the computer to do things with text. The window does the work, so you rarely see one. It's normal, not scary.
- **Netlify account** = your **ID** for Netlify. If you don't have one, **sign up for the free plan first** (age 13 or older).
- **Deploy** = **putting your website on the internet** so it has an address (URL).
  - **Preview** = upload to a temporary address first (your real site stays as it is). Anyone who knows that address may be able to open it, depending on account settings.  **Production** = **anyone** sees it at your site address (be careful).
- **CLI** = "command-line tool." Since we only **press buttons**, there's nothing to memorize.

---

## 2. What the screen looks like (preview)

Double-click `시작하기.bat` and an **app-like window** opens.

```
  Netlify 원클릭 도우미                                   [닫기 Close]

  무엇을 할까요?  (What do you want to do?)
  (Node.js ready) (Netlify tool installed) (Signed in: your name)

  [        내 사이트 올리기  (Publish my site)        ]
  [  처음이라면: 연습으로 올려 보기  (Practice upload) ]

  [Manage my sites] [Run on my computer] [Install/Update] [Diagnose]
  [Guide] [Advanced menu (black window)] [Uninstall] [Another account] [Log out]
```

- **There is nothing to type.** You only press buttons.
- A small black window may show on the taskbar for a moment while it starts. That is normal.
- If the window cannot open on your PC, the **old black-window menu** opens instead.

---

## 3. Prerequisites & required programs

### What you prepare
1. **Windows 10 or 11** — Windows only.
2. **Internet connection** — for install, login and upload.
3. **A Netlify account (free)** — you can create it on the login page.

### What the window installs for you
- **netlify-cli** — the Netlify tool. Installed **automatically** when missing.
- **Node.js 22.13 or newer** — if missing or too old, one button appears: **[설치하고 계속]** (Install and continue). Answer **Yes** if Windows asks for permission.
  When you press **[설치하고 계속]**, the kit runs winget with the options that accept its source and package agreements. To read and accept them yourself, install from nodejs.org instead.
  (If automatic install is not available, the window opens the Node.js download page and continues by itself once you have installed it.)

---

## 4. Download & unblock

Windows sometimes **locks** files downloaded from the internet. Just unblock them.

- **Method 1 (easiest):** **Before** unzipping, right-click the zip → **Properties → check 'Unblock' at the bottom → OK**. Then unzip.
- **Method 2:** Right-click `시작하기.bat` → **Properties → check 'Unblock' → OK**, then double-click.
- If a blue **"Windows protected your PC"** dialog appears → **More info → Run anyway**.

> Once `시작하기.bat` runs, the lock on the rest of the files is **removed automatically.** (So usually you only deal with this once.)

---

## 5. How to install (one-time)

1. Double-click **`시작하기.bat`** (or `INSTALL.bat`).
2. The window installs by itself. **1–3 minutes** (longer on slow internet). Do not close it.
3. When it finishes, the **login page opens in your browser by itself** (section 7).

- Installing netlify-cli needs **no administrator prompt**. Only a new Node.js install may ask.
- Open `INSTALL.bat` again, or press **[설치 · 업데이트]** (Install/Update), to get the latest version.
- If it fails, the window shows details and a **[다시 시도]** (Try again) button. See section 12.

---

## 6. How to run · how to choose menu items

| File you double-click | What opens |
|---|---|
| `시작하기.bat` · `RUN.bat` | Home screen of the window |
| `INSTALL.bat` | The window, starting with install/update |
| `UNINSTALL.bat` | The window, on the uninstall screen |

- Click with the mouse, or move with **Tab** and press **Enter**.
- To finish: **[닫기]** (Close) at the top right, or the window's X.

**The old black windows (26-item English menu, a backup):** installing, publishing, running and managing all work in the helper window. Use a black window only if the window does not open or you want to type commands: the **[고급 메뉴]** (Advanced menu) button, or `RUN.bat --classic`, `INSTALL.bat --classic`, `UNINSTALL.bat --classic`; the Korean black menu is `시작하기.bat --classic`. The English full menu runs commands **in the kit folder**.

**How it works:** the window talks to a small program that runs **only on your PC** (127.0.0.1). That program runs the `netlify` commands for you, and stops when you close the window.

---

## 7. Log in (connect account, incl. sign-up)

> **No account?** Use **Sign up** (free plan) on the login page that opens.

1. If you are not signed in, the window **opens the login page by itself**.
2. In the browser, press **Authorize**.
3. Done. The window **moves on by itself**.

> You only do this once. If you pressed [나중에 하기] (Later), use **[Netlify 로그인]** on the home screen.

---

## 8. Practice deploy with the sample site (1-minute success)

No website of your own yet? Fine.

1. On the home screen press **[처음이라면: 연습으로 올려 보기]** (Practice upload). One click.
2. A **temporary address** appears. Press **[열어 보기]** (Open).
3. If you see the **"축하합니다!"** (Congratulations) page, it worked.

> Practice only ever makes a preview, and reuses one practice site.

---

## 9. Prepare your site · deploy your folder

1. Press **[내 사이트 올리기]** (Publish my site) and pick your **website folder** (the one with index.html).
2. If the project needs a build, a **screen showing what will run** appears. Press **[실행하고 계속]** (Run and continue) and it installs the packages and runs **only that command**. (Netlify build plugins and environment variables saved on your site are not used.)
   - **Projects with server features (functions, edge functions) or special settings** show **"이 프로젝트를 믿나요?"** (Do you trust this project?). Press **[믿는 폴더예요, 계속]** and the Netlify tool builds and uploads inside that folder (plugins and your site's variables are used).
   - ⚠️ This runs the install and build commands that the project contains. Only pick folders **you made or trust**.
3. The destination is already chosen (a new site with an automatic name, or the site this folder went to before). Change it only if you want to.
4. Press one button.
   - **[미리보기로 올리기]** (Preview) — your real site stays; only a temporary address is made. Anyone who knows it may be able to open it, depending on account settings.
   - **[진짜 공개 — site name]** (Publish) — the public address changes at once. **It starts as soon as you press it**, so check the name first.

- **If server code sits inside the folder being uploaded**, function folders and settings files such as `package.json` are left out of the pages. Anyone who knows the address can read the other files. A layout where the build writes beside the function code is not uploaded: put your pages in a `public` folder and write `publish = "public"` in `netlify.toml`.

**Safety:** a whole drive, your user folder, Desktop/Documents/Downloads and the kit folder cannot be uploaded. Key files (`.pem` `.key` `.pfx` `.p12` `.ppk` `id_rsa` and the like) block the upload; files that may hold secrets (password, secret or credential in the name, or `.env` `.sql` `.db` `.bak` `.csv` and the like) are pointed out; unbuilt projects that would show a blank page and folders containing links that point elsewhere are blocked. A normal upload copies only the checked files into a temporary folder and uploads that copy (a project you confirmed as trusted runs in its own folder). **Still check the file list yourself**: passwords written inside files are not detected.

**Settings file check:** if `publish`, `base` or a server-function (functions) setting in `netlify.toml` points somewhere other than what was checked, nothing is uploaded. Read the reason on the screen, then fix the settings file or pick the top folder of the git project. The full table is in section 10.2 of [README.en.md](./README.en.md).

### Running it on your own computer

1. On the first screen press **[내 컴퓨터에서 실행]** (Run on my computer) and choose the project folder.
2. Choose what to do: **미리보기 서버 켜기** (preview server) / **빌드하기** (build) / **함수 서버 켜기** (functions server). Only what fits the folder is shown.
3. When an address appears press **[열어 보기]** (Open); press **[중지]** (Stop) when done. Closing the helper window also stops the server, and a build that never ends.

- ⚠️ Programs in that folder run on your computer. Choose **only folders you trust**.
- It **does not run** if `publish` or `base` in `netlify.toml` points outside the chosen folder or goes through a link, or if the settings file cannot be read.
- ⚠️ A running server **may be reachable from other devices on the same Wi-Fi.** Do not start it on cafe or office Wi-Fi.
- The first time may take a few minutes while the tool downloads extra parts, and it may create a `.netlify` folder there.

### Managing your sites

**[내 사이트 관리]** (Manage my sites) → **[관리]** on a site: **environment variables** (names only; save, overwrite, delete), **deploy history**, **function list**, **logs** (1 hour, 1 day, 7 days). You can also **create an empty site** from the list. Overwriting and deleting ask once more.

---

## 10. Full workflow

```
double-click 시작하기.bat
        │
        ▼
 (automatic) check Node.js ──missing── one button: install and continue
        │
        ▼
 (automatic) install netlify-cli
        │
        ▼
 (automatic) login page opens ── press Authorize once
        │
        ▼
 [Practice upload]  or  [Publish my site] → pick a folder
                                              │
                                              ├─ [Preview]
                                              └─ [Publish — name]
```

---

## 11. How to uninstall

1. Double-click **`UNINSTALL.bat`** (or press **[지우기]** in the window).
2. Read the list and press **[지우기]** (Remove). Done.

**Removed:** netlify-cli, login and settings, the list of sites the window remembered.
**Kept:** your **website files**, **Node.js**, and **your sites** on Netlify's servers.

---

## 12. When a problem or error happens (don't panic)

> **Not sure what is wrong?** Press **[문제 진단]** (Diagnose) on the home screen. It checks Node.js, the tool, login and internet without changing anything.

| The window says (Korean) | Do this |
|---|---|
| 인터넷 연결을 확인 (check internet) | Fix Wi-Fi/cable, then **[다시 시도]** |
| 로그인이 만료 (login expired) | **[다시 로그인]** → Authorize |
| 작업이 끝까지 되지 않았어요 (did not finish) | Open **[자세히 보기]**, then the steps below |
| Node.js 가 먼저 필요해요 | **[설치하고 계속]** |
| 비밀 열쇠 파일 (secret key file) | Move that file out of the folder and pick again |
| 이 폴더는 바로 올릴 수 없어요 (this folder cannot be uploaded) | Fix what the screen says. A block means nothing was uploaded |
| 도우미가 꺼졌어요 (helper stopped) | Close the window and double-click the bat file again |

### If internet or install fails (one step at a time)

1. **Check the internet** by opening any website.
2. **Antivirus** can block downloads. Only on a network you trust, turn it off for **10 minutes**, retry, and **turn it back on**.
3. **Company/school Wi-Fi** often blocks downloads: try home Wi-Fi or a phone hotspot.
4. **Advanced:** in a black window run `npm cache clean --force`, then `npm install -g netlify-cli`.
5. A company network may need a **proxy** setting: ask your IT staff.

---

## 13. File / doc / data locations

### Files inside the kit folder
| File/folder | What it does |
|---|---|
| `시작하기.bat` | Opens the window. **Start here.** |
| `INSTALL.bat` | Window (install/update). `--classic` = black window |
| `RUN.bat` | Window. `--classic` = 26-item full menu |
| `UNINSTALL.bat` | Window (uninstall). `--classic` = black window |
| `lib\dashboard.html` · `lib\dashboard_more.js` · `lib\dash_server.ps1` · `lib\dash_publish.ps1` · `lib\dash_manage.ps1` · `lib\dash_local.ps1` · `lib\dash_rules.ps1` · `lib\read_toml.mjs` · `lib\open_dashboard.bat` | The window |
| `lib\start.ps1` | Old Korean black menu (used when the window cannot open) |
| `images` | Screenshots used by the README |
| `tests\dashboard` | Automated tests for development |
| `sample-site\index.html` | A one-page **practice** sample site |
| `README.md` / `README.en.md` | Overview (Korean / English) |
| `사용설명서.md` / `GUIDE.en.md` | Detailed guide (Korean / English) |
| `LICENSE` / `NOTICE` | License & notices |

### Where your data is stored (Windows)
- **Login key & settings:** `%APPDATA%\netlify\Config\config.json`
  (After logging in from a black window, the key is kept in Windows **Credential Manager** instead of this file.)
- **What the window remembers (folder ↔ site, no secrets):** `%LOCALAPPDATA%\NetlifyOneClickKit`
- **Where the Netlify tool installs:** `%APPDATA%\npm` (user folder — that's why no admin is needed)
- **Note:** `%APPDATA%` is usually `C:\Users\(your name)\AppData\Roaming`.

---

## 14. Command reference

You **don't need to memorize commands** — the menu runs them. For the curious, here is what each number in the English full menu (`RUN.bat --classic`) actually runs:

> ⚠️ This black-window menu runs commands **in the kit folder**. Items 17 and 18 upload the kit folder itself, so they ask once more. Do work on your own website in the helper window.

| Full-menu No. | Command run | Meaning |
|---|---|---|
| 1 | `netlify --version` | Show version |
| 4 / 5 / 6 | `netlify login` / `logout` / `status` | Log in / out / status |
| 7 | `netlify switch` | Switch to another account |
| 8 | `netlify sites:list` | List my sites |
| 9 | `netlify init` | Start this folder as a new site |
| 10 / 11 | `netlify link` / `unlink` | Link / unlink folder ↔ site |
| 12 | `netlify sites:create` | Create a new empty site |
| 13 | `netlify dev` | Local preview server (stop: Ctrl+C) |
| 14 | `netlify build` | Build the project |
| 15 / 16 | `netlify functions:list` / `serve` | List / run functions locally |
| 17 | `netlify deploy` | **Preview** deploy (safe) |
| 18 | `netlify deploy --prod` | **Production** deploy (needs YES) |
| 19 | `netlify watch` | Watch recent deploys |
| 20 / 21 / 22 | `netlify env:list` / `set` / `unset` | View / set / remove env vars |
| 23 / 24 | `netlify open:site` / `open:admin` | Open my site / admin page |
| 25 | `netlify help` | Full help |
| 26 | (type your own) | Run any command after `netlify` (advanced) |

---

## 15. FAQ

**Q. Do I have to memorize commands?**
A. No. In the window you only press buttons. (Advanced users can type a command directly via full-menu item **26**.)

**Q. Does it cost money?**
A. The kit is free. The Netlify free plan has a limit of **300 credits per month** (15 per production deploy). Going over is **not charged**, but services may be paused. Checked on 2027-01-01; it can change, so see the [pricing page](https://www.netlify.com/pricing/).

**Q. Where does my usage information go?**
A. The Netlify tool (netlify-cli) sends usage statistics and error reports to Netlify by default (at login your name and email may be included). To turn this off, create `NETLIFY_TELEMETRY_DISABLED` = `1` in your Windows **account environment variables** and restart the kit. See section 18.1 of [README.en.md](./README.en.md).

**Q. What if I press the wrong thing and break something?**
A. The **red buttons** (publish, remove) are hard to undo and start at once, so read the name and the list first. Other buttons (preview, practice, install, log out) also run at once, but they do not change what your live site shows. (The black windows still ask you to type `YES`.)

**Q. Can I take down a site I published?**
A. Yes. Manage or delete sites at https://app.netlify.com. See Netlify's help for details.

**Q. The window won't open.**
A. The black-window menu opens instead. To open one directly use `INSTALL.bat --classic`, `RUN.bat --classic` or `UNINSTALL.bat --classic` (English).

---

## 16. License · Copyright · Commercial use

Please follow this **strictly**. The full texts are [`LICENSE`](./LICENSE) and [`NOTICE`](./NOTICE) in this folder.

### This kit (the files we authored)
- **License: Apache License 2.0** — © 2026 **SoDam AI Studio**.
- **Commercial use allowed**: copy, modify, distribute, internal and commercial use are all permitted (under Apache-2.0 terms).
- Conditions: when redistributing, **include `LICENSE`/`NOTICE`**, **mark the files you changed**, keep the copyright and attribution notices (Apache-2.0 section 4). **Trademarks are separate** (below).

### External programs the kit installs/uses (not ours)
- **netlify-cli** — **MIT License** © Netlify, Inc. (https://github.com/netlify/cli). Commercial use allowed.
- **Node.js** — MIT-style license © OpenJS Foundation and contributors. Installed from the official release (winget or nodejs.org).

### Trademark · Service · Non-affiliation (important)
- **"Netlify"** is a **trademark** of **Netlify, Inc.** This kit is an **independent** tool, **not affiliated with, endorsed, or sponsored by** Netlify.
- **Code license and use of the Netlify service are separate.** Hosting, deployment, and fees are governed entirely by
  **Netlify's own Terms of Service and pricing** (<https://www.netlify.com>). Paid plans cost money.
- A trademark mention does not grant a code license. To use the "Netlify" name/logo in a commercial service, review Netlify's trademark policy separately.

### Disclaimer
- This kit is provided **"AS IS"** with **no warranty of any kind.**
- **You are responsible** for the results of use (deploys, charges, data, etc.). **Always review your content before a production deploy.**
