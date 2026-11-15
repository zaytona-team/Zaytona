# QA findings — backend

Findings from the end-to-end QA run of **2026-11-03** that need a change in the Flask API, the database or the Render setup, grouped by feature. A finding that also needs an app change is listed in both branches, and each list describes its own side.

- **Tested:** `backend` @ `fdd14c7` (deployed on Render) with the app at `frontend` @ `04350cb`. Code links point to `455beb3` — the tested code plus the `bootstrap-supabase` command.
- **Full report and evidence:** [`QA` › README.md](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md) — screenshots, device logs, API, Socket.IO and database results.
- **App side:** [`frontend` › QA_FINDINGS.md](https://github.com/zaytona-team/Zaytona.app/blob/frontend/QA_FINDINGS.md)
- **IDs** are the report's `F-xx` numbers.

Evidence: ✅ reproduced end-to-end · 🔬 confirmed on the live database or protocol · 📖 confirmed by code review

## Contents

1. [Summary](#summary)
2. [All findings](#all-findings)
3. [Findings by feature](#findings-by-feature)
   1. [Authentication & onboarding](#authentication--onboarding)
   2. [Profile & settings](#profile--settings)
   3. [Groups](#groups)
   4. [Shopping lists](#shopping-lists)
   5. [Items & catalog](#items--catalog)
   6. [Trips & buying](#trips--buying)
   7. [History](#history)
   8. [Notifications & reminders](#notifications--reminders)
   9. [Real-time sync](#real-time-sync)
   10. [Recipes](#recipes)
   11. [Localization (Arabic, RTL, dates)](#localization-arabic-rtl-dates)
   12. [Platform & cross-cutting](#platform--cross-cutting)

## Summary

**26 of the 40 findings** need a backend change — **17** backend only and **9** shared with the app. F-08 was resolved during the run.

```mermaid
pie showData
    title Backend findings by severity (26)
    "Critical" : 2
    "High" : 5
    "Medium" : 12
    "Low" : 7
```

```mermaid
pie showData
    title Where the fix lands (26)
    "Backend only" : 17
    "Shared with the app" : 9
```

```mermaid
xychart-beta
    title "Findings by feature"
    x-axis ["Auth", "Profile", "Groups", "Lists", "Items", "Trips", "History", "Notify", "Real-time", "Recipes", "L10n", "Platform"]
    y-axis "Findings" 0 --> 7
    bar [2, 1, 2, 2, 2, 3, 2, 2, 1, 1, 2, 6]
```

### By feature and severity

| Feature | Critical | High | Medium | Low | Total |
|---|---|---|---|---|---|
| Authentication & onboarding | — | [F-08](#f-08) | [F-24](#f-24) | — | 2 |
| Profile & settings | — | — | — | [F-34](#f-34) | 1 |
| Groups | — | — | [F-21](#f-21) | [F-32](#f-32) | 2 |
| Shopping lists | — | — | [F-10](#f-10), [F-15](#f-15) | — | 2 |
| Items & catalog | — | — | [F-12](#f-12) | [F-37](#f-37) | 2 |
| Trips & buying | — | — | [F-13](#f-13), [F-14](#f-14), [F-17](#f-17) | — | 3 |
| History | — | — | [F-16](#f-16) | [F-35](#f-35) | 2 |
| Notifications & reminders | [F-01](#f-01) | [F-09](#f-09) | — | — | 2 |
| Real-time sync | [F-02](#f-02) | — | — | — | 1 |
| Recipes | — | — | [F-22](#f-22) | — | 1 |
| Localization (Arabic, RTL, dates) | — | [F-07](#f-07) | — | [F-26](#f-26) | 2 |
| Platform & cross-cutting | — | [F-05](#f-05), [F-06](#f-06) | [F-20](#f-20), [F-25](#f-25) | [F-38](#f-38), [F-39](#f-39) | 6 |
| **Total** | **2** | **5** | **12** | **7** | **26** |

### Fix first

| # | Findings | Change | Effort |
|---|---|---|---|
| 1 | [F-01](#f-01) | Set `FIREBASE_CREDENTIALS_JSON` on Render | minutes |
| 2 | [F-02](#f-02) | Give a reason when the socket handshake is refused (pairs with the app fix) | small |
| 3 | [F-06](#f-06) | Patch psycopg2 with `psycogreen` | one line |
| 4 | [F-05](#f-05) | Paid instance or scheduled ping | minutes |
| 5 | [F-07](#f-07) | Store Arabic text as typed | small |
| 6 | [F-10](#f-10), [F-12](#f-12) – [F-16](#f-16) | List counts, merge rule, trip-state checks, clear-list scope, history foreign key | small – medium |
| 7 | [F-09](#f-09) | Run the reminder and retention jobs | medium |

## All findings

| ID | Severity | Feature | Layer | Finding |
|---|---|---|---|---|
| [F-01](#f-01) | Critical | Notifications & reminders | Backend | No push notification is ever delivered |
| [F-02](#f-02) | Critical | Real-time sync | Both | Live updates stop after the app has been away for 15 minutes |
| [F-05](#f-05) | High | Platform & cross-cutting | Both | First request after idle takes 43–73 seconds |
| [F-06](#f-06) | High | Platform & cross-cutting | Backend | Requests are processed one at a time |
| [F-07](#f-07) | High | Localization (Arabic, RTL, dates) | Backend | Arabic text is rewritten when saved |
| [F-08](#f-08) | High | Authentication & onboarding | Backend | Test account B was not on the production OTP whitelist *(resolved)* |
| [F-09](#f-09) | High | Notifications & reminders | Backend | Reminder and retention jobs never run |
| [F-10](#f-10) | Medium | Shopping lists | Both | List cards count items that already moved to trip history |
| [F-12](#f-12) | Medium | Items & catalog | Both | Adding an item that is already on the list merges it silently and drops details |
| [F-13](#f-13) | Medium | Trips & buying | Backend | Any member can close another member's active trip |
| [F-14](#f-14) | Medium | Trips & buying | Backend | Trip actions ignore the trip's state |
| [F-15](#f-15) | Medium | Shopping lists | Backend | Clearing a list also deletes the items stored in trip history |
| [F-16](#f-16) | Medium | History | Backend | Deleting an item deletes its history |
| [F-17](#f-17) | Medium | Trips & buying | Both | A wrong buyer assignment cannot be undone |
| [F-20](#f-20) | Medium | Platform & cross-cutting | Backend | Ordinary text is rejected as "disallowed characters" |
| [F-21](#f-21) | Medium | Groups | Backend | Leaving your personal group deletes it with all its lists |
| [F-22](#f-22) | Medium | Recipes | Backend | Server errors (500) instead of 4xx on recipe and item requests |
| [F-24](#f-24) | Medium | Authentication & onboarding | Backend | OTP bypass is always on, and OTP endpoints have no rate limit |
| [F-25](#f-25) | Medium | Platform & cross-cutting | Both (repository) | A GitHub access token is stored in plain text in a local clone |
| [F-26](#f-26) | Low | Localization (Arabic, RTL, dates) | Both | Server error messages appear in English inside the Arabic UI |
| [F-32](#f-32) | Low | Groups | Backend | Groups are listed in no defined order |
| [F-34](#f-34) | Low | Profile & settings | Both | The selected avatar is saved with a trailing "?" and the activity log shows no avatar |
| [F-35](#f-35) | Low | History | Both | The documented Undo for bulk delete is not implemented |
| [F-37](#f-37) | Low | Items & catalog | Backend | Item photo upload trusts the file type sent by the client |
| [F-38](#f-38) | Low | Platform & cross-cutting | Backend | API conventions: status 209, recipe routes under /recipes, trip paths in Swagger |
| [F-39](#f-39) | Low | Platform & cross-cutting | Backend | Missing indexes on frequent lookups |

## Findings by feature

### Authentication & onboarding

<sub>US-01, US-02, US-36 · sign-up, log-in, OTP, first launch · 2 findings</sub>

<a id="f-08"></a>

#### F-08 · Test account B was not on the production OTP whitelist

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **High** | Authentication & onboarding | Backend only | ✅ reproduced end-to-end |

**Resolved** on Render on 2026-11-03 (live at 12:34 UTC).

**What happens.** Every log-in for the second documented test account sent a real, paid OTP, and the bypass code was refused.

**Evidence.** `POST /auth/login {+966555455545}` → `otp_method: "sms"` (two real OTPs were sent during the run); `POST /auth/otp/verify {token: 4444}` → 422.

**Where.**

- [`app/config.py:72-75`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/config.py#L72-L75) — the whitelist falls back to `+966555455544` alone when `DEV_OTP_WHITELIST_PHONES` is not set.

**Fix.** `DEV_OTP_WHITELIST_PHONES=+966555455544,+966555455545` on Render. To check without sending an OTP: `POST /api/v1/auth/otp/verify {"phone": "+966555455545", "token": "4444"}` must return 200.

<a id="f-24"></a>

#### F-24 · OTP bypass is always on, and OTP endpoints have no rate limit

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Medium** | Authentication & onboarding | Backend only | 📖 code review |

**What happens.** A fixed bypass code works in production for every whitelisted number, and anyone can call log-in or resend repeatedly; each call for a real number is a paid Authentica send.

**Evidence.** Code review.

**Where.**

- [`app/config.py:71-75`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/config.py#L71-L75) — `DEV_OTP_CODE` defaults to `4444` and `DEV_OTP_ENABLED = True` in every environment.
- [`app/api/v1/auth.py`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/api/v1/auth.py) — no rate limiting on `/auth/login`, `/auth/register`, `/auth/otp/resend` or `/auth/otp/verify` (no Flask-Limiter or equivalent in the project).

**Fix.** Read `DEV_OTP_ENABLED` from the environment and keep it off in production except for review accounts; rotate the code; add per-phone and per-IP limits to the OTP endpoints.

### Profile & settings

<sub>US-03 · account, avatar, log-out · 1 finding</sub>

<a id="f-34"></a>

#### F-34 · The selected avatar is saved with a trailing "?" and the activity log shows no avatar

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Low** | Profile & settings · also History | Backend + frontend | ✅ reproduced end-to-end |

**What happens.** After choosing a preset avatar, the stored URL differs from the catalogue URL by a trailing `?`, and activity-log rows show an empty avatar circle.

**Evidence.** `/auth/avatars` returns `…/av-6.png`; `/auth/profile/avatar/select` stored `…/av-6.png?` for account A; empty avatar in the activity log ([A33](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A33_history_actions.png)).

**Where — backend.**

- [`app/api/v1/auth.py:279`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/api/v1/auth.py#L279) — `select` stores the result of `get_public_url()` as is, while the avatar list strips the trailing `?` (line 241).

**Fix — backend.** Strip the trailing `?` in `select` as well, or build avatar URLs in one shared helper.

**App side.** The activity-log tile shows an empty avatar → [frontend list › F-34](https://github.com/zaytona-team/Zaytona.app/blob/frontend/QA_FINDINGS.md#f-34)

### Groups

<sub>US-04 – US-10, US-13 · personal group, create, join, members, admin · 2 findings</sub>

<a id="f-21"></a>

#### F-21 · Leaving your personal group deletes it with all its lists

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Medium** | Groups | Backend only | 📖 code review |

**What happens.** If the leave endpoint is called for a personal group, the group and all its lists are deleted. The app hides the button, so this is reachable only through the API.

**Evidence.** Code review — not executed, because it would delete a real personal group.

**Where.**

- [`app/services/facade/groups.py:180-187`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/services/facade/groups.py#L180-L187) — `leave_group` deletes the group when the caller is the last member, without the `type == "individual"` check that `delete_group` has (line 225).

**Fix.** Reject leaving an `individual` group with 400.

<a id="f-32"></a>

#### F-32 · Groups are listed in no defined order

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Low** | Groups | Backend only | ✅ reproduced end-to-end |

**What happens.** New groups appear at the bottom of the drawer, below older ones, in whatever order the database returns.

**Evidence.** The two new groups appeared at the end of a 14-group drawer ([A44](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A44_drawer_after_create.png)).

**Where.**

- [`app/persistence/repositories/group_repository.py:96-102`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/persistence/repositories/group_repository.py#L96-L102) — `list_groups_for_user` has no `ORDER BY`.

**Fix.** Order by `GroupMember.joined_at.desc()` so the order is stable and the newest groups come first.

### Shopping lists

<sub>US-11, US-14, US-23 · list cards, create / rename / delete, clear list · 2 findings</sub>

<a id="f-10"></a>

#### F-10 · List cards count items that already moved to trip history

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Medium** | Shopping lists · also Trips & buying | Backend + frontend | ✅ reproduced end-to-end |

**What happens.** The list card in the group view shows more items than the list holds (card "3", list shows 2). After a trip is finished the card keeps the old count while the list is empty, and cards do not update when items change live.

**Evidence.** Personal list "hhh": card 3, list 2. After finishing a 2-item trip on "QA UI List" the card still said 2 while the list was empty ([A13](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A13_relaunch_logged_in.png), [A30](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A30_after_finish.png), [A31](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A31_list_after_trip.png)).

**Where — backend.**

- [`app/persistence/repositories/item_repository.py:218-238`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/persistence/repositories/item_repository.py#L218-L238) — `counts_for_lists` counts every row of the list, including rows already claimed by a trip (`trip_id` set); the list itself shows only rows with `trip_id IS NULL`.

**Fix — backend.** Add `ListItem.trip_id.is_(None)` to the counts query's filter.

**App side.** The group view does not refresh card counts on live `item.*` events → [frontend list › F-10](https://github.com/zaytona-team/Zaytona.app/blob/frontend/QA_FINDINGS.md#f-10)

<a id="f-15"></a>

#### F-15 · Clearing a list also deletes the items stored in trip history

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Medium** | Shopping lists · also History (trip history) | Backend only | ✅ reproduced end-to-end |

**What happens.** Using "Clear list" removes the items of past trips as well, so trip history loses its contents.

**Evidence.** Clearing a list that showed 2 items answered `Deleted 4 items`; the completed trip then held 0 items ([T28](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#141-api-cases), [T29](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#141-api-cases)).

**Where.**

- [`app/persistence/repositories/item_repository.py:137-141`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/persistence/repositories/item_repository.py#L137-L141) — `bulk_delete_by_list` deletes every row of the list, including rows claimed by completed trips.

**Fix.** Delete only rows with `trip_id IS NULL` (the active list).

### Items & catalog

<sub>US-16, US-21, US-22, US-25 · add / edit / delete, duplicates, photos, catalog · 2 findings</sub>

<a id="f-12"></a>

#### F-12 · Adding an item that is already on the list merges it silently and drops details

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Medium** | Items & catalog | Backend + frontend | ✅ reproduced end-to-end |

**What happens.** When a member adds an item that is already on the list with the same name and unit, the server adds the quantity to the existing row and discards the new brand, note and urgency — even when the user saw the non-blocking "possible duplicate" hint and chose to add anyway.

**Evidence.** B added `Milk 2 L (Almarai)`; A then added `milk 1 L, brand Nadec, note "low fat", urgent` → 209 and a single row: quantity 3, brand Almarai, no note, not urgent ([I02](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#141-api-cases)). Importing a recipe never merges: two separate "Chicken" rows ([R07](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#141-api-cases)).

**Where — backend.**

- [`app/services/facade/items.py:166-187`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/services/facade/items.py#L166-L187) — same name and same unit → `quantity +=` on the existing row; the brand, notes and urgency of the new request are ignored.
- [`app/services/facade/recipes.py:109`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/services/facade/recipes.py#L109) — `import_recipe_to_list` never merges, so the two add paths follow different duplicate rules.

**Fix — backend.** Merge only when the client asks for it (for example `merge: true`), otherwise add a separate row. When merging, keep the stronger urgency and append the note. Use the same rule (name + brand + unit) for manual add and recipe import.

**App side.** The app cannot pass the user's "add anyway" choice, and its quick-add merge rule differs from the server's → [frontend list › F-12](https://github.com/zaytona-team/Zaytona.app/blob/frontend/QA_FINDINGS.md#f-12)

**Related.** [ISSUES.md #23](https://github.com/zaytona-team/Zaytona.app/blob/backend/ISSUES.md) wired the duplicate hint into the manual add path.

<a id="f-37"></a>

#### F-37 · Item photo upload trusts the file type sent by the client

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Low** | Items & catalog | Backend only | 📖 code review |

**What happens.** Any file can be stored in the public `item-images` bucket if the client labels it as an image.

**Evidence.** Code review.

**Where.**

- [`app/api/v1/items.py:201`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/api/v1/items.py#L201) passes `file.mimetype`, which the client sets; [`app/services/facade/items.py:477-515`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/services/facade/items.py#L477-L515) checks only that value against `ALLOWED_IMAGE_TYPES`, and [`app/services/providers/supabase_storage_provider.py:44-69`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/services/providers/supabase_storage_provider.py#L44-L69) uploads with it.

**Fix.** Check the file's magic bytes (or open it with Pillow and call `verify()`) before uploading.

### Trips & buying

<sub>US-15, US-26, US-38 · assign buyer, buying view, finish / cancel trip · 3 findings</sub>

<a id="f-13"></a>

#### F-13 · Any member can close another member's active trip

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Medium** | Trips & buying | Backend only | ✅ reproduced end-to-end |

**What happens.** While one member is the assigned buyer, any other member can finish the list, which marks the buyer's trip as completed under them.

**Evidence.** B was the buyer of "QA Lock Test"; A, who was not the buyer, called `PATCH /lists/{id}/complete` → 200, and B's trip became `completed` ([T23](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#141-api-cases), [DB04](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#143-database-checks-read-only)).

**Where.**

- [`app/services/facade/lists.py:148-196`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/services/facade/lists.py#L148-L196) — `complete_list` only checks membership (line 176) and adopts the active trip whoever its buyer is (lines 183–196), while `complete_trip` is buyer-only.

**Fix.** In `complete_list`, return 403 when the list has an active trip whose `buyer_id` is not the caller.

**Related.** The buyer lock was added in [ISSUES.md #20](https://github.com/zaytona-team/Zaytona.app/blob/backend/ISSUES.md); this path bypasses it.

<a id="f-14"></a>

#### F-14 · Trip actions ignore the trip's state

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Medium** | Trips & buying · also History (trip history) | Backend only | ✅ reproduced end-to-end |

**What happens.** A completed or cancelled trip can still be cancelled, completed, announced or asked about. Cancelling a completed trip removes it from trip history.

**Evidence.** Completed trip → `PATCH /trips/{id}/cancel` → 200, and `GET /lists/{id}/trips` went from 1 trip to 0 ([T19](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#141-api-cases), [T20](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#141-api-cases)); cancelling twice → 200 ([C03](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#141-api-cases)); heading-out on a cancelled trip → 200 ([C04](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#141-api-cases)).

**Where.**

- [`app/services/facade/trips.py:55-63`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/services/facade/trips.py#L55-L63) `announce_heading_out`, [`app/services/facade/trips.py:104-112`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/services/facade/trips.py#L104-L112) `ask_trip_group`, [`app/services/facade/trips.py:154-172`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/services/facade/trips.py#L154-L172) `complete_trip`, [`app/services/facade/trips.py:198-208`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/services/facade/trips.py#L198-L208) `cancel_trip` — each checks only that the caller is the buyer; none checks `trip.status`.

**Fix.** Allow these actions only while `trip.status == "active"`; otherwise return 409.

<a id="f-17"></a>

#### F-17 · A wrong buyer assignment cannot be undone

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Medium** | Trips & buying | Backend + frontend | 📖 code review |

**What happens.** Once a buyer is assigned, nobody can cancel the trip or change the buyer from the app, and only the buyer can tick items — so a wrong assignment locks ticking for everyone else.

**Evidence.** Code review.

**Where — backend.**

- [`app/services/facade/trips.py:198-206`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/services/facade/trips.py#L198-L206) — `cancel_trip` accepts only the buyer, so an admin cannot release a trip whose buyer is unavailable; there is no reassign operation.

**Fix — backend.** Let the group admin cancel any active trip, and either add a reassign operation or document cancel + assign as the way to change the buyer.

**App side.** The app has no cancel-trip or change-buyer action → [frontend list › F-17](https://github.com/zaytona-team/Zaytona.app/blob/frontend/QA_FINDINGS.md#f-17)

### History

<sub>US-28, US-29 · activity log, trip history, undo · 2 findings</sub>

<a id="f-16"></a>

#### F-16 · Deleting an item deletes its history

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Medium** | History | Backend only | ✅ reproduced · 🔬 protocol / database |

**What happens.** When an item is deleted, its "added" and "edited" entries disappear from the activity log, although the log is meant to outlive the item.

**Evidence.** Yogurt was added and edited (2 history rows), then deleted → 0 rows left for it ([DB05](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#143-database-checks-read-only)). The live foreign key is `list_actions_list_item_id_fkey … ON DELETE CASCADE`.

**Where.**

- [`app/models/history.py:31-35`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/models/history.py#L31-L35) — the model declares `ondelete="SET NULL"`, but the live table was created earlier with `ON DELETE CASCADE`; `db.create_all()` never changes existing constraints.

**Fix.** Run once on Supabase:

```sql
alter table list_actions drop constraint list_actions_list_item_id_fkey;
alter table list_actions add constraint list_actions_list_item_id_fkey
  foreign key (list_item_id) references list_items (list_item_id) on delete set null;
```

<a id="f-35"></a>

#### F-35 · The documented Undo for bulk delete is not implemented

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Low** | History · also Shopping lists (clear list) | Backend + frontend | 📖 code review |

**What happens.** The most recent "clear list" entry in the activity log is supposed to offer a time-limited Undo. No entry ever does.

**Evidence.** Code review.

**Where — backend.**

- [`app/models/history.py:42-43`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/models/history.py#L42-L43) — `undo_available_until` and `is_undone` exist, but nothing writes them (`bulk_delete_list_items`, [`app/services/facade/items.py:355`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/services/facade/items.py#L355)), and there is no undo endpoint.

**Fix — backend.** Set `undo_available_until` on the bulk-delete entry, keep the deleted rows restorable until then, and add an undo endpoint — or drop the rule from the documentation.

**App side.** The app has no Undo action and `canUndo` is always false → [frontend list › F-35](https://github.com/zaytona-team/Zaytona.app/blob/frontend/QA_FINDINGS.md#f-35)

### Notifications & reminders

<sub>US-31, US-32 · push, device registration, buyer alerts, reminders · 2 findings</sub>

<a id="f-01"></a>

#### F-01 · No push notification is ever delivered

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Critical** | Notifications & reminders · also Trips & buying (buyer alerts) | Backend only | ✅ reproduced end-to-end |

**What happens.** Buyer assignment, "I'm heading out", "ask members", reminders and "item added during the trip" alerts never reach a phone. The API still answers `200 {"message": "Notification sent successfully"}`, so nothing looks wrong.

**Evidence.** An invalid FCM token registered for account A was still stored after `POST /lists/{id}/notifications/remind-me` returned 200. FCM rejects such a token and the backend deletes rejected tokens, so the request never reached FCM. A `smoke-test-…` token registered on 2026-08-29 is also still stored ([DB06](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#143-database-checks-read-only), [`qa/results/fcm_probe.json`](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/results/fcm_probe.json)).

**Where.**

- [`app/config.py:93`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/config.py#L93) reads `FIREBASE_CREDENTIALS_JSON`; on Render the service-account JSON is stored under the name `FIREBASE`.
- [`app/services/providers/firebase_provider.py:40-46`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/services/providers/firebase_provider.py#L40-L46) — `_ensure_initialized()` raises when that variable is empty.
- [`app/services/facade/notifications.py:21-33`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/services/facade/notifications.py#L21-L33) — `_push_to_user` catches the error and returns 0 …
- [`app/services/facade/notifications.py:58`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/services/facade/notifications.py#L58) — … and the callers still return "Notification sent successfully" (also lines 73 and 84).

**Fix.** Add `FIREBASE_CREDENTIALS_JSON` on Render with the service-account JSON (or make the config read both names) and redeploy. Return the number of devices notified, with a warning when it is 0, instead of a fixed success message.

<a id="f-09"></a>

#### F-09 · Reminder and retention jobs never run

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **High** | Notifications & reminders · also History (7-day retention) | Backend only | 📖 code review |

**What happens.** The 12-hour "list still has items" reminder never fires, so the app's reminders setting has no effect, and completed trips and history are never purged, so the 7-day history rule does not hold.

**Evidence.** Code and deployment review: no broker, worker or beat process on Render.

**Where.**

- [`app/config.py:102-128`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/config.py#L102-L128) — Celery `beat_schedule`: reminders every 15 minutes, retention daily; `broker_url` falls back to `redis://localhost:6379/0`.
- [`app/tasks/reminders.py`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/tasks/reminders.py), [`app/tasks/retention.py`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/tasks/retention.py) — the two jobs.
- [`Procfile:1`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/Procfile#L1) — only the `web` process is started; `CELERY_BROKER_URL` is not set.

**Fix.** Add a Render Key Value (Redis) instance and a background worker running `celery -A make_celery:celery_app worker -B`, or replace both jobs with Render Cron Jobs that call small Flask CLI commands.

### Real-time sync

<sub>US-24 · Socket.IO live updates · 1 finding</sub>

<a id="f-02"></a>

#### F-02 · Live updates stop after the app has been away for 15 minutes

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Critical** | Real-time sync | Backend + frontend | ✅ reproduced · 🔬 protocol / database |

**What happens.** When the app returns after more than 15 minutes in the background, or starts with an old token, changes made by other family members stop appearing. Nothing tells the user; screens stay stale until the app is closed and reopened.

**Evidence.** A 15-minute-old access token was replayed: `GET /auth/me` → 401 (the app recovers through its refresh interceptor), but the Socket.IO handshake was rejected. On device A, two lists created by account B (12:47:03, 12:47:41) never appeared; after a force-stop the third appeared within 6 s ([A51](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A51_after_B_created_list.png), [A52](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A52_after_resume_B_list2.png), [A53](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A53_cold_start_B_list3.png), [A54](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A54_resume_only_B_list4.png), [`qa/results/ws_expiry.json`](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/results/ws_expiry.json)).

**Where — backend.**

- [`app/sockets/__init__.py:32-44`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/sockets/__init__.py#L32-L44) — `handle_connect` returns `False` for a missing, expired or invalid token, so the client receives a rejection without a reason.

**Fix — backend.** Raise `ConnectionRefusedError("token_expired")`, `("invalid_token")` or `("missing_token")` instead of returning `False`, so the app can tell an expired token (refresh and retry) from other failures.

**App side.** The app connects with the stored token, never refreshes it first and never retries after a rejection → [frontend list › F-02](https://github.com/zaytona-team/Zaytona.app/blob/frontend/QA_FINDINGS.md#f-02)

### Recipes

<sub>US-33 – US-37 · recipes, import into a list · 1 finding</sub>

<a id="f-22"></a>

#### F-22 · Server errors (500) instead of 4xx on recipe and item requests

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Medium** | Recipes · also Items & catalog | Backend only | ✅ reproduced end-to-end |

**What happens.** Some ordinary mistakes end in a 500 instead of a clear 4xx: an admin removing a recipe, a non-member reading recipes, a malformed recipe id, and a malformed catalog `item_id` when adding an item.

**Evidence.** Admin `DELETE /groups/{id}/recipes/{rid}` → 500 ([R08](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#141-api-cases)); non-member `GET /recipes/groups/{id}/recipes` → 500 ([IN07](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#141-api-cases)); `GET /recipes/not-a-uuid` → 500 ([R04](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#141-api-cases)); add item with `item_id: "not-a-uuid"` → 500 ([I06](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#141-api-cases)).

**Where.**

- [`app/services/facade/groups.py:252-262`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/services/facade/groups.py#L252-L262) → [`app/persistence/repositories/group_repository.py:200-206`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/persistence/repositories/group_repository.py#L200-L206) — `delete_recipe` deletes the recipe row but not its ingredients, and the foreign key has no cascade. `RecipeRepository.delete` ([`app/persistence/repositories/recipe_repository.py:36-39`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/persistence/repositories/recipe_repository.py#L36-L39)) already removes ingredients first.
- [`app/api/v1/recipes.py:56`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/api/v1/recipes.py#L56) and [`app/api/v1/recipes.py:72`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/api/v1/recipes.py#L72) — `_require_membership` runs outside the `_handle` error mapper, so its 403 becomes a 500; line 66 looks up `recipe_id` without checking that it is a UUID.
- [`app/services/facade/items.py:35-39`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/services/facade/items.py#L35-L39) — `_validate_item_id` exists but is never called; `add_list_item` looks up the raw `item_id` (lines 146–155).

**Fix.** Use `RecipeRepository.delete` in `remove_group_recipe`; wrap both recipe reads in `_handle`; validate UUIDs before lookups; call `_validate_item_id` in `add_list_item`.

**Related.** [ISSUES.md #12](https://github.com/zaytona-team/Zaytona.app/blob/backend/ISSUES.md) records the `item_id` validation as fixed, and [ISSUES.md #18](https://github.com/zaytona-team/Zaytona.app/blob/backend/ISSUES.md) added the recipe-removal route.

### Localization (Arabic, RTL, dates)

<sub>Arabic text, plurals, RTL, translations, local time · 2 findings</sub>

<a id="f-07"></a>

#### F-07 · Arabic text is rewritten when saved

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **High** | Localization (Arabic, RTL, dates) · also Profile, Groups, Lists, Items, Recipes (every stored name) | Backend only | ✅ reproduced end-to-end |

**What happens.** Names are stored with different letters from the ones typed — `ة→ه`, `أ/إ/آ/ٱ→ا`, `ى→ي`, and diacritics are removed. Users see their own and their family's names misspelled (`فاطمة → فاطمه`) and item names change (`قهوة → قهوه`).

**Evidence.** Group `عائلة الاختبار` was stored as `عائله الاختبار`, list `قائمة الشهر` as `قائمه الشهر`, item `قهوة` as `قهوه`. Existing production rows already contain the rewritten spelling.

**Where.**

- [`app/utils/validators.py:35-52`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/utils/validators.py#L35-L52) — `require_text()` passes every stored text through `normalize_if_arabic()` (lines 40 and 52): user names, group, list, item and recipe names, item notes.
- [`app/utils/text_utils.py:7-50`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/utils/text_utils.py#L7-L50) — the `pyarabic.araby.normalize` import (line 18) does not exist, so the manual fallback runs: `أ→ا` (line 36), `ة→ه` (42), `ى→ي` (45).

**Fix.** Store the text exactly as typed. Normalise only for comparison — a separate normalised column, or an index expression used by duplicate checks and search. Rows saved so far keep the rewritten spelling; the original letters cannot be recovered automatically.

<a id="f-26"></a>

#### F-26 · Server error messages appear in English inside the Arabic UI

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Low** | Localization (Arabic, RTL, dates) · also Authentication & onboarding, Groups | Backend + frontend | ✅ reproduced end-to-end |

**What happens.** Errors such as "Phone already registered" and "Invalid invite code" are shown in English on Arabic screens, and sign-up with a registered phone does not offer to log in instead.

**Evidence.** Snackbar "Phone already registered" on the Arabic sign-up screen ([A06](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A06_signup_409.png)); "Invalid invite code" on the Arabic join sheet ([A49](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A49_join_invalid_code.png)).

**Where — backend.**

- [`app/services/facade/errors.py:9-11`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/services/facade/errors.py#L9-L11) — `FacadeError` carries only an English `message` and a status; routes return it as is (for example [`app/api/v1/auth.py:101-102`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/api/v1/auth.py#L101-L102)). There is no stable error code the app could translate.

**Fix — backend.** Add a machine-readable `code` to error responses (for example `phone_already_registered`, `invalid_invite_code`, `already_member`).

**App side.** The app shows the server's text instead of a translated message → [frontend list › F-26](https://github.com/zaytona-team/Zaytona.app/blob/frontend/QA_FINDINGS.md#f-26)

### Platform & cross-cutting

<sub>hosting, performance, validation, API conventions, database, repository access · 6 findings</sub>

<a id="f-05"></a>

#### F-05 · First request after idle takes 43–73 seconds

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **High** | Platform & cross-cutting · also every feature (app start) | Backend + frontend | ✅ reproduced end-to-end |

**What happens.** The free Render instance sleeps after about 15 minutes without traffic. The first request after that takes 43–73 s, longer than the app's 30 s timeout, so the first screen of the day waits and then shows a network error.

**Evidence.** First request after idle: 42.96 s (`GET /categories/`, 2026-11-02 21:17 UTC) and 73.5 s (`POST /auth/otp/verify`, 2026-11-03 12:29 UTC); the following requests took under 0.5 s ([report §5.1](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#51-cold-start-free-instance-waking-up)).

**Where — backend.**

- [`Procfile:1`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/Procfile#L1) — one `web` process on the free instance type, which spins down when idle.

**Fix — backend.** Move the service to a paid instance (no spin-down), or ping it on a schedule (for example `GET /api/v1/categories/` every 10 minutes) during the hours the app is used.

**App side.** The app's 30 s timeout turns the wake-up into a generic network error → [frontend list › F-05](https://github.com/zaytona-team/Zaytona.app/blob/frontend/QA_FINDINGS.md#f-05)

<a id="f-06"></a>

#### F-06 · Requests are processed one at a time

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **High** | Platform & cross-cutting · also Real-time sync | Backend only | ✅ reproduced end-to-end |

**What happens.** When several family members use the app at once, each request and each live update waits for the ones before it, so response times grow with every extra user.

**Evidence.** Concurrent `GET /groups/{id}/lists`: one request 175 ms; 5 in parallel → p50 525 ms; 10 → 782 ms; 20 → 1 345 ms ([report §5.4](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#54-concurrency--the-single-worker-processes-requests-one-at-a-time)).

**Where.**

- [`requirements.txt:6`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/requirements.txt#L6) — `psycopg2-binary` is a C driver; `eventlet.monkey_patch()` ([`run.py:27`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/run.py#L27)) cannot make its socket calls cooperative.
- [`Procfile:1`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/Procfile#L1) — a single eventlet worker (`-w 1`), so every database call blocks all other requests and Socket.IO emits.

**Fix.** Add `psycogreen` to the requirements and call `psycogreen.eventlet.patch_psycopg()` right after `eventlet.monkey_patch()`. Running more workers instead also needs `SOCKETIO_MESSAGE_QUEUE_URL` (Redis) and a Redis-backed connection registry — [`app/sockets/registry.py`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/sockets/registry.py) is in-memory and only correct with one worker.

<a id="f-20"></a>

#### F-20 · Ordinary text is rejected as "disallowed characters"

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Medium** | Platform & cross-cutting · also Items, Lists, Groups, Profile, Recipes (every text field) | Backend only | ✅ reproduced end-to-end |

**What happens.** Names and notes that contain `;`, `--` or phrases such as "select … from …" are refused with `400 … contains disallowed characters`.

**Evidence.** Item note `2 trays; large` → 400 ([I09](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#141-api-cases)); `select the fresh ones from the bakery` → 400 ([I10](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#141-api-cases)).

**Where.**

- [`app/utils/validators.py:21-32`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/utils/validators.py#L21-L32) — `_SQL_INJECTION_RE` runs on every validated text field.

**Fix.** Remove the pattern. All queries go through SQLAlchemy with bound parameters, so text cannot change a query.

<a id="f-25"></a>

#### F-25 · A GitHub access token is stored in plain text in a local clone

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Medium** | Platform & cross-cutting | Repository (both branches) | 🔬 confirmed in the local clone |

**What happens.** A developer's local clone has a personal access token embedded in its `origin` URL. Anyone who can read that folder can push to every branch of this repository.

**Evidence.** `git remote get-url origin` in that clone contains a `ghp_…` token — seen on 2026-11-03 and still present on 2026-11-15.

**Where.**

- `.git/config` of a developer's local clone (`Documents/Zaytona.app`) — not in any branch of the repository.

**Fix.** Revoke the token on GitHub (Settings → Developer settings → Personal access tokens), then run `git remote set-url origin https://github.com/zaytona-team/Zaytona.app` in that clone and sign in through Git Credential Manager.

<a id="f-38"></a>

#### F-38 · API conventions: status 209, recipe routes under /recipes, trip paths in Swagger

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Low** | Platform & cross-cutting · also Items, Recipes, Trips | Backend only | 🔬 live database / protocol |

**What happens.** A merged item add returns the non-standard status 209; recipe routes are served under `/api/v1/recipes/…` (for example `/api/v1/recipes/groups/{id}/recipes`) instead of the documented paths; Swagger lists the trip routes as `//lists/…`.

**Evidence.** Live API responses and `swagger.json`.

**Where.**

- [`app/api/v1/items.py:84-85`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/api/v1/items.py#L84-L85) — 209 when the add was merged.
- [`app/__init__.py:110`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/__init__.py#L110) — `add_namespace(recipes_ns, path="")` falls back to `/recipes`; line 112 mounts `trips_ns` at `"/"`.

**Fix.** Return 200 with a `merged: true` flag (the app treats every 2xx the same, so it needs no change); mount recipes and trips with explicit paths; update the API table in the Stage 3 documentation.

<a id="f-39"></a>

#### F-39 · Missing indexes on frequent lookups

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Low** | Platform & cross-cutting · also History, Notifications, Trips | Backend only | 🔬 live database / protocol |

**What happens.** Deleting items (which touches their history), finding a device by its token and finding a list's active trip scan the whole table — harmless at today's size, slow as data grows.

**Evidence.** Live indexes: `list_actions` only on `list_id`; `user_devices` only on `user_id`; `trips` only on `list_id`.

**Where.**

- [`app/models/history.py:31-35`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/models/history.py#L31-L35) — the model declares an index on `list_item_id`, but the live table does not have it (`db.create_all()` does not change existing tables).
- [`app/models/user_device.py:20`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/models/user_device.py#L20) — no index on `fcm_token`; [`app/models/trip.py:25-31`](https://github.com/zaytona-team/Zaytona.app/blob/455beb3811ef0c638fda045205e2409f6f179721/zaytona/zaytona_api/app/models/trip.py#L25-L31) — no `(list_id, status)` index.

**Fix.** Run once on Supabase:

```sql
create index if not exists ix_list_actions_list_item_id on list_actions (list_item_id);
create index if not exists ix_user_devices_fcm_token on user_devices (fcm_token);
create index if not exists ix_trips_list_id_status on trips (list_id, status);
```
