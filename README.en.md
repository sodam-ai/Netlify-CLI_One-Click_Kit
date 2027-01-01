# Netlify One-Click Kit (Netlify CLI One-Click Kit)

A Windows tool that lets you **put your website on the internet** with **a few button clicks**, without knowing any commands.
Double-click `시작하기.bat` ("Start here") and a **helper window** opens.

> **You only need `시작하기.bat`.** Install, upload, site management and removal are all inside it. **Do not delete** the other bat files. ([Why are there several?](#8-how-to-run))

**Language / 언어:** [한국어](./README.md) · English

| Item | Details |
|---|---|
| Supported computers | Checked on Windows 11. Windows 10 is intended but **has not been checked**. No macOS, Linux, or phones |
| Screen language | The helper window is **Korean only**. The older black-window menus are mostly English. This guide translates the buttons |
| Cost of the kit | Free (Apache License 2.0) |
| Cost of the Netlify service | A free plan exists. See [Cost](#44-cost-free-and-paid) for limits |
| Made by | SoDam AI Studio. An **independent tool, not affiliated with or endorsed by Netlify, Inc.** |
| What this guide describes | Release `v1.1.0` (2027-01-01), available under [Releases](https://github.com/sodam-ai/Netlify-CLI_One-Click_Kit/releases). The older `v1.0.0` ZIP **does not include** later features and **security fixes** |

**Where should I start?**

| I am | Read |
|---|---|
| A first-time everyday user | [4. Prerequisites](#4-prerequisites-and-required-programs) → [5. Download](#5-how-to-download) → [6. Quick start](#6-quick-start) → [10. Use](#10-how-to-use) → [13. Troubleshooting](#13-troubleshooting) |
| A developer or administrator | [7.2](#72-manual-developers-and-administrators) · [9. Configuration](#9-configuration) · [11. Commands](#11-commands) · [17. Architecture](#17-how-it-works-architecture) · [18. Security](#18-security-and-data-flow) · [19. Test and distribute](#19-for-developers-and-administrators-test-build-distribute) |

---

## Table of Contents

1. [What is this](#1-what-is-this)
2. [Main features](#2-main-features)
3. [Words to know first](#3-words-to-know-first)
4. [Prerequisites and required programs](#4-prerequisites-and-required-programs)
5. [How to download](#5-how-to-download)
6. [Quick start](#6-quick-start)
7. [Installation](#7-installation)
8. [How to run](#8-how-to-run)
9. [Configuration](#9-configuration)
10. [How to use](#10-how-to-use)
11. [Commands](#11-commands)
12. [Update and uninstall](#12-update-and-uninstall)
13. [Troubleshooting](#13-troubleshooting)
14. [FAQ](#14-faq)
15. [File and document locations](#15-file-and-document-locations)
16. [Workflow](#16-workflow)
17. [How it works: architecture](#17-how-it-works-architecture)
18. [Security and data flow](#18-security-and-data-flow)
19. [For developers and administrators: test, build, distribute](#19-for-developers-and-administrators-test-build-distribute)
20. [Update history](#20-update-history)
21. [Legal, copyright, license, commercial use](#21-legal-copyright-license-commercial-use)
22. [If a diagram shows only as text](#22-if-a-diagram-shows-only-as-text)

---

## 1. What is this

- **Netlify** is a service that gives you an **internet address** when you upload website files.
- Normally you type English commands into a black window. This kit turns that into **buttons**.
- What the kit does: check required programs → install the Netlify tool → connect your login → choose a folder → upload.
- What it does **not** do: it does not build your website for you. You provide the files. If you have none yet, try the **practice page** included in the kit.

## 2. Main features

| Feature | Description |
|---|---|
| Automatic setup | On first run it installs the Netlify tool and opens the login page |
| Practice upload | Uploads the one-page sample in the kit as a preview |
| Publish my site | Choose a folder, then press **preview** or **real publish** |
| Remembers the destination | Choosing the same folder again pre-selects the site you uploaded it to last time |
| Safety check before upload | Blocks whole personal folders, secret key files, empty folders, and more |
| Build for you | If `netlify.toml` has a build command, shows that exact command, then, after you press the button, installs the project's packages (`npm install`) and runs that command. Install scripts in the project can also run during installation |
| Upload projects with server features | For functions, plugins and similar settings, asks "do you trust this folder" and then uploads the Netlify way |
| Run on my computer | Start and stop a preview server, a build, or a functions server with buttons |
| Manage my sites | List, environment variables, deploy history, function list, logs, create an empty site |
| Another account | Logs out and logs in with a different account |
| Diagnosis | Checks Node.js, the Netlify tool, login, and internet connection at once |
| Removal | Removes the installed Netlify tool and login information |
| Advanced menu (backup) | A 26-item black-window menu. Use it only if the helper window does not open or you want to type commands |

## 3. Words to know first

| Word | Plain meaning |
|---|---|
| bat file | A Windows file that runs a set of steps when you double-click it |
| Node.js | The **engine** program the Netlify tool needs |
| npm | The **program installer** that comes with Node.js |
| CLI | A tool you use by typing commands. Here, `netlify-cli` |
| Black window (terminal) | A window where you give the computer text commands |
| Deploy | Uploading website files to the internet |
| Preview | Upload to a temporary address first. Your real site stays unchanged |
| Real publish (production) | Replace what everyone sees at your site's address |
| Build | Turning source code into **finished files** a browser can read |
| Login key (token) | A secret string that proves you are logged in. **Never show it to anyone** |

## 4. Prerequisites and required programs

### 4.1 Required

| Item | Condition | Without it |
|---|---|---|
| Windows PC | Windows 10 or 11 | The kit cannot be used |
| Internet connection | For install, login, and upload | You see a "check your internet" message (during installation of the tool, "The task did not finish") |
| Netlify account | Free sign-up: <https://app.netlify.com/signup> · at least 13 years old (or the higher age your country requires) | You can create one in the login window |
| Node.js | **22.13.0 or newer**. Official download: <https://nodejs.org/en/download> | The helper window guides you or installs it for you |
| Netlify tool (netlify-cli) | Installed with npm | The helper window **installs it automatically** |

### 4.2 Optional

| Item | If you have it | If you do not |
|---|---|---|
| winget (Windows package manager) | One button, **[설치하고 계속]** ("Install and continue"), installs Node.js | Use **[Node.js 받는 곳 열기]** ("Open the Node.js download page") and install it yourself |
| Microsoft Edge or Google Chrome | The helper opens like an app window | The black-window menu opens instead |
| Git | Handy for developers to get the source | Download the ZIP |

### 4.3 Hardware and install locations

- The kit itself asks for no particular CPU or memory.
- **Disk space:** the installed Netlify tool takes about **280 MB** (netlify-cli 27.33.0, measured on a Windows 11 PC on 2027-01-01). Node.js, and the extra parts downloaded the first time you run a project locally, need more space.
- **Administrator rights:** not needed to install or remove the Netlify tool (it goes into your user folder). Windows may ask for permission when installing Node.js.

| What | Where it is installed or stored |
|---|---|
| The kit | The folder you unzip it to (e.g. `C:\Tools\netlify-kit`) |
| Netlify tool | `%APPDATA%\npm` |
| Netlify login information and settings | `%APPDATA%\netlify\Config\config.json` (after a black-window login the key is in Windows Credential Manager instead) |
| Sites the helper remembers | `%LOCALAPPDATA%\NetlifyOneClickKit` |
| Node.js | Usually `C:\Program Files\nodejs` |
| Temporary files while working | Under `%TEMP%`, deleted when the job ends |

> Text wrapped in `%`, such as `%APPDATA%`, means "that folder on your computer". Paste it into the File Explorer address bar and press Enter to open it.

### 4.4 Cost: free and paid

Checked on 2027-01-01 on the [Netlify pricing page](https://www.netlify.com/pricing/), the [credits documentation](https://docs.netlify.com/manage/accounts-and-billing/billing/billing-for-credit-based-plans/how-credits-work/) and the [subscription agreement](https://www.netlify.com/pdf/self-serve-subscription-agreement.pdf). **These can change, so check again before you rely on them.**

| Item | Details |
|---|---|
| Free plan | 0 USD. Hard limit of **300 credits per month**. Unused credits do not roll over |
| Examples of credit use | 15 per production deploy · 20 per GB of bandwidth · 2 per 10,000 web requests · 10 per GB-hour of server functions |
| What costs no credits | Preview deploys and failed deploys. **Visits to a preview address** still count as web requests and bandwidth |
| Simple math | With no other usage, **at most 20** real publishes per month |
| When credits run out | The free plan is **not charged**. Instead **all your sites are paused** and visitors see a `Site not available` page. Credits reset at the start of the next cycle |
| Paid | Personal 9 USD per month (1,000 credits) · Pro 20 USD per month (from 3,000 credits), and others |

The kit, netlify-cli, and Node.js themselves are free.

## 5. How to download

1. Open the repository: <https://github.com/sodam-ai/Netlify-CLI_One-Click_Kit>
2. Click the green **Code** button → **Download ZIP**.
   - Or download **Source code (zip)** of **`v1.1.0`** from [Releases](https://github.com/sodam-ai/Netlify-CLI_One-Click_Kit/releases). Do not use the older `v1.0.0`: it lacks the security fixes.
3. **Right-click the ZIP → Properties → check "Unblock" near the bottom → OK.** (If there is no such checkbox, skip this.)
4. **Right-click the ZIP → Extract All.** Prefer a folder path without symbols such as `&`.
5. **Check:** the extracted folder should contain `시작하기.bat` and `lib\dashboard.html`. If `lib\dashboard.html` is missing, you have an older version without the helper window.
6. **If you got the very first helper-window version published on 2026-12-25,** delete it and download again. It is that old version if `lib\read_toml.mjs` is missing.
7. **Do not run the files from inside the ZIP.** Always run them from the extracted folder.

## 6. Quick start

| Step | What you do | What you should see | If not |
|---|---|---|---|
| 1 | Double-click `시작하기.bat` | A black window briefly, then the **Netlify 원클릭 도우미** (Netlify One-Click Helper) window | Check that you extracted the ZIP. If only a black window stays, see [13](#13-troubleshooting) |
| 2 | Wait (the first run installs the Netlify tool) | "Netlify 도구를 설치하는 중입니다" (Installing the Netlify tool) | Keep the window open. If it fails, check the internet and retry |
| 3 | Click **Authorize** in the browser window that opens (within 10 minutes) | The helper moves to "무엇을 할까요?" (What would you like to do?) | Press **[다시 로그인]** (Log in again) |
| 4 | Click **처음이라면: 연습으로 올려 보기** (First time? Try a practice upload) | "연습 성공" (Practice succeeded) and an address | Read the reason on screen, then **[문제 진단]** (Diagnosis) |
| 5 | Click **열어 보기** (Open) | The practice page says "축하합니다!" (Congratulations!) | Press **[주소 복사]** (Copy address) and paste it into a browser |

> If a blue **"Windows protected your PC"** screen appears, first confirm you downloaded from the official repository above, then click **More info → Run anyway**.

![Home screen of the helper window. A large blue button 'Publish my site', below it 'Try a practice upload', and several small buttons. Labels are in Korean.](./images/screen-1-home.png)

*The screenshots show the real helper window with **made-up practice data** (name "Tester", fake addresses).*

## 7. Installation

### 7.1 Automatic (everyday users)

Double-click `시작하기.bat` or `INSTALL.bat`. The window does the rest.

- **If Node.js is missing or too old** you see "Node.js 가 먼저 필요해요" (Node.js is needed first).
  - If you see **[설치하고 계속]** (Install and continue), click it. If Windows asks for permission, choose **Yes**.
  - If you see **[Node.js 받는 곳 열기]** (Open the download page), click it, download the **LTS** version, and install it. The window moves on by itself when done.
- The screen for installing the Netlify tool says "1 to 3 minutes". A slow connection can take longer. **Do not close the window.**
- When you click **[설치하고 계속]**, the kit runs winget with the options that **accept its source and package agreements** and installs Node.js LTS silently. To read and accept the terms yourself, install it from the [Node.js download page](https://nodejs.org/en/download) instead.

### 7.2 Manual (developers and administrators)

```bat
node -v
npm install -g netlify-cli
netlify --version
```

- Where to run: a Command Prompt (cmd) in any folder.
- `node -v` must show `v22.13.0` or newer. A Netlify documentation page lists a lower version, but **the actual package (netlify-cli 27.33.0, the newest on 2027-01-01) requires 22.13.0 or newer**.
- The kit does not pin a version; it installs **whatever netlify-cli is newest at that time**.

## 8. How to run

| Double-click this file | Screen that opens | To open the black window instead |
|---|---|---|
| `시작하기.bat` | Home | `시작하기.bat --classic` |
| `RUN.bat` | Home | `RUN.bat --classic` (26-item menu) |
| `INSTALL.bat` | Install and update | `INSTALL.bat --classic` |
| `UNINSTALL.bat` | Removal | `UNINSTALL.bat --classic` |

- **For everyday use `시작하기.bat` is enough.** `RUN.bat` opens the same home screen, and `INSTALL.bat` and `UNINSTALL.bat` are shortcuts to the install and removal screens.
- Install / update and removal in the helper window run `INSTALL.bat` and `UNINSTALL.bat` behind the scenes, and the advanced menu opens `RUN.bat --classic`. So **do not delete or move** these files. `lib\open_dashboard.bat` is a part the bat files share; you never click it.
- To add `--classic`, open **Command Prompt**, go to the kit folder, and type the line.
- If the helper window cannot open (for example, no Edge or Chrome), the black window opens automatically.
- To finish, click **[닫기]** (Close) or close the window. The background helper exits by itself. If a job is running it finishes first, except a **full upload, a build, or installing the project's parts**: closing the window stops those. Keep the window open while uploading.

## 9. Configuration

**Usually there is nothing to configure.** The kit has no settings file you need to edit.

### 9.1 Environment variable (optional, developers and administrators)

| Name | Purpose |
|---|---|
| `NETLIFY_AUTH_TOKEN` | Use a Netlify personal access token instead of browser login. When set, the helper treats you as logged in |
| `NETLIFY_TELEMETRY_DISABLED` | Set to `1` to turn off netlify-cli usage statistics and error reports ([18.1](#181-turning-off-usage-statistics-and-error-reports)) |

To set it: Windows **Start** → search "environment variables" → **Edit environment variables for your account** → **New**. Then restart the kit. A token is like a password, so keep it out of screen shares and files. Do not create variables beginning with `KIT_`; they are for automated tests.

### 9.2 Projects that need a build (optional)

Put a `netlify.toml` at the top of your website folder and the helper will also run the build.

```toml
[build]
  command = "npm run build"
  publish = "dist"
```

`command` creates the finished files; `publish` is the folder they appear in. A build **runs that project's commands on your computer**, so choose **only folders you trust**.

The helper runs **the command written there**. Before that, installing packages (`npm install`) can also run install scripts that come with the project. Netlify's own build features (plugins, environment variables saved on your Netlify site) are not used. `redirects` and `headers` settings are applied when uploading.

**If server code sits inside the folder being uploaded**, the pages are uploaded **without** the function folders and settings files such as `package.json` and `netlify.toml` (functions go up only as functions). Anyone who knows the address can read the other files, so keep secrets out by using a separate publish folder such as `public`. A layout where the build writes its output beside the function code is not uploaded.

**Projects with server features (functions, edge functions) or complex settings** work differently. The helper first asks **"이 프로젝트를 믿나요?"** (Do you trust this project?). After you press **[믿는 폴더예요, 계속]** (I trust it, continue), the Netlify tool builds and uploads inside that folder, using plugins and your site's environment variables. A simple `netlify/functions` folder with no `package.json` needs no question: the checked copy is uploaded together with the functions.

## 10. How to use

### 10.1 Publish your website

1. Click **[내 사이트 올리기]** (Publish my site).
2. In the "Browse for folder" window, choose the folder **that contains `index.html`**. If you cannot see the window, check the taskbar. If the folder has a build command in `netlify.toml`, a **confirmation screen showing what will run** appears first. Package installation and the build start only after you press **[실행하고 계속]** (Run and continue).
3. On "어디에 올릴까요?" (Where to publish?), check the folder and file count.
4. Choose the destination. For a new site, an address name is pre-filled; you can change it using lowercase letters, numbers, and `-`. If you uploaded this folder before, that site is pre-selected and marked **"(이 폴더가 올라갔던 사이트)"** (the site this folder went to). A link record inside the folder (`.netlify`) wins when it points to a site in your account; when it points to a site your account does not have (for example a folder received from someone else), the helper uses the site it remembers.
5. Click **[미리보기로 올리기]** (Upload as preview) first and check the result.
6. If it looks right, click **[이 내용으로 진짜 공개]** (Publish this for real).

![Destination screen. The chosen folder path and file count, 'Create a new site' with an address name box, a blue preview button, and a red real publish button.](./images/screen-2-target.png)

![Preview result screen. The new address with 'Open' and 'Copy address' buttons, and a red 'Publish this for real' button.](./images/screen-3-result.png)

> **Caution 1.** The red **real publish** button acts **immediately**. It does not ask again.
> **Caution 2.** A preview address can also be **visible to anyone who knows it** (depends on account settings).

### 10.2 When the helper blocks an upload

| What you chose | Why | What to do |
|---|---|---|
| A whole drive (`C:\` etc.) | Could publish every file | Choose your website folder |
| Your user folder and folders above it, or the **whole** Desktop, Documents, or Downloads | Could publish personal files | Choose the site folder inside it |
| The kit folder (or a folder containing the kit) | Would publish the kit itself | Choose your website folder |
| A folder without `index.html` | Not a website | If it has `dist`, `build`, `public`, or `_site`, a button offers that folder |
| Unbuilt source code | Would show a blank page | Choose the folder created by the build |
| Secret key files (`.pem` `.key` `.pfx` `.p12` `.ppk` `id_rsa`, etc.) | Risk of leaking | Move those files out of the folder |
| A folder with a file that cannot be read | It cannot be checked | Close the program using that file, or choose another folder |
| 0 files, or more than 20,000 | Cannot upload | Choose a folder with website files only |
| The publish folder is outside the folder you chose | A different folder could be uploaded | Fix the settings. **Run on my computer** is refused for the same reason |
| `netlify.toml` also sets `publish` to a different folder elsewhere (such as `[context.…]`) | The folder that was checked and the folder that goes up would differ | Remove that line or make it match `publish` in `[build]` |
| There is a `base` and the chosen folder sits inside a larger git project, or `base` points outside the chosen folder, or a second `netlify.toml` in the `base` folder sets anything besides redirects and headers, or a folder inside a larger git project names a functions folder outside it | Files that were never checked could be uploaded | Choose the top folder of the git project, or merge the settings into one file |
| **Run on my computer**, or an upload by the netlify tool itself, in a folder whose `netlify.toml` cannot be read | The kit cannot tell which folder would be served | Fix the typo in the settings file |
| A private key file (`.pem`, `.key` and the like) inside a project that the netlify tool uploads itself. Folders starting with a dot and `node_modules` are skipped, but a published folder under `base` is checked including its `node_modules` | A `base` setting (in the file or on the Netlify website) can make another folder go up, so the whole chosen folder is checked | Move the key file out of the project |
| A network folder (starting with `\\`) that needs a build or parts | Commands would run in the Windows folder | Copy it to a folder on your PC |
| A folder with server features or settings such as `base` or plugins | Usually not blocked; it **asks first**, because programs in the folder will run on your PC. It **is blocked** if server code sits inside the published folder and there is a `base`, build command, plugin or context setting, or the published folder is itself a code folder | If you trust it, press **[믿는 폴더예요, 계속]**. If blocked, move the pages into `public` and set `publish = "public"` in `netlify.toml` |
| A folder that contains a junction or symbolic link | Other files on your PC could be uploaded with it | Move it out or replace it with real files |

- Files with `password`, `secret`, `credential` or `service account` in their names, or ending in `.env`, `.sql`, `.sqlite`, `.db`, `.bak`, `.kdbx` or `.csv`, trigger a **warning**. If uploaded, others can see them, so check first. If such a file appears after the list was shown, publishing stops and tells you again.
- Files starting with a dot (such as `.env`, except `.well-known`) are not uploaded.
- When **the whole chosen folder** is uploaded, `node_modules` folders are left out at any depth. When **only a finished-build folder (publish)** is uploaded, a `node_modules` inside it is uploaded too, and the safety check then looks inside it.
- A normal upload copies **only the checked files into a temporary folder and uploads that copy.** The netlify tool does not run inside your folder, and the temporary folder is deleted when the job ends. `_redirects` and `_headers` files still apply. **Exceptions:** projects you confirmed as trusted, and [Run on my computer](#105-run-on-my-computer), run inside that folder. Files a build creates cannot be checked beforehand.
- These checks **cannot find every secret.** Look through your files yourself before uploading.

### 10.3 Other buttons

| Button (Korean) | What it does |
|---|---|
| 처음이라면: 연습으로 올려 보기 (Practice upload) | Creates one `practice-...` site in your account and uploads the sample page as a preview. Reused next time |
| 내 사이트 관리 (Manage my sites) | Shows your sites; open or manage them ([10.4](#104-manage-my-sites)) |
| 내 컴퓨터에서 실행 (Run on my computer) | Runs a project on your PC ([10.5](#105-run-on-my-computer)) |
| 다른 계정으로 (Another account) | Logs out of this account and opens the login page |
| 설치 · 업데이트 (Install / Update) | Reinstalls the latest Netlify tool |
| 문제 진단 (Diagnosis) | Checks status without changing anything |
| 사용설명서 (Manual) | Opens the Korean manual [사용설명서.pdf](./사용설명서.pdf) (or `.md`). English: [GUIDE.en.md](./GUIDE.en.md) |
| 고급 메뉴 (검은 창) (Advanced menu) | Opens `RUN.bat --classic` (backup) |
| 지우기 (Remove) | Shows what will be removed, then removes it |
| 로그아웃 (Log out) | Disconnects the Netlify login on this PC |

### 10.4 Manage my sites

Press **[내 사이트 관리]** and then **[관리]** (manage) on a site. You need to be logged in.

| Button | What it does |
|---|---|
| 환경변수 (Environment variables) | Shows **names only** (values never appear). Team-wide values are listed separately and cannot be changed here. Save, overwrite, delete. Overwriting and deleting ask once more. A changed value applies from the next deploy |
| 배포 기록 (Deploy history) | State, time and address of recent deploys |
| 함수 목록 (Functions) | Names of deployed functions |
| 로그 보기 (Logs) | Function logs of the last hour, day or 7 days. E-mail addresses are hidden |
| 사이트 열기 / 관리 페이지 열기 | Opens in the browser |
| 빈 사이트 만들기 (list screen) | Creates a site without files |

### 10.5 Run on my computer

Press **[내 컴퓨터에서 실행]**, choose your project folder, then choose what to do.

| Button | What it does | Needs |
|---|---|---|
| 미리보기 서버 켜기 (Preview server) | An address for checking. Press **[열어 보기]** to open it | `index.html`, `package.json`, `netlify.toml` or `netlify/functions` |
| 빌드하기 (Build) | Creates the finished files | `netlify.toml` or `package.json` |
| 함수 서버 켜기 (Functions server) | Runs only the server functions | A `netlify/functions` folder |

- **Programs in that folder run on your PC.** Use it only with folders you trust.
- It **does not run** if `publish` or `base` in `netlify.toml` points outside the chosen folder or goes through a link, or if `netlify.toml` cannot be read, because files above the folder could become visible.
- Pressing **[중지]** (stop) or closing the helper window also stops the server. Closing the window also stops a build that never ends.
- **Other devices on the same Wi-Fi may be able to reach the server** (this is how the netlify tool works). Do not start it on shared Wi-Fi such as a cafe or office.
- If `package.json` lists packages, `npm install` runs first.
- The Netlify tool may create a `.netlify` folder there and add it to `.gitignore`.
- The first time, the tool may spend a few minutes downloading extra parts (such as the edge functions runner).
- If the tool cannot decide which command to run, the screen says so. Add `[dev] command` to `netlify.toml`.

## 11. Commands

**You normally do not need this section.** Everything above works with buttons in the helper window. Below are the numbers in the backup **advanced menu (`RUN.bat --classic`)** and the commands they actually run. Type a number and press Enter. `0` exits.

> **Caution.** The advanced menu runs commands **inside the kit folder**. Menus that act on the "current folder" (9 to 11 and 13 to 24) apply to the kit folder, not your website folder. Items 17 and 18 **upload the kit folder itself**, so they ask once more. **Typing `deploy` into item 26 (your own command) uploads the kit folder without asking.** Do work on your own site in the helper window.

| No. | Command run | Meaning |
|---|---|---|
| 1 | `netlify --version`, `node -v`, `npm -v` | Show versions |
| 2 | `npm install -g netlify-cli@latest` | Update to the newest |
| 3 | Checks versions, locations, and login status in turn | Diagnosis |
| 4 / 5 | `netlify login` / `netlify logout` | Log in / out |
| 6 / 7 | `netlify status` / `netlify switch` | Login status / switch account |
| 8 | `netlify sites:list` | My sites |
| 9 | `netlify init` | Start a new site |
| 10 / 11 | `netlify link` / `netlify unlink` | Connect / disconnect folder and site |
| 12 | `netlify sites:create` | Create an empty site |
| 13 / 14 | `netlify dev` / `netlify build` | Local preview server / build |
| 15 / 16 | `netlify functions:list` / `netlify functions:serve` | List functions / run locally |
| 17 | `netlify deploy` | Preview deploy |
| 18 | `netlify deploy --prod` | Real publish (you must type `YES`) |
| 19 | `netlify watch` | Watch deploys |
| 20 / 21 / 22 | `netlify env:list` / `env:set` / `env:unset` | List / set / delete environment variables |
| 23 / 24 | `netlify open:site` / `netlify open:admin` | Open site / admin page |
| 25 / 26 | `netlify help` / type your own | Help / any command |

`시작하기.bat --classic` opens a Korean text guide (install, use, self-check, remove). Move with arrow keys and Enter, or type a number. Its deploy uploads only a copy that passed the same safety check as the helper window, and sends projects with builds or server features to the helper window. If the folder is already linked to a site, it **shows that site ID** before a real publish.

### 11.1 Deploying by command (developers and administrators)

| Step | What to do | What you should see |
|---|---|---|
| 1 | Open your website's finished folder (the one with `index.html`) in File Explorer, type `cmd` in the address bar, press Enter | A black window opens in that folder |
| 2 | `netlify login` | Press **Authorize** in the browser to log in |
| 3 | `netlify deploy --dir .` | The first time it asks you to pick or create a site, then shows a **temporary address** |
| 4 | Open the temporary address and check | Your page is shown |
| 5 | `netlify deploy --prod --dir .` | The **real public** address. Anyone can see it |

```bat
netlify login
netlify deploy --dir .
netlify deploy --prod --dir .
```

Deploying from the black window does **not** apply the helper window's [safety check before upload](#102-when-the-helper-blocks-an-upload). Check for secret files yourself.

## 12. Update and uninstall

### 12.1 Update

| What | How |
|---|---|
| Netlify tool | **[설치 · 업데이트]** in the helper window, or `INSTALL.bat` |
| Node.js | Install the new LTS from <https://nodejs.org/en/download> |
| The kit itself | Download a new ZIP from the repository into a new folder. Your login and remembered sites stay |

### 12.2 Uninstall

1. Double-click `UNINSTALL.bat`.
2. Check the list of what will be removed, then click **[지우기]** (Remove).
3. **Success:** "깨끗이 지웠어요" (Removed cleanly).

| Removed | Kept |
|---|---|
| The Netlify tool (netlify-cli) | Your website files |
| `%APPDATA%\netlify`, `%LOCALAPPDATA%\netlify`, `%USERPROFILE%\.netlify` | Node.js, npm |
| The login key of the account you are logged in to (including one kept in Windows Credential Manager) | If you registered several accounts from a black window, **the keys of the other accounts** |
| `%LOCALAPPDATA%\NetlifyOneClickKit` (when removed from the helper window) | Your published sites and Netlify account |

- Removing from the black window (`--classic`) leaves `%LOCALAPPDATA%\NetlifyOneClickKit` in place.
- To remove a published site, delete it yourself at <https://app.netlify.com>.
- Finally, just delete the kit folder.
- **If you have used more than one account,** run `netlify logout --all` in Command Prompt **before** removing.
- To check that the login key is gone, open Start → "Credential Manager" → **Windows Credentials** and delete any entry left with `netlify-cli` in its name. If the log out step fails, the removal screen does not say so.
- If a folder cannot be deleted, it does not say "done"; it tells you **"일부가 지워지지 않았어요"** (some items were not removed).
- Environment variables you created yourself (such as `NETLIFY_AUTH_TOKEN`) remain.

## 13. Troubleshooting

Try **[문제 진단]** (Diagnosis) on the home screen first. **[자세히 보기]** (Details) on an error screen shows the actual log.

| Symptom (Korean message) | Fix |
|---|---|
| "Windows protected your PC" | Confirm the official source → More info → Run anyway |
| A black window opens instead of the helper | Check that Edge or Chrome is installed and that antivirus is not blocking PowerShell |
| "Node.js 가 먼저 필요해요" (Node.js is needed) | Press the button shown. If already installed, check the version is 22.13 or newer |
| "설치는 끝났는데 도구를 찾지 못했어요" (Installed but tool not found) | Close the window and open it again |
| "작업이 끝까지 되지 않았어요" (The task did not finish) | Read Details, check internet, antivirus, or company network, then retry |
| "인터넷 연결을 확인" (Check your internet) | Check Wi-Fi and press [다시 시도] (Retry) |
| "로그인이 만료됐어요" / "로그인이 거절됐거나 시간이 지났어요" (Login expired or refused) | [다시 로그인] (Log in again). Approve within 10 minutes |
| "이 폴더는 바로 올릴 수 없어요" (This folder cannot be uploaded) | Read the reason on screen and the table in [10.2](#102-when-the-helper-blocks-an-upload) |
| "올릴 파일을 복사하지 못했어요" (Could not copy the files) | Close programs that use the files, and check for very long paths and free disk space |
| "다른 작업이 아직 진행 중이에요" (Another task is running) | Wait for the other helper window to finish |
| "일부가 지워지지 않았어요" (Some items were not removed) | Close all other black windows and try again |
| An upload, install or build never finishes | These jobs have no time limit (only lookups such as login or lists give up after 3 minutes). Closing the window stops a **full upload, a build, or installing parts**. If it still says another task is running, restart the PC |
| "업데이트하지 못했어요" (Update failed, black window) | Check the internet and try again |
| Your site shows `Site not available` | The free credits may be used up. Check at <https://app.netlify.com> ([4.4](#44-cost-free-and-paid)) |
| A project on a network folder (starting with `\\`) does not build or run | Not supported. Copy the project to a folder on your PC |
| A new account cannot make its first upload, or you logged in but it says you are not | An older problem fixed on 2027-01-01. Download again with **Code → Download ZIP** |
| Garbled text or broken menu in the black window | Remove symbols such as `&` from the kit folder path |

## 14. FAQ

<details>
<summary><b>Why is a folder that used to upload now blocked?</b></summary>

Security fixes widened what is checked. Read the reason on the screen and follow the table in [10.2](#102-when-the-helper-blocks-an-upload). A block means nothing was uploaded.
</details>

<details>
<summary><b>Can I use it without knowing how to code?</b></summary>

Uploading needs only button clicks. You do need website files ready to upload.
</details>

<details>
<summary><b>Does it cost money?</b></summary>

The kit is free. Netlify has a free plan with a monthly limit. See [4.4](#44-cost-free-and-paid).
</details>

<details>
<summary><b>Does it work on a phone or a Mac?</b></summary>

The kit runs only on Windows PCs. The website address you publish can be opened anywhere, including phones.
</details>

<details>
<summary><b>Can I undo an upload?</b></summary>

Check the deploy list in the Netlify admin page to see whether you can republish an earlier deploy. The kit has no undo button. What others already saw while it was public cannot be taken back.
</details>

<details>
<summary><b>Will my code be deleted?</b></summary>

Removal deletes only the Netlify tool and its settings. It does not touch website folders. A project that runs a build may, however, create or change files through its own commands.
</details>

<details>
<summary><b>It is a public repository, so can I use it any way I like?</b></summary>

You can use it freely if you follow the Apache License 2.0 conditions in [section 21](#21-legal-copyright-license-commercial-use). No trademark rights are included.
</details>

<details>
<summary><b>Does every upload create a new site?</b></summary>

For the same folder, the previous site is pre-selected. For a folder uploaded for the first time, or one you moved or renamed, **Create a new site** may be pre-selected. To use an existing site, pick it under **다른 내 사이트에 올리기** (Upload to another of my sites).
</details>

<details>
<summary><b>Where is my login information stored?</b></summary>

Only on your PC: in a settings file after logging in from the helper window, or in Windows Credential Manager after logging in from a black window ([18.3](#183-what-you-should-do)).
</details>

<details>
<summary><b>May I use it at a company or for paid work?</b></summary>

The kit allows it if you follow the Apache License 2.0. Netlify's service terms, and your rights to the text and photos you upload, are separate matters ([section 21](#21-legal-copyright-license-commercial-use)).
</details>

## 15. File and document locations

```text
Kit folder
├─ 시작하기.bat          ← start here
├─ INSTALL.bat           install and update
├─ RUN.bat               run (--classic: 26-item menu)
├─ UNINSTALL.bat         remove
├─ lib
│  ├─ open_dashboard.bat opens the helper window
│  ├─ dash_server.ps1    helper program that runs only inside your PC
│  ├─ dash_rules.ps1     rules for which folder may be uploaded
│  ├─ dash_publish.ps1   uploading
│  ├─ dash_manage.ps1    managing my sites
│  ├─ dash_local.ps1     running on my computer
│  ├─ read_toml.mjs      reads netlify.toml with the netlify tool's parser
│  ├─ dashboard.html     the helper window screen
│  ├─ dashboard_more.js  manage and run screens
│  └─ start.ps1          Korean black-window guide
├─ sample-site
│  └─ index.html         practice page
├─ images                README screenshots
├─ tests\dashboard       automated tests (developers; the kit works without them)
├─ README.md / README.en.md
├─ 사용설명서.md · .pdf / GUIDE.en.md · .pdf
└─ LICENSE / NOTICE
```

| Document | Contents |
|---|---|
| [README.md](./README.md) / [README.en.md](./README.en.md) | Full guide (Korean / English) |
| [사용설명서.md](./사용설명서.md) · [PDF](./사용설명서.pdf) | Step-by-step manual (Korean) |
| [GUIDE.en.md](./GUIDE.en.md) · [PDF](./GUIDE.en.pdf) | Step-by-step manual (English) |
| [LICENSE](./LICENSE) · [NOTICE](./NOTICE) | License text and notices |

## 16. Workflow

### Figure 1. First run

The order in which the helper handles only what is needed when you first open `시작하기.bat`.

```mermaid
flowchart TD
  A["Double-click 시작하기.bat"] --> B{"Can the helper window open?"}
  B -->|"No"| C["Black-window guide opens instead"]
  B -->|"Yes"| D{"Node.js 22.13 or newer?"}
  D -->|"No"| E["Guide to install Node.js"]
  E --> D
  D -->|"Yes"| F{"Netlify tool present?"}
  F -->|"No"| G["Install the Netlify tool automatically"]
  F -->|"Yes"| H{"Logged in?"}
  G --> H
  H -->|"No"| I["Click Authorize on the login page"]
  H -->|"Yes"| J["Home screen: What would you like to do?"]
  I --> J
```

| Step | Explanation |
|---|---|
| 1 | If the helper window cannot open, the black window opens |
| 2 | If Node.js is missing or old, it guides installation and continues when ready |
| 3 | If the Netlify tool is missing, it installs it automatically |
| 4 | If you are not logged in, it opens the login page |
| 5 | The home screen appears |

### Figure 2. Publishing a website

After choosing a folder, it must pass the safety check before it can be uploaded.

```mermaid
flowchart TD
  A["Publish my site"] --> B["Choose a folder"]
  B --> C{"Passes the safety check?"}
  C -->|"No"| D["Explains why and stops"]
  D --> B
  C -->|"Yes"| S{"Server features or special settings?"}
  S -->|"Yes"| T["Confirm you trust the folder"]
  T --> G
  S -->|"No"| E{"Build command present?"}
  E -->|"Yes"| K["Check what will run, then press"]
  K --> F["Install packages and build"]
  E -->|"No"| G["Choose the destination site"]
  F --> G
  G --> H["Upload as preview"]
  G --> I["Real publish"]
  H --> J["Check, then real publish"]
```

| Step | Explanation |
|---|---|
| 1 | The chosen folder is checked with the rules in [10.2](#102-when-the-helper-blocks-an-upload) |
| 2 | If `netlify.toml` has a build command, the command is shown and, after your confirmation, packages are installed and that command is run. Secret key files and file count are checked again in the built output |
| 3 | Create a new site or choose an existing one. A folder uploaded before has its site pre-selected |
| 4 | Previewing before real publish is recommended. You can also publish for real right away |

## 17. How it works: architecture

### Figure 3. Components

The helper is a small program and a screen window on your PC; internet communication is mainly done by the Netlify tool.

```mermaid
flowchart LR
  subgraph PC["My computer"]
    BAT["bat files"] --> OPEN["open_dashboard.bat"]
    OPEN --> SRV["Helper program dash_server.ps1"]
    SRV <--> UI["Helper window dashboard.html"]
    SRV --> RULE["Folder check dash_rules.ps1"]
    SRV --> MOD["Upload · manage · run dash_publish · manage · local"]
    SRV --> CLI["Netlify tool netlify-cli"]
    SRV --> SCR["INSTALL.bat / UNINSTALL.bat"]
    SRV --> MEM["Remembered sites folders.json"]
    CLI --> KEY["Login key: config.json or Credential Manager"]
  end
  subgraph NET["Internet"]
    NPM["npm registry"]
    NF["Netlify service"]
  end
  SCR -->|"when installing"| NPM
  CLI --> NF
```

| Component | What it does |
|---|---|
| bat files | Starting point. Falls back to the black-window menu if no window can open |
| `open_dashboard.bat` | Starts the helper program and waits about 30 seconds at most for it to be ready |
| `dash_server.ps1` | Accepts screen requests only on `127.0.0.1` and runs fixed jobs only, one at a time, plus one running server kept separately. Closing the window stops that server |
| `dash_publish.ps1` / `dash_manage.ps1` / `dash_local.ps1` | Upload / manage my sites / run on my computer |
| `dashboard.html` | The screen with buttons, opened as an Edge (or Chrome) app window |
| `dash_rules.ps1` | Only reads the folder and decides whether it may be uploaded |
| `read_toml.mjs` | Reads `netlify.toml` with the same parser as the netlify tool, so the tool must be installed |
| netlify-cli | Actually logs in, creates sites, uploads, manages and runs. A normal upload runs in a temporary folder; a trusted-folder upload and local runs act on the folder you chose |
| `INSTALL.bat` / `UNINSTALL.bat` | Install and removal work |
| `folders.json` | Remembers which folder went to which site (`%LOCALAPPDATA%\NetlifyOneClickKit`) |
| Login key | Stored and read by netlify-cli. The kit keeps no copy of it |

Communication not shown above: installing build packages contacts the npm registry. Installing Node.js with winget contacts winget's package source, diagnosis checks whether `api.netlify.com` (helper window) or `registry.npmjs.org` (black window) is reachable, and `INSTALL.bat` pings `registry.npmjs.org`.

### 17.1 How it works: what a button press does

1. The bat file starts the helper program, and the helper opens an Edge or Chrome window that looks like an app.
2. When you press a button, the screen sends the helper only a **fixed task name** and the values you chose.
3. The helper checks the values and runs the right program (netlify-cli, npm, winget, or the install and removal bat files).
4. It reads the result and shows it in plain words. **[자세히 보기]** (Details) shows the actual log.
5. Closing the window also ends the helper. A running job finishes first, except a **full upload, a build, or installing parts**, which stop at once.

## 18. Security and data flow

### Figure 4. Login and upload

You never type your password into the kit. You log in on Netlify's web page, and the Netlify tool does the upload.

```mermaid
sequenceDiagram
  actor U as User
  participant W as Helper window
  participant S as Helper program
  participant C as Netlify tool
  participant N as Netlify
  U->>W: Press log in
  W->>S: Request login
  S->>C: Run login
  C->>N: Ask for a login check number
  S->>U: Open the Netlify login page
  U->>N: Press Authorize
  C->>N: Check whether approved
  N-->>C: Login key
  C->>C: Save in config.json
  U->>W: Choose folder and upload
  W->>S: Request upload
  S->>S: Copy only the checked files to a temporary folder
  S->>C: Run deploy in that folder
  C->>N: Send the copies
  N-->>C: Site address
  S-->>W: Show the address
  C->>N: Command usage statistics (can be turned off)
```

| Order | What goes where |
|---|---|
| 1 | The helper window and helper program talk **only inside your PC** |
| 2 | You approve the login yourself on Netlify's web page |
| 3 | The login key stays on this PC: in `%APPDATA%\netlify\Config\config.json` after logging in from the helper window, or in Windows Credential Manager after logging in from a black window |
| 4 | When you upload, **the checked files** are sent to Netlify. For a trusted-folder project, the Netlify tool sends what it builds, plus the functions |
| 5 | netlify-cli sends **usage statistics** to Netlify by default |

### 18.1 Turning off usage statistics and error reports

netlify-cli sends the command name, duration, success or failure, Node.js and CLI versions, and a user identifier to Netlify; at login it may also send your name and email. When an error occurs it may also send an error report. There are two ways to turn this off.

| Method | What it turns off | After removing the kit |
|---|---|---|
| **Recommended:** environment variable `NETLIFY_TELEMETRY_DISABLED` = `1` | Usage statistics and error reports | Stays |
| Command `netlify --telemetry-disable` | Usage statistics | The setting is deleted, so do it again |

Create the environment variable as described in [9.1](#91-environment-variable-optional-developers-and-administrators) and restart the kit. Run the command once in Command Prompt; `Netlify telemetry has been disabled` means it worked.

```bat
netlify --telemetry-disable
```

> The environment variable was confirmed in the netlify-cli **27.33.0** code. Older releases such as 27.5.0 do not have it, so update with **[설치 · 업데이트]** (Install / Update) first.

### 18.2 Protections in the kit

| Protection | Details |
|---|---|
| Local only | The helper program listens only on a random port of `127.0.0.1` |
| One-time secret | A new random token each run; requests without it are refused |
| Screen protection | Only the intended script may run (CSP) |
| Fixed tasks only | The screen cannot make it run arbitrary commands |
| Log masking | Email addresses and tokens of the form `nf?_` are hidden in on-screen logs |
| Raw logs removed | The tool's raw output files are deleted when a job ends or is stopped |
| Minimal storage | The kit itself stores only which folder went to which site, and the practice site ID |

The kit's code has no feature that sends information to its author.

### 18.3 What you should do

- `config.json` may contain your login key **as is**. Never send it to anyone or show it on screen.
- On a shared PC, **[로그아웃]** (Log out) when you finish.
- Make sure the folder you upload has no personal data, passwords, or private material.
- When run, the kit removes the "downloaded from the internet" block **only from its own files** (the four bat files and the `lib` folder) and runs its scripts with a PowerShell execution policy bypass (`-ExecutionPolicy Bypass`). On a company PC, check with your administrator.

### 18.4 Known limits

| Limit | Details |
|---|---|
| No time limit | If the network drops, an upload, install or build can wait forever |
| Secret check | It looks at file names and types, so it **cannot find secrets written inside files** |
| Running on your computer | Other devices on the same Wi-Fi can connect, and the tool may add a line to `.gitignore` |
| Reading settings | The kit reads `netlify.toml` with the netlify tool's own parser and blocks risky settings, but it may not mirror every behavior of the tool. In particular, for a site with **`base` set on the Netlify website** the kit cannot see that value and may miss a `node_modules` inside the published folder. Settings that pack files into server functions, such as `included_files`, are not checked |
| Scope of checking | Development tests used a fake Netlify. **Login and upload with a real Netlify account have not been checked yet.** Neither have real credential storage, installation on a new PC without Node.js, or Windows 10. Start with the practice upload |

## 19. For developers and administrators: test, build, distribute

### 19.1 Tests

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\dashboard\run.ps1
```

- Where to run: the kit folder (top level).
- Run one suite: add `rules`, `server`, `launcher`, or `ui` at the end.
- Needs: Windows, Node.js 22.13 or newer, and Microsoft Edge for `ui`.
- Fake netlify-cli, npm, and winget are used, so no account or real deploy is needed. The config-file tests do use the parser of the installed netlify-cli, so it must be installed first.
- Do not run two at once (they share a job lock).
- Four old/new black-window comparisons in `launcher` run only inside a Git repository.
- To test the real netlify-cli against a fake Netlify server on your PC, add `realcli` at the end. netlify-cli must be installed; no account is needed. It takes more than 10 minutes and is not part of the default run.

Results on Windows 11, 2027-01-01:

| Suite | What it covers | Passed / failed |
|---|---|---|
| `rules` | Which folders may be uploaded | 164 / 0 |
| `server` | Helper program | 154 / 0 |
| `launcher` | bat files and black window | 21 / 0 |
| `ui` | Screens (Edge) | 86 / 0 |
| `realcli` | Real tool + fake server | 173 / 0 |

### 19.2 Build, lint, type check

There is no build step, and the repository has no `package.json`, lint, or type-check configuration. For the 2027-01-01 check, ESLint and PSScriptAnalyzer were installed temporarily and reported **0 errors** (warnings remain).

### 19.3 Distribution

- The official version is the latest one under [Releases](https://github.com/sodam-ai/Netlify-CLI_One-Click_Kit/releases) (`v1.1.0`). Its ZIP is frozen at that point; later merged changes appear first in the **repository ZIP** (Code → Download ZIP).
- There is no automatic check (CI). Tests, pull requests, merges and releases are run by a person.
- File encoding rules: `INSTALL/RUN/UNINSTALL.bat` are CP949 + CRLF, `시작하기.bat` and `lib\open_dashboard.bat` are ASCII + CRLF, `.ps1` files are UTF-8 (BOM) + CRLF. If an editor changes these, the black window can misbehave.
- Shape of the upload command: `netlify deploy --site <id> --no-build --dir <temporary folder>\site --json` (add `--functions` when there are functions, `--prod` for real publish). It runs in the temporary folder. A trusted-folder project runs `netlify deploy --site <id> --json`, adding `--dir`, `--functions`, `--no-build` or `--prod` as needed. With no `.git` folder in or above the chosen folder, it runs from the parent folder with `--cwd <chosen folder>`.

### Figure 5. How a fix reaches users (developers and administrators)

The actual order from changing the code to what users download.

```mermaid
flowchart LR
  A["Change the code"] --> B["Run the automated tests"]
  B -->|"fail"| A
  B -->|"pass"| C["Pull request"]
  C --> D["Merge into main"]
  D --> E["Included in the repository ZIP"]
  D -->|"when decided separately"| F["Publish a new version under Releases"]
```

| Step | Explanation |
|---|---|
| 1 | Change the code and run the `run.ps1` tests. If they fail, fix again |
| 2 | When they pass, open a pull request (a request to review the change) and merge it into `main` |
| 3 | After the merge, **Code → Download ZIP** includes it at once |
| 4 | A new Releases version is made by a separate decision. Until then, Releases holds the older version |

## 20. Update history

Compiled from Git commits, pull requests and releases. Click to expand. The versions published under Releases are `v1.0.0` and `v1.1.0`. `v1.1.0` contains everything from PR #6 to #14 made after `v1.0.0`.

<details open>
<summary><b>2027-01-01 · v1.1.0 — security fixes for what gets uploaded and served (PR #9 to #12)</b></summary>

- Fixed: a `publish` written elsewhere in `netlify.toml` (`[context.…]`, `[Build]`) could upload a folder that was never checked
- Fixed: a `base` setting (in the file or on the Netlify website) and dot or `node_modules` folders could carry private key files up unchecked
- Fixed: other capitals in setting names, or the `[functions."*"]` form, could upload server functions from outside the folder
- Fixed: **Run on my computer** could show files from outside the chosen folder
- Fixed: builds and installs in a network folder ran in the Windows folder
- Changed behavior: in these cases nothing is uploaded or run, and the reason is shown
- Docs: reflected in the READMEs and the guides (Korean and English, with PDF)
</details>

<details>
<summary><b>2027-01-01 · READMEs reorganized (PR #8)</b></summary>

- Reorganized the contents, explanations and diagrams of both READMEs to match the code
</details>

<details>
<summary><b>2027-01-01 · Fixes from the pre-release check (PR #7)</b></summary>

- Fixed: a newly registered account (no sites) could not make its first upload
- Fixed: after logging in from a black window the kit said you were not logged in
- Fixed: an old link record in a folder caused a new site on every upload
- Fixed: a failed removal or update was shown as done
- Fixed: `%` and `^` in a setting value were changed when saved from the black-window menu
- Fixed: the download block was also lifted from unrelated files beside the kit; raw job logs stayed in the temporary folder after closing the window
- Added: the black-window guide shows the destination site ID before a real publish
- Documents: where the login is stored; broken links in the PDFs
</details>

<details>
<summary><b>2027-01-01 · Everything from the helper window (PR #6)</b></summary>

- Added: uploading projects with server features, running on your computer (preview server, build, functions), managing sites (environment variables, deploy history, functions, logs, empty site), logging in with another account
- Fixed: the helper window could be hidden behind Edge extension "welcome" tabs
- Fixed: the deploy in the Korean black-window guide uploaded the whole chosen folder without checks. The advanced menu now warns that its deploy uploads the kit folder
- More file names now trigger the secret warning
</details>

<details>
<summary><b>2026-12-25 · v1.0.0 security fix (PR #3 to #5)</b></summary>

- Fixed: choosing a folder made by someone else could run a program inside it, or upload other files from your PC. The netlify tool no longer runs in the chosen folder, and only copies of the checked files are uploaded
- Changed behaviour: a build runs exactly the command shown on screen (no plugins, no site environment variables). Projects with server features use the advanced menu. Folders containing links are not uploaded
- If you downloaded the first ZIP published the same day, delete it and download again
</details>

<details>
<summary><b>2026-12-25 · Helper window (PR #2)</b></summary>

- Added the **helper window** that opens from the bat files (install, login, upload, list, diagnosis, removal)
- Added the folder safety check before upload
- Added automated tests (`tests\dashboard`)
- Fixed: long site names overflowing on narrow screens; a blank error when the chosen folder had a locked file
- Documents: rewrote the READMEs, added screenshots, removed the two README PDFs (their content no longer matched)
- Documents: corrected cost and license wording in both manuals and added how to turn off statistics; fixed the Node.js version hint in the text-menu self-check to 22.13
</details>

<details>
<summary><b>2026-06-19 · Korean guide and documents</b> (commits 21ad393, 0c816e4, f50bd70, PR #1)</summary>

- Added the Korean guide `시작하기.bat` and `lib\start.ps1`
- Install without administrator rights
- Safer deploy (preview and real publish separated), added the practice page
- Added Korean and English manuals (MD, PDF) and NOTICE
- Added `.gitattributes` to fix line endings
</details>

<details>
<summary><b>2026-05-31 · First release</b> (commits 99f5f5e, 89f84ff, 627b20b)</summary>

- Added `INSTALL.bat`, `RUN.bat`, `UNINSTALL.bat`
- Added README (Korean and English), LICENSE (Apache 2.0), `.gitignore`
</details>

## 21. Legal, copyright, license, commercial use

> **This is general information and is not guaranteed to have legal effect. You are responsible for your use; consult a lawyer before important commercial decisions.**

### 21.1 License of this kit

- **Apache License, Version 2.0** (SPDX: `Apache-2.0`)
- **Copyright 2026 SoDam AI Studio**
- Full text: [LICENSE](./LICENSE) · Notices: [NOTICE](./NOTICE) · Official: <https://www.apache.org/licenses/LICENSE-2.0>
- **Covers:** code, documents, the helper window screen and icon, the practice page, test files, and README screenshots made by SoDam AI Studio.
- **Rights status:** this is not a fork, and the commit history shows no outside contributors. Code and documents were written with help from an AI tool (Claude Code), as marked in the commit history. How far copyright protects AI-generated parts **needs legal confirmation**.
- **Does not cover:** the third-party programs, services, fonts, and trademarks in 21.3 and 21.6, and the websites you upload.

### 21.2 What you may do and what you must keep

| May I | Answer |
|---|---|
| Use it personally or at work | Yes |
| Modify, copy, fork | Yes |
| Redistribute, sell, use commercially | Yes (if you meet the conditions below) |
| Publish my modified source | Not required |
| Use the name "Netlify" or "SoDam AI Studio" as my brand | No. No trademark rights are granted |

When redistributing (LICENSE section 4):

1. Include a copy of LICENSE.
2. Mark the files you changed.
3. Keep the original copyright, patent, trademark, and attribution notices.
4. Pass on the notices in NOTICE.

Also: a patent license from contributors is included and ends if you sue over patents in this software (section 3). There is **no warranty** (section 7) and liability is limited (section 8).

**Simple example:** a company may modify this kit's screen and deliver it to a client, as long as LICENSE and NOTICE are included and changed files are marked. It may not advertise it as an "official Netlify tool".

### 21.3 Third-party programs and services

The items below are **not included** in the kit. Your PC downloads them from their official sources when you run it, or uses what is already there. Each has its own terms.

| Name | Rights holder | License or terms | Source |
|---|---|---|---|
| netlify-cli | Netlify, Inc. | MIT | <https://github.com/netlify/cli> |
| Node.js | Node.js contributors | Its own LICENSE (MIT-style permission; bundled parts have their own terms) | <https://github.com/nodejs/node/blob/main/LICENSE> |
| npm | npm, Inc. and others | Artistic License 2.0 | <https://github.com/npm/cli/blob/latest/LICENSE> |
| winget | Microsoft | MIT | <https://github.com/microsoft/winget-cli/blob/master/LICENSE> |
| Edge / Chrome, PowerShell 5.1 | Microsoft / Google | Each product's terms | Windows or each distributor |
| Netlify service | Netlify, Inc. | Terms in 21.4 | <https://www.netlify.com> |

- Sub-packages installed with netlify-cli: on 2027-01-01 the licenses declared by the **846** packages of a netlify-cli 27.33.0 installation were counted automatically (this is not a legal review). MIT 712 · ISC 42 · Apache-2.0 36 · BSD 2/3-clause 27 · BlueOak 14 · other 15.
- Those that need a closer look: `@img/sharp-win32-x64` and `@img/sharp-wasm32` (include LGPL-3.0-or-later), `postcss-values-parser` (MPL-2.0), `@netlify/redirect-matcher` (declares `UNLICENSED`), `callsite` and `precond` (no license declared).
- The kit **does not bundle** these packages. If you redistribute the installed result (`node_modules`), check and follow each license.
- **Fonts:** the helper window uses fonts already on your PC (Segoe UI, Malgun Gothic). The manual PDFs in the folder contain parts of these fonts and of Consolas. All three fonts are marked "editable embedding". The [Microsoft font FAQ](https://learn.microsoft.com/typography/fonts/font-faq) allows embedding them in documents according to that mark and says there are generally no special restrictions on distributing such documents (except documents made with software licensed only for home, student, or non-commercial use). **You may not extract or separately distribute the font files.**
- The screenshots are of this kit's own screens with made-up data.

### 21.4 When you use the Netlify service

The kit's license does not give you the right to use the Netlify service. Creating an account or using the service means agreeing to:

- [Self-Serve Subscription Agreement](https://www.netlify.com/pdf/self-serve-subscription-agreement.pdf) (revision of 2026-12-11)
- [Acceptable Use Policy](https://www.netlify.com/legal/acceptable-use-policy/) (revised 2026-11-04)
- [Privacy Statement](https://www.netlify.com/privacy/) (revised 2026-12-17)

Key points checked on 2027-01-01:

| Item | Details |
|---|---|
| Age | At least 13. May be higher in your country, and some AI features may be limited to 18 and over |
| Commercial use | Building and hosting your own or a client's site is allowed. Reselling Netlify itself as a hosting product is not |
| Rights to uploaded content | Yours. Netlify receives permission to use it for providing, securing, supporting and customizing the service, improving it with anonymized statistics, complying with law and the like, and states it will not use your content to train AI without your opt-in |
| Forbidden content | Unlawful, rights-infringing, privacy-violating, malware, spam, impersonation, fraud, file storage or media streaming unrelated to a site, handling card numbers yourself (use a payment provider's own payment form), storing health data without a separate agreement, etc. |
| Free plan | No warranty or service level commitment; Netlify may suspend or remove sites, or change the free tier, **at any time, even without notice** (it says it will try to give advance notice before removing a site where practical) |
| Backups | Your responsibility |
| Governing law and courts | Law of California, USA; courts in San Francisco County |

### 21.5 Responsibility for what you upload

- Upload only text, photos, music, fonts, and video **you have the right to use**. Free to download does not mean free to use.
- Material showing people's faces may require their consent.
- Features that collect visitor information (such as a contact form) can create data protection duties.
- If you operate in Korea, check the [Copyright Act](https://www.law.go.kr/법령/저작권법), the [Personal Information Protection Act](https://www.law.go.kr/법령/개인정보보호법), the [Trademark Act](https://www.law.go.kr/법령/상표법), and others (official texts are in Korean).

### 21.6 Trademarks

- **Netlify** is a trademark of Netlify, Inc. **Node.js** is a trademark of the OpenJS Foundation. Windows, Edge, Chrome, and other names belong to their owners.
- This kit has no affiliation, sponsorship, or endorsement from any of them.
- How far you may use the "Netlify" name or logo in a product name or advertising **needs to be confirmed**. The [Netlify brand page](https://www.netlify.com/press/) and [brand guidelines](https://www.netlify.com/pdf/netlify-brand-guidelines.pdf) say not to alter the logo and to follow the usage rules. On 2027-01-01 neither said whether another product may use "Netlify" in its **name**. Ask Netlify if needed.

### 21.7 No warranty

This kit is provided **AS IS** without any warranty. Deploy results, charges, data loss, and the like are your responsibility. Check your content before a real publish.

## 22. If a diagram shows only as text

The five figures in sections 16 to 19 are written in **Mermaid**.

- **Checked environment:** all five figures (Korean and English) were drawn with Mermaid 11.17.2 in Microsoft Edge on Windows (2027-01-01). All five also drew on the GitHub page. Other editors have not been checked.

- GitHub [officially supports](https://docs.github.com/en/get-started/writing-on-github/working-with-advanced-formatting/creating-diagrams) Mermaid inside Markdown.
- Some editors and viewers show the raw text, such as `flowchart TD`. In that case, view it on the GitHub page or use an editor that supports Mermaid.
- Even without the figures, the **table** under each one gives the same information.
