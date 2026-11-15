<div align="center">

# Zaytona — End-to-End QA Report

**Flutter app (`frontend` @ `04350cb`) · Flask API (`backend` @ `fdd14c7`) · Render + Supabase production**

![Scope](https://img.shields.io/badge/scope-end--to--end-0D0050?style=flat-square)
![Roles](https://img.shields.io/badge/roles-individual%20·%20admin%20·%20member-FF4924?style=flat-square)
![Env](https://img.shields.io/badge/environment-production-FF4924?style=flat-square)
![Date](https://img.shields.io/badge/run-2026--11--03-0D0050?style=flat-square)

</div>

---

## Contents

1. [Executive summary](#1-executive-summary)
2. [Scope, environment and method](#2-scope-environment-and-method)
3. [Feature readiness](#3-feature-readiness)
4. [Findings](#4-findings)
5. [Performance](#5-performance)
6. [Real-time (Socket.IO)](#6-real-time-socketio)
7. [UI / UX review](#7-ui--ux-review)
8. [Business-logic review](#8-business-logic-review)
9. [Data integrity (database)](#9-data-integrity-database)
10. [Security](#10-security)
11. [Manual end-to-end test plan](#11-manual-end-to-end-test-plan)
12. [Logs and evidence](#12-logs-and-evidence)
13. [Re-running the automated suite](#13-re-running-the-automated-suite)
14. [Appendix — automated test results](#14-appendix--automated-test-results)

## 1. Executive summary

**Verdict: the core collection loop works, but three production problems make the household experience unreliable today — push notifications are never delivered (F-01), live sync silently stops after the app has been away for 15 minutes (F-02), and the backend sleeps and takes 43–73 s to answer the first request (F-05).** All three are configuration or small client changes; none needs a redesign.

| Measure | Result |
|---|---|
| Automated API cases (both accounts, all roles) | **129 / 143 passed** — every failure maps to a finding |
| Socket.IO delivery checks (right user gets it, wrong user doesn't) | **31 / 31 passed** · p50 **211 ms** from request to the other device |
| Database integrity checks | **4 / 7 passed** (F-13, F-16, F-01) |
| UI cases on emulators (Arabic, RTL) | **35 run** — 21 pass · 6 pass with issues · 8 fail |
| Warm API latency (13 endpoints, 15 samples each) | p50 **150–183 ms**, p95 ≤ 245 ms |
| Cold start after idle | **43.0 s** and **73.5 s** |
| Findings | **40** — 2 Critical · 7 High · 17 Medium · 14 Low |
| Where the fixes land | **17** backend only · **14** frontend only · **9** both — per-branch lists in [§4.5](#45-findings-by-layer-and-feature) |

```mermaid
pie showData
    title Automated API cases (143)
    "Passed" : 129
    "Failed (all are findings)" : 14
```

```mermaid
pie showData
    title UI cases on device (35)
    "Pass" : 21
    "Pass with issues" : 6
    "Fail" : 8
```

### 1.1 Fix first

| Priority | Finding | Effort |
|---|---|---|
| 1 | **F-01** set `FIREBASE_CREDENTIALS_JSON` on Render (the value already exists under `FIREBASE`) | minutes |
| 2 | **F-03** register the device for push right after OTP verification | one line |
| 3 | **F-02** refresh the token before the socket handshake, retry on `connect_error`, reload screens after reconnect | small (§6.4) |
| 4 | **F-05 / F-06** paid Render instance or keep-alive; `psycogreen` so the eventlet worker is not blocked by every query | small |
| 5 | **F-04 / F-40** close the create/join sheets on success; guard `emit` after `close` | small |
| 6 | **F-07** stop rewriting Arabic text on save | small (+ data repair) |
| 7 | **F-10, F-12–F-16** list counts, merge rule, trip state checks, bulk delete scope, history FK | small–medium |
| 8 | **F-09** run the reminder and retention jobs (Redis + worker, or Render cron) | medium |

### 1.2 What works well

- Phone/OTP login and sign-up, phone normalisation (`05…`, `9665…`, `+9665…`), refresh tokens, and authorisation (members vs admin vs outsiders: every forbidden action returned 403/404).
- Group lifecycle: create, invite code (case-insensitive), join, rename, transfer admin, remove member, leave, delete — and the database is left with **no orphan rows** after deleting a group with lists, trips, history and recipes.
- Buyer lock during a trip (only the buyer can tick), bought items moving into trip history, unbought items staying on the list.
- Real-time fan-out: every event reached the right users in ~0.2 s; private `trip.asked` did not leak to the sender, and a removed member stopped receiving the group's events immediately.
- Arabic-first UI: RTL layout, Arabic copy, aisle grouping, runtime switch to English with a correct LTR mirror.

## 2. Scope, environment and method

### 2.1 System under test

```mermaid
flowchart LR
    subgraph Devices["Android emulators (Pixel 6a, API 37)"]
        A["Device A<br/>account +966555455544<br/>admin / individual"]
        B["Device B<br/>account +966555455545<br/>member"]
    end
    subgraph Render["Render — zaytona-app.onrender.com (free tier)"]
        G["gunicorn -w 1<br/>eventlet worker"]
        F["Flask-RESTX /api/v1"]
        S["Flask-SocketIO<br/>rooms group:* / user:*"]
        G --> F
        G --> S
    end
    subgraph Supabase
        DB[("Postgres<br/>13 tables, RLS on")]
        ST[("Storage<br/>avatars · item-images")]
    end
    AU["Authentica<br/>OTP"]
    FCM["Firebase Cloud<br/>Messaging"]
    CEL["Celery beat/worker<br/>(not deployed)"]
    A -- "HTTPS (Dio + JWT)" --> F
    B -- "HTTPS (Dio + JWT)" --> F
    A -. "WebSocket" .-> S
    B -. "WebSocket" .-> S
    F --> DB
    F --> ST
    F --> AU
    F -. "push (not configured)" .-> FCM
    CEL -. "reminders / retention" .-> DB
```

| Layer | Version / setting |
|---|---|
| Mobile app | `frontend` branch, commit `04350cb` ("new baseURL"), Flutter 3.44.4 / Dart 3.12.2, **debug** APK (Dio request/response logging enabled) |
| Backend | `backend` branch, commit `fdd14c7`, Python 3.12, Flask 3.0.3, Flask-SocketIO 5.3.5, eventlet 0.34.3, `gunicorn --worker-class eventlet -w 1` |
| Hosting | Render web service `zaytona-app` (free instance — sleeps when idle) |
| Database | Supabase Postgres via pooler (port 6543), row-level security enabled on all 13 tables |
| Devices | 2 × Android emulator Pixel 6a, Android API 37, 1080×2400, locale `ar`, timezone `Asia/Riyadh`, software rendering (`-gpu swiftshader_indirect`) |
| Test accounts | A `+966555455544` (personal group "hi hhh"), B `+966555455545` ("Test 45"); OTP bypass code `4444` |

### 2.2 Method

| Track | What was done | Evidence |
|---|---|---|
| Static review | Full read of the API (≈6.8 k lines: routes, facade, repositories, models, sockets, tasks) and of the app's networking, auth, real-time, groups, lists, items, trips and history code (≈16.5 k lines) | file/line references in each finding |
| Database | Read-only inspection of the live schema: columns, foreign keys and their `ON DELETE` rules, indexes, RLS, row counts; read-only `select` checks after each API step | `qa/results/db_checks.json` |
| API end-to-end | Scripted suite against production with both accounts and every role, including negative and authorisation cases | `qa/scripts/e2e_api.py`, `qa/logs/api_log.txt` |
| Real-time | Two live Socket.IO clients per run; every mutation is followed by a check that the right event reaches the right user (and does **not** reach the wrong one); latency measured from request send | `qa/results/socket_latency.json` |
| UI end-to-end | Driven on the emulators through `adb` (tap / type / UI-tree dump), screenshot after every step, app logs captured with `logcat` | `qa/screenshots/`, `qa/logs/flutter_*.log` |
| Performance | Cold start, warm latency per endpoint (15 samples), concurrency bursts (5/10/20), socket handshake and event fan-out (100 events), device-side latency parsed from app logs | `qa/results/perf.json` |

> **Note on Render logs.** Render's log stream is not reachable without dashboard access, so server-side evidence in this report comes from API responses, socket events and database state. Section 12 lists the exact Render log lines to look for when re-running the manual plan.

> **Note on the emulator GPU.** With the default host-GPU mode, the app's renderer (Impeller on OpenGL ES) stopped producing frames shortly after the soft keyboard opened, while the Dart side kept running (requests were still sent). This is an emulator/driver issue on this machine, not an app defect; all UI tests were therefore run with `-gpu swiftshader_indirect`.

## 3. Feature readiness

✅ works end-to-end · ⚠️ works with defects · ❌ does not work in production · — not built

| Feature (user story) | Backend API | App UI | Real-time | Verdict | Findings |
|---|---|---|---|---|---|
| Sign up (US-01) | ✅ | ✅ | — | ⚠️ | F-07, F-26 |
| Log in by phone / email (US-02) | ✅ | ✅ | — | ✅ | F-29 |
| OTP verify / resend (US-36) | ✅ | ⚠️ | — | ⚠️ | F-19, F-08, F-24 |
| Profile, avatar, language (US-03) | ✅ | ✅ | — | ⚠️ | F-28, F-33, F-34 |
| Personal group + 5-list cap (US-13) | ✅ | ✅ | — | ⚠️ | F-21 (API only) |
| Create group (US-04) | ✅ | ⚠️ | — | ⚠️ | F-04 |
| Join by invite code (US-05) | ✅ | ⚠️ | ✅ | ⚠️ | F-04, F-40 |
| My groups / switcher (US-06) | ✅ | ✅ | ✅ | ⚠️ | F-27, F-32 |
| Group detail, members, remove member (US-07/08) | ✅ | ✅ | ✅ | ✅ | — |
| Edit group, transfer admin (US-09/10) | ✅ | ✅ | ✅ | ✅ | F-07 |
| Lists: create, rename, colour, delete (US-11/13/14) | ✅ | ✅ | ✅ | ⚠️ | F-07, F-10 |
| Add / edit / delete items, photo, urgent (US-16/21/22) | ✅ | ✅ | ✅ | ⚠️ | F-07, F-20, F-30 |
| Duplicate warning (US-25) | ⚠️ | ✅ | ✅ | ⚠️ | F-12 |
| Clear list (US-23) | ⚠️ | ✅ | ✅ | ⚠️ | F-15, F-35 |
| Buying view by aisle (US-26) | ✅ | ✅ | ✅ | ✅ | F-29 |
| Assign buyer / trip lock (US-38) | ⚠️ | ⚠️ | ✅ | ⚠️ | F-13, F-14, F-17 |
| Finish trip (US-15) | ✅ | ✅ | ✅ | ✅ | F-10 |
| Activity log (US-28) | ⚠️ | ✅ | ✅ | ⚠️ | F-11, F-16 |
| Trip history (US-29) | ⚠️ | ✅ | ✅ | ⚠️ | F-11, F-14, F-15 |
| Buyer alerts: assign, heading out, ask, remind (US-31/32) | ⚠️ | ⚠️ | ⚠️ | ❌ | F-01, F-03, F-18 |
| 12-hour reminders, 7-day retention | ⚠️ | — | — | ❌ | F-09 |
| Live sync between family members | ✅ | ⚠️ | ⚠️ | ⚠️ | F-02 |
| Recipes (US-33…37) | ⚠️ | — | ✅ | — | F-22, F-23 |

## 4. Findings

Severity scale: **Critical** — a core promise of the product does not work in production · **High** — users lose data, get stuck, or a feature fails for a common path · **Medium** — wrong behaviour on a specific path, or a rule that can be bypassed · **Low** — polish, wording, consistency.

Status: ✅ reproduced end-to-end · 🔬 confirmed on the live database / protocol · 📖 confirmed by code review (not executed because it is destructive or has no UI).

### 4.1 Summary table

| ID | Severity | Feature | Layer | Finding | Status |
|---|---|---|---|---|---|
| F-01 | Critical | Notifications & reminders | Backend | No push notification is ever delivered in production; the API still answers "Notification sent successfully" | ✅ |
| F-02 | Critical | Real-time sync | Both | Live updates silently stop after the app has been away > 15 min (socket reconnects with an expired token) | ✅ 🔬 |
| F-03 | High | Notifications & reminders | Frontend | After log-in or sign-up the device is not registered for push until the app is restarted | ✅ |
| F-04 | High | Groups | Frontend | "Create group" and "Join group" sheets stay open after success → users tap again → duplicate group / "Already a member" error | ✅ |
| F-05 | High | Platform & cross-cutting | Both | First request after idle takes 43–73 s (free instance sleeping); the app times out after 30 s and shows a network error | ✅ |
| F-06 | High | Platform & cross-cutting | Backend | All requests and socket traffic are processed one at a time (psycopg2 blocks the single eventlet worker) | ✅ |
| F-07 | High | Localization (Arabic, RTL, dates) | Backend | Arabic text is rewritten on save (`ة→ه`, `أ/إ/آ→ا`, `ى→ي`) in names of people, groups, lists, items and recipes | ✅ |
| F-08 | High | Authentication & onboarding | Backend | Documented test account B is not on the production OTP whitelist — each login sends a real, paid OTP | ✅ |
| F-09 | High | Notifications & reminders | Backend | 12-hour list reminders and 7-day history retention never run (no Celery broker / worker deployed) | 📖 |
| F-10 | Medium | Shopping lists | Both | List cards count items that already moved to trip history (e.g. card "3 items", list shows 2) | ✅ |
| F-11 | Medium | Localization (Arabic, RTL, dates) | Frontend | All dates/times are shown in UTC (3 h behind Riyadh); items created after midnight show yesterday | ✅ |
| F-12 | Medium | Items & catalog | Both | Adding an item that already exists merges silently and drops the second member's brand, note and urgency | ✅ |
| F-13 | Medium | Trips & buying | Backend | Any member can close another member's active trip through `PATCH /lists/{id}/complete` | ✅ |
| F-14 | Medium | Trips & buying | Backend | Trip actions don't check the trip's state — cancelling a *completed* trip erases it from history | ✅ |
| F-15 | Medium | Shopping lists | Backend | "Clear list" also deletes the items stored in trip history | ✅ |
| F-16 | Medium | History | Backend | Deleting an item deletes its whole history (DB rule `ON DELETE CASCADE`, model says `SET NULL`) | ✅ 🔬 |
| F-17 | Medium | Trips & buying | Both | No way in the app to cancel a trip or change the buyer — a wrong assignment locks ticking for everyone else | 📖 |
| F-18 | Medium | Notifications & reminders | Frontend | "I'm heading out" and "ask members" events reach the app but are never shown — they rely on push only (F-01) | 📖 |
| F-19 | Medium | Authentication & onboarding | Frontend | OTP boxes reject paste / SMS autofill (each box holds 1 char); an incomplete code is sent to the server | ✅ |
| F-20 | Medium | Platform & cross-cutting | Backend | Ordinary text is rejected as "disallowed characters": `;`, `--`, phrases like "select … from …" | ✅ |
| F-21 | Medium | Groups | Backend | Leaving your personal group deletes it with all its lists (API path; the app hides the button) | 📖 |
| F-22 | Medium | Recipes | Backend | 500 instead of 4xx: admin recipe removal, recipe reads by non-members / bad ids, malformed catalog `item_id` on add item | ✅ |
| F-23 | Medium | Recipes | Frontend | Recipes (US-33…37) exist only in the API — the app has no recipe screens although the README lists the feature | 📖 |
| F-24 | Medium | Authentication & onboarding | Backend | OTP bypass active in production with a fixed code; no rate limit on OTP-sending endpoints | 📖 |
| F-25 | Medium | Platform & cross-cutting | Both | A GitHub personal access token is stored in plain text in a local repository's remote URL | 🔬 |
| F-40 | Medium | Groups | Frontend | After joining a group the group page can stay on the loading spinner: `GetGroupCubit` emits after it was closed (`Bad state: Cannot emit new states after calling close`) | ✅ |
| F-26 | Low | Localization (Arabic, RTL, dates) | Both | Server error messages appear in English inside the Arabic UI ("Phone already registered", "Invalid invite code") | ✅ |
| F-27 | Low | Localization (Arabic, RTL, dates) | Frontend | Arabic plural forms are wrong ("2 عنصر", "3 عنصر", "1 أفراد", "2 أفراد") | ✅ |
| F-28 | Low | Localization (Arabic, RTL, dates) | Frontend | Phone number renders as `966555455544+` in the Arabic account screen | ✅ |
| F-29 | Low | Localization (Arabic, RTL, dates) | Frontend | Untranslated strings in Arabic mode: units (`pcs`), trip badge `items 2`; OTP subtitle always says "via WhatsApp" | ✅ |
| F-30 | Low | Items & catalog | Frontend | "Manual add" button covers the last row of the catalog grid | ✅ |
| F-31 | Low | Authentication & onboarding | Frontend | Notification permission is requested before the first screen; a "Welcome to Zaytona" notification is posted on every cold start | ✅ |
| F-32 | Low | Groups | Backend | Group list has no defined order — new groups appear at the bottom of the drawer | ✅ |
| F-33 | Low | Profile & settings | Frontend | Log out happens on one tap with no confirmation; last name and avatar of the previous user stay in secure storage | ✅ |
| F-34 | Low | Profile & settings | Both | Avatar URL saved with a trailing `?` (differs from the catalogue URL); activity-log rows show an empty avatar | ✅ |
| F-35 | Low | History | Both | The documented time-limited "Undo" for bulk delete is not implemented (fields exist, never written) | 📖 |
| F-36 | Low | Groups | Frontend | The app re-fetches group detail repeatedly (17 × `GET /groups/{id}` in one short session) | ✅ |
| F-37 | Low | Items & catalog | Backend | Item photo upload trusts the client's MIME type (no content sniffing) before storing in a public bucket | 📖 |
| F-38 | Low | Platform & cross-cutting | Backend | Non-standard status `209` for duplicates; recipe routes live under `/api/v1/recipes/…` (not where the docs say); Swagger lists trip routes as `//lists/…` | 🔬 |
| F-39 | Low | Platform & cross-cutting | Backend | Missing indexes on hot paths (`list_actions.list_item_id`, `user_devices.fcm_token`, `trips(list_id, status)`) | 🔬 |

```mermaid
pie showData
    title Findings by severity
    "Critical" : 2
    "High" : 7
    "Medium" : 17
    "Low" : 14
```

### 4.2 Details — Critical and High

#### F-01 · Critical · No push notification is ever delivered

- **Where:** `app/config.py` reads `FIREBASE_CREDENTIALS_JSON`; the Render environment defines the credentials under the name `FIREBASE`. `FirebaseProvider._ensure_initialized()` therefore raises on every send, and every caller (`_push_to_user`, heading-out, ask, new-item-during-trip) catches the error and continues.
- **Evidence:** a deliberately invalid FCM token was registered for account A and `POST /lists/{id}/notifications/remind-me` was called. Response: `200 {"message": "Notification sent successfully"}` in 165 ms, yet the invalid token was **not** pruned (FCM would reject it and the backend deletes rejected tokens). A 25-character `smoke-test-…` token registered on 2026-08-29 is also still present — no push has reached FCM since at least then. Re-checked after the pause: same result.
- **Impact:** buyer assignment, "I'm heading out", "ask members", reminders and "item added during trip" alerts never reach anyone. US-31/US-32 do not work in production.
- **Fix:** rename the Render variable to `FIREBASE_CREDENTIALS_JSON` (or read both names), and return `notified_devices`/a warning instead of a success message when nothing was sent.

#### F-02 · Critical · Live updates stop after 15 minutes away

- **Where:** `mobile/lib/core/realtime/socket_service.dart` → `connect()` reads the stored access token and passes it in the handshake. Access tokens live 15 min (`JWT_ACCESS_EXPIRES_SECONDS`). The token is refreshed only when a REST call returns 401 — never before the socket connects. `connect()` runs at cold start and on every app resume; there is no `onConnectError`, no retry with a fresh token, and no re-sync after reconnect.
- **Evidence:** a 15-min-old access token was replayed: `GET /auth/me → 401 Token expired` (the app recovers from this via its refresh interceptor) but the Socket.IO handshake was **rejected** ("One or more namespaces failed to connect"). On device A, after the app came back from a long background stint: account B created a list in a shared group at 12:47:03 → **not shown** on A; app backgrounded and resumed (REST had refreshed the token meanwhile) → B's second list at 12:47:41 → **still not shown**. After a force-stop and cold start the third list (12:49:07) appeared within 6 s, and a later resume with a healthy socket also worked (12:49:51). Once a handshake has been rejected, the app does not recover until it is restarted (screenshots `A51`–`A54`).
- **Impact:** after a user returns to the app later in the day, items added by family members do not appear until the app is restarted or backgrounded again after some REST call refreshed the token — silently.
- **Fix:** see §6.4 (refresh before handshake, refresh-and-retry on `connect_error`, re-load on reconnect; server returns a reason with `ConnectionRefusedError`).

```mermaid
sequenceDiagram
    autonumber
    participant App
    participant API as Flask API
    participant WS as Socket.IO
    Note over App: token issued 09:00 (valid 15 min)
    App->>App: user returns 09:40 → resume
    App->>WS: connect(auth: token@09:00)
    WS-->>App: connect_error (expired) — no handler
    App->>API: GET /groups (token@09:00)
    API-->>App: 401 Token expired
    App->>API: POST /auth/refresh
    API-->>App: new access token (REST works again)
    Note over App,WS: socket is never retried → no live updates for the session
```

#### F-03 · High · Device not registered for push after log-in

- **Where:** `PushNotificationService.registerCurrentDevice()` is called only from `main.dart` (cold start with a stored token). The OTP success handler (`otp_page.dart`) connects the socket and navigates, but does not register the device. Logout correctly calls `DELETE /devices/{token}`.
- **Evidence:** on device A: log out → `DELETE /devices/dkBTMmLe…` → log in again → requests were `login, otp/verify, groups, groups/{id}, lists` — **no `POST /devices`**. Database afterwards: the device's token is absent from `user_devices`.
- **Impact:** every new user (sign-up) and every user who logs out and back in receives no push notifications until they kill and reopen the app.
- **Fix:** call `registerCurrentDevice()` in the `OtpVerified` branch next to `SocketService.connect()`.

#### F-04 · High · Creating a group creates duplicates

- **Where:** `create_group_sheet.dart` — on `CreateGroupSuccess` it calls `context.go('/groups/<id>')` but never pops the bottom sheet opened from the drawer.
- **Evidence:** one tap on "إنشاء المجموعة" → `POST /groups 201` (group `1e0d3385…`) and the app fetched the new group, but the sheet stayed on screen unchanged. A second tap → `POST /groups 201` (group `2b1d7196…`). Both appeared in the drawer as "QA UI Family". (Screenshots `A41`–`A44`.) The join sheet has the same defect: account B joined with code `m1pzjv` → `POST /groups/join 200`, the sheet stayed open, a second tap showed "Already a member of this group" (`B05`–`B07`).
- **Fix:** `Navigator.of(context).pop()` before navigating in both `create_group_sheet.dart` and `join_group_sheet.dart`; keep the button disabled until navigation completes.

#### F-05 · High · Cold start of 43–73 seconds

- **Evidence:** first request after idle: **42.96 s** (`GET /categories/`, 2026-11-02 21:17 UTC) and **73.5 s** (`POST /auth/otp/verify`, 2026-11-03 12:29 UTC); the following requests took 0.42 s. The app's requests time out after 30 s (`connectTimeout` / `receiveTimeout`) and a timeout is not retried, so the first request of the day waits 30 s and then shows a network error; trying again works once the instance is awake.
- **Fix:** a paid Render instance (no spin-down), or a scheduled keep-alive ping; show a "waking up the server" state instead of a generic error.

#### F-06 · High · Requests are processed one at a time

- **Where:** `psycopg2` is a C driver; `eventlet.monkey_patch()` cannot make its socket calls cooperative (that needs `psycogreen`). With one eventlet worker, each database call blocks every other request and every socket emit.
- **Evidence:** concurrent `GET /groups/{id}/lists`: 5 parallel → p50 525 ms, 10 → 782 ms, 20 → **1 345 ms** (single request: 175 ms). Latency grows linearly with concurrency — the signature of serial processing.
- **Fix:** `psycogreen.eventlet.patch_psycopg()` at start-up (one line), or more workers + `SOCKETIO_MESSAGE_QUEUE_URL` (Redis).

#### F-07 · High · Arabic text is changed when saved

- **Where:** `app/utils/validators.py` → `require_text()` → `normalize_if_arabic()`; `pyarabic.araby.normalize` does not exist, so the manual fallback rewrites `أ إ آ ٱ → ا`, `ة → ه`, `ى → ي` and strips diacritics. It runs on every stored name (`users.first_name/last_name`, `groups.name`, `shopping_lists.name`, `list_items.name/notes`, `items.name`, `recipes.name`).
- **Evidence:** API run: group name sent `عائلة الاختبار` → stored `عائله الاختبار`; list `قائمة الشهر` → `قائمه الشهر`; item `قهوة` → `قهوه`. Unit check: `فاطمة → فاطمه`, `مستشفى → مستشفي`, `إسماعيل → اسماعيل`. Existing production data already shows the rewritten form.
- **Impact:** in an Arabic-first product, users see their own names and family members' names misspelled (`فاطمة → فاطمه`), and every item name ending in ة changes (`قهوة → قهوه`).
- **Fix:** store what the user typed; keep a separate normalised column (or normalise only the search query and an index expression) for matching.

#### F-08 · High · Test account B is not whitelisted in production

- **Evidence:** `POST /auth/login {+966555455545}` → `otp_method: "sms"` (a real Authentica OTP was dispatched — twice during this QA run), and `POST /auth/otp/verify {token: 4444}` → `422 Failed to verify OTP`. Account A → `otp_method: "dev-bypass"`. The running service uses the code default (`+966555455544` only); `DEV_OTP_WHITELIST_PHONES` is not set on Render. After the variable was set and the service redeployed, the free probe (`/auth/otp/verify` with `4444`, which never sends an OTP) returned `200` at 12:34:25 UTC and the two-user suite ran.
- **Fix:** set `DEV_OTP_WHITELIST_PHONES=+966555455544,+966555455545` and redeploy.

#### F-09 · High · Reminder and retention jobs never run

- **Where:** `app/tasks/reminders.py` (every 15 min, 12-h list reminders) and `app/tasks/retention.py` (daily, 7-day history/trip retention) are Celery beat tasks. The Procfile starts only `web`; no Redis broker (`CELERY_BROKER_URL`) is configured on Render.
- **Impact:** the 12-hour "list still has items" reminder (and its `reminders_enabled` setting in the app) has no effect; completed trips and history are never purged — the "7-day history" rule does not hold.
- **Fix:** add a Render Redis + background worker (`celery -A make_celery worker -B`), or replace both jobs with Render Cron Jobs calling small management commands.

### 4.3 Details — Medium

| ID | Where | Evidence | Suggested fix |
|---|---|---|---|
| F-10 | `ItemRepository.counts_for_lists` counts every row of the list; the list screen shows only `trip_id IS NULL` rows | Personal list "hhh": card **3**, screen **2** (1 row belongs to a past trip). After finishing a 2-item trip on "QA UI List" the card still said **2** while the list was empty (screenshots `A30`, `A31`) | add `ListItem.trip_id.is_(None)` to the counts query |
| F-11 | `DateTime.tryParse(...)` on `+00:00` timestamps keeps them in UTC; the app never calls `.toLocal()` (0 occurrences) | Device clock Tue 3 Nov 00:43 (Riyadh); new list shows "2 نوفمبر 2026" (`A30`), trip card "2 نوفمبر" (`A34`) | `.toLocal()` at parse time in the entity factories |
| F-12 | `ItemFacadeMixin.add_list_item` merges same name + unit into the existing row with `quantity += n`, ignoring the new brand / notes / urgency | Member B added `Milk 2 L (Almarai)`; admin A then added `milk 1 L, brand Nadec, note "low fat", urgent` → `209`, same row: quantity 3, brand `Almarai`, note `null`, urgent `false` (API case I02). Importing a recipe does **not** merge at all (2 separate "Chicken" rows, case R07) — two different duplicate rules | keep the warning non-blocking as documented (US-25) and let the user choose "merge" or "add separately"; when merging, keep the stronger urgency and append the note |
| F-13 | `ListFacadeMixin.complete_list` only requires membership and adopts the active trip, while `complete_trip` is buyer-only | B was assigned buyer of "QA Lock Test"; A (not the buyer) called `PATCH /lists/{id}/complete` → `200`; B's trip status became `completed` (cases T23, DB04) | in `complete_list`, refuse (403/409) when an active trip belongs to someone else |
| F-14 | `cancel_trip`, `complete_trip`, `announce_heading_out`, `ask_trip_group` never check `trip.status` | Completed trip → `PATCH /trips/{id}/cancel` → `200`; `GET /lists/{id}/trips` went from 1 trip to **0** (T19, T20). Cancelling twice → `200` (C03); heading-out on a cancelled trip → `200` (C04) | allow these only when `status == "active"`; otherwise 409 |
| F-15 | `ItemRepository.bulk_delete_by_list` deletes every row of the list, including rows claimed by completed trips | Trip 3 held 1 item; "clear list" answered `Deleted 4 items` for a list showing 2; the trip then held **0** items (T28, T29) | delete only `trip_id IS NULL` rows |
| F-16 | Live FK `list_actions_list_item_id_fkey … ON DELETE CASCADE`; the model declares `ondelete="SET NULL"` and its docstring promises "the log outlives the item" (`db.create_all()` never alters existing constraints) | Yogurt added and edited (2 history rows), then deleted → 0 `created`/`updated` rows left for it (DB05) | migration: drop and recreate the FK with `ON DELETE SET NULL` |
| F-17 | No call to `/trips/{id}/cancel` anywhere in the app; only the buyer can tick items during a trip | — | add "cancel trip / change buyer" for the buyer and the admin |
| F-18 | `trip.heading_out` and `trip.asked` are emitted (`trips.py`) but no cubit subscribes | — | show an in-app banner from these events |
| F-19 | `ZaytonaOtpField`: one `TextField(maxLength: 1)` per digit, focus moves only in `onChanged` | Typing "4444" in one burst filled only the first box (`A10`); the Confirm tap then sent `token: "4"` → 400 | single hidden field with `AutofillHints.oneTimeCode` (or distribute pasted text), disable Confirm until 4 digits |
| F-20 | `_SQL_INJECTION_RE` in `validators.py` rejects `;`, `--`, and "select/insert/update/delete/drop … from/into/values" anywhere in names and notes | Item note `2 trays; large` → `400 notes contains disallowed characters` (I09); `select the fresh ones from the bakery` → `400` (I10) | remove the regex — every query is parameterised by SQLAlchemy |
| F-21 | `GroupFacadeMixin.leave_group`: when the caller is the last member the group is deleted, without the `type == "individual"` check that `delete_group` has | not executed (would delete a real personal group) | reject leave for `individual` groups |
| F-22 | `GroupRepository.delete_recipe` deletes the recipe row without its ingredients (FK has no cascade); `GET /groups/{id}/recipes` and `GET /{recipe_id}` call `_require_membership` outside the error mapper and look up non-UUID ids directly | Admin `DELETE /groups/{id}/recipes/{rid}` → `500` (R08); non-member `GET /recipes/groups/{id}/recipes` → `500` (IN07); `GET /recipes/not-a-uuid` → `500` (R04); add item with `item_id: "not-a-uuid"` → `500` (I06) | reuse `RecipeRepository.delete`; wrap reads in `_handle`; validate UUIDs |
| F-40 | `GetGroupCubit.load` awaits two calls and emits without checking `isClosed` (only 2 cubits in the app guard this); the join sheet's navigation replaces the page mid-load | Device B after joining: `Unhandled Exception: Bad state: Cannot emit new states after calling close` (`get_group_cubit.dart:29`), group page stuck on the spinner (`B08`, `B09`); Back left the app | `if (isClosed) return;` after every await (or a shared `safeEmit`) |
| F-23 | `mobile/lib/features` has no recipes feature; only `list.items_imported` is referenced | — | build the screens or remove the feature from the README until it exists |
| F-24 | `DEV_OTP_ENABLED = True` in every config, fixed code `4444`; `/auth/login` and `/auth/otp/resend` have no rate limit and each call to a non-whitelisted number is a paid Authentica send | — | keep the whitelist to review accounts only and rotate the code; add per-phone and per-IP rate limits (e.g. Flask-Limiter) |
| F-25 | `git remote -v` in the local `Documents/Zaytona.app` clone shows `https://ghp_…@github.com/zaytona-team/Zaytona.app` | — | revoke the token on GitHub; use the credential manager (`git remote set-url origin https://github.com/zaytona-team/Zaytona.app`) |

### 4.4 Details — Low

| ID | Evidence | Suggested fix |
|---|---|---|
| F-26 | Snackbar "Phone already registered" on the Arabic sign-up screen (`A06`); inline "Invalid invite code" on the Arabic join sheet (`A49`) | map server error codes to ARB strings; offer "Log in instead" on 409 |
| F-27 | "2 عنصر", "3 عنصر" on list cards; "1 أفراد", "2 أفراد" in the drawer (`A13`, `A36`) | ICU plural messages in `app_ar.arb` (zero/one/two/few/many/other) |
| F-28 | Account card shows `966555455544+` (`A37`) | wrap phone numbers in `Directionality(textDirection: TextDirection.ltr)` or `‎` |
| F-29 | `pcs 1` in the buying view (`A27`), `items 2` badge in trip history (`A34`); OTP subtitle "عبر واتساب" while the server reported `dev-bypass` / `sms` | localise units and badges; build the subtitle from `otp_method` |
| F-30 | "إضافة يدوية" floating button hides the bottom card's name and buttons (`A22`) | bottom padding = FAB height + margin |
| F-31 | Grey screen + permission dialog before any branding (`A01`); "Welcome to Zaytona" heads-up on every launch (`A02`) | ask for notifications after login with an explanation; show the welcome notification once |
| F-32 | `GroupRepository.list_groups_for_user` has no `ORDER BY`; the two new groups appeared at the end of a 14-group drawer (`A44`) | order by `joined_at desc` or pin the active group |
| F-33 | One tap on "تسجيل الخروج" logs out (`A38`); `TokenStorage.clearToken()` leaves `last_name` and `avatar` keys | confirmation dialog; clear all keys |
| F-34 | `/auth/avatars` returns `…/av-6.png`; `/auth/profile/avatar/select` stores `…/av-6.png?` (DB row of account A); empty avatar circle in the activity log (`A33`) | strip the trailing `?` in `select`; load the avatar in the history tile |
| F-35 | `list_actions.undo_available_until` / `is_undone` are never written; the app's `canUndo` is therefore always false | implement or drop the documented rule |
| F-36 | Device-side log: 81 requests in a short session, 17 × `GET /groups/{id}`, 16 × `GET /groups/{id}/lists` | cache group detail in the cubit; rely on socket events for invalidation |
| F-37 | `upload_item_image` trusts `file.mimetype` | verify magic bytes (Pillow `Image.open().verify()`) |
| F-38 | `POST /lists/{id}/items` returns **209** when merged; `api.add_namespace(recipes_ns, path="")` falls back to `/recipes`, so the real routes are `/api/v1/recipes/groups/{id}/recipes`, `/api/v1/recipes/{rid}`, `/api/v1/recipes/lists/{id}/items/from-recipe/{rid}`; trips (`path="/"`) show as `//lists/…` in Swagger | use 200 + flag; mount namespaces with explicit paths and update the docs |
| F-39 | Live indexes: `list_actions` only on `list_id`; `user_devices` only on `user_id`; `trips` only on `list_id` | add indexes before data grows (history cascade deletes and token look-ups scan) |

### 4.5 Findings by layer and feature

Every finding is also listed in the branch where its fix lands, grouped by feature, with code links at the tested commit and the fix for that layer:

| List | Findings |
|---|---|
| [`backend` › QA_FINDINGS.md](https://github.com/zaytona-team/Zaytona.app/blob/backend/QA_FINDINGS.md) | 26 — 17 backend only + 9 shared |
| [`frontend` › QA_FINDINGS.md](https://github.com/zaytona-team/Zaytona.app/blob/frontend/QA_FINDINGS.md) | 23 — 14 frontend only + 9 shared |

*Both* means each side needs its own change; the finding appears in both lists, each with that side's part. F-25 (a token in a local clone) affects the whole repository and is listed in both.

```mermaid
pie showData
    title Where the fix lands (40 findings)
    "Backend only" : 17
    "Frontend only" : 14
    "Both" : 9
```

```mermaid
xychart-beta
    title "Findings by feature (all layers)"
    x-axis ["Auth", "Profile", "Groups", "Lists", "Items", "Trips", "History", "Notify", "Real-time", "Recipes", "L10n", "Platform"]
    y-axis "Findings" 0 --> 7
    bar [4, 2, 5, 2, 3, 3, 2, 4, 1, 2, 6, 6]
```

| Feature | Scope | Backend only | Frontend only | Both | Total |
|---|---|---|---|---|---|
| Authentication & onboarding | US-01, US-02, US-36 · sign-up, log-in, OTP, first launch | F-08, F-24 | F-19, F-31 | — | 4 |
| Profile & settings | US-03 · account, avatar, log-out | — | F-33 | F-34 | 2 |
| Groups | US-04 – US-10, US-13 · personal group, create, join, members, admin | F-21, F-32 | F-04, F-40, F-36 | — | 5 |
| Shopping lists | US-11, US-14, US-23 · list cards, create / rename / delete, clear list | F-15 | — | F-10 | 2 |
| Items & catalog | US-16, US-21, US-22, US-25 · add / edit / delete, duplicates, photos, catalog | F-37 | F-30 | F-12 | 3 |
| Trips & buying | US-15, US-26, US-38 · assign buyer, buying view, finish / cancel trip | F-13, F-14 | — | F-17 | 3 |
| History | US-28, US-29 · activity log, trip history, undo | F-16 | — | F-35 | 2 |
| Notifications & reminders | US-31, US-32 · push, device registration, buyer alerts, reminders | F-01, F-09 | F-03, F-18 | — | 4 |
| Real-time sync | US-24 · Socket.IO live updates | — | — | F-02 | 1 |
| Recipes | US-33 – US-37 · recipes, import into a list | F-22 | F-23 | — | 2 |
| Localization (Arabic, RTL, dates) | Arabic text, plurals, RTL, translations, local time | F-07 | F-11, F-27, F-28, F-29 | F-26 | 6 |
| Platform & cross-cutting | hosting, performance, validation, API conventions, database, repository access | F-06, F-20, F-38, F-39 | — | F-05, F-25 | 6 |
| **Total** | | **17** | **14** | **9** | **40** |

## 5. Performance

All timings are wall-clock from the test machine to `zaytona-app.onrender.com` (Cloudflare edge → Render), so they include the network round trip (≈ 100–120 ms of every number below).

### 5.1 Cold start (free instance waking up)

| When (UTC) | First request after idle | Time to first byte | Next requests |
|---|---|---|---|
| 2026-11-02 21:17 | `GET /api/v1/categories/` | **42.96 s** | 0.42 s |
| 2026-11-03 12:29 | `POST /api/v1/auth/otp/verify` | **73.5 s** | 0.17 s |

```mermaid
xychart-beta
    title "First request after idle vs warm (seconds)"
    x-axis ["Cold #1", "Cold #2", "Warm p50"]
    y-axis "seconds" 0 --> 80
    bar [42.96, 73.5, 0.17]
```

The app's requests time out after 30 s (`connectTimeout` / `receiveTimeout`) and a timeout is not retried, so on a cold start the first screen waits 30 s and then shows a network error (F-05).

### 5.2 Warm API latency per endpoint (15 sequential samples each)

| Endpoint | p50 (ms) | p95 (ms) | Body |
|---|---|---|---|
| `GET /users/me/items` | 150 | 158 | 1.2 KB |
| `GET /catalog/search?q=milk` | 153 | 163 | 0.3 KB |
| `GET /categories` | 155 | 169 | 1.8 KB |
| `GET /auth/me` | 162 | 171 | 0.4 KB |
| `GET /lists/{id}` | 170 | 190 | 0.4 KB |
| `GET /lists/{id}/trips/active` | 171 | 188 | — |
| `GET /groups` | 172 | 199 | 5.3 KB |
| `GET /lists/{id}/items` | 173 | 188 | — |
| `GET /groups/{id}` | 174 | 186 | 0.7 KB |
| `GET /groups/{id}/lists` | 175 | 216 | 1.4 KB |
| `GET /lists/{id}/history` | 176 | 189 | 1.9 KB |
| `GET /lists/{id}/trips` | 182 | 197 | 0.5 KB |
| `GET /auth/avatars` (lists the storage bucket on every call) | 183 | 243 | 3.4 KB |

```mermaid
xychart-beta
    title "Warm GET latency p50 (ms)"
    x-axis ["me/items", "catalog", "categories", "auth/me", "list", "trip active", "groups", "items", "group", "group lists", "history", "trips", "avatars"]
    y-axis "ms" 0 --> 260
    bar [150, 153, 155, 162, 170, 171, 172, 173, 174, 175, 176, 182, 183]
    line [158, 163, 169, 171, 190, 188, 199, 188, 186, 216, 189, 197, 243]
```

*Bars = p50, line = p95.*

### 5.3 Latency per feature (all API calls of the end-to-end run, both accounts)

| Feature area | Calls | p50 (ms) | Max (ms) |
|---|---|---|---|
| Auth | 15 | 173 | 423 |
| Groups | 26 | 180 | 263 |
| Lists | 16 | 182 | 215 |
| History | 8 | 179 | 229 |
| Push / devices | 6 | 180 | 205 |
| Profile / avatars | 6 | 190 | 262 |
| Trips | 26 | 197 | 495 |
| Recipes | 11 | 200 | 349 |
| Items (incl. photo upload) | 22 | 230 | 1 450 |

```mermaid
xychart-beta
    title "p50 latency per feature (ms)"
    x-axis ["Auth", "History", "Groups", "Push", "Lists", "Profile", "Trips", "Recipes", "Items"]
    y-axis "ms" 0 --> 260
    bar [173, 179, 180, 180, 182, 190, 197, 200, 230]
```

The photo upload (1.45 s) is the only slow mutation; it streams the file through the API to Supabase Storage.

### 5.4 Concurrency — the single worker processes requests one at a time

| Parallel requests (`GET /groups/{id}/lists`) | Wall time | p50 | Max |
|---|---|---|---|
| 1 | — | 175 ms | — |
| 5 | 624 ms | 525 ms | 623 ms |
| 10 | 983 ms | 782 ms | 965 ms |
| 20 | 1 514 ms | **1 345 ms** | 1 509 ms |

```mermaid
xychart-beta
    title "p50 latency vs parallel requests (ms)"
    x-axis ["1", "5", "10", "20"]
    y-axis "ms" 0 --> 1500
    line [175, 525, 782, 1345]
```

Latency grows linearly with load: each request holds the only event loop while psycopg2 waits on Postgres (F-06). A household of 5 opening the app together already doubles everyone's wait; socket events queue behind the same calls.

### 5.5 As seen from the phone (device-side, from the app's own request log)

120 requests captured on the two emulators (all `2xx`). Device-side numbers include the emulator network stack.

| Request | Count | p50 (ms) |
|---|---|---|
| `GET /groups/{id}` | 27 | 812 |
| `GET /groups/{id}/lists` | 26 | 386 |
| `GET /groups/{id}/members` | 12 | 214 |
| `GET /groups` | 8 | 1 060 |
| `GET /categories` | 7 | 2 067 |
| `POST /lists/{id}/items` | 2 | 710 |
| `PATCH …/purchase` | 2 | 532 |
| `PATCH /trips/{id}/complete` | 1 | 709 |
| `POST /groups/join` | 1 | 1 546 |

Group detail is fetched far more often than anything else (27 of 120 requests) — every return to a group page reloads it even when nothing changed (F-36).

### 5.6 App start-up (debug build on emulator)

| Launch | Time to first activity |
|---|---|
| Cold, first install (permission prompt) | 10.9 s |
| Cold, logged in | 11.5 s |
| Warm | 4.0–6.4 s |

Debug builds are JIT-compiled and much slower than release builds; repeat this on a release build on a real phone (manual case M-RT-04).

## 6. Real-time (Socket.IO)

**Verdict:** the server side is fast and correct — every event reached the right users in about 0.2 s and nothing leaked to the wrong user. The weak point is the app's connection lifecycle (F-02): after a rejected handshake the app never reconnects until it is restarted, and nothing re-syncs missed events.

### 6.1 Measured behaviour

| Check | Result |
|---|---|
| Handshake (WebSocket transport, JWT in `auth`) | 515–600 ms |
| Handshake without token / with refresh token / with garbage | rejected (3 / 3) |
| Handshake with an expired access token | rejected — the case the app hits after 15 min away |
| Cross-user delivery (A acts → B receives, and vice versa) | **29 / 29** delivered, p50 **211 ms**, max 351 ms (photo upload event 1.45 s) |
| Same-user fan-out (two sockets of one account, 100 events) | **100 / 100** delivered, p50 202–245 ms, p95 ≤ 307 ms |
| Private event `trip.asked` must not reach the buyer who sent it | not received ✅ |
| Removed member must stop receiving group events | not received ✅ |
| Payload size | 73 B – 1 KB per event (item events ≈ 0.85 KB) |
| Device A, app resumed after hours (expired token) | B's new list **not shown**; still not shown after another resume; shown after cold start (F-02) |

```mermaid
xychart-beta
    title "Socket.IO delivery to the other user (ms from request sent)"
    x-axis ["member_joined", "group.updated", "list.created", "list.updated", "item.added", "item.updated", "item.purchased", "item.deleted", "trip.assigned", "heading_out", "trip.asked", "trip.completed", "bulk_deleted", "admin_transferred", "group.deleted"]
    y-axis "ms" 0 --> 400
    bar [259, 202, 188, 214, 294, 280, 230, 211, 197, 192, 181, 261, 207, 195, 204]
```

```mermaid
xychart-beta
    title "Same-user fan-out, 20 events per type (ms from request sent)"
    x-axis ["item.added", "item.updated", "item.purchased", "item.unpurchased", "item.deleted"]
    y-axis "ms" 0 --> 350
    bar [245, 213, 218, 226, 202]
    line [307, 253, 240, 236, 239]
```

*Bars = p50, line = p95.* Events arrive at the other device at about the same moment the acting device receives its HTTP response — the emit happens inside the request.

### 6.1.1 Does Socket.IO need changes?

| Area | Assessment |
|---|---|
| Latency and delivery | No change needed at household scale |
| Authentication on reconnect | **Change needed** (F-02) — §6.4 |
| Missed events while disconnected | **Change needed** — reload on reconnect |
| Event coverage in the app | **Change needed** — show `trip.heading_out` / `trip.asked` (F-18); refresh list-card counts on `item.*` |
| Throughput | Blocked by F-06 (one worker, blocking DB driver) — fix that before adding users |
| Scaling past one worker | Needs `SOCKETIO_MESSAGE_QUEUE_URL` + a Redis-backed connection registry |

### 6.2 Event coverage — what the server emits vs. what the app listens to

| Event | Emitted by (backend) | Room | App listener | Effect in app |
|---|---|---|---|---|
| `item.added` | add item | group | `ListItemsCubit`, `HistoryCubit` | row appended / history reload |
| `item.updated` | edit, merge-on-add, photo upload | group | `ListItemsCubit`, `HistoryCubit` | row replaced |
| `item.deleted` | delete item | group | `ListItemsCubit`, `HistoryCubit` | row removed |
| `item.bulk_deleted` | clear list | group | `ListItemsCubit`, `HistoryCubit` | full reload |
| `item.purchased` / `item.unpurchased` | tick / untick | group | `ListItemsCubit`, `HistoryCubit` | row replaced |
| `list.created` / `.updated` / `.deleted` / `.completed` | list CRUD, finish | group | `GroupListsCubit` | lists reload |
| `list.items_imported` | recipe import | group | `GroupListsCubit` | lists reload |
| `trip.assigned` | assign buyer | group | `ActiveTripCubit` | buyer state |
| `trip.completed` / `trip.cancelled` | finish / cancel | group | `ActiveTripCubit`, `HistoryCubit` | buyer state cleared |
| `trip.heading_out` | buyer "I'm heading out" | group | **none** | **nothing on screen** — relies on FCM only (F-18; push itself is broken, F-01) |
| `trip.asked` | buyer asks chosen members | user | **none** | **nothing on screen** — relies on FCM only (F-18; push itself is broken, F-01) |
| `group.member_joined` / `.member_left` / `.member_removed` / `.admin_transferred` | membership | group | `GroupSettingsCubit` | settings reload |
| `group.updated` | rename / icon | group | `GroupSettingsCubit`, `ListGroupsCubit` | patched |
| `group.deleted` | delete / last member leaves | group | `GroupSettingsCubit`, `ListGroupsCubit` | group removed |
| `group.membership_changed` | join / remove / leave | user | `ListGroupsCubit` | drawer updated |
| `recipe.created` / `.updated` / `.deleted` | recipes API | group | **none** | no recipe UI exists (F-23) |
| *(any `item.*`)* | — | — | **not** `GroupListsCubit` | list-card counts stay stale until the page reloads |

### 6.3 Connection lifecycle problems

| # | Problem | Where | Consequence |
|---|---|---|---|
| R1 | Handshake uses the **stored** access token (15-min lifetime) without refreshing it first | `core/realtime/socket_service.dart` → `connect()` | After 15 min away, app resume / cold start connects with an expired token → server rejects → **no live updates for the session**, silently |
| R2 | No `onConnectError` / `onDisconnect` / `onReconnect` handling | `SocketService` | Rejections and drops are invisible to the user and to the cubits |
| R3 | No re-fetch after reconnect | every cubit | Events emitted while the socket was down are lost; screens stay stale until manual navigation |
| R4 | Token is checked only at handshake | `app/sockets/__init__.py` | A connection outlives its token (acceptable), but removal from a group relies on `_evict_user_from_group` with the in-memory registry |
| R5 | In-memory `ConnectionRegistry` and no message queue | `app/sockets/registry.py`, `SOCKETIO_MESSAGE_QUEUE_URL` unset | Correct only with `-w 1`. Scaling to 2+ workers or instances breaks room eviction and cross-worker emits |
| R6 | Every group event goes to every member's socket regardless of the screen they are on | `_emit_group` | Fine at household scale (payloads ≤ 1 KB); filter is client-side by `list_id` |

### 6.4 Recommended changes

**Client — always handshake with a fresh token, recover from rejections, and resync after reconnect**

```dart
// core/realtime/socket_service.dart (sketch)
Future<void> connect() async {
  if (_connecting) return;
  _connecting = true;
  try {
    final token = await TokenRefresher.instance.freshAccessToken(); // refresh if exp < 60 s
    if (token == null) return;
    _socket?.dispose();
    final socket = socket_io.io(host, socket_io.OptionBuilder()
        .setTransports(['websocket'])
        .setAuth({'token': token})
        .enableReconnection()
        .build());
    socket.onConnectError((_) async {
      final fresh = await TokenRefresher.instance.refresh();
      if (fresh != null) {
        socket.auth = {'token': fresh};
        socket.connect();
      }
    });
    socket.onReconnect((_) => _reconnected.add(null)); // cubits re-load on this stream
    socket.onAny(_dispatch);
    _socket = socket;
  } finally {
    _connecting = false;
  }
}
```

**Server — tell the client *why* a handshake failed**

```python
# app/sockets/__init__.py
from flask_socketio import ConnectionRefusedError

@socketio.on("connect")
def handle_connect(auth):
    token = (auth or {}).get("token")
    if not token:
        raise ConnectionRefusedError("missing_token")
    try:
        payload = decode_access_token(token)
    except jwt.ExpiredSignatureError:
        raise ConnectionRefusedError("token_expired")   # client refreshes and retries
    except jwt.InvalidTokenError:
        raise ConnectionRefusedError("invalid_token")
    ...
```

**App — listen to the two buyer events that are emitted today but never shown**: `trip.heading_out` (group) and `trip.asked` (user) → show an in-app banner, so the alert does not depend on FCM alone.

**Scaling** — before running more than one gunicorn worker or instance: set `SOCKETIO_MESSAGE_QUEUE_URL` (Redis) and move `ConnectionRegistry` to Redis, as the module docstring already notes.

## 7. UI / UX review

Run on two Pixel 6a emulators (Android API 37, Arabic locale, Asia/Riyadh). Every step was screenshotted (`qa/screenshots/`) and every request captured from the app log.

### 7.1 UI cases

| ID | Role | Case | Result | Finding |
|---|---|---|---|---|
| UI-01 | new user | First launch | ⚠️ permission dialog over a blank screen; "Welcome" notification on every start | F-31 |
| UI-02 | new user | Welcome screen, Arabic RTL | ✅ | — |
| UI-03 | new user | Sign-up with empty fields | ✅ "هذا الحقل مطلوب" under each required field | — |
| UI-04 | new user | Sign-up with a registered phone | ⚠️ 409 handled, message in English, no "log in" shortcut | F-26 |
| UI-05 | individual | Log in → OTP screen | ✅ (subtitle always says WhatsApp) | F-29 |
| UI-06 | individual | Paste / fast-type the 4-digit code | ❌ only the first box fills; incomplete code sent | F-19 |
| UI-07 | individual | Type digits one by one → home | ✅ auto-submits on the 4th digit | — |
| UI-08 | individual | Restart app → still logged in | ✅ | — |
| UI-09 | individual | Personal group list cards | ❌ "hhh: 3 items" while the list holds 2 | F-10, F-27 |
| UI-10 | individual | List page: aisle groups, category chips, steppers | ✅ | — |
| UI-11 | individual | Create list with colour | ✅ | F-11 (date) |
| UI-12 | individual | Add items from personal catalog | ✅ "تمت إضافة «fish»" | F-30 |
| UI-13 | individual | Add an item already on the list | ✅ "تمت زيادة كمية «milk» إلى 4" | — |
| UI-14 | individual | Start trip → buying view | ✅ grouped by aisle, urgent filter | F-29 (`pcs`) |
| UI-15 | individual | Tick items | ✅ | — |
| UI-16 | individual | Finish trip dialog → finish | ✅ clear summary "تم شراء 2 · تبقّى 0" | — |
| UI-17 | individual | Group page after the trip | ❌ card still "2 items" for an empty list | F-10 |
| UI-18 | individual | Activity log | ✅ correct Arabic sentences, relative times | F-34 (avatar) |
| UI-19 | individual | Trip history | ✅ items listed | F-11, F-29 |
| UI-20 | individual | Personal group settings | ✅ explains it is private; no invite/delete | — |
| UI-21 | individual | Drawer: my groups | ⚠️ plurals, unordered list | F-27, F-32 |
| UI-22 | individual | Account settings | ⚠️ phone shown as `966…+` | F-28 |
| UI-23 | individual | Log out | ⚠️ no confirmation; device token removed ✅ | F-33 |
| UI-24 | individual | Log back in → push registration | ❌ no `POST /devices` | F-03 |
| UI-25 | admin | Create group | ❌ sheet stays open → second tap → duplicate group | F-04 |
| UI-26 | admin | New group page | ✅ admin badge, clear empty state | — |
| UI-27 | admin | Group settings | ✅ members, invite code, danger zone | — |
| UI-28 | admin | Switch to English and back | ✅ full LTR mirror | — |
| UI-29 | admin | Join with an invalid code | ⚠️ inline error, in English | F-26 |
| UI-30 | member | Log in on the second device | ✅ | — |
| UI-31 | member | Join with lowercase code | ❌ joined (200) but the sheet stays; second tap → "Already a member" | F-04 |
| UI-32 | member | Group page after joining | ❌ endless spinner (`emit` after `close`) | F-40 |
| UI-33 | admin | Live update after the app was away for hours | ❌ not shown, even after resume | F-02 |
| UI-34 | admin | Live update after a cold start | ✅ shown within 6 s | — |
| UI-35 | admin | Live update after a resume with a healthy socket | ✅ | — |

### 7.2 Screens

<table>
<tr>
<td align="center"><img src="qa/screenshots/A01_first_launch_permission.png" width="200"/><br/><sub>UI-01 · permission before any UI (F-31)</sub></td>
<td align="center"><img src="qa/screenshots/A02_after_permission.png" width="200"/><br/><sub>UI-02 · welcome + start-up notification (F-31)</sub></td>
<td align="center"><img src="qa/screenshots/A04_signup_empty_submit.png" width="200"/><br/><sub>UI-03 · required-field validation ✅</sub></td>
<td align="center"><img src="qa/screenshots/A06_signup_409.png" width="200"/><br/><sub>UI-04 · English error in Arabic UI (F-26)</sub></td>
</tr>
<tr>
<td align="center"><img src="qa/screenshots/A08_otp_page.png" width="200"/><br/><sub>UI-05 · OTP screen, "via WhatsApp" (F-29)</sub></td>
<td align="center"><img src="qa/screenshots/A10_after_login.png" width="200"/><br/><sub>UI-06 · fast input keeps 1 digit (F-19)</sub></td>
<td align="center"><img src="qa/screenshots/A13_relaunch_logged_in.png" width="200"/><br/><sub>UI-09 · "hhh · 3 عنصر" (F-10, F-27)</sub></td>
<td align="center"><img src="qa/screenshots/A14_list_hhh.png" width="200"/><br/><sub>UI-09 · the same list holds 2 items</sub></td>
</tr>
<tr>
<td align="center"><img src="qa/screenshots/A22_catalog_page.png" width="200"/><br/><sub>UI-12 · catalog; FAB covers last row (F-30)</sub></td>
<td align="center"><img src="qa/screenshots/A25_dup_add_milk.png" width="200"/><br/><sub>UI-13 · duplicate → quantity merged ✅</sub></td>
<td align="center"><img src="qa/screenshots/A27_start_trip.png" width="200"/><br/><sub>UI-14 · buying view by aisle (`pcs`, F-29)</sub></td>
<td align="center"><img src="qa/screenshots/A29_finish_dialog.png" width="200"/><br/><sub>UI-16 · finish-trip summary ✅</sub></td>
</tr>
<tr>
<td align="center"><img src="qa/screenshots/A30_after_finish.png" width="200"/><br/><sub>UI-17 · empty list shown as "2 عنصر", UTC date (F-10, F-11)</sub></td>
<td align="center"><img src="qa/screenshots/A31_list_after_trip.png" width="200"/><br/><sub>UI-17 · the list is empty</sub></td>
<td align="center"><img src="qa/screenshots/A33_history_actions.png" width="200"/><br/><sub>UI-18 · activity log (empty avatar, F-34)</sub></td>
<td align="center"><img src="qa/screenshots/A34_history_trips.png" width="200"/><br/><sub>UI-19 · trip history ("items 2", UTC date)</sub></td>
</tr>
<tr>
<td align="center"><img src="qa/screenshots/A35_settings.png" width="200"/><br/><sub>UI-20 · personal group settings ✅</sub></td>
<td align="center"><img src="qa/screenshots/A36_drawer.png" width="200"/><br/><sub>UI-21 · drawer, "1 أفراد" (F-27)</sub></td>
<td align="center"><img src="qa/screenshots/A37_app_settings.png" width="200"/><br/><sub>UI-22 · phone shown as "966…+" (F-28)</sub></td>
<td align="center"><img src="qa/screenshots/A42_group_created.png" width="200"/><br/><sub>UI-25 · group created, sheet still open (F-04)</sub></td>
</tr>
<tr>
<td align="center"><img src="qa/screenshots/A44_drawer_after_create.png" width="200"/><br/><sub>UI-25 · two "QA UI Family" groups (F-04)</sub></td>
<td align="center"><img src="qa/screenshots/A46_group_settings_admin.png" width="200"/><br/><sub>UI-27 · admin settings ✅</sub></td>
<td align="center"><img src="qa/screenshots/A48_group_english.png" width="200"/><br/><sub>UI-28 · English / LTR ✅</sub></td>
<td align="center"><img src="qa/screenshots/A49_join_invalid_code.png" width="200"/><br/><sub>UI-29 · English inline error (F-26)</sub></td>
</tr>
<tr>
<td align="center"><img src="qa/screenshots/B07_join_again_409.png" width="200"/><br/><sub>UI-31 · joined, sheet stays → "Already a member" (F-04)</sub></td>
<td align="center"><img src="qa/screenshots/B09_joined_group_member_view.png" width="200"/><br/><sub>UI-32 · endless spinner after join (F-40)</sub></td>
<td align="center"><img src="qa/screenshots/A52_after_resume_B_list2.png" width="200"/><br/><sub>UI-33 · B's new lists not shown live (F-02)</sub></td>
<td align="center"><img src="qa/screenshots/A54_resume_only_B_list4.png" width="200"/><br/><sub>UI-34/35 · live after restart ✅</sub></td>
</tr>
</table>

### 7.3 UX observations (not defects)

- The finish-trip dialog, the merge snackbar ("تمت زيادة كمية …") and the personal-group explanation are clear and well written.
- Long shared-group names and several groups make the drawer long; consider pinning the current/most-used group.
- Ask for notification permission at the moment it matters (first time the user becomes a buyer or joins a family) with one line of explanation.

## 8. Business-logic review

Each rule from the product documentation (`CLAUDE.md`, Stage 3 user stories) checked against the code and the live system.

| Rule | Implementation | Verdict |
|---|---|---|
| One admin per group; transfer is atomic | both role flips in one commit; exactly one admin row after each transfer (A01–A03) | ✅ |
| Admin cannot leave or be removed while others remain | 400 on admin leave (A09) and admin self-remove (A04) | ✅ |
| Last member leaving deletes the group | implemented — **also for the personal group** (F-21) | ⚠️ |
| Personal group: private, not joinable, not deletable, 5-list cap | 403 on delete (IN05), 409 on 6th list (IN04), outsider 403 (IN06, IN08); no invite code | ✅ |
| Client cannot create extra "individual" groups | `type` forced to `household` (G01) | ✅ |
| Any member can create a list; only the admin renames / recolours / deletes it | 201 for member create (L02), 403 for member rename (L03) | ✅ |
| Duplicate warning is **non-blocking**, user may proceed (US-25) | the API **merges** silently and drops brand/note/urgency (F-12); recipe import never merges (R07) | ❌ |
| Buying view is locked; only the buyer ticks during a trip (US-38) | 403 for non-buyer tick (T04) — but `PATCH /lists/{id}/complete` lets any member close the buyer's trip (F-13) | ⚠️ |
| A trip has one lifecycle: active → completed / cancelled | no state checks: completed trips can be cancelled, cancelled trips can be completed / announced (F-14) | ❌ |
| Finishing moves bought items to trip history, unbought stay | correct (T14, DB03) — list-card counts ignore it (F-10) | ⚠️ |
| Bulk delete needs confirmation; last bulk delete offers a timed Undo | confirmation ✅; Undo not implemented (F-35); bulk delete also wipes trip history (F-15) | ❌ |
| History record and WebSocket broadcast happen with the change | yes for every item mutation; history is lost when the item is deleted (F-16) | ⚠️ |
| Only list-level changes are broadcast; buying-view ticks are not | ticks **are** broadcast (`item.purchased` / `item.unpurchased`) — harmless, but differs from the documented scope | ℹ️ |
| Flutter never calls Supabase directly | confirmed — all traffic goes through the API | ✅ |
| JWT issued and validated only by Flask | confirmed; access 15 min, refresh 7 days, refresh token rejected as access token (AU08, AU10) | ✅ |
| Recipe owner or group admin can edit/delete (US-37) | admin edit ✅ (R05); owner keeps edit/delete rights after leaving the group (code) | ⚠️ |
| 12-hour reminder for lists with unbought items | logic present, never scheduled in production (F-09) | ❌ |
| History kept 7 days | retention job never scheduled (F-09) | ❌ |

## 9. Data integrity (database)

Inspected read-only on the live Supabase database.

| Check | Result |
|---|---|
| Schema vs models (13 tables) | columns match; `users.first_name/last_name/phone` and `recipes.group_id` are nullable in the database but required in the models |
| Foreign keys | 25; only two have an `ON DELETE` rule: `list_items.trip_id → SET NULL` ✅ and `list_actions.list_item_id → CASCADE` ❌ (model says `SET NULL`, F-16) |
| `recipe_ingredients.recipe_id`, `instructions.recipe_id`, `recipes.source_recipe_id` | no cascade — deleting a recipe outside `RecipeRepository.delete` fails (F-22) |
| Row-level security | enabled on all 13 tables (anon key cannot read through the REST API) ✅ |
| Group created by API | 1 group row + 1 admin membership (DB01) ✅ |
| Idempotent tick | exactly one `consumed` and one `restocked` row for tick, re-tick, untick (DB02) ✅ |
| Finish trip | trip `completed`, only bought rows claimed (DB03) ✅ |
| Non-buyer `/complete` | buyer's trip became `completed` (DB04) ❌ F-13 |
| History after item delete | created/updated rows gone (DB05) ❌ F-16 |
| Push token pruning | invalid token never pruned (DB06) ❌ F-01 |
| Delete group with lists, trips, history, recipes | **0** rows left in any table (DB07) ✅ |
| Arabic names already stored | production data already contains rewritten names (e.g. `قائمه …`) — repair needed once F-07 is fixed |
| Indexes | missing on `list_actions.list_item_id`, `user_devices.fcm_token`, `trips(list_id, status)` (F-39) |
| Leftover QA data | every group, list, item, trip, history row and device token created by this QA run was deleted afterwards and verified |

## 10. Security

| # | Observation | Risk | Recommendation |
|---|---|---|---|
| S-1 | OTP bypass (`DEV_OTP_ENABLED = True`) active in production with a fixed code; anyone who knows a whitelisted number can sign in as that account | account takeover of whitelisted accounts | keep the whitelist to store-review accounts only; rotate `DEV_OTP_CODE`; never whitelist real users |
| S-2 | No rate limit on `/auth/login`, `/auth/otp/resend`, `/auth/otp/verify` | OTP-cost abuse (each send is billed), brute force of 4-digit codes | Flask-Limiter per phone and per IP; lock after N failed verifies |
| S-3 | GitHub token embedded in a local clone's remote URL (F-25) | repository write access if the machine or a screen share leaks it | revoke the token; use the credential manager |
| S-4 | Image upload trusts the declared MIME type; files go to a public bucket (F-37) | arbitrary content hosted under the project's storage URL | verify image bytes; re-encode |
| S-5 | Refresh tokens are not rotated and there is no server-side revocation | a leaked refresh token works for 7 days | rotate on use; store a token version per user to allow logout-everywhere |
| S-6 | Error responses on unhandled exceptions are generic (`Internal Server Error`) ✅; tracebacks are not exposed ✅ | — | keep |
| S-7 | Authorisation | 403/404 returned for every forbidden action tested (member edits, outsider reads, non-buyer trip actions, foreign device token delete) ✅ | — |
| S-8 | Debug builds log full requests including `Authorization` headers and OTP codes (Dio `LogInterceptor`, gated by `kDebugMode`) | only in debug builds ✅ | keep the `kDebugMode` gate; never ship a debug APK |
| S-9 | `CORS_ORIGINS` unset → `*` | low (bearer tokens, no cookies) | set the real origins once a web client exists |

## 11. Manual end-to-end test plan

Run these on the two emulators (`Pixel_6a` = **Device A**, `Pixel_6a_2` = **Device B**) against production. Each case lists what to do, what the user must see, and what to verify in each layer. Record the result in the **Result** column (✅ / ❌ / ⚠️) and attach the evidence the case asks for.

### 11.1 Before you start

| # | Preparation | How |
|---|---|---|
| P1 | Both test numbers whitelisted on Render | `DEV_OTP_WHITELIST_PHONES=+966555455544,+966555455545` → Save and deploy → wait for **Live**. Check without sending an SMS: `POST /api/v1/auth/otp/verify {"phone":"+966555455545","token":"4444"}` must return **200** |
| P2 | Push credentials present on Render | `FIREBASE_CREDENTIALS_JSON` = service-account JSON (see F-01) |
| P3 | Fresh app state on both devices | `adb -s <serial> shell pm clear com.zaytona.mobile` |
| P4 | Capture app logs (one terminal per device) | `adb -s <serial> logcat -v time flutter:V AndroidRuntime:E *:S > device_A.log` |
| P5 | Open Render → **Logs** for the `zaytona-app` service in a browser tab | keep it streaming during every case |
| P6 | Open Supabase → **SQL Editor** | queries below are read-only `select`s |
| P7 | Warm the backend first (free tier sleeps after ~15 min) | open `https://zaytona-app.onrender.com/api/v1/categories/` and wait for JSON |

Account A = `0555455544` (admin role in tests), account B = `0555455545` (member role). OTP `4444` for both.

Useful SQL (replace the placeholders):

```sql
-- who am I
select user_id, first_name, last_name, phone, avatar_url from users where phone in ('+966555455544','+966555455545');
-- groups + roles of the test accounts
select g.name, g.type, g.invite_code, u.phone, m.role from groups g join group_members m using(group_id) join users u using(user_id) where u.phone in ('+966555455544','+966555455545') order by g.created_at desc;
-- items of a list (active view = trip_id is null)
select name, quantity, unit, brand, notes, is_urgent, is_bought, trip_id from list_items where list_id = '<LIST_ID>' order by created_at;
-- action log of a list
select action, metadata, created_at from list_actions where list_id = '<LIST_ID>' order by created_at desc;
-- trips of a list
select trip_id, buyer_id, status, completed_at from trips where list_id = '<LIST_ID>' order by created_at desc;
-- registered push devices
select u.phone, left(d.fcm_token, 16) token, d.updated_at from user_devices d join users u using(user_id) where u.phone in ('+966555455544','+966555455545');
```

### 11.2 Individual user (personal group)

| ID | Steps (Device A) | User must see | API / status (Flutter log) | DB check | Render log | Result |
|---|---|---|---|---|---|---|
| M-IN-01 | Cold start the app after `pm clear` | Permission prompt, then Welcome screen (Arabic, RTL) | `GET /categories 200` | — | `GET /api/v1/categories/` | |
| M-IN-02 | Tap **سجل الان**, submit empty form | "هذا الحقل مطلوب" under first/last name and phone | none | — | none | |
| M-IN-03 | Sign up with an already-registered phone | Error message — check it is Arabic and offers "Log in" | `POST /auth/register 409` | no new row in `users` | `409` line | |
| M-IN-04 | Log in with `0555455544` | OTP screen; channel text matches the real channel | `POST /auth/login 200` (`otp_method`) | — | `POST /api/v1/auth/login` | |
| M-IN-05 | Paste `4444` into the first OTP box | All four boxes fill and verify | `POST /auth/otp/verify 200` | `phone_verified = true` | — | |
| M-IN-06 | After login, check push registration | Notifications work without restarting the app | `POST /devices 200` **must appear** after verify | new row in `user_devices` | `POST /api/v1/devices` | |
| M-IN-07 | Open personal group | Badge "خاصة", no invite/delete options | `GET /groups`, `GET /groups/{id}`, `GET /groups/{id}/lists` | `type = individual` | — | |
| M-IN-08 | Create lists until the 6th | 6th is refused with a clear Arabic message | 5× `201`, 6th `409` | 5 rows in `shopping_lists` | `409` line | |
| M-IN-09 | Add 2 items from the catalog, add one twice | "تمت زيادة كمية …" snackbar; one row with summed quantity | `POST …/items 201`, then `PATCH …/items/{id} 200` | one row, summed quantity | — | |
| M-IN-10 | Add an item with an Arabic name ending in ة (e.g. قهوة) | Name shown exactly as typed | `POST …/items 201` | `name` stored exactly as typed | — | |
| M-IN-11 | Add an item with note `2 trays; large` | Accepted | `201` (currently `400`) | — | — | |
| M-IN-12 | Start trip → tick all → finish | Buying view groups by aisle; dialog shows counts; list empties | `POST /lists/{id}/trip 201`, `PATCH …/purchase 200`, `PATCH /trips/{id}/complete 200` | `trips.status = completed`, items have `trip_id` | — | |
| M-IN-13 | Back on the group page | List card shows **0 items** for the emptied list | `GET /groups/{id}/lists 200` | `item_count` in response = active rows | — | |
| M-IN-14 | Open list → ⋯ → السجل → both tabs | Activity log entries; trip card with bought items; **local** date/time | `GET …/history`, `GET …/trips` | — | — | |
| M-IN-15 | Settings → switch to English and back | Full LTR mirror; no Arabic left in English mode and vice-versa | — | — | — | |
| M-IN-16 | Settings → log out | Confirmation; back to Welcome | `DELETE /devices/{token} 200` | token row removed | — | |

### 11.3 Group admin

| ID | Steps (Device A) | User must see | API / status | DB check | Result |
|---|---|---|---|---|---|
| M-AD-01 | Drawer → إنشاء مجموعة → name + icon → create **once** | Sheet closes and the new group opens | `POST /groups 201` exactly once | one new `groups` row, `type = household` | |
| M-AD-02 | Group settings → copy invite code | Code visible and copyable | `GET /groups/{id}` | `invite_code` matches | |
| M-AD-03 | Rename group / change icon | Device B sees the new name live (no refresh) | `PATCH /groups/{id} 200` | name stored exactly as typed | |
| M-AD-04 | Create a list in the group | Device B sees the list appear live | `POST /groups/{id}/lists 201` | row in `shopping_lists` | |
| M-AD-05 | Assign Device B as buyer | Device B shows buyer state live | `POST /lists/{id}/trip 201` | `trips.status = active` | |
| M-AD-06 | Try to tick an item during B's trip | Tick is blocked with an Arabic message | `PATCH …/purchase 403` | `is_bought` unchanged | |
| M-AD-07 | Transfer admin to B, then B transfers back | Roles swap on both devices | `POST /groups/{id}/transfer-admin 200` ×2 | exactly one `admin` row at all times | |
| M-AD-08 | Remove member B | B loses the group live | `DELETE /groups/{id}/members/{uid} 204` | membership row gone | |
| M-AD-09 | Delete the group | Both devices leave the group | `DELETE /groups/{id} 204` | no rows left for the group in any table | |

### 11.4 Group member

| ID | Steps (Device B) | User must see | API / status | DB check | Result |
|---|---|---|---|---|---|
| M-MB-01 | Log in as B | Home with B's groups | `POST /auth/otp/verify 200` (`otp_method = dev-bypass` at login) | — | |
| M-MB-02 | Drawer → الانضمام لمجموعة → enter A's code in lowercase | Joins and opens the group | `POST /groups/join 200` | membership row `role = member` | |
| M-MB-03 | Device A adds an item while B has the list open | Item appears on B within ~1 s, no refresh | socket `item.added` | — | |
| M-MB-04 | B adds "Milk 1 L Nadec, urgent, note: low fat" when A already has "Milk 1 L" | Expect a separate row **or** a visible merge prompt — brand/note/urgent must not be lost | `POST …/items` (`209` = merged) | compare `brand`, `notes`, `is_urgent` | |
| M-MB-05 | B as buyer: heading out | Device A receives a push / in-app banner | `POST /trips/{id}/heading-out 200` with `notified_devices > 0` | — | |
| M-MB-06 | B as buyer: finish trip | Device A's list updates live | `PATCH /trips/{id}/complete 200` | `trips.status = completed` | |
| M-MB-07 | B tries to rename the group or list | Option hidden or refused | `403` | unchanged | |
| M-MB-08 | B leaves the group | Group disappears from B's drawer | `POST /groups/{id}/leave 200` | membership row gone | |

### 11.5 Real-time resilience

| ID | Steps | Expected | Result |
|---|---|---|---|
| M-RT-01 | Both devices on the same list; A adds, edits, ticks, deletes items | Every change appears on B without refresh | |
| M-RT-02 | Put Device B in background for **16+ minutes**, reopen, then A adds an item | B still updates live (today: fails — see F-02) | |
| M-RT-03 | Toggle airplane mode on B for 30 s while A adds 2 items, then restore | B shows both items after reconnect | |
| M-RT-04 | Leave the backend idle 15+ min, then open the app | First screen loads (cold start 43–73 s today, see F-05) | |

## 12. Logs and evidence

Tokens (JWT access/refresh tokens, FCM device tokens) are redacted in every committed file.

| File | Content |
|---|---|
| `qa/logs/api_log.txt` | every request/response of the automated run (method, path, status, ms, body excerpt) and every socket / DB check line |
| `qa/logs/flutter_device_A.log`, `qa/logs/flutter_device_B.log` | app logs from the emulators (`adb logcat flutter:V`): every Dio request and response, plus Flutter errors such as the `emit after close` stack (F-40) |
| `qa/results/api_results.json` | structured results: 143 API cases, 31 socket checks, 7 DB checks, performance samples |
| `qa/results/perf.json` | endpoint latency, concurrency bursts, socket fan-out (100 events) |
| `qa/results/app_requests.json` | 120 device-side requests with latency |
| `qa/results/fcm_probe.json`, `qa/results/ws_expiry.json` | push-configuration probe (F-01) and expired-token handshake (F-02) |
| `qa/screenshots/` | 50+ screenshots referenced as `A..`/`B..` in this report |

### 12.1 Render logs

The web process runs `gunicorn --worker-class eventlet -w 1 run:app` **without an access log**, so Render shows application warnings and errors but not one line per request. Add `--access-logfile -` to the Procfile to get request lines (method, path, status, time).

Lines you should see in **Render → Logs** while re-running this plan:

| Trigger | Expected log line |
|---|---|
| Any push (assign buyer, heading out, remind, item added during a trip) | `WARNING zaytona.facade Push to user … failed: FIREBASE_CREDENTIALS_JSON is not set` / `Heading-out push for trip … failed: …` (F-01) |
| Admin recipe removal | `Exception on /api/v1/groups/<id>/recipes/<rid> [DELETE]` → `IntegrityError … recipe_ingredients_recipe_id_fkey` (F-22) |
| Outsider reads group recipes | `Exception on /api/v1/recipes/groups/<id>/recipes [GET]` → `FacadeError: Not a member of this group` (F-22) |
| Malformed id (`/recipes/not-a-uuid`, item `item_id`) | `DataError … invalid input syntax for type uuid` (F-22) |
| Login of a non-whitelisted number | `→ Authentica POST …/send-otp` then `← Authentica …` (a paid OTP was sent) |
| First request after idle | Render "Service waking up" / new instance start, then `Booting worker with pid …` (F-05) |

## 13. Re-running the automated suite

```bash
# one-time
python -m venv venv && venv/Scripts/pip install requests==2.32.3 "python-socketio[client]==5.10.0" websocket-client==1.8.0 psycopg2-binary==2.9.9 python-dotenv==1.0.1 pillow==10.4.0

# 0. free whitelist probe for account B — must print 200 before anything else (never sends an OTP)
venv/Scripts/python -c "import requests;print(requests.post('https://zaytona-app.onrender.com/api/v1/auth/otp/verify',json={'phone':'+966555455545','token':'4444'}).status_code)"

# 1. full API + Socket.IO + DB suite (creates and deletes its own group, lists, items, trips, recipe)
venv/Scripts/python qa/scripts/e2e_api.py            # → results/api_results.json, results/api_log.txt

# 2. performance (account A only, cleans up after itself)
venv/Scripts/python qa/scripts/perf_a.py <QA_LIST_ID> <A_PERSONAL_GROUP_ID>

# 3. push configuration probe (account A only)
venv/Scripts/python qa/scripts/fcm_probe.py <A_LIST_ID>

# 4. device-side latency from captured app logs
venv/Scripts/python qa/scripts/parse_flutter_log.py device_A.log device_B.log > app_requests.json
```

`dbq.py` (read-only SQL) and the DB checks inside `e2e_api.py` read `DATABASE_URL` from `zaytona/zaytona_api/.env`; the session is opened `readonly`, so the suite never writes to the database directly — all writes go through the API exactly as the app does.

Emulators: start with `emulator -avd Pixel_6a -gpu swiftshader_indirect -memory 1536` (host-GPU mode froze the Flutter renderer on this machine). Two software-rendered emulators need ≈ 4 GB of free RAM; with less, they crash (`exit 139`). Drive them with `qa/scripts/ui.py` (`shot`, `dump`, `tap`, `tapq`, `type`, `key`).

## 14. Appendix — automated test results

Run against `https://zaytona-app.onrender.com/api/v1` on 2026-11-03 (UTC 12:35–12:41). IDs in paths are shown as `{id}`.

### 14.1 API cases

| ID | Area | Role | Case | Request | Status | Expected | ms | Result | Finding |
|---|---|---|---|---|---|---|---|---|---|
| S0 | Platform | anon | Warm-up: public categories | `GET /categories/` | 200 | 200 | 403.2 | ✅ |  |
| AU01 | Auth | individual | Login with local phone shape 05XXXXXXXX | `POST /auth/login` | 200 | 200 | 411.8 | ✅ |  |
| AU02 | Auth | individual | Verify with wrong OTP is rejected | `POST /auth/otp/verify` | 400 | 400 | 160.3 | ✅ |  |
| AU03 | Auth | individual | Verify whitelisted OTP 4444 -> tokens | `POST /auth/otp/verify` | 200 | 200 | 172.6 | ✅ |  |
| AU04 | Auth | member | Verify B with OTP 4444 (whitelist probe, sends nothing) | `POST /auth/otp/verify` | 200 | 200 | 378.6 | ✅ |  |
| AU05 | Auth | member | Login account B (international shape) -> dev-bypass | `POST /auth/login` | 200 | 200 | 214.4 | ✅ |  |
| AU06 | Auth | individual | GET /auth/me with access token | `GET /auth/me` | 200 | 200 | 209.8 | ✅ |  |
| AU07 | Auth | anon | GET /auth/me without token | `GET /auth/me` | 401 | 401 | 165.5 | ✅ |  |
| AU08 | Auth | individual | Refresh token cannot be used as access token | `GET /auth/me` | 401 | 401 | 145.3 | ✅ |  |
| AU09 | Auth | individual | Refresh -> new access token | `POST /auth/refresh` | 200 | 200 | 167.3 | ✅ |  |
| AU10 | Auth | individual | Access token rejected by /auth/refresh | `POST /auth/refresh` | 401 | 401 | 143.9 | ✅ |  |
| AU11 | Auth | anon | Register with an existing phone -> 409 | `POST /auth/register` | 409 | 409 | 422.7 | ✅ |  |
| AU12 | Auth | anon | Login with unregistered phone -> 404 (no OTP sent) | `POST /auth/login` | 404 | 404 | 354.3 | ✅ |  |
| AU13 | Auth | anon | Login with malformed phone -> 400 | `POST /auth/login` | 400 | 400 | 355.1 | ✅ |  |
| AU14 | Auth | individual | Resend OTP (whitelisted -> dev-bypass) | `POST /auth/otp/resend` | 200 | 200 | 158.5 | ✅ |  |
| AU15 | Auth | individual | Resend OTP with invalid channel -> 400 | `POST /auth/otp/resend` | 400 | 400 | 152.2 | ✅ |  |
| AU16 | Profile | individual | List preset avatars (Supabase Storage) | `GET /auth/avatars` | 200 | 200 | 261.7 | ✅ |  |
| AU17 | Profile | individual | Read profile before avatar test | `GET /auth/me` | 200 | 200 | 157.4 | ✅ |  |
| AU18 | Profile | individual | Select avatar (same as current) -> stored URL shape | `POST /auth/profile/avatar/select` | 200 | 200 | 242.6 | ✅ |  |
| AU19 | Profile | individual | Select unknown avatar -> 404 | `POST /auth/profile/avatar/select` | 404 | 404 | 195.4 | ✅ |  |
| AU20 | Profile | individual | Toggle reminders off | `PATCH /auth/me` | 200 | 200 | 171.5 | ✅ |  |
| AU21 | Profile | individual | Toggle reminders back on | `PATCH /auth/me` | 200 | 200 | 185.6 | ✅ |  |
| WS01 | Realtime | anon | Handshake without token is rejected | `WS /socket.io` | rejected | rejected | 15696.4 | ✅ |  |
| WS02 | Realtime | anon | Handshake with refresh token is rejected | `WS /socket.io` | rejected | rejected | 15693.3 | ✅ |  |
| WS03 | Realtime | anon | Handshake with garbage token is rejected | `WS /socket.io` | rejected | rejected | 15714.0 | ✅ |  |
| IN01 | Groups | individual | List my groups (A) | `GET /groups` | 200 | 200 | 181.1 | ✅ |  |
| IN02 | Lists | individual | Personal group lists | `GET /groups/{id}/lists` | 200 | 200 | 174.9 | ✅ |  |
| IN03.3 | Lists | individual | Create personal list #4 (cap 5) | `POST /groups/{id}/lists` | 201 | 201 | 194.2 | ✅ |  |
| IN03.4 | Lists | individual | Create personal list #5 (cap 5) | `POST /groups/{id}/lists` | 201 | 201 | 195.5 | ✅ |  |
| IN04 | Lists | individual | 6th list in personal group is blocked (US-13 cap) | `POST /groups/{id}/lists` | 409 | 409 | 163.5 | ✅ |  |
| IN05 | Groups | individual | Personal group cannot be deleted | `DELETE /groups/{id}` | 403 | 403 | 181.7 | ✅ |  |
| IN06 | Groups | outsider | Outsider cannot read someone's personal group | `GET /groups/{id}` | 403 | 403 | 170.1 | ✅ |  |
| IN07 | Recipes | outsider | Outsider lists recipes of a group they are not in (expect 403) | `GET /recipes/groups/{id}/recipes` | 500 | 403 | 166.3 | ❌ | F-22 |
| IN08 | Lists | outsider | Outsider cannot read a personal list | `GET /lists/{id}` | 403 | 403 | 177.7 | ✅ |  |
| IN09.0 | Lists | individual | Cleanup: delete QA personal list | `DELETE /lists/{id}` | 204 | 204 | 204.9 | ✅ |  |
| IN09.1 | Lists | individual | Cleanup: delete QA personal list | `DELETE /lists/{id}` | 204 | 204 | 202.4 | ✅ |  |
| G01 | Groups | admin | Create household group (client sends type=individual) | `POST /groups` | 201 | 201 | 198.3 | ✅ |  |
| G02 | Groups | admin | Blank group name rejected | `POST /groups` | 400 | 400 | 165.5 | ✅ |  |
| G03 | Groups | member | Join with lowercase invite code | `POST /groups/join` | 200 | 200 | 262.8 | ✅ |  |
| G04 | Groups | member | Join again -> 409 | `POST /groups/join` | 409 | 409 | 158.7 | ✅ |  |
| G05 | Groups | member | Invalid invite code -> 404 | `POST /groups/join` | 404 | 404 | 162.5 | ✅ |  |
| G06 | Groups | member | Group detail as member | `GET /groups/{id}` | 200 | 200 | 190.7 | ✅ |  |
| G07 | Groups | member | Member cannot rename group | `PATCH /groups/{id}` | 403 | 403 | 170.2 | ✅ |  |
| G08 | Groups | admin | Admin renames group + icon (Arabic name) | `PATCH /groups/{id}` | 200 | 200 | 205.1 | ✅ |  |
| G09 | Groups | admin | Invalid icon rejected | `PATCH /groups/{id}` | 400 | 400 | 138.7 | ✅ |  |
| G10 | Groups | member | My groups (B) shows member_count + role | `GET /groups` | 200 | 200 | 171.3 | ✅ |  |
| G11 | Groups | member | Malformed group id -> 404 | `GET /groups/not-a-uuid` | 404 | 404 | 139.0 | ✅ |  |
| L01 | Lists | admin | Admin creates list (Arabic name) | `POST /groups/{id}/lists` | 201 | 201 | 187.3 | ✅ |  |
| L02 | Lists | member | Member creates list | `POST /groups/{id}/lists` | 201 | 201 | 184.6 | ✅ |  |
| L03 | Lists | member | Member cannot rename list (admin-only) | `PATCH /lists/{id}` | 403 | 403 | 168.5 | ✅ |  |
| L04 | Lists | admin | Invalid list colour rejected | `PATCH /lists/{id}` | 400 | 400 | 179.5 | ✅ |  |
| L05 | Lists | admin | Admin sets list colour | `PATCH /lists/{id}` | 200 | 200 | 215.0 | ✅ |  |
| L06 | Lists | member | Member reads list | `GET /lists/{id}` | 200 | 200 | 166.9 | ✅ |  |
| L07 | Lists | member | Bad status filter -> 400 | `GET /groups/{id}/lists?status=bogus` | 400 | 400 | 158.3 | ✅ |  |
| I01 | Items | member | Member adds Milk 2 L (Almarai) | `POST /lists/{id}/items` | 201 | 201 | 294.9 | ✅ |  |
| I02 | Items | admin | Same name+unit from another member merges (brand/notes/urgent sent) | `POST /lists/{id}/items` | 209 | 209 | 285.9 | ✅ |  |
| I03 | Items | admin | Same name, different unit -> new row + warning | `POST /lists/{id}/items` | 209 | 209 | 264.7 | ✅ |  |
| I04 | Items | admin | Invalid unit rejected | `POST /lists/{id}/items` | 400 | 400 | 142.3 | ✅ |  |
| I05 | Items | admin | Zero quantity rejected | `POST /lists/{id}/items` | 400 | 400 | 242.5 | ✅ |  |
| I06 | Items | admin | Malformed catalog item_id (expect 400/404) | `POST /lists/{id}/items` | 500 | 400, 404 | 191.9 | ❌ | F-22 |
| I07 | Items | admin | Malformed category_id rejected | `POST /lists/{id}/items` | 400 | 400 | 333.4 | ✅ |  |
| I08 | Items | admin | Arabic item name قهوة | `POST /lists/{id}/items` | 201 | 201 | 424.2 | ✅ |  |
| I09 | Items | admin | Everyday note with a semicolon (expect accepted) | `POST /lists/{id}/items` | 400 | 201 | 236.9 | ❌ | F-20 |
| I10 | Items | admin | Everyday note 'select ... from ...' (expect accepted) | `POST /lists/{id}/items` | 400 | 201 | 205.5 | ❌ | F-20 |
| I11 | Items | admin | Urgent item Tomatoes 2 kg | `POST /lists/{id}/items` | 201 | 201 | 266.9 | ✅ |  |
| I12 | Items | member | List items (urgent first) | `GET /lists/{id}/items` | 200 | 200 | 191.9 | ✅ |  |
| I13 | Items | admin | Edit quantity 2 -> 3 | `PATCH /lists/{id}/items/{id}` | 200 | 200 | 223.4 | ✅ |  |
| I14 | Items | admin | Edit quantity 0 rejected | `PATCH /lists/{id}/items/{id}` | 400 | 400 | 190.0 | ✅ |  |
| I15 | Items | member | Member checks item (no trip) | `PATCH /lists/{id}/items/{id}/purchase` | 200 | 200 | 236.2 | ✅ |  |
| I16 | Items | member | Check again is idempotent | `PATCH /lists/{id}/items/{id}/purchase` | 200 | 200 | 184.5 | ✅ |  |
| I17 | Items | member | Uncheck item | `PATCH /lists/{id}/items/{id}/purchase` | 200 | 200 | 243.5 | ✅ |  |
| I18 | Items | admin | Personal quick-add catalog | `GET /users/me/items` | 200 | 200 | 166.0 | ✅ |  |
| I19 | Catalog | admin | Catalog search Arabic with taa marbuta (قهوة) | `GET /catalog/search?q=قهوة` | 200 | 200 | 178.1 | ✅ |  |
| I20 | Catalog | admin | Catalog search latin | `GET /catalog/search?q=Milk` | 200 | 200 | 169.3 | ✅ |  |
| I21 | Items | admin | Upload item photo (PNG) | `POST /lists/{id}/items/{id}/image` | 201 | 201 | 1450.1 | ✅ |  |
| I22 | Items | admin | Upload non-image rejected | `POST /lists/{id}/items/{id}/image` | 400 | 400 | 179.7 | ✅ |  |
| I23 | Items | member | Delete Milk(pcs) row | `DELETE /lists/{id}/items/{id}` | 200 | 200 | 220.2 | ✅ |  |
| T01 | Trips | admin | Assign member B as buyer | `POST /lists/{id}/trip` | 201 | 200, 201 | 207.9 | ✅ |  |
| T02 | Trips | admin | Second active trip -> 409 | `POST /lists/{id}/trip` | 409 | 409 | 169.3 | ✅ |  |
| T03 | Trips | admin | Active trip lookup | `GET /lists/{id}/trips/active` | 200 | 200 | 163.9 | ✅ |  |
| T04 | Trips | admin | Non-buyer cannot check items during trip | `PATCH /lists/{id}/items/{id}/purchase` | 403 | 403 | 163.0 | ✅ |  |
| T05 | Trips | member | Buyer checks item | `PATCH /lists/{id}/items/{id}/purchase` | 200 | 200 | 252.2 | ✅ |  |
| T06 | Trips | member | Buyer checks item | `PATCH /lists/{id}/items/{id}/purchase` | 200 | 200 | 223.7 | ✅ |  |
| T07 | Trips | admin | Admin adds item mid-trip (buyer push attempted) | `POST /lists/{id}/items` | 201 | 201 | 260.4 | ✅ |  |
| T08 | Trips | admin | Non-buyer cannot announce heading-out | `POST /trips/{id}/heading-out` | 403 | 403 | 162.3 | ✅ |  |
| T09 | Trips | member | Buyer announces heading-out (push + socket) | `POST /trips/{id}/heading-out` | 200 | 200 | 197.6 | ✅ |  |
| T10 | Trips | member | Ask with empty recipients -> 400 | `POST /trips/{id}/ask` | 400 | 400 | 164.5 | ✅ |  |
| T11 | Trips | member | Ask with non-member id -> 400 | `POST /trips/{id}/ask` | 400 | 400 | 182.8 | ✅ |  |
| T12 | Trips | member | Buyer privately asks A | `POST /trips/{id}/ask` | 200 | 200 | 182.7 | ✅ |  |
| T13 | Trips | admin | Non-buyer cannot complete trip | `PATCH /trips/{id}/complete` | 403 | 403 | 495.4 | ✅ |  |
| T14 | Trips | member | Buyer completes trip | `PATCH /trips/{id}/complete` | 200 | 200 | 263.5 | ✅ |  |
| T15 | Trips | member | Active list hides claimed (bought) items | `GET /lists/{id}/items` | 200 | 200 | 215.2 | ✅ |  |
| T16 | Lists | admin | List card counts after trip (expect claimed excluded) | `GET /groups/{id}/lists` | 200 | 200 | 172.2 | ❌ | F-10 |
| T17 | History | member | Trip history for list | `GET /lists/{id}/trips` | 200 | 200 | 174.4 | ✅ |  |
| T18 | History | member | Action log for list | `GET /lists/{id}/history` | 200 | 200 | 172.9 | ✅ |  |
| T19 | Trips | member | Cancel an already-completed trip (expect 409) | `PATCH /trips/{id}/cancel` | 200 | 400, 409 | 184.6 | ❌ | F-14 |
| T20 | History | member | Trip history after cancelling completed trip | `GET /lists/{id}/trips` | 200 | 200 | 160.5 | ❌ |  |
| T21 | Trips | member | Member adds Rice to lock-test list | `POST /lists/{id}/items` | 201 | 201 | 242.3 | ✅ |  |
| T22 | Trips | admin | Assign B as buyer on lock-test list | `POST /lists/{id}/trip` | 201 | 200, 201 | 206.1 | ✅ |  |
| T23 | Trips | admin | Non-buyer closes list via /lists/{id}/complete (expect 403) | `PATCH /lists/{id}/complete` | 200 | 403 | 196.8 | ❌ | F-13 |
| T24 | Trips | admin | Admin self-assigns as buyer on L1 | `POST /lists/{id}/trip` | 201 | 200, 201 | 190.9 | ✅ |  |
| T25 | Trips | admin | Buyer checks Sugar | `PATCH /lists/{id}/items/{id}/purchase` | 200 | 200 | 221.1 | ✅ |  |
| T26 | Trips | admin | Buyer completes trip 3 | `PATCH /trips/{id}/complete` | 200 | 200 | 222.3 | ✅ |  |
| T27 | History | admin | Trip 3 in history | `GET /lists/{id}/trips` | 200 | 200 | 184.0 | ✅ |  |
| T28 | Items | admin | Bulk delete (clear list) | `DELETE /lists/{id}/items` | 200 | 200 | 208.7 | ✅ |  |
| T29 | History | admin | Trip history must survive clearing the list | `GET /lists/{id}/trips` | 200 | 200 | 172.6 | ❌ | F-15 |
| H01 | History | member | Add Yogurt (history: created) | `POST /lists/{id}/items` | 201 | 201, 209 | 228.8 | ✅ |  |
| H02 | History | member | Edit Yogurt qty (history: updated) | `PATCH /lists/{id}/items/{id}` | 200 | 200 | 228.6 | ✅ |  |
| H03 | History | member | Delete Yogurt (history: deleted) | `DELETE /lists/{id}/items/{id}` | 200 | 200 | 213.9 | ✅ |  |
| C01 | Trips | admin | Assign B as buyer again on L2 | `POST /lists/{id}/trip` | 201 | 200, 201, 409 | 205.3 | ✅ |  |
| C02 | Trips | member | Buyer cancels trip | `PATCH /trips/{id}/cancel` | 200 | 200 | 177.8 | ✅ |  |
| C03 | Trips | member | Cancel twice (expect 409) | `PATCH /trips/{id}/cancel` | 200 | 400, 409 | 171.7 | ❌ | F-14 |
| C04 | Trips | member | Heading-out on a cancelled trip (expect 409) | `POST /trips/{id}/heading-out` | 200 | 400, 409 | 191.2 | ❌ | F-14 |
| D01 | Push | member | Register a probe FCM token for B | `POST /devices` | 200 | 200, 201 | 178.4 | ✅ |  |
| D02 | Push | admin | A cannot delete B's token (IDOR guard) | `DELETE /devices/qa-probe-1793709500` | 404 | 404 | 158.0 | ✅ |  |
| N01 | Push | admin | Remind member B (push to B's devices) | `POST /lists/{id}/notifications/remind-member` | 200 | 200 | 182.0 | ✅ |  |
| N02 | Push | admin | Remind me | `POST /lists/{id}/notifications/remind-me` | 200 | 200 | 180.9 | ✅ |  |
| N03 | Push | admin | Remind non-member -> 400 | `POST /lists/{id}/notifications/remind-member` | 400 | 400 | 204.8 | ✅ |  |
| D03 | Push | member | Cleanup: B deletes probe token | `DELETE /devices/qa-probe-1793709500` | 200 | 200, 404 | 174.1 | ✅ |  |
| R00 | Recipes | admin | Seed Chicken on L2 (for duplicate-import check) | `POST /lists/{id}/items` | 201 | 201, 209 | 297.3 | ✅ |  |
| R01 | Recipes | member | Member creates recipe with ingredients | `POST /recipes/groups/{id}/recipes` | 201 | 201 | 349.3 | ✅ |  |
| R02 | Recipes | admin | List group recipes | `GET /recipes/groups/{id}/recipes` | 200 | 200 | 200.3 | ✅ |  |
| R03 | Recipes | admin | Recipe detail | `GET /recipes/{id}` | 200 | 200 | 174.4 | ✅ |  |
| R04 | Recipes | admin | Malformed recipe id (expect 404) | `GET /recipes/not-a-uuid` | 500 | 404 | 166.2 | ❌ | F-22 |
| R05 | Recipes | admin | Admin (not owner) renames recipe | `PATCH /recipes/{id}` | 200 | 200 | 204.7 | ✅ |  |
| R06 | Recipes | admin | Import recipe into list | `POST /recipes/lists/{id}/items/from-recipe/{id}` | 201 | 201 | 302.6 | ✅ |  |
| R07 | Recipes | admin | Imported duplicates are merged like manual adds | `GET /lists/{id}/items` | 200 | 200 | 197.9 | ❌ | F-12 |
| R08 | Recipes | admin | Admin removes recipe via US-12 route | `DELETE /groups/{id}/recipes/{id}` | 500 | 204 | 216.5 | ❌ | F-22 |
| R09 | Recipes | member | Owner deletes recipe (fallback route) | `DELETE /recipes/{id}` | 200 | 200, 404 | 184.4 | ✅ |  |
| A01 | Groups | admin | Transfer admin to B | `POST /groups/{id}/transfer-admin` | 200 | 200 | 192.2 | ✅ |  |
| A02 | Groups | member | Former admin can no longer rename | `PATCH /groups/{id}` | 403 | 403 | 167.2 | ✅ |  |
| A03 | Groups | admin | New admin transfers back | `POST /groups/{id}/transfer-admin` | 200 | 200 | 187.4 | ✅ |  |
| A04 | Groups | admin | Admin cannot remove self | `DELETE /groups/{id}/members/{id}` | 400 | 400 | 179.4 | ✅ |  |
| A05 | Groups | admin | Admin removes member B | `DELETE /groups/{id}/members/{id}` | 204 | 204 | 187.1 | ✅ |  |
| A06 | Groups | outsider | Removed member loses access | `GET /groups/{id}` | 403 | 403 | 168.7 | ✅ |  |
| A07 | Realtime | admin | Item added after removal | `POST /lists/{id}/items` | 201 | 201 | 254.3 | ✅ |  |
| A08 | Groups | member | B re-joins | `POST /groups/join` | 200 | 200 | 252.3 | ✅ |  |
| A09 | Groups | admin | Admin cannot leave while others remain | `POST /groups/{id}/leave` | 400 | 400 | 168.9 | ✅ |  |
| A10 | Groups | member | Member leaves | `POST /groups/{id}/leave` | 200 | 200 | 198.4 | ✅ |  |
| A11 | Groups | member | B re-joins for delete broadcast | `POST /groups/join` | 200 | 200 | 206.4 | ✅ |  |
| X01 | Lists | admin | Delete list that has completed trips | `DELETE /lists/{id}` | 204 | 204 | 199.6 | ✅ |  |
| X02 | Groups | admin | Admin deletes group | `DELETE /groups/{id}` | 204 | 204 | 201.9 | ✅ |  |
| X03 | Groups | member | Deleted group is gone | `GET /groups/{id}` | 404 | 404 | 153.2 | ✅ |  |

### 14.2 Socket.IO delivery checks

| ID | Event | From → To | Expected | Delivered | ms from request | Payload (B) | Result |
|---|---|---|---|---|---|---|---|
| G03a | `group.member_joined` | B → A | arrive | yes | 259.3 | 405 | ✅ |
| G03b | `group.membership_changed` | B → B | arrive | yes | 263.4 | 434 | ✅ |
| G08a | `group.updated` | A → B | arrive | yes | 201.5 | 527 | ✅ |
| L01a | `list.created` | A → B | arrive | yes | 188.0 | 583 | ✅ |
| L02a | `list.created` | B → A | arrive | yes | 183.0 | 535 | ✅ |
| L05a | `list.updated` | A → B | arrive | yes | 213.9 | 585 | ✅ |
| I01a | `item.added` | B → A | arrive | yes | 293.8 | 941 | ✅ |
| I02a | `item.updated` | A → B | arrive | yes | 280.4 | 940 | ✅ |
| I13a | `item.updated` | A → B | arrive | yes | 220.1 | 840 | ✅ |
| I15a | `item.purchased` | B → A | arrive | yes | 230.3 | 873 | ✅ |
| I17a | `item.unpurchased` | B → A | arrive | yes | 234.9 | 840 | ✅ |
| I21a | `item.updated` | A → B | arrive | yes | 1452.4 | 994 | ✅ |
| I23a | `item.deleted` | B → A | arrive | yes | 210.6 | 216 | ✅ |
| T01a | `trip.assigned` | A → B | arrive | yes | 196.5 | 466 | ✅ |
| T01b | `trip.assigned` | A → A | arrive | yes | 194.0 | 466 | ✅ |
| T07a | `item.added` | A → B | arrive | yes | 261.8 | 866 | ✅ |
| T09a | `trip.heading_out` | B → A | arrive | yes | 191.9 | 397 | ✅ |
| T12a | `trip.asked` | B → A | arrive | yes | 180.7 | 335 | ✅ |
| T12b | `trip.asked` | B → B | must not arrive | no | — | — | ✅ |
| T14a | `trip.completed` | B → A | arrive | yes | 260.9 | 993 | ✅ |
| T14b | `list.completed` | B → A | arrive | yes | 256.0 | 603 | ✅ |
| T28a | `item.bulk_deleted` | A → B | arrive | yes | 207.0 | 180 | ✅ |
| C02a | `trip.cancelled` | B → A | arrive | yes | 172.0 | 499 | ✅ |
| R01a | `recipe.created` | B → A | arrive | yes | 350.8 | 889 | ✅ |
| R06a | `list.items_imported` | A → B | arrive | yes | 301.0 | 234 | ✅ |
| A01a | `group.admin_transferred` | A → B | arrive | yes | 194.5 | 170 | ✅ |
| A05a | `group.member_removed` | A → A | arrive | yes | 177.3 | 167 | ✅ |
| A05b | `group.membership_changed` | A → B | arrive | yes | 178.7 | 73 | ✅ |
| A07a | `item.added` | A → B | must not arrive | no | — | — | ✅ |
| A10a | `group.member_left` | B → A | arrive | yes | 193.0 | 109 | ✅ |
| X02a | `group.deleted` | A → B | arrive | yes | 203.9 | 109 | ✅ |

### 14.3 Database checks (read-only)

| ID | Check | Expected | Actual | Result | Finding |
|---|---|---|---|---|---|
| DB01 | Group row + admin membership written | 1 row: household/admin | `[('household', 'admin')]` | ✅ |  |
| DB02 | Idempotent purchase wrote exactly 1 'consumed' + 1 'restocked' | consumed=1, restocked=1 | `[('consumed', 1), ('restocked', 1)]` | ✅ |  |
| DB03 | Trip closed and only bought items claimed | status=completed, 2 claimed items | `[('completed', 2, 2)]` | ✅ |  |
| DB04 | Buyer's trip must still be active after non-buyer /complete | status=active | `[('completed',)]` | ❌ | F-13 |
| DB05 | Yogurt's created/updated history survives item deletion | >=2 rows (model says ON DELETE SET NULL) | `[(0,)]` | ❌ | F-16 |
| DB06 | FCM probe: invalid token pruned only if Firebase is configured | 0 rows (FCM rejected the fake token and it was pruned) | `[(1,)]` | ❌ | F-01 |
| DB07 | No orphan rows left for deleted group | 0 rows | `[(0,)]` | ✅ |  |

---

<sub>Prepared by the Zaytona QA pass, 2026-11-03. Evidence files are in `qa/`.</sub>
