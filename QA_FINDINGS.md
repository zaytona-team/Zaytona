# QA findings — frontend (mobile app)

Findings from the end-to-end QA run of **2026-11-03** that need a change in the Flutter app (`mobile/`), grouped by feature. A finding that also needs a backend change is listed in both branches, and each list describes its own side.

- **Tested:** `frontend` @ `04350cb` against the API at `backend` @ `fdd14c7` on Render. Code links point to `04350cb`.
- **Full report and evidence:** [`QA` › README.md](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md) — screenshots, device logs, API, Socket.IO and database results.
- **Backend side:** [`backend` › QA_FINDINGS.md](https://github.com/zaytona-team/Zaytona.app/blob/backend/QA_FINDINGS.md)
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

**23 of the 40 findings** need an app change — **14** frontend only and **9** shared with the backend.

```mermaid
pie showData
    title App findings by severity (23)
    "Critical" : 1
    "High" : 3
    "Medium" : 9
    "Low" : 10
```

```mermaid
pie showData
    title Where the fix lands (23)
    "Frontend only" : 14
    "Shared with the backend" : 9
```

```mermaid
xychart-beta
    title "Findings by feature"
    x-axis ["Auth", "Profile", "Groups", "Lists", "Items", "Trips", "History", "Notify", "Real-time", "Recipes", "L10n", "Platform"]
    y-axis "Findings" 0 --> 6
    bar [2, 2, 3, 1, 2, 1, 1, 2, 1, 1, 5, 2]
```

### By feature and severity

| Feature | Critical | High | Medium | Low | Total |
|---|---|---|---|---|---|
| Authentication & onboarding | — | — | [F-19](#f-19) | [F-31](#f-31) | 2 |
| Profile & settings | — | — | — | [F-33](#f-33), [F-34](#f-34) | 2 |
| Groups | — | [F-04](#f-04) | [F-40](#f-40) | [F-36](#f-36) | 3 |
| Shopping lists | — | — | [F-10](#f-10) | — | 1 |
| Items & catalog | — | — | [F-12](#f-12) | [F-30](#f-30) | 2 |
| Trips & buying | — | — | [F-17](#f-17) | — | 1 |
| History | — | — | — | [F-35](#f-35) | 1 |
| Notifications & reminders | — | [F-03](#f-03) | [F-18](#f-18) | — | 2 |
| Real-time sync | [F-02](#f-02) | — | — | — | 1 |
| Recipes | — | — | [F-23](#f-23) | — | 1 |
| Localization (Arabic, RTL, dates) | — | — | [F-11](#f-11) | [F-26](#f-26), [F-27](#f-27), [F-28](#f-28), [F-29](#f-29) | 5 |
| Platform & cross-cutting | — | [F-05](#f-05) | [F-25](#f-25) | — | 2 |
| **Total** | **1** | **3** | **9** | **10** | **23** |

### Fix first

| # | Findings | Change | Effort |
|---|---|---|---|
| 1 | [F-03](#f-03) | Register the device right after OTP verification | one line |
| 2 | [F-02](#f-02) | Fresh token before the socket handshake, retry on `connect_error`, reload after reconnect | small |
| 3 | [F-04](#f-04), [F-40](#f-40) | Close the create / join sheets on success; guard `emit` after `close` | small |
| 4 | [F-05](#f-05) | "Waking up the server" state and one retry on the first request | small |
| 5 | [F-19](#f-19), [F-11](#f-11) | OTP paste and autofill; show local time | small |
| 6 | [F-18](#f-18), [F-17](#f-17) | In-app buyer alerts; cancel trip / change buyer | small – medium |

## All findings

| ID | Severity | Feature | Layer | Finding |
|---|---|---|---|---|
| [F-02](#f-02) | Critical | Real-time sync | Both | Live updates stop after the app has been away for 15 minutes |
| [F-03](#f-03) | High | Notifications & reminders | Frontend | Device is not registered for push after log-in or sign-up |
| [F-04](#f-04) | High | Groups | Frontend | Create-group and join-group sheets stay open after success |
| [F-05](#f-05) | High | Platform & cross-cutting | Both | First request after idle takes 43–73 seconds |
| [F-10](#f-10) | Medium | Shopping lists | Both | List cards count items that already moved to trip history |
| [F-11](#f-11) | Medium | Localization (Arabic, RTL, dates) | Frontend | Dates and times are shown in UTC |
| [F-12](#f-12) | Medium | Items & catalog | Both | Adding an item that is already on the list merges it silently and drops details |
| [F-17](#f-17) | Medium | Trips & buying | Both | A wrong buyer assignment cannot be undone |
| [F-18](#f-18) | Medium | Notifications & reminders | Frontend | Buyer alerts ("heading out", "ask members") are never shown in the app |
| [F-19](#f-19) | Medium | Authentication & onboarding | Frontend | OTP boxes reject paste and SMS autofill |
| [F-23](#f-23) | Medium | Recipes | Frontend | Recipes exist only in the API |
| [F-25](#f-25) | Medium | Platform & cross-cutting | Both (repository) | A GitHub access token is stored in plain text in a local clone |
| [F-40](#f-40) | Medium | Groups | Frontend | The group page can stay on the loading spinner after joining |
| [F-26](#f-26) | Low | Localization (Arabic, RTL, dates) | Both | Server error messages appear in English inside the Arabic UI |
| [F-27](#f-27) | Low | Localization (Arabic, RTL, dates) | Frontend | Arabic plural forms are wrong |
| [F-28](#f-28) | Low | Localization (Arabic, RTL, dates) | Frontend | Phone number is shown backwards in the Arabic account screen |
| [F-29](#f-29) | Low | Localization (Arabic, RTL, dates) | Frontend | Untranslated text in Arabic mode |
| [F-30](#f-30) | Low | Items & catalog | Frontend | The "manual add" button covers the last row of the catalog |
| [F-31](#f-31) | Low | Authentication & onboarding | Frontend | Permission prompt before the first screen and a welcome notification on every launch |
| [F-33](#f-33) | Low | Profile & settings | Frontend | Log out has no confirmation and leaves profile data on the device |
| [F-34](#f-34) | Low | Profile & settings | Both | The selected avatar is saved with a trailing "?" and the activity log shows no avatar |
| [F-35](#f-35) | Low | History | Both | The documented Undo for bulk delete is not implemented |
| [F-36](#f-36) | Low | Groups | Frontend | The app re-fetches group detail repeatedly |

## Findings by feature

### Authentication & onboarding

<sub>US-01, US-02, US-36 · sign-up, log-in, OTP, first launch · 2 findings</sub>

<a id="f-19"></a>

#### F-19 · OTP boxes reject paste and SMS autofill

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Medium** | Authentication & onboarding | Frontend only | ✅ reproduced end-to-end |

**What happens.** Pasting the code or using the keyboard's SMS suggestion fills only the first box, and Confirm still sends the incomplete code.

**Evidence.** Typing "4444" in one burst filled only the first box ([A10](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A10_after_login.png)); Confirm then sent `token: "4"` → 400.

**Where.**

- [`packages/zaytona_design_system/lib/src/widgets/otp_field.dart:12-81`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/packages/zaytona_design_system/lib/src/widgets/otp_field.dart#L12-L81) — one `TextField(maxLength: 1)` per digit (line 81); focus moves only in `onChanged` (line 78). Used by [`lib/features/auth/presentation/pages/otp_page.dart:132`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/auth/presentation/pages/otp_page.dart#L132).

**Fix.** Use one hidden input with `AutofillHints.oneTimeCode` (or spread pasted text across the boxes), and keep Confirm disabled until all 4 digits are entered.

<a id="f-31"></a>

#### F-31 · Permission prompt before the first screen and a welcome notification on every launch

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Low** | Authentication & onboarding · also Notifications & reminders | Frontend only | ✅ reproduced end-to-end |

**What happens.** A blank screen with the system notification-permission dialog appears before any branding, and an English "Welcome to Zaytona" notification is posted every time the app starts.

**Evidence.** First launch ([A01](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A01_first_launch_permission.png)) and every later start ([A02](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A02_after_permission.png)).

**Where.**

- [`lib/main.dart:44-47`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/main.dart#L44-L47) — `main()` requests the permission and shows the hard-coded `Welcome to Zaytona` notification before the first frame, on every start.

**Fix.** Ask for notification permission after log-in with a short explanation; show the welcome notification once (store a flag) and localise it.

### Profile & settings

<sub>US-03 · account, avatar, log-out · 2 findings</sub>

<a id="f-33"></a>

#### F-33 · Log out has no confirmation and leaves profile data on the device

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Low** | Profile & settings | Frontend only | ✅ reproduced end-to-end |

**What happens.** One tap on "تسجيل الخروج" logs out immediately, and the previous user's last name and avatar stay in secure storage.

**Evidence.** Settings ([A38](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A38_logout_step.png)).

**Where.**

- [`lib/features/settings/presentation/pages/settings_page.dart:98-112`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/settings/presentation/pages/settings_page.dart#L98-L112) — `_logout()` runs directly from the tile's `onTap` (line 281), with no confirmation.
- [`lib/core/network/token_storage.dart:82-87`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/core/network/token_storage.dart#L82-L87) — `clearToken()` deletes the tokens, user id, first name and phone, but not `last_name` (line 12) or `avatar` (line 13).

**Fix.** Ask for confirmation before logging out, and delete `last_name` and `avatar` in `clearToken()`.

<a id="f-34"></a>

#### F-34 · The selected avatar is saved with a trailing "?" and the activity log shows no avatar

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Low** | Profile & settings · also History | Backend + frontend | ✅ reproduced end-to-end |

**What happens.** After choosing a preset avatar, the stored URL differs from the catalogue URL by a trailing `?`, and activity-log rows show an empty avatar circle.

**Evidence.** `/auth/avatars` returns `…/av-6.png`; `/auth/profile/avatar/select` stored `…/av-6.png?` for account A; empty avatar in the activity log ([A33](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A33_history_actions.png)).

**Where — app.**

- [`lib/features/histories/presentation/cubit/history_cubit.dart:61`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/histories/presentation/cubit/history_cubit.dart#L61) → [`lib/features/histories/presentation/widgets/history_group_tile.dart:28-30`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/histories/presentation/widgets/history_group_tile.dart#L28-L30) — the tile's avatar comes from the group-member lookup; in the run it rendered empty for account A.

**Fix — app.** Check that the member lookup carries the avatar URL into the tile, and re-test after the backend fix.

**Backend side.** The selected avatar URL is saved with a trailing `?` → [backend list › F-34](https://github.com/zaytona-team/Zaytona.app/blob/backend/QA_FINDINGS.md#f-34)

### Groups

<sub>US-04 – US-10, US-13 · personal group, create, join, members, admin · 3 findings</sub>

<a id="f-04"></a>

#### F-04 · Create-group and join-group sheets stay open after success

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **High** | Groups | Frontend only | ✅ reproduced end-to-end |

**What happens.** After "إنشاء المجموعة" the group is created but the sheet stays on screen, so users tap again and create a second identical group. The join sheet behaves the same way; the second tap shows "Already a member of this group".

**Evidence.** One tap → `POST /groups` 201; second tap → another 201; both "QA UI Family" groups appeared in the drawer ([A41](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A41_create_group_filled.png), [A42](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A42_group_created.png), [A43](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A43_after_group_sheet.png), [A44](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A44_drawer_after_create.png)). Join with code `m1pzjv` → 200, sheet still open, second tap → 409 ([B05](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/B05_join_code_lowercase.png), [B06](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/B06_after_join.png), [B07](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/B07_join_again_409.png)).

**Where.**

- [`lib/features/groups/presentation/pages/create_group_sheet.dart:81-85`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/groups/presentation/pages/create_group_sheet.dart#L81-L85) — on `CreateGroupSuccess` it calls `context.go('/groups/<id>')` without closing the bottom sheet.
- [`lib/features/groups/presentation/pages/join_group_sheet.dart:68-72`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/groups/presentation/pages/join_group_sheet.dart#L68-L72) — the same on `JoinGroupSuccess`.

**Fix.** Close the sheet (`Navigator.of(context).pop()`) and then navigate; keep the submit button disabled from the first tap until navigation finishes.

**Related.** [ISSUES.md #22](https://github.com/zaytona-team/Zaytona.app/blob/backend/ISSUES.md) replaced the join flow's `pop` with `context.go`; the sheet needs both — pop first, then go.

<a id="f-40"></a>

#### F-40 · The group page can stay on the loading spinner after joining

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Medium** | Groups | Frontend only | ✅ reproduced end-to-end |

**What happens.** Right after joining a group, the group page can stay on the spinner indefinitely; pressing Back leaves the app.

**Evidence.** Device B after joining: `Unhandled Exception: Bad state: Cannot emit new states after calling close` at `get_group_cubit.dart:29`, page stuck on the spinner ([B08](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/B08_group_after_join.png), [B09](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/B09_joined_group_member_view.png)).

**Where.**

- [`lib/features/groups/presentation/cubit/groups/get_group_cubit.dart:15-29`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/groups/presentation/cubit/groups/get_group_cubit.dart#L15-L29) — `load()` awaits two calls and emits after each without checking `isClosed`; the join sheet's navigation replaces the page while it is loading.

**Fix.** Return early when `isClosed` after every `await` (or use a shared `safeEmit`).

**Related.** [ISSUES.md #24](https://github.com/zaytona-team/Zaytona.app/blob/backend/ISSUES.md) fixed the same pattern in the OTP cubit.

<a id="f-36"></a>

#### F-36 · The app re-fetches group detail repeatedly

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Low** | Groups · also Platform (server load, [F-06](https://github.com/zaytona-team/Zaytona.app/blob/backend/QA_FINDINGS.md#f-06)) | Frontend only | ✅ reproduced end-to-end |

**What happens.** Every return to the group page reloads the group and its lists, even when nothing changed, which adds avoidable load on the single server worker ([F-06](https://github.com/zaytona-team/Zaytona.app/blob/backend/QA_FINDINGS.md#f-06)).

**Evidence.** 81 requests in a short session, including 17 × `GET /groups/{id}` and 16 × `GET /groups/{id}/lists` ([`qa/results/app_requests.json`](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/results/app_requests.json)).

**Where.**

- [`lib/features/groups/presentation/pages/group_view.dart:62-71`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/groups/presentation/pages/group_view.dart#L62-L71) — `didPopNext()` → `_refresh()` reloads both cubits whenever any page above is closed; more reloads at lines 82, 123 and 132–133, and [`lib/features/groups/presentation/cubit/groups/group_settings_cubit.dart:54`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/groups/presentation/cubit/groups/group_settings_cubit.dart#L54) fetches the group again.

**Fix.** Keep the loaded group in the cubit and refresh it from socket events (`group.updated`, `list.*`) instead of on every return to the page.

### Shopping lists

<sub>US-11, US-14, US-23 · list cards, create / rename / delete, clear list · 1 finding</sub>

<a id="f-10"></a>

#### F-10 · List cards count items that already moved to trip history

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Medium** | Shopping lists · also Trips & buying | Backend + frontend | ✅ reproduced end-to-end |

**What happens.** The list card in the group view shows more items than the list holds (card "3", list shows 2). After a trip is finished the card keeps the old count while the list is empty, and cards do not update when items change live.

**Evidence.** Personal list "hhh": card 3, list 2. After finishing a 2-item trip on "QA UI List" the card still said 2 while the list was empty ([A13](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A13_relaunch_logged_in.png), [A30](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A30_after_finish.png), [A31](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A31_list_after_trip.png)).

**Where — app.**

- [`lib/features/lists/presentation/cubit/lists/group_lists_cubit.dart:48-52`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/lists/presentation/cubit/lists/group_lists_cubit.dart#L48-L52) — the group view reloads on `list.*` events only, so card counts do not change on `item.added`, `item.deleted` or `item.purchased` (code review, [report §6.2](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#62-event-coverage--what-the-server-emits-vs-what-the-app-listens-to)).

**Fix — app.** Also listen to `item.added`, `item.deleted`, `item.bulk_deleted`, `item.purchased` and `item.unpurchased`, and refresh the affected card.

**Backend side.** The counts query includes rows that belong to finished trips → [backend list › F-10](https://github.com/zaytona-team/Zaytona.app/blob/backend/QA_FINDINGS.md#f-10)

### Items & catalog

<sub>US-16, US-21, US-22, US-25 · add / edit / delete, duplicates, photos, catalog · 2 findings</sub>

<a id="f-12"></a>

#### F-12 · Adding an item that is already on the list merges it silently and drops details

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Medium** | Items & catalog | Backend + frontend | ✅ reproduced end-to-end |

**What happens.** When a member adds an item that is already on the list with the same name and unit, the server adds the quantity to the existing row and discards the new brand, note and urgency — even when the user saw the non-blocking "possible duplicate" hint and chose to add anyway.

**Evidence.** B added `Milk 2 L (Almarai)`; A then added `milk 1 L, brand Nadec, note "low fat", urgent` → 209 and a single row: quantity 3, brand Almarai, no note, not urgent ([I02](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#141-api-cases)). Importing a recipe never merges: two separate "Chicken" rows ([R07](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#141-api-cases)).

**Where — app.**

- [`lib/features/items/presentation/pages/add_item_form_view.dart:82`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/items/presentation/pages/add_item_form_view.dart#L82) — the manual add form warns on a name-only match and lets the user continue (US-25), but cannot tell the server to add a separate row.
- [`lib/features/items/presentation/cubit/items/catalog_cubit.dart:60-88`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/items/presentation/cubit/items/catalog_cubit.dart#L60-L88) — catalog quick-add merges on the client by name + brand, while the server merges by name + unit.

**Fix — app.** Once the backend accepts it, send the user's choice with the add request, and use the server's rule for the quick-add merge too (see [`Documentation/backend-needs.md`](Documentation/backend-needs.md), "Duplicate-name detection ignores brand").

**Backend side.** The server merges on name + unit and drops brand, note and urgency → [backend list › F-12](https://github.com/zaytona-team/Zaytona.app/blob/backend/QA_FINDINGS.md#f-12)

**Related.** [ISSUES.md #23](https://github.com/zaytona-team/Zaytona.app/blob/backend/ISSUES.md) wired the duplicate hint into the manual add path.

<a id="f-30"></a>

#### F-30 · The "manual add" button covers the last row of the catalog

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Low** | Items & catalog | Frontend only | ✅ reproduced end-to-end |

**What happens.** The floating "إضافة يدوية" button hides the name and buttons of the bottom catalog card.

**Evidence.** Catalog page ([A22](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A22_catalog_page.png)).

**Where.**

- [`lib/features/items/presentation/pages/catalog_page.dart:251-252`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/items/presentation/pages/catalog_page.dart#L251-L252) — the grid's bottom padding does not leave room for the floating button.

**Fix.** Set the bottom padding to the button's height plus margin and the safe-area inset.

### Trips & buying

<sub>US-15, US-26, US-38 · assign buyer, buying view, finish / cancel trip · 1 finding</sub>

<a id="f-17"></a>

#### F-17 · A wrong buyer assignment cannot be undone

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Medium** | Trips & buying | Backend + frontend | 📖 code review |

**What happens.** Once a buyer is assigned, nobody can cancel the trip or change the buyer from the app, and only the buyer can tick items — so a wrong assignment locks ticking for everyone else.

**Evidence.** Code review.

**Where — app.**

- No call to `/trips/{id}/cancel` exists in `mobile/lib`; the trip UI has no cancel or change-buyer action (trip state lives in [`lib/features/items/presentation/cubit/trip/active_trip_cubit.dart`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/items/presentation/cubit/trip/active_trip_cubit.dart)).

**Fix — app.** Add "Cancel trip" for the buyer and the group admin, and "Change buyer" (cancel, then assign) for the admin.

**Backend side.** Only the buyer may cancel a trip, so an admin cannot release it → [backend list › F-17](https://github.com/zaytona-team/Zaytona.app/blob/backend/QA_FINDINGS.md#f-17)

### History

<sub>US-28, US-29 · activity log, trip history, undo · 1 finding</sub>

<a id="f-35"></a>

#### F-35 · The documented Undo for bulk delete is not implemented

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Low** | History · also Shopping lists (clear list) | Backend + frontend | 📖 code review |

**What happens.** The most recent "clear list" entry in the activity log is supposed to offer a time-limited Undo. No entry ever does.

**Evidence.** Code review.

**Where — app.**

- [`lib/features/histories/domain/entities/history_model.dart:72-74`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/histories/domain/entities/history_model.dart#L72-L74) — `canUndo` is derived from those fields and is therefore always false; no screen renders an Undo action.

**Fix — app.** Show Undo on the entry while `canUndo` is true and call the new endpoint (rule: `CLAUDE.md`, "Non-Obvious Business Rules").

**Backend side.** Nothing sets the undo fields and there is no undo endpoint → [backend list › F-35](https://github.com/zaytona-team/Zaytona.app/blob/backend/QA_FINDINGS.md#f-35)

### Notifications & reminders

<sub>US-31, US-32 · push, device registration, buyer alerts, reminders · 2 findings</sub>

<a id="f-03"></a>

#### F-03 · Device is not registered for push after log-in or sign-up

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **High** | Notifications & reminders · also Authentication & onboarding | Frontend only | ✅ reproduced end-to-end |

**What happens.** A user who signs up, or logs out and back in, receives no push notifications until they close and reopen the app.

**Evidence.** Log out → `DELETE /devices/{token}` → log in: the app sent `login`, `otp/verify`, `groups`, `groups/{id}`, `lists` and no `POST /devices`; the device token was missing from `user_devices` afterwards ([`qa/results/app_requests.json`](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/results/app_requests.json)).

**Where.**

- [`lib/features/auth/presentation/pages/otp_page.dart:98-106`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/auth/presentation/pages/otp_page.dart#L98-L106) — the `OtpVerified` branch connects the socket and navigates, but never registers the device.
- [`lib/main.dart:61-66`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/main.dart#L61-L66) — `registerCurrentDevice()` runs only at cold start with a stored session; the comment there expects `otp_page.dart` to register new log-ins.

**Fix.** Call `sl<PushNotificationService>().registerCurrentDevice()` in the `OtpVerified` branch, next to `SocketService.connect()`.

<a id="f-18"></a>

#### F-18 · Buyer alerts ("heading out", "ask members") are never shown in the app

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Medium** | Notifications & reminders · also Trips & buying, Real-time sync | Frontend only | 📖 code review |

**What happens.** The server sends both events over Socket.IO, but the app ignores them and relies on push alone — which is not delivered today ([F-01](https://github.com/zaytona-team/Zaytona.app/blob/backend/QA_FINDINGS.md#f-01)). Family members get no alert that the buyer is leaving or has a question.

**Evidence.** Code review ([report §6.2](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#62-event-coverage--what-the-server-emits-vs-what-the-app-listens-to)).

**Where.**

- [`lib/features/items/presentation/cubit/trip/active_trip_cubit.dart:20`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/items/presentation/cubit/trip/active_trip_cubit.dart#L20) — `trip.heading_out` and `trip.asked` have no handler, and no other cubit subscribes to them.

**Fix.** Subscribe to both events and show an in-app banner: heading out → the whole group; asked → the chosen members.

### Real-time sync

<sub>US-24 · Socket.IO live updates · 1 finding</sub>

<a id="f-02"></a>

#### F-02 · Live updates stop after the app has been away for 15 minutes

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Critical** | Real-time sync | Backend + frontend | ✅ reproduced · 🔬 protocol / database |

**What happens.** When the app returns after more than 15 minutes in the background, or starts with an old token, changes made by other family members stop appearing. Nothing tells the user; screens stay stale until the app is closed and reopened.

**Evidence.** A 15-minute-old access token was replayed: `GET /auth/me` → 401 (the app recovers through its refresh interceptor), but the Socket.IO handshake was rejected. On device A, two lists created by account B (12:47:03, 12:47:41) never appeared; after a force-stop the third appeared within 6 s ([A51](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A51_after_B_created_list.png), [A52](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A52_after_resume_B_list2.png), [A53](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A53_cold_start_B_list3.png), [A54](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A54_resume_only_B_list4.png), [`qa/results/ws_expiry.json`](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/results/ws_expiry.json)).

**Where — app.**

- [`lib/core/realtime/socket_service.dart:27-59`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/core/realtime/socket_service.dart#L27-L59) — `connect()` reads the stored access token (line 31) and sends it in the handshake (line 45) without checking its expiry or refreshing it; there is no `onConnectError`, `onDisconnect` or `onReconnect` handler.
- [`lib/main.dart:70`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/main.dart#L70), [`lib/main.dart:105`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/main.dart#L105), [`lib/features/auth/presentation/pages/otp_page.dart:102`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/auth/presentation/pages/otp_page.dart#L102) — `connect()` runs at cold start, on resume and after OTP; a rejected handshake is never retried.

**Fix — app.** Get a fresh access token before every handshake (refresh when it expires within 60 s); on `connect_error`, refresh once and reconnect; after a reconnect, reload the data of the open screen, because events sent while disconnected are lost. A sketch is in [report §6.4](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#64-recommended-changes).

**Backend side.** The server rejects the handshake without saying why → [backend list › F-02](https://github.com/zaytona-team/Zaytona.app/blob/backend/QA_FINDINGS.md#f-02)

### Recipes

<sub>US-33 – US-37 · recipes, import into a list · 1 finding</sub>

<a id="f-23"></a>

#### F-23 · Recipes exist only in the API

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Medium** | Recipes | Frontend only | 📖 code review |

**What happens.** The README advertises group recipes, but the app has no recipe screens, and recipe events from the server are ignored.

**Evidence.** Code review: `mobile/lib/features` contains auth, groups, histories, items, lists, notifications, onboarding and settings — no recipes.

**Where.**

- [`mobile/lib/features/`](https://github.com/zaytona-team/Zaytona.app/tree/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features) has no recipes feature; [`README.md:24`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/README.md#L24) lists "Group recipes".

**Fix.** Build the recipe screens on the existing API (`/api/v1/recipes/groups/{id}/recipes`, `/api/v1/recipes/{rid}`, `/api/v1/recipes/lists/{id}/items/from-recipe/{rid}`), or mark the feature as coming later in the README.

**Related.** Already listed as a gap (US-37) in section D of [ISSUES.md](https://github.com/zaytona-team/Zaytona.app/blob/backend/ISSUES.md).

### Localization (Arabic, RTL, dates)

<sub>Arabic text, plurals, RTL, translations, local time · 5 findings</sub>

<a id="f-11"></a>

#### F-11 · Dates and times are shown in UTC

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Medium** | Localization (Arabic, RTL, dates) · also Shopping lists, History | Frontend only | ✅ reproduced end-to-end |

**What happens.** Every date and time is 3 hours behind Riyadh, so anything created between midnight and 03:00 shows the previous day.

**Evidence.** Device clock Tue 3 Nov 00:43 (Riyadh): the new list showed "2 نوفمبر 2026" ([A30](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A30_after_finish.png)) and the trip card "2 نوفمبر" ([A34](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A34_history_trips.png)).

**Where.**

- [`lib/features/histories/domain/entities/history_model.dart:69`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/histories/domain/entities/history_model.dart#L69), [`lib/features/histories/domain/entities/trip_history_entry.dart:62`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/histories/domain/entities/trip_history_entry.dart#L62), [`lib/features/lists/domain/entities/shopping_list.dart:68`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/lists/domain/entities/shopping_list.dart#L68), [`lib/features/notifications/domain/entities/active_trip.dart:29`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/notifications/domain/entities/active_trip.dart#L29), [`lib/features/items/domain/entities/catalog_entry.dart:29`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/items/domain/entities/catalog_entry.dart#L29) — `DateTime.tryParse` of the server's `+00:00` timestamps returns UTC values, and `toLocal()` is not called anywhere in `mobile/lib`.

**Fix.** Call `.toLocal()` where each timestamp is parsed in these entity factories.

<a id="f-26"></a>

#### F-26 · Server error messages appear in English inside the Arabic UI

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Low** | Localization (Arabic, RTL, dates) · also Authentication & onboarding, Groups | Backend + frontend | ✅ reproduced end-to-end |

**What happens.** Errors such as "Phone already registered" and "Invalid invite code" are shown in English on Arabic screens, and sign-up with a registered phone does not offer to log in instead.

**Evidence.** Snackbar "Phone already registered" on the Arabic sign-up screen ([A06](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A06_signup_409.png)); "Invalid invite code" on the Arabic join sheet ([A49](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A49_join_invalid_code.png)).

**Where — app.**

- [`lib/core/network/remote_data_source_base.dart:27-31`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/core/network/remote_data_source_base.dart#L27-L31) — the server's `message` becomes the exception text and is shown unchanged (for example [`lib/features/auth/presentation/pages/otp_page.dart:111`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/auth/presentation/pages/otp_page.dart#L111)).

**Fix — app.** Map error codes (until they exist: status + endpoint) to ARB strings and show only localised text; on 409 at sign-up, offer "Log in instead".

**Backend side.** Errors carry only an English message, with no code to translate → [backend list › F-26](https://github.com/zaytona-team/Zaytona.app/blob/backend/QA_FINDINGS.md#f-26)

<a id="f-27"></a>

#### F-27 · Arabic plural forms are wrong

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Low** | Localization (Arabic, RTL, dates) · also Shopping lists, Groups | Frontend only | ✅ reproduced end-to-end |

**What happens.** Counts read "2 عنصر", "3 عنصر", "1 أفراد", "2 أفراد".

**Evidence.** List cards ([A13](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A13_relaunch_logged_in.png)) and the group drawer ([A36](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A36_drawer.png)).

**Where.**

- [`lib/l10n/app_ar.arb:73`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/l10n/app_ar.arb#L73) `listItemCount` is `{count} عنصر` and [`lib/l10n/app_ar.arb:230`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/l10n/app_ar.arb#L230) `memberCount` is `{count} أفراد`; neither uses an ICU plural.

**Fix.** Use ICU plurals (with `count` declared as `int` in the `@` metadata), then run `flutter gen-l10n`:

```json
"listItemCount": "{count, plural, =0{لا توجد عناصر} =1{عنصر واحد} =2{عنصران} few{{count} عناصر} many{{count} عنصرًا} other{{count} عنصر}}",
"memberCount": "{count, plural, =1{فرد واحد} =2{فردان} few{{count} أفراد} many{{count} فردًا} other{{count} فرد}}"
```

<a id="f-28"></a>

#### F-28 · Phone number is shown backwards in the Arabic account screen

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Low** | Localization (Arabic, RTL, dates) · also Profile & settings | Frontend only | ✅ reproduced end-to-end |

**What happens.** The account card shows `966555455544+` instead of `+966555455544`.

**Evidence.** Account settings ([A37](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A37_app_settings.png)).

**Where.**

- [`lib/features/settings/presentation/pages/settings_page.dart:74`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/settings/presentation/pages/settings_page.dart#L74) — the phone string is passed to the account card and laid out in the right-to-left context.

**Fix.** Render phone numbers as a left-to-right run: wrap them in `Directionality(textDirection: TextDirection.ltr, …)` or prefix U+200E.

<a id="f-29"></a>

#### F-29 · Untranslated text in Arabic mode

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **Low** | Localization (Arabic, RTL, dates) · also Trips & buying, History, Authentication & onboarding | Frontend only | ✅ reproduced end-to-end |

**What happens.** Units appear in English in the buying view (`pcs 1`), the trip-history badge reads `items 2`, and the OTP screen always says the code was sent by WhatsApp, also when it went by SMS or the test bypass.

**Evidence.** Buying view ([A27](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A27_start_trip.png)), trip history ([A34](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A34_history_trips.png)), OTP screen ([A08](https://github.com/zaytona-team/Zaytona.app/blob/QA/qa/screenshots/A08_otp_page.png)) while the server reported `sms` / `dev-bypass`.

**Where.**

- [`lib/features/items/presentation/widgets/buying_row.dart:34-35`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/items/presentation/widgets/buying_row.dart#L34-L35) — prints `item.unit` as stored (`pcs`).
- [`packages/zaytona_design_system/lib/src/widgets/trip_card.dart:19`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/packages/zaytona_design_system/lib/src/widgets/trip_card.dart#L19) and [`packages/zaytona_design_system/lib/src/widgets/trip_card_header.dart:15`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/packages/zaytona_design_system/lib/src/widgets/trip_card_header.dart#L15) — `countLabel` defaults to the English `items`, and the history page does not pass a localised label.
- [`lib/features/auth/presentation/pages/otp_page.dart:117`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/features/auth/presentation/pages/otp_page.dart#L117) — always uses `otpSubtitleWhatsapp` ([`lib/l10n/app_ar.arb:160`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/l10n/app_ar.arb#L160)), ignoring `otp_method` from `/auth/login`.

**Fix.** Localise unit labels through the ARB files, pass a localised `countLabel`, and choose the OTP subtitle from `otp_method`.

### Platform & cross-cutting

<sub>hosting, performance, validation, API conventions, database, repository access · 2 findings</sub>

<a id="f-05"></a>

#### F-05 · First request after idle takes 43–73 seconds

| Severity | Feature | Layer | Evidence |
|---|---|---|---|
| **High** | Platform & cross-cutting · also every feature (app start) | Backend + frontend | ✅ reproduced end-to-end |

**What happens.** The free Render instance sleeps after about 15 minutes without traffic. The first request after that takes 43–73 s, longer than the app's 30 s timeout, so the first screen of the day waits and then shows a network error.

**Evidence.** First request after idle: 42.96 s (`GET /categories/`, 2026-11-02 21:17 UTC) and 73.5 s (`POST /auth/otp/verify`, 2026-11-03 12:29 UTC); the following requests took under 0.5 s ([report §5.1](https://github.com/zaytona-team/Zaytona.app/blob/QA/README.md#51-cold-start-free-instance-waking-up)).

**Where — app.**

- [`lib/core/network/api_config.dart:15-16`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/core/network/api_config.dart#L15-L16) — `connectTimeout` and `receiveTimeout` are 30 s.
- [`lib/core/network/remote_data_source_base.dart:24-25`](https://github.com/zaytona-team/Zaytona.app/blob/04350cbd95bedaf553df40dc5714064973af0457/mobile/lib/core/network/remote_data_source_base.dart#L24-L25) — a timeout becomes a `NetworkException` and is shown as a generic network error; it is not retried.

**Fix — app.** On the first request of a session, show a "waking up the server" state instead of an error and retry once automatically with a longer timeout.

**Backend side.** The free instance sleeps when idle and needs 43–73 s to wake → [backend list › F-05](https://github.com/zaytona-team/Zaytona.app/blob/backend/QA_FINDINGS.md#f-05)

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
