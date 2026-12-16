# doxx.net API Reference (Agent-Optimized)

**Config API version: 1.1.0** and **mail API (setup.dx.email) version: 1.0.0** (live manifests), synced against both live manifests on 2026-12-16. The `mail_*` verbs are answered by the mail system's own API, `https://setup.dx.email/v1/` (its manifest: `curl -s https://setup.dx.email/v1/`); see "Mail". This file is a snapshot: the live API self-documents. `curl -s https://config.doxx.net/` (a GET, no token) returns the current manifest (every endpoint with params, returns, auth, min role and side effects, plus `use_cases` recipes), and every API response carries a `context` field with per-endpoint help. Where this file and the manifest disagree, the entries below follow the handler code: see "Known manifest errors" at the end.

How to use it: one entry per endpoint, grouped like the manifest (`.endpoints`): purpose, **Role** (minimum token role), params, returns, gates (plan features, limits) and side effects. Plan names: Free, Essentials (API slug `basic`), Pro. Pro+ is legacy, not sold. Never quote seat counts, limits or prices from memory: read them live (see "Plans and entitlements").

## Calling the API

All Config API calls are `POST https://config.doxx.net/v1/` with `application/x-www-form-urlencoded` params. The endpoint is selected by `<endpoint>=1`; the account token goes in as `token`. Responses are JSON with `status` `success` or `error`: HTTP 200 can still be an error, so always check `status`. The mail verbs (`mail_*`) are the exception: since Dec 15 2026 they go to the mail system's own API, `POST https://setup.dx.email/v1/`, with the same token and the same form, while `auth` and every other account call stay here (see "Mail"; a mail verb sent here answers 410 `mail_moved`).

Every example below calls `doxx`, a shell function that sends the token and every param to curl as a config on stdin (`curl -K -`), so no token and no param value (a `tunnel_token` included) ever appears in a command line. Each shell call starts fresh, so define it in the same command as the call (the definition is the same as the one in the skills' "Calling the API" section: `DOXX_TOKEN` env, then `~/.config/doxx/token`, then the legacy `DOXXNET_TOKEN` / `~/.config/doxxnet/token`):

```
doxx() { { printf 'url=https://config.doxx.net/v1/\ndata-urlencode=token=%s\n' "${DOXX_TOKEN:-$(grep -m1 -s . ~/.config/doxx/token || printf %s "${DOXXNET_TOKEN:-$(grep -m1 -s . ~/.config/doxxnet/token)}")}"; while [ $# -ge 2 ]; do case "$1" in -d) printf 'data=%s\n' "$2" ;; *) printf '%s=%s\n' "${1#--}" "$2" ;; esac; shift 2; done; } | awk -v n=$(($# / 2 + 2)) '{s = ""; for (i = 1; i <= length($0); i++) {c = substr($0, i, 1); s = s (c == "\\" || c == "\"" ? "\\" : "") c}; k = index(s, "="); o = o substr(s, 1, k - 1) " = \"" substr(s, k + 1) "\"\n"} END {if (NR == n) printf "%s", o}' | curl -s -K - -X POST; }
doxx -d "list_domains=1"
```

- Pass params to `doxx` as `-d "endpoint=1&a=b"`, and values that may hold spaces or symbols (JSON, PEM, config text) as `--data-urlencode "name=value"` (or `"name@file"`). Each pair becomes one curl config line, with `\` and `"` escaped. A value that holds a line break would add a config line of its own, so then the `awk` line count does not match, nothing is written, and curl sends nothing (it has no URL). A multi-line value, such as a PEM, must go in as `"name@file"`. `doxx` takes only `-d` and long `--option value` pairs.
- `TUNNEL_TOKEN` and `TARGET_TOKEN` in the examples stand for a shell variable such as `$tt` that the shell fills in from a `jq` lookup (`list_tunnels`, `user_list_tokens`): never type a token value into a command.
- Never echo, print or log the token. `tunnel_token` values are credentials too: refer to tunnels by name and never print them. `list_tunnels` returns every tunnel's `private_key` and `tunnel_token`; `user_list_tokens` returns full token strings. Always pipe such answers through `jq` selecting only the fields you show.
- If doxx MCP tools are available in the session (tool names equal endpoint names), they may be used instead of curl: the server injects the token. Everything else here applies the same way.
- Other token carriers the API accepts (a `doxx_token` cookie, an `X-Auth` header) are for browsers and the apps; use the `token` param.
- Booleans are `1` or `0` (`true` is accepted by most handlers).
- Regional endpoints (same `/v1/` path, same data): `config.doxx.net` (round robin, default), `config-us-east.doxx.net`, `config-us-west.doxx.net`, `config-eu-central.doxx.net`.

Roles are hierarchical: `admin` includes `net-admin` and `mail-manager`, and each of those includes `read-only`. `net-admin` and `mail-manager` are siblings: neither includes the other, so a `net-admin` token cannot set up mail. A `mail-manager` token is walled to mail: it may call every mail verb at setup.dx.email (see "Mail") and, here at config.doxx.net, only `auth`, `user_list_tokens`, `get_profile`, `current_build`, `macos_releases`, `servers`, `dns_get_options`, `version_check` and `tos_status` (the last two are app calls: the skills do not call them). A mail verb sent here passes the wall only to answer 410 `mail_moved`; every other call answers 403 `insufficient_role` with `error_code: "mail_manager_restricted"`, an `allowed` list and `mail_api` (see Errors). The `allowed` list is the source of truth for what the token may call here (it leaves out the mail verbs, which belong to setup.dx.email); the refusal's `message` names only the first four entries. Another role, `device`, is a gateway credential bound to one tunnel (it can call `auth`, fetch that tunnel's WireGuard config and read its firewall rules; everything else is refused). **Role** below is the minimum role; "any" means every role. A role that is too low answers `insufficient_role`.

### auth
Check a token: the cheapest way to see that a token works before anything else. No side effects.
```
doxx -d "auth=1"
```
Returns `status`, `message` ("Authentication successful") and `role` (the token's role: `admin`, `net-admin`, `mail-manager`, `read-only`, `device`). **Role:** any. Prints nothing secret. A bad or expired token fails every call, so run this first when a call answers an authentication error.

## Errors

An error has `status: "error"` and a `message`. Read the `context` field too, when present. Most structured errors name themselves in `error_code`; two use the key `error` instead (marked below). Note the HTTP codes: one of them arrives with HTTP 200.

| Code | HTTP | Key fields | What to do |
|---|---|---|---|
| `feature_required` | 403 | `feature`, `feature_display`, `field`, `plan`, `upgrade_url` | The plan does not include this feature. Tell the user what is locked. Do not retry with other values to get around it. |
| `feature_required` with `feature: "connect"` | 403 | `account_status`, `plan`, `fix`, `upgrade_url` | The account is paused, expired or revoked. The user fixes it in the portal (revoked: support@doxx.net). |
| `seat_limit` | 409 | `seated_devices`, `total_seats`, `my_device_seated`, `fix`, `upgrade_url`, `devices_url` | Every device seat is in use. Offer to list devices (`device_list_unified`) so the user can pick one to remove. Adding seats is their decision, in the portal. |
| `agent_limit` | 403 | `limit`, `used`, `max`, `upgrade_url` | All agent seats are in use. The user removes an agent or adds agent seats. |
| `domain_limit` | 403 | `limit`, `used`, `max`, `upgrade_url` | Each domain past the ones the plan includes is an add-on. The user adds it in the portal, then you retry. |
| `vps_limit` | 409 | `component`, `available`, `needed`, `monthly_usd`, `fix`, `upgrade_url` | The VPS add-on lacks that resource. Offer a smaller shape, or the user adds capacity. Here `upgrade_url` is a path on the portal (https://app.doxx.net): show it as given and say so. |
| `vps_firewall_limit` | 409 | `used`, `max`, `fix`, `upgrade_url` | A cloud server already holds its plan's cap of firewall rules (the default ICMP rules do not count). Show `fix`: the user removes a rule or moves to a plan with a higher cap. `upgrade_url` is a portal path, as for `vps_limit`. |
| `dedicated_ip_limit` (key `error`) | 200 | `current_count`, `max_slots`, `existing_allocation` | Every dedicated IPv4 slot is in use. `existing_allocation` names the IP and server that hold it and carries a `tunnel_token`: name that tunnel, never print the token. |
| `profile_in_use` | 409 | `in_use_by` (device name), `in_use_tunnel_token`, `in_use_server`, `profile_id`, `release_action` | The profile is live on another connected tunnel: it is bound there, or that tunnel holds one of the profile's reserved addresses. Show `message`. `in_use_tunnel_token` is a credential: never print it. To name the tunnel, match it against `list_tunnels` inside the shell and show only the `name`. Never act on `release_action`: it describes a call outside the public API. Tell the user to disconnect that tunnel (by name, on `in_use_by`) or pick another profile. Other profile and address calls (lock, unlock, release, lease) answer the same conflict with the key `error` and only `in_use_by`. |
| `insufficient_role` (key `error`) | 403 | `required_role`, `your_role` | The token's role is too low for this call. Ask the user for a token with the named role. Do not look for a way around it. |
| `insufficient_role` (key `error`) with `error_code: "mail_manager_restricted"` | 403 | `required_role` (`net-admin`), `your_role` (`mail-manager`), `allowed` (sorted list), `mail_api` | A `mail-manager` token called something outside its wall at config.doxx.net. `allowed` is the full list it may call here and the source of truth (the `message` names only the first four); its mail verbs go to `mail_api` (https://setup.dx.email/v1/). That call needs another token: ask the user. |
| `mail_moved` | 410 | `verb`, `url`, `context` | A mail verb was sent to config.doxx.net, which no longer answers mail. Send the same request (same fields, same token) to `url`, https://setup.dx.email/v1/. Nothing was read or changed, and the token was not checked. |
| `plan_required` | 403 | `feature` (`mail`), `feature_display`, `field` (the endpoint), `upgrade_url` | From setup.dx.email: mail needs an active paid plan (a `past_due` account does not have it). Tell the user; looking, pausing, removing and cancelling still work. Do not retry. |
| (none: HTTP 423, profile lock) | 423 | `lock_type` (`settings` or `ip`), `profile_id`, `profile_name`; a settings lock also has `in_use`, `in_use_by` (device name) | The tunnel's saved profile is locked against this change. Show `message` and name the profile. Do not unlock it on your own: ask the user first (`unlock_profile` with that `lock_type`). With `in_use: true` the profile is live on `in_use_by`: that device must disconnect from it or switch profiles first. |

Any other error: a plain `message`, often with `context` and a `fix`. Other status codes seen across endpoints: 400 (bad or missing param), 403 (not your tunnel, domain or agent), 404, 409 (conflict, duplicate or limit), 410 (retired endpoint or field), 423 (profile lock), 429 (rate limit), 5xx (retry later). The `upgrade_url` and `fix` values name the portal usually as https://app.doxx.net and sometimes as `a0x13.doxx.net`, the same portal under its other name (`seat_limit`, `agent_limit`, `domain_limit` and some `feature_required` answers); the cloud server ones are bare portal paths. Show them verbatim either way.

Rules:

- Show `message`, `fix` and `upgrade_url` to the user verbatim. They are written for people.
- Never buy, subscribe, upgrade or add seats or add-ons on the user's behalf, even if a `fix` names a payments endpoint that would do it. Explain the options and let the user act in the portal.
- Do not retry a limit or plan error in a loop. It will not change until the user changes the plan or frees a resource.

## Plans and entitlements

Plan, seats and features are live data, never fixed numbers. This account: `POST https://payments.doxx.net/v1/access/status` with the token (stdin, as above). The answer is under `access`: `plan`, `status`, `total_seats`, `seated_devices`, `features` (name to true/false), `limits` (name to `used`/`max`). Public price list (no token): `curl -s https://payments.doxx.net/v1/pricing` returns `plans`, `addons` and a feature `comparison`. Plan changes, seats and add-ons are the user's decision, in the portal at https://app.doxx.net/ops/account/subscription. Accounts cannot be created through the API, and neither can recovery codes: both are managed in the portal (https://app.doxx.net).

---

## Account (group `account`)

### get_profile
Read the account profile. **Role:** any.
```
doxx -d "get_profile=1"
```
Returns `profile` (`recovery_email`, `recovery_phone`: `null` when unset; `email_notifications`, `sms_notifications`: 0 or 1; `created_at`, `updated_at`) and `recovery_codes_count` (unused recovery codes). Recovery contacts are opt-in; doxx.net does not need them.

### update_profile
Set the recovery contacts and notification switches. **Role:** admin. A partial update: only the fields you send are written.
```
doxx -d "update_profile=1&recovery_email=me@example.com"
```
Params, each optional: `recovery_email` (must contain `@`, max 254 chars), `recovery_phone` (international format `+1234567890`, 7 to 15 digits, separators are stripped; URL-encode the `+` as `%2B`), `email_notifications`, `sms_notifications` (`1` or `0`). A field you leave out keeps its stored value. An empty `recovery_email` or `recovery_phone` clears that contact; `0` turns a notification off. A call with none of the four fields answers 400. Returns a confirmation message.

### delete_account
Permanently delete the account and everything it holds: tunnels and addresses, domains and records, DNS and firewall settings, proxy configs, devices, saved profiles, owned bots, tokens, recovery codes and chat-side data (friends, agents). **Role:** admin.
```
doxx -d "delete_account=1"
```
Irreversible. Every active tunnel disconnects at once on all edge servers; any subscription is cancelled. Needs the user's explicit confirmation in the same conversation.

## Agents (group `agents`)

Agent principals are chat identities owned by the account: an owned sub-friend, not a separate user, token or billing entity. The agent binds to one of the account's devices through `create_token role=device` and is hosted by the doxxGateway binary (https://github.com/doxxcorp/gateway) on Linux, or the in-app gateway on macOS. See the `chat_bot_gateway_for_ai_agents` recipe in the live manifest's `use_cases`.

### create_agent
Create an agent principal. **Role:** net-admin.
```
doxx -d "create_agent=1&agent_name=Fable"
```
Params: `agent_name` (required, max 64 chars: the friend name the devices show). Optional: `kind` (`agent` default, a dedicated-machine gateway; `device_agent`, the in-app gateway sharing one of your device seats; `webhook`, a post-only receiver hosted on one of your devices), `a2a_enabled=1` (agent-to-agent chat, off by default and needed on both agents). Returns `agent_id`, `agent_name`, `kind`, `a2a_enabled`, `notes`. New agents start OWNER-ONLY (`owner_only` 1): they reach the owner and nobody else until the owner unlocks friend links; every link is then double opt-in. The agent is paired to you as a friend at once. No token is minted.
Gates: `feature_required` with `feature: "agents"` (no agents on this plan) or `"p2p"` (no chat at all, for example a paused account), `agent_limit` (all agent seats used), 400 "Set your profile name before creating an agent".

### list_agents
List the agents the account owns (the directory only). **Role:** any.
```
doxx -d "list_agents=1"
```
Returns `agents[]`: `agent_id`, `agent_name`, `kind`, `a2a_enabled`, `owner_only` (booleans), `status`, `bound` (has a host), `credentials` (live device credentials), `pair_count`, `created_at`. A hosted agent also has `bound_device_hash`, `bound_device_name` and `host_name` (the same name), `host_os`, `host_tunnel_name`, `host_online` (the host's tunnel is up) and `host_tunnel_token` (a credential: never print it). There are no `gateway_serving` or `gateway_last_seen` fields: whether an agent is answering is presence, which travels over the mesh, not this API. The persona (motd, photo) is not here either.

### update_agent
Edit an agent's directory entry. **Role:** net-admin.
```
doxx -d "update_agent=1&agent_id=AGENT_ID&owner_only=0"
```
Params: `agent_id` (required). Optional, each independent (omitted fields stay): `agent_name` (rename; every pair sees it), `owner_only` (`1`/`0`), `a2a_enabled` (`1`/`0`), `host_device_hash` (a `device_hash` from `device_list_unified`, or an empty value to unhost). Returns `agent_id`, `changed`, `note` (on a re-host). Re-hosting or unhosting revokes the old host's credentials for this agent at once; the new host claims it on its next check. The host gateway picks changes up within about a minute. `motd` is refused with 410 (it travels over the mesh); a deleted agent answers 410.

### delete_agent
Delete an agent: revokes all its pairs and its device credential, clears its host. **Role:** admin.
```
doxx -d "delete_agent=1&agent_id=AGENT_ID"
```
Returns `deleted_agent_id`, `notes`. The device row and tunnel remain (remove with `delete_tunnel` if the machine is going away); the chat-identity certificate lives on the host and dies with it.

## Bots (group `bots`, deprecated)

Bot accounts are replaced by agent principals. Existing bots keep working until removed; no new bots can be created.

### create_bot
Always answers 410 `create_bot_deprecated` with migration instructions, for every role: use `create_agent` plus the doxxGateway setup. **Role:** any valid token (the answer is the same 410).
```
doxx -d "create_bot=1"
```

### list_bots
List the bots the account owns with seat and liveness state. **Role:** any.
```
doxx -d "list_bots=1"
```
Returns `bots[]`: `bot_user_id`, `bot_name`, `tunnel_count`, `seated` (its tunnel is provisioned), `online` (its tunnel is connected), `created_at`.

### delete_bot
Delete a bot and everything it holds (user row, token, profile, seat grant, pairs, tunnels). **Role:** admin.
```
doxx -d "delete_bot=1&bot_user_id=BOT_USER_ID"
```
Param: `bot_user_id` (from `list_bots`). The seat returns to the plan; the bot's tunnels disconnect. Irreversible.

## Clients (group `clients`)

App build and update information for the doxx.net apps and the download site. Both calls are public (no token). The skills do not use them: they are listed here so the reference covers the whole manifest.

### current_build
Tell an app whether a newer build exists for its platform and channel, and whether the installed build is still allowed. **Role:** none (no auth). Nothing about the caller is stored.
```
curl -s -X POST https://config.doxx.net/v1/ -d "current_build=1&platform=macos&channel=standalone&build=BUILD"
```
Params: `platform` (`ios`, `macos`, `android`, `linux`, `windows`), `channel` (`appstore`, `testflight`, `standalone`, `play`, `cli`); optional `track` (`stable` or `beta`, default `stable`), `build` (the installed build number), `version` (the installed version, like `1.4.3`). Returns `platform`, `channel`, `track`, `action` (`none`: up to date; `optional`: a newer build exists; `graceful`: below the minimum, with a `deadline`; `forced`: below the minimum or withdrawn, the app must update), `min_build` (0 when none is set), `enforce` (for example `off` or `graceful`), `deadline` (RFC 3339 or null), `client_build`, `client_track` (`stable`, `beta`, `unknown`), `current` (left out when the track has no registered build; `build`, `version`, `track`, `download_url`, `appcast_url`, `sha256`, `notes`, `min_os`, `published_at`), and for beta callers `stable` (`build`, `version`). A beta caller sees the newer of beta and stable.

### macos_releases
List the registered builds for a platform and channel, with the release policy of each track. **Role:** none (no auth). Cached 60 seconds; withdrawn builds are left out.
```
curl -s -X POST https://config.doxx.net/v1/ -d "macos_releases=1"
```
Optional params: `platform` (default `macos`), `channel` (default `standalone`), `track` (`stable`, or `beta`, which includes stable), `build` (one build only). Returns `builds[]` (`build`, `version`, `track`, `state`, `download_url`, `zip_url`, `appcast_url`, `sha256`, `zip_sha256`, `ed_signature`, `length`, `min_os`, `notes`, `published_at`, `promoted_at`) and `policy` (`stable` and `beta`, each with `current_build`, `min_build`, `enforce`, `grace_days`, `updated_at`, `updated_by`). The download site and the release process read it.

## Devices (group `devices`)

### device_list_unified
List all devices with seat state, online state and guest accounts. **Role:** any. Works on every plan.
```
doxx -d "device_list_unified=1"
```
Returns an object (the manifest says "array"): `my_devices[]` (`device_hash`, `device_name`, `device_model`, `os_type`, `device_type` (mobile, server, desktop, tablet, or `vps` for a cloud server), `device_icon`, `is_current`, `is_online`, `last_seen`, `last_active_at`, `tunnel_count`, `has_seat`, `can_remove`, `can_rename`, `can_delete`, and optional `services`: per-device service state keyed `remote_desktop`, `mps` or `vps`, each with `state` and `updated_at`), `guest_accounts[]` (`profile_name`, `nickname`, `devices[]`), `subscription` (`exists`, `tier`, `status`, `device_count`, `max_devices`, `is_account_owner`; empty on Free).

### device_rename
Rename a device or change its icon. **Role:** net-admin.
```
doxx -d "device_rename=1&device_hash=DEVICE_HASH&device_name=NEW_NAME"
```
Params: `device_hash`, `device_name` (required); optional `device_icon`. The name cascades to the device's tunnels, seat and share records. Needs no subscription.

### device_delete
Permanently delete another device. **Role:** admin.
```
doxx -d "device_delete=1&target_device_hash=DEVICE_HASH"
```
Param: `target_device_hash`. Cannot delete the device in use (use `device_logout`). Removes its tunnels (disconnected at once), seat, saved profiles and NetDrop share record; its addresses stay on the account. Agents hosted on it are unhosted and their credentials revoked. The device is told to sign itself out; the account's other devices and friends refresh. Returns `deleted`, `tunnels_removed`, `seat_removed`, `netdrop_removed`, `profiles_cleaned`, `ips_freed`, `disconnected`. Irreversible.

### device_status
Read-only check that a device is still registered to the account. **Role:** any.
```
doxx -d "device_status=1&device_id_hash=DEVICE_HASH"
```
Param: `device_id_hash` (the calling device). Returns `registered`, `seated`, `tunnels` (count). No side effects.

### device_service_state
Publish the state of a service hosted on a device (`remote_desktop` or `mps`) so the account's other devices can show it. **Role:** any. **Written by the doxx.net apps on their own device; agents only read it** (the same state appears as `services` on each `device_list_unified` entry).
```
# The call the apps make (agents never send it):
#   doxx -d "device_service_state=1&device_id_hash=DEVICE_HASH&service=mps&state=ready"
# How an agent reads the state:
doxx -d "device_list_unified=1" | jq '.my_devices[] | {device_name, services}'
```
Params: `device_id_hash` (the device), `service` (`remote_desktop` or `mps`), `state` (`off`, `ready`, `blocked`, `busy`, `running`); optional `detail` (a small JSON object with allowlisted keys such as `blocked_reason`, `displays`, `controller_hash`, `since`). Returns `changed`, `rev` and `services` (the device's current service map). A change bumps the device's `rev` and pushes `device_services_updated` to the account's devices. Only the device's own account may write. Do not call it: a wrong state misleads the user's other devices.

### device_logout
Sign the calling device out of the account server side: the `device_delete` cleanup applied to the device named in `device_id_hash`. **Role:** any (the device must belong to the account).
```
doxx -d "device_logout=1&device_id_hash=DEVICE_HASH"
```
Params: `device_id_hash`; optional `tunnel_token` (when sent, it must be one of that device's tunnels, else 403). A cloud server hash (`vps_...`) is refused with 409 `vps_device`, as in `device_delete`: remove a server with `vps_delete`. Idempotent: a device already gone answers `already_absent: true`. Same return fields as `device_delete`, plus `already_absent`. Destructive: use it only to remove the machine the agent itself runs on, with the user's explicit consent. Never pass another device's hash or a `vps_` hash, and never use it as a workaround when `device_delete` is refused (ask for an admin token or use the portal). The device registers as new at its next sign-in.

## DNS blocklists (group `dns_blocklists`)

Per-tunnel blocking. Calls that take a `tunnel_token` need a tunnel that belongs to the account (`list_tunnels`). Changes take effect immediately on active connections.

### dns_get_options
The live catalog of blocklists and allowlists. **Role:** none (no auth).
```
curl -s -X POST https://config.doxx.net/v1/ -d "dns_get_options=1"
```
Returns `options[]`: `name`, `display_name`, `description`, `category` (security, ads, mixed, trackers, content, allowlist), `icon`, `domain_count`, `default_enabled`, `user_toggleable`, `is_base_safety`, `requires_pro`.

### dns_blocklist_stats
The blocklist catalog with counts, for the account. **Role:** any. Read-only: turn a list on or off with `dns_set_subscription`.
```
doxx -d "dns_blocklist_stats=1"
```
Returns `total_domains`, `count`, `lists[]` (`name`, `display_name`, `description`, `category`, `icon`, `domain_count`, `last_download`, `is_base_safety`, `default_enabled`, `user_toggleable`, `enabled`, `requires_pro`). `dns_get_options` has the same catalog without the token.

### dns_get_tunnel_config
A tunnel's blocking configuration. **Role:** any.
```
doxx -d "dns_get_tunnel_config=1&tunnel_token=TUNNEL_TOKEN"
```
Returns `tunnel_token`, `dns_blocking_enabled`, `block_bad_dns_pause_started_at`, `block_bad_dns_pause_until`, `base_protections[]`, `subscriptions[]` (`blocklist_name`, `enabled`: blocklists and allowlists), `whitelists[]` and `blacklists[]` (custom entries with `domain`, `reason`).

### dns_set_subscription
Enable or disable a blocklist or allowlist subscription. **Role:** net-admin.
```
doxx -d "dns_set_subscription=1&tunnel_token=TUNNEL_TOKEN&blocklist_name=NAME&enabled=1"
```
Single mode: `blocklist_name`, `enabled` (0/1). Batch mode: `changes`, a JSON object that maps each blocklist name to `true` or `false`, for example `{"adguard":true,"stevenblack_social":false}` (pass with `--data-urlencode`; an array or a 0/1 value answers 400 "Invalid changes format"). Optional `apply_to_all=1` (every tunnel of the account). Premium lists need Pro.

### dns_add_whitelist
Unblock a domain even if a blocklist covers it. **Role:** net-admin.
```
doxx -d "dns_add_whitelist=1&tunnel_token=TUNNEL_TOKEN&domain=example.com"
```
Params: `tunnel_token`, `domain`; optional `reason`, `apply_to_all=1`.

### dns_remove_whitelist
**Role:** net-admin. Params: `tunnel_token`, `domain`; optional `apply_to_all=1` (remove it from every tunnel of the account). Blocklists may block the domain again.
```
doxx -d "dns_remove_whitelist=1&tunnel_token=TUNNEL_TOKEN&domain=example.com"
```

### dns_add_blacklist
Always block a domain on this tunnel. **Role:** net-admin.
```
doxx -d "dns_add_blacklist=1&tunnel_token=TUNNEL_TOKEN&domain=evil.example"
```
Params: `tunnel_token`, `domain`; optional `reason`, `apply_to_all=1`.

### dns_remove_blacklist
**Role:** net-admin. Params: `tunnel_token`, `domain`; optional `apply_to_all=1` (remove it from every tunnel of the account).
```
doxx -d "dns_remove_blacklist=1&tunnel_token=TUNNEL_TOKEN&domain=evil.example"
```

### dns_blocking_pause
Pause Smart Blocking (`block_bad_dns`) for a while, or clear a pause. **Role:** any.
```
doxx -d "dns_blocking_pause=1&tunnel_token=TUNNEL_TOKEN&seconds=600"
```
Params: `tunnel_token`, `seconds` (0 to 86400; `0` clears a pause). The setting itself does not change: the pause is a self-expiring window, and blocking resumes on its own. Base safety lists keep blocking during a pause. Ignored (current state returned) when Smart Blocking is off; an explicit `update_tunnel` with `block_bad_dns` also ends a pause. Returns `block_bad_dns`, `block_bad_dns_pause_started_at`, `block_bad_dns_pause_until` (unix time, 0 = none), `seconds_remaining`, and the `tunnel_token` (do not print it).

### dns_get_all_tunnel_configs
The DNS configuration of every tunnel in one call. **Role:** any.
```
doxx -d "dns_get_all_tunnel_configs=1"
```
Returns `base_protections[]`, `tunnel_count`, `tunnels[]` (each with `tunnel_token`, `name`, `server`, `dns_blocking_enabled`, `snarf_dns`, `block_doh_dot`, `subscriptions[]`, `whitelists[]`, `blacklists[]`).

### dns_get_user_custom_rules
Every custom blacklist and whitelist entry across all tunnels. **Role:** any.
```
doxx -d "dns_get_user_custom_rules=1"
```
Optional `domain` (substring filter). Returns `blacklists[]` (`tunnel_token`, `tunnel_name`, `domain`, `reason`, `created_at`), `whitelists[]` (same, plus `blocked_by`, `expires_at`), `blacklist_count`, `whitelist_count`.

### dns_get_user_subscriptions
Every blocklist subscription across all tunnels with a per-list summary. **Role:** any.
```
doxx -d "dns_get_user_subscriptions=1"
```
Returns `subscriptions[]` (`tunnel_token`, `tunnel_name`, `blocklist_name`, `enabled`), `summary` (per list: `enabled_count`, `disabled_count`), `tunnel_count`, `subscription_count`.

### public_dns_create_hash
Create a Secure DNS (DoH/DoT) hash that applies a tunnel's blocking config without a tunnel connection. **Role:** net-admin.
```
doxx -d "public_dns_create_hash=1&tunnel_token=TUNNEL_TOKEN&label=phone"
```
Params: `tunnel_token`; optional `label`. Returns `host_hash`, `tunnel_token`, `label`, `doh_url` (`https://<host_hash>.sdns.doxx.net/dns-query`), `dot_host` (`<host_hash>.sdns.doxx.net`). An existing hash for the tunnel is returned as is.

### public_dns_list_hashes
**Role:** any.
```
doxx -d "public_dns_list_hashes=1"
```
Optional `tunnel_token` (only that tunnel's hashes). Returns `count`, `hashes[]` (`host_hash`, `tunnel_token`, `label`, `created_at`, `last_seen_at`, `tunnel_name`, `tunnel_server`).

### public_dns_delete_hash
**Role:** net-admin. Param: `host_hash`. Disables DoH/DoT access for that hash.
```
doxx -d "public_dns_delete_hash=1&host_hash=HASH"
```

## DNS records (group `dns_records`)

Supported types: `A`, `AAAA`, `CNAME`, `MX`, `TXT`, `NS`, `SRV`, `PTR`. The domain must belong to the account. Changes take effect immediately.

### list_dns
**Role:** any.
```
doxx -d "list_dns=1&domain=mysite.doxx"
```
Param: `domain`. Returns `domain` and `records[]` (`name`, `type`, `content`, `ttl`, `prio`; `null` when unset).

### create_dns_record
**Role:** net-admin.
```
doxx -d "create_dns_record=1&domain=mysite.doxx&name=www.mysite.doxx&type=A&content=203.0.113.7&ttl=300"
```
Params: `domain`, `name` (FQDN), `type`, `content` (validated per type: IPv4 for A, IPv6 for AAAA; optional for SRV). Optional: `ttl` (60 to 86400), `prio` (MX/SRV). TTL is per RRset (RFC 2181): omit it to inherit the existing set's TTL; an explicit `ttl` is applied to every record of the same name and type. SRV records use `srv_priority`, `srv_weight`, `srv_port` (1 to 65535) and `srv_target`. CNAME is not allowed at the zone apex. An exact duplicate is idempotent.

### update_dns_record
Replace one record, identified by its old values. **Role:** net-admin.
```
doxx -d "update_dns_record=1&domain=mysite.doxx&old_name=www.mysite.doxx&old_type=A&old_content=203.0.113.7&name=www.mysite.doxx&content=203.0.113.8"
```
Params: `domain`, `old_name`, `old_type`, `old_content`, `name`, and `content` or `srv_target`. Optional `ttl` (kept when omitted), `prio`. The type cannot change: the record keeps `old_type` and a `type` param is ignored (delete and re-create to change it). A change that would duplicate an existing record answers 409.

### delete_dns_record
Delete one record. **Role:** net-admin.
```
doxx -d "delete_dns_record=1&domain=mysite.doxx&name=www.mysite.doxx&type=A&content=203.0.113.7"
```
Params: `domain`, `name`, `type`, `content`. Optional `ttl`, `prio` to pick one of two near-identical records. With duplicates, one record is deleted per call.

### sign_certificate
Sign a PEM CSR with the doxx.net root CA. **Role:** net-admin. **Returns raw PEM (`application/x-pem-file`), not JSON, on success.**
```
printf %s "${DOXX_TOKEN:-$(grep -m1 -s . ~/.config/doxx/token || printf %s "${DOXXNET_TOKEN:-$(grep -m1 -s . ~/.config/doxxnet/token)}")}" | curl -s -X POST https://config.doxx.net/v1/ -d "sign_certificate=1&domain=mysite.doxx" --data-urlencode "csr@mysite.doxx.csr" --data-urlencode "token@-" -o mysite.doxx.crt
```
Params: `domain` (the account's, under a doxx.net TLD: the root CA is name constrained to the doxx namespace, so imported public domains cannot be signed), `csr` (PEM). The certificate is upgraded to a wildcard (`*.domain` plus `domain`) and is valid 825 days, the longest Apple platforms accept. Every issuance is logged. Create the key and CSR locally (`openssl ecparam -genkey -name prime256v1 -out k.key` then `openssl req -new -key k.key -out d.csr -subj "/CN=mysite.doxx"`); the root CA certificate is downloadable from the portal. On an error the body is JSON: check the first byte before treating the file as a certificate.

## Domains (group `domains`)

### list_tlds
The available doxx.net TLDs. **Role:** none (no auth).
```
curl -s -X POST https://config.doxx.net/v1/ -d "list_tlds=1"
```
Returns `tlds[]` (`tld`, `category`). Optional: `group_by=category` (TLDs grouped per category), `format=count` (per-category counts and `total` only). The number of TLDs is live data: read `total`.

### list_domains
**Role:** any.
```
doxx -d "list_domains=1"
```
Returns `domains[]` (`name`, `id`, `record_count`).

### create_domain
Register a domain under a doxx.net TLD. **Role:** net-admin.
```
doxx -d "create_domain=1&domain=mysite.doxx"
```
Param: `domain` (full name; with no known TLD, `.doxx` is appended). Must not exist, must not be reserved, letters, digits and hyphens, max 253 chars. Creates the SOA and NS records. Rate limited per account. Gate: every account includes a set number of domains; past that, each is an add-on and the call answers 403 `domain_limit` (see Errors). Returns a confirmation and the domain name.

### delete_domain
Delete a domain and all its records (A, AAAA, CNAME, TXT, MX, SRV, PTR, NS, SOA). **Role:** net-admin. Irreversible.
```
doxx -d "delete_domain=1&domain=mysite.doxx"
```

### get_domain_validation
The account's TXT verification code for importing external domains. **Role:** any.
```
doxx -d "get_domain_validation=1"
```
No params; one code per account (generated on first call). Returns `validation_code`. Add it as a TXT record at `_doxx-verify.<domain>` at the DNS provider, then call `import_domain`.

### import_domain
Import an external domain (.com, .net and so on) after TXT verification. **Role:** net-admin.
```
doxx -d "import_domain=1&domain=example.com"
```
Param: `domain` (apex). The handler looks up `_doxx-verify.<domain>` and compares it with the account's stored code: it reads only `domain` (the manifest lists a `validation_code` param, which the server ignores). Refused for doxx.net TLDs (use `create_domain`), for infrastructure domains, and for a domain already registered. Subject to the same `domain_limit` gate as `create_domain`. Returns `nameservers` (`a.root-dx.net`, `a.root-dx.com`, `a.root-dx.org`) to set at the registrar, and a note.

### link_profile_domain
Link a saved profile to a hostname under a domain: creates A and AAAA records that follow the profile's addresses. **Role:** net-admin.
```
doxx -d "link_profile_domain=1&domain=mysite.doxx&hostname=home&profile_id=PROFILE_ID"
```
Params: `domain` (apex, the account's), `hostname` (one label, letters, digits, hyphens), `profile_id`. Returns the FQDN created. The records update when the profile's IPs change.

### unlink_profile_domain
Remove the A/AAAA records created by `link_profile_domain`. **Role:** net-admin. Param: `profile_id`.
```
doxx -d "unlink_profile_domain=1&profile_id=PROFILE_ID"
```

## Firewall (group `firewall`)

Per-tunnel rules, default deny. The firewall is a Pro feature to edit (`firewall_edit`; `purpose=port_forward` checks `port_forwarding`, also Pro), except on a cloud server's own `tunnel_token`: see "Billing, suspension, firewall" under Cloud servers.

### firewall_rule_list
**Role:** any.
```
doxx -d "firewall_rule_list=1"
```
Optional `tunnel_token` (filter). Returns `link_all_enabled`, `rules[]` (`tunnel_token` (do not print), `protocol`, `src_ip`, `src_port`, `dst_ip`, `dst_port`, `enabled`: `false` is a rule that is kept but not enforced), `count`; with a `tunnel_token` also `firewall_enabled`, `ipv6_enabled`. With Full Mesh on, those two flags are in every answer, but they mean something only with a `tunnel_token`: without one they are `false`. With Full Mesh (Link All) off, a call without `tunnel_token` lists every rule of the account. With Full Mesh on, rules come only per tunnel: **without `tunnel_token` the answer is `rules: null`, `count: 0`**, so call it once per tunnel; each call lists only that tunnel's enforced rules (the parked tunnel-to-tunnel rules are not shown), plus `user_tunnel_ips`. `rules` is JSON `null`, not `[]`, whenever there are none, in both modes: read it as `.rules // []`.

### firewall_rule_add
**Role:** net-admin.
```
doxx -d "firewall_rule_add=1&tunnel_token=TUNNEL_TOKEN&protocol=TCP&src_ip=0.0.0.0/0&src_port=ALL&dst_ip=TUNNEL_IP&dst_port=443"
```
Params: `tunnel_token`, `src_ip` (address or CIDR), `dst_ip` (must be one of the account's addresses); optional `protocol` (`TCP`, `UDP`, `ICMP`, `ALL`; default `ALL`), `src_port`, `dst_port` (a port 1 to 65535, a range `8000-8100`, or `ALL`; default `ALL`), `purpose=port_forward` (so a plan refusal names Port Forwarding). Cannot create tunnel-to-tunnel links while Link All is on. The plan's rule quota answers 409 "Firewall rule limit reached"; an identical rule answers 409 "already exists". On a cloud server's own `tunnel_token` there is no plan gate and no device quota: the per-server cap answers 409 `vps_firewall_limit` (`used`, `max`, `fix`, `upgrade_url` as a portal path). Caution with `src_ip` pinned to one public address: ISPs rotate addresses and a device on a doxx.net tunnel arrives from its tunnel IP, so a stale pin drops packets silently; prefer protocol and port scoping.

### firewall_rule_delete
Delete a rule, matched on all of its fields. **Role:** net-admin.
```
doxx -d "firewall_rule_delete=1&tunnel_token=TUNNEL_TOKEN&protocol=TCP&src_ip=0.0.0.0/0&src_port=ALL&dst_ip=TUNNEL_IP&dst_port=443"
```
All six params are required, with no defaults: `tunnel_token`, `protocol`, `src_ip`, `src_port`, `dst_ip`, `dst_port`. Copy them from the rule as `firewall_rule_list` shows it, and send `ALL` explicitly where the rule has `ALL` (a rule added without a protocol or ports has `ALL` there). A missing param answers 400; a value that matches no rule answers 404 "Firewall rule not found". 423 under a settings lock.

### firewall_link_all_status
Is Full Mesh (Link All) on. **Role:** any.
```
doxx -d "firewall_link_all_status=1"
```
Returns `link_all_tunnels` (0 or 1).

### firewall_link_all_toggle
Turn Full Mesh on or off: all of the account's tunnels may talk to each other, across servers, over the encrypted backbone. **Role:** net-admin.
```
doxx -d "firewall_link_all_toggle=1&enabled=1"
```
Param: `enabled` (0/1). When enabled, existing tunnel-to-tunnel rules go dormant (kept, not enforced) and return when disabled; inbound rules from outside the account are untouched. Returns `link_all_tunnels`, `rules_dormant`, `rules_restored`.

## IP addresses (group `ip_addresses`)

Address types: `static_private`, `static_public`, `static_ipv6`. Addresses live on saved profiles, at one site each.

### list_addresses
**Role:** any.
```
doxx -d "list_addresses=1"
```
Optional `tunnel_token`, `device_hash` (filters). Returns `addresses[]` (`address`, `type`, `site_id`, `location`, `profile_id`, `profile_name`, `tunnel_name`, `connected`, `device_name`, `persistent`), `public_ipv4_used`, `public_ipv4_max`.

### assign_address
Move an address onto a saved profile. **Role:** net-admin.
```
doxx -d "assign_address=1&address=ADDRESS&type=static_public&profile_id=PROFILE_ID"
```
Params: `address`, `type`, `profile_id` (`0` or empty unassigns). An IP lock on the profile does not block it. Optional `update_location=1` (on a site mismatch, move the profile's server to the address's site), `tunnel_token` (the caller's own tunnel, so the answer says whether this device must reconnect). One IPv4 per profile: a public IPv4 releases the private one and the other way round. Returns `replacement_ip` (an unassign left the profile a fresh private address), `needs_reconnect`, `reconnect_this_device`, `reconnect_device`, `reconnect_message`. Site mismatch: 409 with key `error: "site_mismatch"`, `ip_location`, `ip_site_id`, `profile_location`, `profile_site_id`, `profile_name`.

### release_address
**Role:** net-admin.
```
doxx -d "release_address=1&address=ADDRESS&type=static_public"
```
Params: `address`, `type`; optional `tunnel_token`. Returns `replacement_ip` (the profile lost its only address and got a private one), `needs_reconnect`, `reconnect_message`. 423 when the profile has an IP lock. The address is deleted from the account: with `type=static_public` the dedicated IPv4 is gone for good and may never come back (irreversible; confirm first).

### rotate_address
New random address at the same site; the old one is gone. **Role:** net-admin.
```
doxx -d "rotate_address=1&address=ADDRESS&type=static_private"
```
Params: `address`, `type` (`static_private` or `static_ipv6` only: a public IPv4 cannot be rotated). Returns `new_address`. 423 under an IP lock.

### lease_public_ipv4
Lease a dedicated public IPv4. **Role:** net-admin.
```
doxx -d "lease_public_ipv4=1&profile_id=PROFILE_ID"
```
Three modes: (1) `profile_id`; (2) `profile_name` plus `server` (creates a profile); (3) `server` alone (pool-only lease). Modes 1 and 2 always lease an IPv6 for the profile too (unless it already has one), whatever `include_ipv6` says. Optional: `include_ipv6=1` (pool-only mode), `ip_type=ipv6` (IPv6 only, honoured only in pool-only mode), `profile_icon`, `profile_type`, `tunnel_token` (in-use detection). Returns `ip_address`, `ipv6_address`, `site_id`, `server`, `profile_id`, `message`, flags `pool_only`, `profile_created`, `requires_reconnect`. Gates: an IPv4 needs a dedicated IP slot (an add-on; without one `feature_required` with `feature: "dedicated_ip"`; all used: 409 "All dedicated IP slots in use"); an IPv6 lease needs the `internet` feature; a profile that already has a public IPv4 or an IP lock (423) is refused; mode 1 fails with 400 when the profile has no preferred server.

### list_ip_reservations
**Role:** any.
```
doxx -d "list_ip_reservations=1"
```
Returns `reservations[]` (`ip_address`, `server`, `profile_id`, `profile_name`), `slots_used`, `slots_max`.

### release_ip_reservation
Unlink a dedicated IPv4 from its saved profile. **Role:** net-admin. Param: `ip_address`.
```
doxx -d "release_ip_reservation=1&ip_address=ADDRESS"
```
The address stays on the account as a pool-only address (no profile) and still uses a dedicated IP slot; the profile's `ipv4_public_enabled` is turned off. 400 when the address is not on a profile. To give the address up for good, use `release_address` with `type=static_public` (irreversible).

## Mail (group `mail`)

dx.email (dxmail in older text) forwards email: mail sent to the account's addresses is scanned and passed on to real inboxes the account owns. It is not a mailbox: nothing is stored to read later. Terms: a name, an alias and `local` are the same thing (the part before the @); an inbox and a destination are the same thing. Every name forwards to the same inboxes (a name on a relay domain, and a name claimed with `mail_address_claim`, go to that domain's mail host instead), and `name+anything@` works without setup.

Where to call: since Dec 15 2026 the mail verbs are answered by the mail system's own API, `POST https://setup.dx.email/v1/`, with the same form fields and the same doxx.net account token (`token`). `GET https://setup.dx.email/v1/` (no token) returns its manifest, in the shape of the Config API's. The token check (`auth`) and every other account call stay at `https://config.doxx.net/v1/`: setup.dx.email answers only mail verbs (anything else is 404 `unknown_verb`), and tokens are made and revoked only at config.doxx.net. A mail verb sent to config.doxx.net is not answered there: it answers 410 `mail_moved` with `url` (`https://setup.dx.email/v1/`), whatever the token; send the same request to that URL. setup.dx.email has no regional names.

Every example below calls `dxmail`, a shell function that pipes the token into curl on stdin (the same sources as `doxx`), so the token never appears in a command line. The other params go on the command line: none of them is a credential (the skills never send a link token). Define it in the same command as the call:

```
dxmail() { printf %s "${DOXX_TOKEN:-$(grep -m1 -s . ~/.config/doxx/token || printf %s "${DOXXNET_TOKEN:-$(grep -m1 -s . ~/.config/doxxnet/token)}")}" | curl -s -X POST https://setup.dx.email/v1/ "$@" --data-urlencode "token@-"; }
dxmail -d "mail_status=1"
```

Service domains: a name is issued on the domains in `mail_catalog` `domains` (today `dx.email` alone; the first is the one to hand out). `former_domains` (today `dxmail.ai` and `dxmail.si`) are no longer issued on, but a name issued while one of them was current still receives mail there. Never hardcode a domain or the MX host: read `domains` and `setup.mx`.

First setup, in this order: `mail_catalog` (what is offered), `mail_setup` (pick the one dx.email name), `mail_destination_add` (an inbox; a 6-digit code goes to it), `mail_destination_verify` (the code the person reads in that inbox; the first verified inbox goes live at once), `mail_filter_recipe` (the one filter to make in that inbox). `mail_status` shows the result.

Own domain, in this order: `mail_domain_add`, publish the TXT record it returns, `mail_domain_verify`, `mail_alias_add` for every address that should receive mail, `mail_domain_delivery` when the addresses are real mailboxes at the domain's own mail host (relay; then the host's allowlist, see that entry), for a domain that publishes an MTA-STS policy the pre-flight below, and last the domain's MX record set to `setup.mx`. No mail arrives before the MX record points there; from then on an address that was not added is refused, unless the domain is in relay delivery with `mail_domain_mode` `any` (a catch-all that asks the domain's own host). So add the names before the MX record.

MTA-STS pre-flight: if the domain publishes an MTA-STS policy (a `_mta-sts.<domain>` TXT record and `https://mta-sts.<domain>/.well-known/mta-sts.txt`), change the policy's `mx:` lines to the MX host in `setup.mx` (the host name without the preference number) and bump the `id` in the `_mta-sts` TXT record, both before the MX record moves. Listing the old and the new host while the MX moves is fine. A policy in `enforce` mode that still names only the old host makes Gmail and Outlook refuse to deliver to dx.email for up to the policy's `max_age`. Take the host from `setup.mx`, never from memory: it has changed before (an MX of `mail.dxmail.ai` set up earlier is the same host and keeps working).

Plan gate: the entitlements feature `mail` needs an active paid plan (`past_due` does not have it; `mail_status` `entitled` says). Without it, `mail_setup`, `mail_destination_add`, `mail_destination_verify`, `mail_destination_change`, `mail_domain_add`, `mail_domain_verify`, `mail_domain_mode`, `mail_domain_delivery` and `mail_alias_add` answer 403 `plan_required` (`feature`, `feature_display`, `field`, `upgrade_url`). Looking, pausing, removing and cancelling still work. The checks run in this order: token, role, plan.

Roles: the reading calls (and `sub_action=list` of `mail_tag_deny`, `mail_feedback` and `mail_sender_allow`) accept any token, `read-only` included; `mail_alias_pause` and `mail_tag_deny` `add`/`remove` need `net-admin` or `mail-manager`; every other change (reporting with `mail_feedback`, `mail_sender_allow`, `mail_alias_suspicious` and `mail_address_claim` included) needs `mail-manager` (or `admin`), so a plain `net-admin` token is refused there. The role made for an agent that only handles mail is `mail-manager` (see "Calling the API"). A bot token and a `device` credential are refused every mail verb (403, `error_code` `bot_restricted` or `device_restricted`).

Token answers at setup.dx.email: it keeps no tokens and asks config.doxx.net about each one (a revoked token stops working there within about a minute), so a refused token gets config.doxx.net's own answer passed on: 401 (no token, or an unknown or revoked one), 403 (the request comes from outside the token's IP Fence or Geo Fence). 429 `rate_auth` (`retry_after`): too many refused tokens from the address. 503 `auth_unavailable` ("Try again in a moment."): the token could not be checked just now; nothing was changed, try again shortly (a call that only looks may still answer, for up to 15 minutes). These carry no `context`.

Limits (inboxes per account, own domains per account, names per domain, code rates) are live data: read `mail_status` `limits` and `mail_catalog` `limits`, never quote numbers as fixed. 409 `mail_unavailable`: the server that took the request cannot answer that call right now; nothing was changed, try again shortly, and write to support@doxx.net if it stays. Error extras are under `details` (for example `details.attempts_left`); a 429, role or plan refusal carries them at the top level instead. Any call can answer 500 `database_error`: look (`mail_status`) before repeating a change. A request body over 128 KB answers 413. Changes reach the mail servers within a few seconds.

Secrets: the 6-digit codes and the link tokens (cancel, approve, not me, and the verify link of `mail_address_claim`) arrive only in mails. Whoever holds a link token can act without an account token. Never ask the user to paste a link or a link token into the chat: the person clicks the links in their own mail. Opening a link changes nothing: it shows a page with one button, and only that button's POST acts, so a mail gateway or a link preview triggers nothing. The 6-digit code is the one thing the person reads out of the mailbox and gives back, for `mail_destination_verify` and `mail_address_claim`. The link calls take a param named `token` that is the link token, not the account token: never send the account token to them. The `verify_record` value is meant for public DNS and is safe to show. Inbox addresses are personal data. Pass every address and every `confirm` value with `--data-urlencode`: with `-d`, the `+` in an address like `me+news@gmail.com` arrives as a space.

Verdicts: the two judges either agree (the class is `spam`, `scam`, `phishing`, `malware` or `flood`) or disagree (the `suspicious` band, where most false positives are). Caught mail is still forwarded, marked, except a message that carries malware itself. How a disagreed verdict is delivered is `mail_domain_delivery` `suspicious` for a relay domain and `mail_alias_suspicious` for one name. A wrong (or right) verdict is reported with `mail_feedback` (by the message's `X-Dxmail-Trace` id), which tunes the judge for everyone and never changes how this account's mail from that sender is judged. The one per-account list is Allow (`mail_sender_allow`): it lifts a spam verdict for one sender, and only while the sender proves who it is; phishing, scam and malware from it are still caught. There is no block list of senders (refuse a plus tag with `mail_tag_deny` instead).

Alerts: mail caught for an address alerts the account that verified it, and only that account (the doxx.net apps show the alert, with the sender's `sk` hash and the `trace` id that `mail_sender_allow` takes). The dx.email name and names on a forward domain are verified from the start (`verified: true`); a name on a relay domain only once the address was proven, by the code (`mail_address_claim`) or the link (`mail_address_verify`) mailed to it. Its mail is delivered either way.

Not finished: `mail_trace` is not implemented and `mode=pattern` is saved but not in effect.

### mail_catalog
Start here: what dx.email offers before anything is set up. **Role:** any. Answers on any plan; needs no `mail` feature.
```
dxmail -d "mail_catalog=1"
```
No params. Returns `domains` (the service domains a name is issued on; the first is the one to hand out), `former_domains` (service domains no longer issued on; a name issued while one was current still receives mail there), `former_domains_note`, `customer_domains` (`max`, `aliases_per_domain`, `verify_record`, `modes`: `explicit` and `any`), `naming` (`pattern`, `min`, `max`, `separators`, `rules`, `too_close`), `reserved`, `plus_hint`, `providers`, `recipes` (per provider: `title`, `filter`, `steps`, `note`, `spam_address`, `list_id`, for a placeholder inbox), `list_id` (the List-Id on every unwanted message), `spam_subaddr` (the plus tag unwanted mail is addressed to), `limits`.

### mail_setup
Pick the account's one dx.email name. **Role:** mail-manager. Needs `mail`.
```
dxmail -d "mail_setup=1&local=NAME"
```
Param: `local` (3 to 40 characters `a-z 0-9 . _ -`, starting and ending with a letter or digit, no two separators in a row). The name is issued on the current service domains (`mail_catalog` `domains`, today `name@dx.email`); a name issued before Dec 12 2026 also keeps its `dxmail.ai` and `dxmail.si` addresses. Irreversible: one name per account; it cannot be changed or removed afterwards, only paused, and names are never issued again. Ask the person before choosing. Mail to it is not accepted until an inbox is verified: senders get a temporary 451 and retry for days (not a refusal). Returns `alias` (`id`, `local`, `paused`), `addresses`, `plus_hint`, `live_destinations` (0: add and verify an inbox). Errors: 400 `invalid_name`, 409 `name_unavailable` (reserved, taken or too close to one that is), 409 `already_set_up` (`details.local`, `details.addresses`), 409 `mail_unavailable` (also when no service domain exists), 403 `plan_required`.

### mail_status
The whole state of the account's mail in one answer. **Role:** any.
```
dxmail -d "mail_status=1"
```
No params. Applies destination changes that are due before it answers. Returns `entitled` (the plan includes `mail`), `alias` (the dx.email name: `id`, `local`, `paused`, `created_at`, `denied_tags` (how many plus tags are blocked), `subject_tags`, `subject_tags_default`, `suspicious`, `suspicious_default`; `null` before `mail_setup`), `addresses`, `aliases[]` (every name of the account, the dx.email name first: the alias object of `mail_alias_list`, so names on own domains, and addresses claimed with `mail_address_claim`, which carry `claimed: true`, with `verified` on each), `customer_domains[]`, `domains`, `destinations[]` (`id` = the `dest_id` the destination calls take, `address`, `provider`, `verified`, `live` (mail goes there now), `plus_address`, `spam_subaddr`, `created_at`, `verified_at`, `code_expires_at`), `pending_changes[]` (`id`, `mode`, `old_dest_id`, `new_dest_id`, `requested_at`, `effective_at`), `today` (`forwarded`, `tagged`, `dropped`, `queued`, `egress`, `egress_refused`), `egress` (the `mail_egress_status` object), `limits` (`mail_destinations`, `mail_customer_domains`, each `used`/`max`).

### mail_alias_pause
Pause or resume a name. **Role:** net-admin or mail-manager.
```
dxmail -d "mail_alias_pause=1&paused=1"
```
Params: `paused` (0 or 1), optional `alias_id` (default the dx.email name). While paused, mail to the name is accepted and discarded, not kept; senders are not told. Returns `paused`, `note`. Errors: 400 `invalid_paused`, 404 `no_alias`, 404 `not_found`. A `read-only` caller is told `required_role: "net-admin"`, though `mail-manager` passes too.

### mail_tag_deny
The plus tags blocked on a name: once a tag is listed, mail to `name+tag@` is refused (how an address given to one sender is shut off). **Role:** any for `list`; net-admin or mail-manager for `add` and `remove`.
```
dxmail -d "mail_tag_deny=1&sub_action=add&tag=shop"
```
Params: `sub_action` (`add`, `remove`, `list`), `tag` (for `add`/`remove`: the text after the +, a leading + is stripped, lowercased, up to 64 characters), optional `alias_id`. Returns `local`, `denied_tags`, `max`. Errors: 400 `invalid_tag`, 409 `tag_limit`, 400 `invalid_sub_action`, 404 `no_alias`, 404 `not_found`.

### mail_alias_subject_tags
Turn subject tags on or off for a name: unwanted mail then gets a tag like `[spam:cn]` (kind and the delivering network's country) at the start of its subject. Wanted and bulk mail are never changed. **Role:** mail-manager. Does not need `mail`.
```
dxmail -d "mail_alias_subject_tags=1&on=1"
```
Params: `on` (0, 1, or `default`: off for a forward name, on for a name on a relay domain), optional `alias_id`. Returns `alias` (the alias object: `id`, `local`, `kind`, `domain_id`, `domain`, `addresses`, `paused`, `subject_tags`, `subject_tags_default`, `suspicious`, `suspicious_default`, `created_at`, `verified`), `note`. Errors: 400 `invalid_on`, 404 `no_alias`, 404 `not_found`.

### mail_alias_suspicious
How mail to one name that the two judges disagreed on (the `suspicious` band, where most false positives are) is delivered. Mail the judges agreed is unwanted is never affected. **Role:** mail-manager. Does not need `mail`.
```
dxmail -d "mail_alias_suspicious=1&alias_id=ALIAS_ID&on=warn"
```
Params: `on` (`warn`: it reaches the inbox with `X-Dxmail-Verdict: suspicious` and the `[suspicious:cc]` subject tag as the only warning, so a host that files by that header (Gmail with the inbound gateway header regexp) leaves it in the inbox; `junk`: treated as its class, like every unwanted verdict; `default`: follow the domain, that is `mail_domain_delivery` `suspicious` for a name on a relay domain and `junk` for a forward name), optional `alias_id` (default the dx.email name). Per name: on a catch-all relay domain, add one address as a name (`mail_alias_add`) to give it its own setting, or, for a person whose address is on a domain someone else manages, `mail_address_claim` first. Returns `alias` (the alias object, with `suspicious` in effect and `suspicious_default`, what applies while the name has no choice of its own), `note`. Errors: 400 `invalid_on`, 404 `no_alias`, 404 `not_found`. Side effect: the mail servers pick it up within a few seconds.

### mail_destination_add
Add an inbox to forward to and send it a 6-digit code. **Role:** mail-manager. Needs `mail`.
```
dxmail -d "mail_destination_add=1" --data-urlencode "address=you@example.com"
```
Param: `address`. The code goes to that inbox, never into this answer: the person reads it there and gives it for `mail_destination_verify`. Calling again with the same address sends a new code. An address at dx.email, or at a domain that receives its mail through dx.email, cannot be an inbox. Returns `destination` (`id`, `address`, `provider`, `verified`, `code_expires_at`), `code_life_minutes`, `code_attempts`, `message`. Errors: 400 `invalid_address`, 400 `own_domain`, 403 `destination_adds_locked` (adds locked after not-me reports: support only), 403 `address_suppressed` (the inbox's owner said "not me"), 409 `already_verified` (`details.dest_id`), 409 `destination_limit`, 409 `already_added`, 409 `mail_unavailable`, 429 `rate_minute`, `rate_day`, `rate_address`, `rate_unverified` (top-level `retry_after` in seconds and a `Retry-After` header), 403 `plan_required`. Side effect: sends the code mail, with a not-me link.

### mail_destination_verify
Verify an inbox with the code mailed to it. **Role:** mail-manager. Needs `mail`.
```
dxmail -d "mail_destination_verify=1&dest_id=DEST_ID&code=123456"
```
Params: `dest_id` (`destination.id` from `mail_destination_add`, or `destinations[].id` in `mail_status`), `code` (6 digits, from the person). The first verified inbox goes live at once (`live: true`); a later one must be put in use with `mail_destination_change` (`next` says so). Returns `destination` (`id`, `address`, `provider`, `verified`, `live`), `live`, `next`, `recipe` (as `mail_filter_recipe`). Errors: 400 `invalid_code`, 404 `not_found`, 400 `no_code`, 400 `code_expired`, 400 `code_spent` (`details.attempts_left` 0), 400 `code_wrong` (`details.attempts_left`), 409 `destination_limit`, 403 `plan_required`. After `no_code`, `code_expired` or `code_spent`, `mail_destination_add` with the same address sends a new code. Idempotent: on an inbox that is already verified it answers success whatever the code (a retried verify after a lost reply; nothing is granted and the code is not read), so check `verified` in `mail_status` first and do not verify it again. Side effect: a confirmation mail.

### mail_destination_delete
Remove an inbox. **Role:** mail-manager.
```
dxmail -d "mail_destination_delete=1&dest_id=DEST_ID" --data-urlencode "confirm=you@example.com"
```
Params: `dest_id`, `confirm` (the inbox address again, as `mail_status` shows it; case does not matter). A pending change that involves the inbox is cancelled. Returns `dest_id`, `deleted`. Errors: 404 `not_found`, 400 `confirm_mismatch`, 409 `only_destination` (the only live inbox: change to another one first).

### mail_destination_change
Point the mail at another verified inbox (`mode=replace`, default) or add a second one beside the first (`mode=add`). **Role:** mail-manager. Needs `mail`.
```
dxmail -d "mail_destination_change=1&new_dest_id=DEST_ID&mode=replace" --data-urlencode "confirm=new@example.com"
```
Params: `new_dest_id` (a verified inbox), `confirm` (its address again), optional `mode`, `old_dest_id` (required for `replace` when mail goes to two inboxes). The change takes effect after 72 hours; every live inbox gets a notice at once with a cancel link and an approve link. One change at a time. When no inbox is live yet, the change applies at once and answers `live: true` with `message` only. Otherwise returns `live` (false), `change` (`id`, `mode`, `old_dest_id`, `new_dest_id`, `requested_at`, `effective_at`), `message`. Errors: 404 `no_alias`, 404 `not_found`, 409 `not_verified`, 400 `confirm_mismatch`, 409 `already_live`, 409 `change_pending`, 409 `destination_limit`, 400 `old_dest_required`, 400 `old_dest_not_live`, 400 `invalid_mode`, 409 `notice_not_queued` (the notice could not be queued: nothing changed), 403 `plan_required`. Applying a change sends a mail too.

### mail_destination_change_cancel
Cancel a destination change before it takes effect. **Role:** mail-manager, with `change_id`. With a link `token` instead, no account token: that is what the cancel link in the notice mail does, and the skills never call it that way.
```
dxmail -d "mail_destination_change_cancel=1&change_id=CHANGE_ID"
```
Params: `change_id` (`pending_changes[].id` in `mail_status`; checked first), or `token` (the cancel link token). The account path returns `change_id`, `cancelled`; the link path `cancelled`, `message`. A change that is already cancelled answers success on the link path. Errors: 404 `not_found`, 409 `already_applied`; link path also 405 `post_required`, 400 or 404 `invalid_link`.

### mail_destination_change_approve
What the approve link in a change notice does: the change takes effect now instead of after 72 hours. **Role:** none (link token, POST only). The skills never call it; the person clicks the link in the mail. Param: `token` (the approve link token, not the account token). Returns `approved`, `message`; an already applied change answers success. Errors: 405 `post_required`, 400 or 404 `invalid_link`, 409 `already_cancelled`, 409 `not_applied`.

### mail_destination_not_me
What the not-me link in a verification mail does, for someone who did not ask for it. **Role:** none (link token, POST only). The skills never call it. Param: `token` (the link token, not the account token). The address is never mailed again by dx.email, on any account (later adds answer `address_suppressed`); two reports against one account lock its inbox adds (`destination_adds_locked`, support only). Returns `suppressed`, `message`. Errors: 405 `post_required`, 400 or 404 `invalid_link`.

### mail_address_verify
What the verify link in the mail of `mail_address_claim` does: the address is verified for the account that asked (never for whoever opens the link), without a code to carry back. **Role:** none (link token, POST only). The skills never call it; the person opens the link in that mailbox and presses the button. Param: `token` (the link token, not the account token). The link works once, for 24 hours; asking for a new mail replaces it. Returns `address`, `verified`, `message`. Errors: `invalid_link` (400 or 404), 410 `link_expired`, and `not_claimable`, `name_unavailable`, `not_found` or `own_domain` when the address can no longer be verified. Side effect: as the second call of `mail_address_claim`.

### mail_filter_recipe
The one filter to make in an inbox so unwanted mail is sorted there, with steps for its provider. **Role:** any.
```
dxmail -d "mail_filter_recipe=1&dest_id=DEST_ID"
```
Params: `dest_id` (wins; the recipe with the real address) or `provider` (`gmail`, `icloud`, `outlook`, `yahoo`, `fastmail`, `other`: a sample for a placeholder address). Unwanted mail (spam, scam, phishing) is still forwarded but marked: addressed to the inbox's plus address (`spam_address`) when it takes one, and carrying `List-Id: <unwanted.dxmail.ai>`; the filter matches either. Only a message that carries malware itself is not forwarded. Every forwarded message also has `X-Dxmail-Verdict`, `X-Dxmail-Scan`, `X-Dxmail-Alias` and `X-Dxmail-Trace` headers. The person makes the filter; nothing here changes the mailbox. Returns `recipe` (`provider`, `title`, `filter` (text to paste), `steps`, `note`, `spam_address` (absent when the inbox takes no plus address), `list_id`), and `dest_id` when called with one. Errors: 404 `not_found`, 400 `invalid_provider` (also when both are left out).

### mail_stats
Daily counts. **Role:** any.
```
dxmail -d "mail_stats=1&days=7"
```
Param: optional `days` (7 or 30, default 30). Returns `days[]` (`day`, `forwarded`, `tagged`, `dropped`, `queued`, `egress`, `egress_refused`; newest first), `window`, `totals` (`7d`, `30d`). Counts only; nothing about senders or content is kept. Error: 400 `invalid_days`.

### mail_feedback
Tell dx.email about its verdict on one message, by the `X-Dxmail-Trace` header on it: `not_spam` when it was wrongly junked or tagged, `is_spam` when it was missed, `correct` when a caught message was rightly caught. **Role:** mail-manager to report; any for `sub_action=list`. Does not need `mail`.
```
dxmail -d "mail_feedback=1&trace_id=dx-abcdefghijklmnop&label=not_spam"
```
Params: `trace_id` (`dx-` and 16 characters; in Gmail: Show original), `label` (`not_spam`, `is_spam` or `correct`), optional `source` (`api`, the default, `app` or `portal`); or `sub_action=list`. By default nothing of the message reaches doxx.net: the trace id joins to the mail server's own record of the message for the operators' daily review, which tunes the judge for everyone. A correction is not a list: it never changes how this account's mail from that sender is judged (to let one sender's spam through, `mail_sender_allow`; to stop a sender, block it in the mailbox or refuse its plus tag with `mail_tag_deny`; to keep disagreed verdicts out of Spam, `mail_alias_suspicious` or `mail_domain_delivery` `suspicious=warn`). One record per message; reporting the same trace again replaces the label. Optional, and only when the person chooses it: hand the message over with the correction, as `message` (the whole source, up to 256 KB) or `headers` (up to 32 KB) and `body` (up to 192 KB). It is stored, read only by the operators to replay what the judge saw, and deleted after 30 days. Ask the person before sending any of it; never send it on your own. The request body is capped at 128 KB with the token in the form (the 1 MB cap needs the token sealed in the `X-Auth` header the way the doxx.net apps seal it, which a script cannot do; a plain token there is refused): a larger message answers 413, so send only `headers` then. Returns `trace_id`, `label`, `recorded`, `changed`, `note`, and `sample` (`parts`, `size`, `kept_days`) when a message was handed over; with `list`: `feedback[]` (`trace_id`, `label`, `source`, `created_at`, `updated_at`, `reviewed`; the last 30 days), `days`, `per_day`. Errors: 400 `invalid_trace_id`, 400 `invalid_label`, 400 `invalid_sample` (`message` together with `headers` or `body`), 400 `sample_too_big`, 429 `rate_day` (200 corrections a day, `details.per_day`), 429 `rate_sample` (20 handed-over messages a day; the correction still counts without one).

### mail_sender_allow
Allow one sender for this account: its mail that would have been filed as spam reaches the inbox from then on. **Role:** mail-manager to allow or remove; any for `sub_action=list`. Does not need `mail`.
```
dxmail -d "mail_sender_allow=1&sk=SENDER_KEY&trace_id=dx-abcdefghijklmnop"
```
Params: `sk` (32 hex characters: the `sk` field of the spam alert, a keyed hash of the sender) and `trace_id` (the alert's `trace` field: the message it is allowed from), optional `source` (`api`, `app`, `portal`); or `sub_action=remove` with `sk`; or `sub_action=list`. The sender's address is never sent or stored, and the hash cannot be turned back into one, so the person reads both values from the alert in the doxx.net app (an alert goes only to the account that verified the address, see "Alerts" above). An allow lifts a spam verdict only, and only while the sender proves who it is (its mail passes authentication): phishing, scam and malware from an allowed sender are still caught. An account holds up to `max` (100). Allowing the same sender again only updates its `trace_id`. Returns `sk`, `trace_id`, `allowed`, `count`, `max`, `note`; with `remove`: `sk`, `allowed` (false), `removed`, `note`; with `list`: `senders[]` (`sk`, `trace_id`, `source`, `created_at`), `max`. Errors: 400 `invalid_sk`, 400 `invalid_trace_id`, 400 `invalid_sub_action`, 409 `no_alias` (the account has no name yet), 409 `allow_limit` (`details.max`: remove one first). Side effect: the mail servers pick it up within a few seconds.

### mail_trace
Look up one message by its trace ID (the `X-Dxmail-Trace` header). **Role:** any. Not implemented: it never succeeds. Param: `trace_id` (`dx-` and 16 characters `a-z 2-7`). Errors: 400 `invalid_trace_id`, 409 `not_implemented` (`details.trace_id`). Do not call it for now.

### mail_domain_add
Claim a domain the account owns, so chosen names on it can receive mail. **Role:** mail-manager. Needs `mail`.
```
dxmail -d "mail_domain_add=1&domain=example.com"
```
Param: `domain` (an apex). A domain that is already a DNS zone on the account is verified at once (`verified_by: "dns_zone"`); otherwise the answer carries `verify_record` (`name`, `type`, `value`) to publish as TXT, and calling again returns the same record. Adding a domain already verified on this account answers success. dx.email's own domains (`dx.email`, `dxmail.ai`, `dxmail.si`) and anything under doxx.net are refused (the doxx.net apex itself only for an account that does not hold its DNS zone). Returns `domain` (`id`, `domain`, `verified`, `mode`, `effective_mode`, `delivery`, `relay_mx`, `relay_plus_address`, `prior_mx`, `setup`, `verify_record`, `aliases`, `aliases_max`, `created_at`), `verified`, `verified_by`, `verify_record` (while unverified), `message`. Errors: 400 `invalid_domain`, 409 `domain_taken`, 409 `domain_limit` (the mail domain cap, not the DNS add-on error of the same name), 409 `destination_on_domain` (an inbox of the account is at that domain), 403 `plan_required`. Side effect: reads the domain's MX hosts into `prior_mx`, for relay later.

### mail_domain_verify
Check the TXT record and mark the domain verified. **Role:** mail-manager. Needs `mail`.
```
dxmail -d "mail_domain_verify=1&domain_id=DOMAIN_ID"
```
Param: `domain_id`. Until verified the domain forwards nothing and takes no names; a claim not verified within 7 days is dropped. Returns `domain`, `verified`, `verified_by` (`txt` or `dns_zone`), `message`. Errors: 404 `not_found`, 409 `txt_not_found` (`details.verify_record`, `details.found`: publish the record, wait for DNS, call again), 403 `plan_required`.

### mail_domain_list
The account's own mail domains. **Role:** any.
```
dxmail -d "mail_domain_list=1"
```
No params. Returns `customer_domains[]` (`id`, `domain`, `verified`, `verified_at`, `mode`, `effective_mode`, `pattern`, `delivery` (`forward` or `relay`), `relay_mx`, `relay_plus_address`, `prior_mx[]`, `setup` (`mx`: the MX record to publish; for relay also `allowlist`, `provider`, `instructions`), `verify_record`, `aliases[]` (alias objects, each with `verified`; a name another account claimed on the domain with `mail_address_claim` has `claimed: true` and does not say who claimed it), `aliases_max`, `created_at`), `max`, `aliases_per_domain`, `verify_record` (the record label `_dxmail-verify`, a string). `relay_mx` and `relay_plus_address` apply only while delivery is relay, and so does `suspicious` (`junk` or `warn`, set with `mail_domain_delivery`), which every domain object carries. `setup.mx` is the MX record to publish (preference and host): read it here, never from memory.

### mail_domain_mode
How a domain decides which addresses receive mail. **Role:** mail-manager. Needs `mail`.
```
dxmail -d "mail_domain_mode=1&domain_id=DOMAIN_ID&mode=any"
```
Params: `domain_id`, `mode` (`explicit`, default: only the added names; `any`: catch-all for a relay domain, every address is accepted and the domain's own mail host is asked whether it exists; `pattern`: saved, not in effect), `pattern` (with `mode=pattern`). This is not forward or relay (that is `mail_domain_delivery`). Returns `domain_id`, `mode`, `effective_mode` (`explicit` or `any`: what is in effect), `note`. Errors: 400 `invalid_mode`, 400 `invalid_pattern`, 404 `not_found`, 409 `not_available` (`details.domain_id`, `mode`, `effective_mode`, `stored: true`; `details.reason` `forward_delivery` for `any` on a forwarding domain), 403 `plan_required`. A 409 `not_available` still saves the mode: `any` takes effect when the domain switches to relay and stops when it switches back. Names added on a catch-all domain keep their own settings; every other address follows the domain. While `any` is in effect on a relay domain, a person whose address is on it can claim that one address from their own account (`mail_address_claim`).

### mail_domain_delivery
Choose how a verified domain's mail is delivered. **Role:** mail-manager. Needs `mail`.
```
dxmail -d "mail_domain_delivery=1&domain_id=DOMAIN_ID&delivery=relay&relay_mx=aspmx.l.google.com"
```
Params: `domain_id`, `delivery` (`forward`, default: to the account's inboxes; `relay`: dx.email delivers each scanned message to the domain's own mail host for the same address), `relay_mx` (with relay: that host's public name; when left out, the host already stored, else the domain's first MX host from when it was added, and `relay_mx_suggested` is true), `plus_address` (with relay, optional: 1 (default) when the host accepts `name+tag@`, 0 when not; shown as `relay_plus_address`), `suspicious` (optional, kept when left out: `junk`, the default, or `warn`: how a verdict the two judges disagreed on is delivered on a relay domain. `junk`: as its class, like every unwanted verdict; `warn`: to the plain address with `X-Dxmail-Verdict: suspicious` and the `[suspicious:cc]` subject tag as the only warning, for a domain whose people read their own mail and prefer a warning to a trip to the Spam folder. One name can differ with `mail_alias_suspicious`). The MX record must be `setup.mx` either way. With relay the inboxes are not used and subject tags default on. After choosing relay, and before the MX record moves:
- the mail host must allow mail from dx.email: `setup.allowlist` is the address block, `setup.instructions` names where. `google_inbound_gateway`: in the Google Admin console (Apps, Google Workspace, Gmail, Spam, phishing and malware), turn on **Inbound gateway** and add the `setup.allowlist` block, tick "Require TLS for connections from the gateway", leave "Reject all mail not from gateway IPs" off. On the same screen tick "Message is considered spam if the following header regexp matches", enter exactly `^X-Dxmail-Verdict: (spam|scam|phishing|malware|flood)$` and select "Message is spam if regexp matches": Google matches it against the whole header line, the header name included, and then files dx.email's unwanted verdicts in the user's Spam folder itself. Leave "Disable Gmail spam evaluation on mail from this gateway" off, so Gmail keeps its own filtering as a second opinion. With the regexp in place the subject tags are not needed: they can be turned off per name (`mail_alias_subject_tags` `on=0`). `microsoft_connector`: an inbound connector from a partner organization in the Exchange admin center, identified by the `setup.allowlist` range, with Enhanced Filtering for Connectors skipping that range. `generic`: wherever that host filters by sending address.
- a domain with an MTA-STS policy needs the pre-flight at the top of this section (the `mx:` lines and the `_mta-sts` TXT `id`).

Going back to forward keeps `relay_mx` and releases every name another account claimed on the domain (`mail_address_claim`); `message` says how many. Only added names receive mail, except a relay domain in mode `any`. Returns `domain` (with `setup` `mx`, `allowlist`, `provider`, `instructions`), `verified`, `delivery`, `relay_mx`, `relay_plus_address`, `relay_mx_suggested`, `suspicious` (`junk` or `warn`), `message`. Errors: 400 `invalid_delivery`, 400 `invalid_plus_address`, 400 `invalid_suspicious`, 404 `not_found`, 409 `not_verified`, 400 `relay_mx_required` (`details.prior_mx`), 400 or 409 `invalid_relay_mx` (`details.relay_mx`, `details.reason`: `syntax`, `ours`, `self`, `loop`, `unresolvable`, `not_public`, `lookup_failed`), 403 `plan_required`. Side effect: looks `relay_mx` up in DNS.

### mail_domain_delete
Remove a domain. **Role:** mail-manager.
```
dxmail -d "mail_domain_delete=1&domain_id=DOMAIN_ID" --data-urlencode "confirm=example.com"
```
Params: `domain_id`, `confirm` (the domain name again). Refused while the domain has names: remove them first. Re-adding the domain later gives it a new id and a new claim. Returns `domain_id`, `domain`, `deleted`. Errors: 404 `not_found`, 400 `confirm_mismatch`, 409 `aliases_exist` (`details.aliases`).

### mail_alias_add
Add a name on a verified own domain: `name@domain` and `name+anything@domain` then receive mail. **Role:** mail-manager. Needs `mail`.
```
dxmail -d "mail_alias_add=1&domain_id=DOMAIN_ID&local=hello"
```
Params: `domain_id`, `local` (same format as `mail_setup`; reserved words are allowed on your own domain). A name that reads the same as one already on the domain is refused. Removing a name and adding it again on the same domain revives it. On a relay domain a new name (and a revived one) is not verified (`alias.verified` false, `verify_hint` in the answer): its mail is delivered all the same, but mail caught for it alerts this account only once the address is proven with `mail_address_claim`. Returns `alias` (`id`, `local`, `kind`, `domain_id`, `domain`, `addresses`, `paused`, `subject_tags`, `subject_tags_default`, `suspicious`, `suspicious_default`, `created_at`, `verified`), `address`, `plus_hint`, `live_destinations`, `verify_hint` (only while the name is not verified). Errors: 400 `invalid_name`, 404 `not_found`, 409 `domain_not_verified`, 409 `name_unavailable`, 409 `alias_limit`, 403 `plan_required`.

### mail_alias_delete
Remove a name from an own domain; mail to it is refused from then on. **Role:** mail-manager.
```
dxmail -d "mail_alias_delete=1&alias_id=ALIAS_ID" --data-urlencode "confirm=hello@example.com"
```
Params: `alias_id` (`aliases[].id` in `mail_alias_list`, or in `mail_domain_list` for a name on one of the account's domains), `confirm` (the address again). A claimed name (`mail_address_claim`) can be removed by the account that claimed it and by the owner of its domain. The dx.email name (on `dx.email`) cannot be removed, only paused. Returns `alias_id`, `address`, `deleted`, `claimed` (true when the domain's owner removed a name another account had claimed). Errors: 404 `not_found`, 409 `service_alias` (the dx.email name: pause it instead), 400 `confirm_mismatch`.

### mail_alias_list
Every name of the account with its addresses. **Role:** any.
```
dxmail -d "mail_alias_list=1"
```
No params. Returns `aliases[]` (`id` = the `alias_id` other calls take, `local`, `kind` (`service`: the dx.email name; `customer`: a name on an own domain, or an address claimed on someone else's domain), `domain_id`, `domain`, `addresses` (for the dx.email name: the current service domains first, then any former ones it was issued on), `claimed` (present and true for a claimed address), `paused`, `subject_tags`, `subject_tags_default`, `suspicious`, `suspicious_default`, `created_at`, `verified` (mail caught for the address alerts this account: always true for the dx.email name and a name on a forward domain, on a relay domain only after `mail_address_claim` or its link)).

### mail_address_claim
Prove that this account reads one address on a domain that dx.email relays to the domain's own mail host, by a code mailed to that address. A proven address is verified: mail caught for it then alerts this account, and only this account. For `holder@example.com` on an `example.com` someone else put behind dx.email as a catch-all, it also makes that address a name of the calling account, so the person who reads that mailbox can set it from their own account. **Role:** mail-manager (the claimant's own account token; `admin` passes too). Does not need `mail`: the address is already theirs, dx.email only lets them speak for it.
```
dxmail -d "mail_address_claim=1" --data-urlencode "address=holder@example.com"
dxmail -d "mail_address_claim=1&code=123456" --data-urlencode "address=holder@example.com"
```
Two calls. With `address` alone (one address, no plus tag), a mail goes to that address through the domain's own mail host, with a 6-digit code (15 minutes, 3 tries) and a verify link (24 hours, once: `mail_address_verify`); the answer is the same whether or not the address exists. Either proves it: the person presses the link's button in that mailbox, or reads the code to you for the second call, with `address` and `code`. What the proof does depends on the domain:
- someone else's relay domain in mode `any`: the address becomes a `customer` name with `claimed: true` owned by the calling account. That account's token then acts on that one name by its `alias_id` (`mail_alias_suspicious`, `mail_alias_subject_tags`, `mail_tag_deny`, `mail_alias_pause`, `mail_alias_delete`) and on nothing else of the domain. A claimed name has no inboxes: it is relayed with the rest of its domain, and it follows the domain's settings until the claimant chooses. The domain's owner sees it in `mail_domain_list` as `claimed: true` (not who claimed it) and can remove it; when the owner switches the domain to forward delivery every claim on it ends.
- the account's own relay domain: a name added with `mail_alias_add` becomes verified, and on a catch-all an address that has no name yet becomes a verified name.
- a name the domain's owner added that nobody has proven: whoever takes the code reads that mailbox, so the name becomes theirs; its delivery and settings do not change.
- a relay domain that takes added names only: only an existing name can be proven; a proof never creates one. The dx.email name and names on a forward domain need no proof.

Limits: 10 codes a day per account, 3 a day per address, 10 addresses on other accounts' domains per account. Returns, first call: `address`, `code_expires_at`, `code_life_minutes`, `code_attempts`, `message`, `link` (true: the mail carries the verify link too), `link_expires_at`, `link_life_hours`; second call: `alias` (the alias object, with `claimed` and `verified`), `address`, `claimed` (true on another account's domain), `verified`, `message`. Errors: 400 `invalid_address`, 409 `not_claimable` (nothing to prove there: the domain does not relay through dx.email, or the address is not a name on a domain that takes names only; the same answer for a domain dx.email does not know), 409 `own_domain` (the caller's own forwarding domain: nothing to prove), 404 `not_found` (not a name on the caller's own names-only domain yet: `mail_alias_add` first), 409 `already_claimed` (already theirs and verified, `details.alias_id`), 409 `name_unavailable` (another account's, or reads the same as a name that exists), 409 `alias_limit` (the caller's own catch-all domain is full), 400 `no_code`, 400 `invalid_code`, 400 `code_wrong` (`details.attempts_left`), 400 `code_expired`, 400 `code_spent`, 409 `claim_limit` (10 claimed addresses already), 429 `claim_limit` (enough codes today, `retry_after`), 409 `mail_unavailable`. Side effect: the code mail, sent to the address at the domain's own host.

### mail_egress_status
Sending as one of the account's addresses, and whether it is allowed now. **Role:** any.
```
dxmail -d "mail_egress_status=1"
```
No params. There is nothing to call to send: the person writes from an inbox with `live: true`, to `<alias>+<local>=<domain>@<alias-domain>` (for the name `herwy`, a message to `herwy+b=example.com@dx.email` reaches `b@example.com` from `herwy@dx.email`); Reply on a forwarded message already uses such an address. One recipient per message, no Cc. Names on a relay domain do not use this. Sending follows the plan; every outgoing message is scanned, a refused one counts as a strike, and three strikes in 30 days or one message with malware lock sending until support reviews it (support@doxx.net). Receiving is never affected. Returns `enabled`, `locked`, `locked_reason` (`strikes` or `malware`, or null), `locked_at`, `strikes_30d`, `limits` (`first_contact_per_day`, `first_contact_per_hour`, `replies_per_day`, `per_correspondent_per_day`), `today` (`egress`, `egress_refused`), `reply_address_format`, `how_it_works`.

## Proxy (group `proxy`)

Web Privacy: web traffic appears from another location with a spoofed browser fingerprint. Enabling it needs the `proxy` feature (Pro).

### get_proxy_config
**Role:** any.
```
doxx -d "get_proxy_config=1&tunnel_token=TUNNEL_TOKEN"
```
Returns `config`: `tunnel_token`, `assigned_ip`, `assigned_v6`, `enabled` (boolean), `location` (default `newyork-us`), `browser`, `custom_lat`, `custom_lon`, `custom_timezone`, `custom_language`.

### update_proxy_config
**Role:** net-admin.
```
doxx -d "update_proxy_config=1&tunnel_token=TUNNEL_TOKEN&enabled=1&location=newyork-us"
```
Params: `tunnel_token`; `enabled` (`1`/`0`), `location`, `browser`, `hardware`. The manifest lists `cloud_proxy_*` names: the handler reads the four above. It is a full write of the row: an omitted `enabled` counts as 0 (disables the proxy), an omitted `location` resets to `newyork-us`, and omitted `browser` and `hardware` become empty. Send the current values of everything you do not change (from `get_proxy_config`). Mobile tunnels get the app proxy, other tunnels the cloud proxy; the two exclude each other. 423 when the tunnel's saved profile has a settings lock.

## Saved profiles (group `saved_profiles`)

A profile is a named snapshot of tunnel settings plus reserved addresses. Types do not mix: `wireguard` profiles are for standalone WireGuard clients (created in the portal or with `create_saved_profile`); `ios` or `android` profiles are for app-managed connections.

### list_saved_profiles
**Role:** any.
```
doxx -d "list_saved_profiles=1"
```
Returns `profiles[]`: `profile_id`, `profile_name`, `profile_icon`, `profile_notes`, `profile_type`, `preferred_server`, `domain_name`, the settings flags (`block_bad_dns`, `firewall`, `kill_switch`, `transport` and the rest), `locked`, `ip_locked`, `settings_locked`, `source_tunnel_name`, `created_at`, `updated_at`, and `in_use`, `in_use_by`, `in_use_device_icon`, `in_use_tunnel_token` (a credential: never print it), `in_use_by_address`. `in_use` is true when a connected tunnel is bound to the profile or holds one of its reserved addresses (a sleeping phone still counts); `in_use_by_address` is true when only the address matched (that tunnel is no longer bound to the profile but still carries its address). `in_use_by` is the device name, or `Unknown`. `in_use: false` does not mean no tunnel is bound.

### create_saved_profile
Create an empty profile (for static addresses with standalone WireGuard clients). **Role:** net-admin.
```
doxx -d "create_saved_profile=1&profile_name=NAME&server=SERVER_HOSTNAME"
```
Params: `profile_name` (max 128 chars), `server`; optional `profile_icon`, `profile_type` (default `wireguard`). For app profiles use `save_profile`. Returns `profile_id`. Gates: `feature_required` with `feature: "saved_profiles"` (Pro); the plan's profile quota answers 409 "Profile limit reached".

### save_profile
Snapshot a tunnel's settings (DNS blocklists, firewall, proxy, transport, server) into a new profile. **Role:** net-admin.
```
doxx -d "save_profile=1&tunnel_token=TUNNEL_TOKEN&profile_name=NAME"
```
Params: `tunnel_token`, `profile_name` (max 128 chars); optional `profile_icon`, `profile_notes`, `profile_type`, `preferred_server`, `save_preferred_server=1`, `lock_after_save=1`. Returns `profile_id` and `bound` (the source tunnel now uses the profile: it had none, was not in Easy Mode, and the profile is for its own location). Gates: `feature_required` with `feature: "saved_profiles"` (Pro); the plan's profile quota answers 409 "Profile limit reached".

### update_saved_profile
Update a profile's metadata. **Role:** net-admin.
```
doxx -d "update_saved_profile=1&profile_id=PROFILE_ID&profile_name=NEW_NAME"
```
Params: `profile_id`; optional `profile_name`, `profile_icon`, `profile_notes`. The preferred server is not changed here. **Do not send `re_snapshot=1`:** it deletes the profile and still answers "Profile re-snapshotted". To capture a tunnel's current settings, use `save_profile` to a new profile.

### load_profile
Apply a profile to a tunnel. **Role:** net-admin. **Replaces all the tunnel's settings** with the profile's snapshot.
```
doxx -d "load_profile=1&tunnel_token=TUNNEL_TOKEN&profile_id=PROFILE_ID"
```
Params: `tunnel_token`, `profile_id`; optional `source` (the tunnel's type: `ios`, `android` or `wireguard`), `lock_after_load=1` (`switch_server` is accepted but ignored). The profile type is checked only when `source` is sent (400 "Cannot apply a ... profile to a ... tunnel"): without it a mismatched profile loads anyway, so check `profile_type` yourself first, and its location must match the tunnel's (400 "Profile location does not match tunnel location"); refused with 409 `profile_in_use` when another connected tunnel is bound to the profile or holds one of its reserved addresses (see Errors: name that tunnel, never print `in_use_tunnel_token`, never act on `release_action`). Pro settings inside the profile need their own Pro features. Returns `profile_id`, `profile_name`, `mode`.

### delete_saved_profile
**Role:** net-admin. Param: `profile_id`. Permanent. Tunnels on it are detached; its addresses stay on the account without a profile; a tunnel on its dedicated IPv4 gets a new private address (the response then has `needs_reconnect`).
```
doxx -d "delete_saved_profile=1&profile_id=PROFILE_ID"
```

### lock_profile
Lock a profile against IP and/or settings changes. **Role:** net-admin.
```
doxx -d "lock_profile=1&profile_id=PROFILE_ID&lock_type=ip"
```
Params: `profile_id` or `tunnel_token`; optional `lock_type` (`ip`, `settings`; omit for both). Returns `profile_id`, `lock_type`. A lock makes the affected calls answer 423 (see Errors). An IP lock blocks `release_address`, `rotate_address` and `lease_public_ipv4` on the profile, not `assign_address`. A settings lock blocks `update_tunnel`, `update_proxy_config`, the DNS subscription and custom rule writes, and `firewall_rule_add` / `firewall_rule_delete`, not `set_mobile_options`.

### unlock_profile
**Role:** net-admin. Params: `profile_id` or `tunnel_token`; optional `lock_type`.
```
doxx -d "unlock_profile=1&profile_id=PROFILE_ID"
```

### apply_mode
Apply a connection mode template to a tunnel. **Role:** net-admin. **A REPLACE, not a patch.**
```
doxx -d "apply_mode=1&tunnel_token=TUNNEL_TOKEN&template_key=security" --data-urlencode 'settings={"block_bad_dns":1,"kill_switch":1}'
```
Params: `tunnel_token`, `settings` (JSON object; only these keys: `auto_reconnect`, `bandwidth_stats`, `block_bad_dns`, `block_doh_dot`, `connect_on_startup`, `connection_profile`, `enable_routing`, `firewall`, `ipv4_public_enabled`, `ipv6_enabled`, `keep_established_ssh`, `kill_default_route`, `kill_switch`, `mtu_spoofing`, `onion_enabled`, `port`, `proxy_enabled`, `security_stats`, `snarf_dns`, `transport`; unknown keys are a 400), optional `template_key` (`default` resets to a freshly created tunnel's settings and blocklists), `dns` (JSON). Every omitted key resets to its default; DNS blocklists, whitelists and blacklists are replaced; the tunnel detaches from its saved profile and releases profile-reserved IPs (a dedicated public IPv4 too), and assigned tunnel IPs are cleared so the next connect allocates fresh ones. The device must reconnect. Needs the `modes` feature (not on Free). To change one setting use `update_tunnel`. Returns `template_key`, `mode`.

## Servers and info (group `servers_and_info`)

### servers
Tunnel locations. **Role:** none (no auth). Cached 5 minutes.
```
curl -s -X POST https://config.doxx.net/v1/ -d "servers=1"
```
Optional `type` (filter, for example `wireguard`). Returns `servers[]`: `server_name`, `hostname` (the same value: pass it as `server` to tunnel and profile calls), `location`, `description`, `type`, `operator`, `continent`, `flag_image`, `bg_image`, `best_for`, `cluster_key_count`, `public_key` (always empty: each tunnel gets its own server key). Each location is a cluster addressed by one hostname: choose the nearest.

### network_info
What the caller's network looks like from doxx.net's side. **Role:** any.
```
doxx -d "network_info=1"
```
Returns `ip` (the public address the request came from), `family` (`ipv4`/`ipv6`), `asn` and `org` (the ISP; left out for a private or unrouted address), `node`, `ts`, `history` (always `none`). Answered from a local database: no outside service is asked and nothing is recorded. Call it once when the network changes, never on a timer: 30 calls a minute per account (then 429). When internet traffic runs through a doxx.net tunnel, `org` usually shows doxx.net.

### entity_catalog
The entity catalog behind the apps' Traffic view (Security > Traffic). **Role:** any (also accepts an infrastructure token).
```
doxx -d "entity_catalog=1"
```
No params; send `If-None-Match` with the ETag you hold to get 304 with no body when nothing changed. The reply is the catalog document itself, not wrapped: `status`, `v` (catalog version, only ever increases), `generated_at` (RFC3339), `entities[]` (`id`, `name`, `cat`, `match` with `suffix[]` and `asn[]`, `upload_normal`, `serves`, `periodic_ok`, `risk`, `brand`: the known networks and domain families, keyed by Keystone brand token), `categories` (id to `name`, `upload_normal`, `symmetric`, `periodic_ok`, `risk`; the `isp` category also lists `asn[]` of residential and mobile access networks), `detector` (the upload detector's tunables, platform exemptions, allowlists, reputation weights and energy profiles). Headers: `ETag`, `Cache-Control: private, max-age=86400`. The same bytes go to every caller from every API node; it is not signed (TLS on this authenticated channel is what makes it trustworthy). Clients require `status` success, refuse a `v` lower than the highest they have accepted, and keep their last good copy otherwise. Cache it 24 hours. 503 when the catalog did not compile on the node. Nothing about the call is stored. The skills do not use it.

## Tokens (group `tokens`)

Roles: `admin`, `net-admin`, `mail-manager` (mail only, see "Calling the API"), `read-only`, and `device` (a gateway credential bound to one tunnel). Every call here needs `admin` except `user_list_tokens` (any role), and `create_token` with `role=device` (a `net-admin` token may mint it). `target_token` is the full token string: read it from `user_list_tokens` inside the shell and never print it (a `device` credential is not in that list).

### user_list_tokens
**Role:** any. An admin token sees every token on the account; a `net-admin`, `mail-manager` or `read-only` token sees only itself. Gateway (`device`) credentials are never listed, for any caller: a `device` token gets an empty list, not itself. Manage those through the agent: `list_agents` (`credentials`, the live count), `update_agent` (re-hosting or unhosting revokes them) and `delete_agent`.
```
doxx -d "user_list_tokens=1" | jq '.tokens // [] | .[] | {label, role, expires_at, revoked_at, is_current}'
```
Returns `tokens[]`: `token` (full value: filter it out), `label`, `role`, `created_at`, `expires_at`, `revoked_at`, `is_current`, `geo_fence[]` (`country`, `label`), `ip_fence[]` (`cidr`, `label`), `tunnel_scope[]` (`tunnel_token`, `label`). `tokens` is `null` when the list is empty.

### create_token
**Role:** admin (`net-admin` for `role=device`). The full token string is returned once.
```
doxx -d "create_token=1&label=my-agent&role=net-admin&expires_at=2026-12-17T00:00:00Z"
```
Optional: `label` (max 64 chars), `role` (`admin`, `net-admin`, `mail-manager`, `read-only`, `device`; **default `read-only`**), `expires_at` (RFC3339). Always pass `role` and `expires_at` explicitly. `role=device` needs `tunnel_token` (one of the account's tunnels; the token is born bound to it) and takes an optional `agent_id` (binds that agent to the tunnel's device; the tunnel needs a device hash). Returns `new_token` (store it securely, never print it); for `device` also `role`, `bound_tunnel` (a `tunnel_token`) and `bound_agent_id`.

### update_token
Change label, role or expiry. **Role:** admin.
```
doxx -d "update_token=1&target_token=TARGET_TOKEN&expires_at=2027-01-01T00:00:00Z"
```
Params: `target_token`; optional `label` (empty clears it), `role` (`admin`, `net-admin`, `mail-manager`, `read-only`), `expires_at` (RFC3339 or `never`). Works on an expired token (extend its expiry to revive it), not on a revoked one. Cannot lower the role of your own active token.

### revoke_token
Revoke at once (soft). **Role:** admin. Param: `target_token`. The token stays listed with `revoked_at`. Refused for your own active token and the last admin token.
```
doxx -d "revoke_token=1&target_token=TARGET_TOKEN"
```

### unrevoke_token
Re-enable a revoked token with its role, fences and tunnel scope intact. **Role:** admin. Param: `target_token`. Errors when the token is not revoked.
```
doxx -d "unrevoke_token=1&target_token=TARGET_TOKEN"
```

### delete_token
Delete a token and its fences and scope for good. **Role:** admin. Param: `target_token`. Same refusals as `revoke_token`. Prefer revoke unless the user wants the token gone.
```
doxx -d "delete_token=1&target_token=TARGET_TOKEN"
```

### add_geo_fence
Allow a token only from listed countries (GeoIP; a failed lookup is allowed). **Role:** admin.
```
doxx -d "add_geo_fence=1&target_token=TARGET_TOKEN&country=US"
```
Params: `target_token`, `country` (ISO 3166-1 alpha-2); optional `label`.

### remove_geo_fence
**Role:** admin. Params: `target_token`, `country`. Removing the last entry removes the restriction.
```
doxx -d "remove_geo_fence=1&target_token=TARGET_TOKEN&country=US"
```

### add_ip_fence
Allow a token only from listed addresses. **Role:** admin.
```
doxx -d "add_ip_fence=1&target_token=TARGET_TOKEN&cidr=203.0.113.0/24"
```
Params: `target_token`, `cidr` (IPv4/IPv6 address or CIDR; a bare address becomes /32 or /128; a CIDR is normalized to its network address); optional `label`.

### remove_ip_fence
**Role:** admin. Params: `target_token`, `cidr` (exactly as stored). Removing the last entry removes the restriction.
```
doxx -d "remove_ip_fence=1&target_token=TARGET_TOKEN&cidr=203.0.113.0/24"
```

### add_token_tunnel
Restrict a token to a tunnel: with any scope entry it sees and changes only those tunnels. **Role:** admin.
```
doxx -d "add_token_tunnel=1&target_token=TARGET_TOKEN&tunnel_token=TUNNEL_TOKEN"
```
Params: `target_token`, `tunnel_token` (the account's); optional `label`.

### remove_token_tunnel
**Role:** admin. Params: `target_token`, `tunnel_token`. Removing the last entry gives the token every tunnel again.
```
doxx -d "remove_token_tunnel=1&target_token=TARGET_TOKEN&tunnel_token=TUNNEL_TOKEN"
```

Recovery codes are created and redeemed in the portal, not through the API. Redeeming one makes doxx.net assume the account is compromised: every token on the account is revoked, gateway (`device`) credentials included, and one new `admin` token (label `Primary`) goes to whoever redeemed it. The revoked `device` credentials do not appear in `user_list_tokens`, so they cannot be re-enabled from there: re-run each gateway's setup (`list_agents` shows `credentials: 0` until then).

## Tunnels (group `tunnels`)

### list_tunnels
**Role:** any. Every tunnel's `private_key` and `tunnel_token` are in the answer: always filter with `jq`.
```
doxx -d "list_tunnels=1" | jq '.tunnels[] | {name, server, assigned_ip, is_connected, connection_status}'
```
Optional: `device_hash`, `device_type` (filters), `include_vps=1` (also return cloud server tunnel rows, hidden by default). Returns `tunnels[]` with `tunnel_token`, `name`, `server`, `assigned_ip`, `assigned_v6`, `public_ipv4` (when a dedicated IPv4 is bound), `public_key`, `private_key`, `is_connected`, `connection_status`, the settings flags (`firewall`, `ipv6_enabled`, `block_bad_dns`, `ip_options_filter` and the rest), `mode`, `active_profile_id`, `active_profile_name`, and the top-level `mesh_public_pools` (CIDRs of the dedicated public IPv4 pools: a source address inside one is a doxx.net device, not a stranger). Fields that are not update params are read-only status.

### create_tunnel
Create a generic WireGuard tunnel (desktop, server, WireGuard app). **Role:** net-admin.
```
doxx -d "create_tunnel=1&type=wireguard&server=SERVER_HOSTNAME&name=NAME"
```
Params: `server` (hostname from `servers`), `type` (`wireguard`, `tcp-encrypted`, `https` or `cdn`; use `wireguard`, and always pass it: the handler refuses a call without it, though the manifest says it defaults to `wireguard`). Optional: `name` (max 64 chars), `profile_id`, and initial flags, each 0/1: `bandwidth_stats`, `security_stats`, `block_bad_dns`, `block_doh_dot`, `keep_established_ssh`, `kill_default_route`, `auto_reconnect`, `enable_routing`, `snarf_dns`, `firewall`, `ipv6_enabled`, `mtu_spoofing`, `ip_options_filter`. Returns only `message` and `tunnel_token` (the manifest promises the whole WireGuard config: fetch it with `wireguard`). Gates: needs the `connect` feature (a paused, expired or revoked account is refused: `feature_required`); `seat_limit` for a new device when all seats are used. Edge servers are notified to apply the tunnel.

### create_tunnel_mobile
The apps' alias of `create_tunnel`: the same handler in mobile mode. **Role:** net-admin. Do not use it for generic WireGuard clients.
```
doxx -d "create_tunnel_mobile=1&device_hash=DEVICE_HASH&server=SERVER_HOSTNAME"
```
Params as `create_tunnel`, but `device_hash` is required and `type` defaults to `wireguard`. Optional `mode`, `mode_settings` (JSON), `mode_dns` (JSON) apply a connection mode on first connect. Returns the full config including `private_key`, `public_key`, `assigned_ip`, `assigned_v6`, `config`, `wireguard_config`, and `public_ipv4` when one is allocated: never print it.

### create_native_tunnel
Create or refresh the tunnel of a doxx.net native iOS, Android or macOS app install. **Role:** net-admin.
```
doxx -d "create_native_tunnel=1&device_hash=DEVICE_HASH&server=SERVER_HOSTNAME"
```
Params: `device_hash` (from `device_list_unified` or `list_tunnels`), `server`; optional `name`, `profile_id`. Checks the `connect` feature, then runs the mobile path of `create_tunnel`, so the answer and the gates (`seat_limit`) are the same as `create_tunnel_mobile`. It reuses the device's existing tunnel; moving it to another server without `profile_id` detaches its saved profile. Do not call `wireguard` on a native tunnel. This is the call that gives a gateway agent its device tunnel.

### update_tunnel
PATCH a tunnel: only the fields passed change. **Role:** net-admin.
```
doxx -d "update_tunnel=1&tunnel_token=TUNNEL_TOKEN&name=NEW_NAME&block_bad_dns=1"
```
Params: `tunnel_token`; any of `name` (max 64), `server`, `mode` (empty string clears it), `type` (`wireguard`, `tcp-encrypted`, `https`, `cdn`), and the 0/1 flags `bandwidth_stats`, `security_stats`, `block_bad_dns`, `block_doh_dot`, `keep_established_ssh`, `kill_default_route`, `auto_reconnect`, `enable_routing`, `snarf_dns`, `firewall`, `ipv6_enabled`, `onion_enabled`, `mtu_spoofing`, `ip_options_filter` (default 1: the server drops inbound connection attempts with risky IPv4 options or IPv6 extension headers and strips MPTCP negotiation toward this tunnel; set 0 only when MPTCP or source-routed diagnostics run behind a port forward). If a saved profile is active, flag changes also go to the profile. 423 when the profile has a settings lock. Turning `firewall` off deletes the tunnel's rules. Edge servers are notified.

### delete_tunnel
**Role:** net-admin. Param: `tunnel_token`. Frees the addresses; active connections drop at once. Irreversible.
```
doxx -d "delete_tunnel=1&tunnel_token=TUNNEL_TOKEN"
```

### wireguard
The WireGuard configuration of a generic tunnel. **Role:** any (a `device` credential for its own tunnel). **The answer holds the tunnel private key**: build the config file in a private temp directory with `jq`, as in the skills' WireGuard recipe; never print it.
```
doxx -d "wireguard=1" --data-urlencode "tunnel_token=TUNNEL_TOKEN" | jq '{status, requires_reconnect}'
```
Param: `tunnel_token`. Returns `config` with `interface` (`private_key`, `address`, `dns`) and `peer` (`public_key`, `allowed_ips`, `endpoint`, `persistent_keepalive`). Generic WireGuard tunnels only: never call it on a native app tunnel.

### get_mobile_options
**Role:** any.
```
doxx -d "get_mobile_options=1&tunnel_token=TUNNEL_TOKEN"
```
Returns `mobile_options`: `connect_on_startup`, `kill_switch`, `transport`, `port` (`null` for the default), `proxy_enabled`, `onion_enabled`, `connection_profile`, `tcp_fingerprint`, `netdrop_turbo` (0/1: NetDrop transfer profile, 1 turbo, 0 polite).

### set_mobile_options
Change connection and transport options. **Role:** net-admin. A PATCH: only the params passed change.
```
doxx -d "set_mobile_options=1&tunnel_token=TUNNEL_TOKEN&kill_switch=1&connect_on_startup=1"
```
Params: `tunnel_token`; any of `kill_switch`, `connect_on_startup`, `proxy_enabled`, `onion_enabled`, `netdrop_turbo`, `firewall` (0/1), `transport`, `port` (1 to 65535), `connection_profile`, `tcp_fingerprint`, `ipv4_public_enabled` (0/1). Per code the values are: `transport` `normal`, `wss`, `sip`, `icmp`, `quic`, `cloudflare`, `https` (anything but `normal` is Covert Communications, a Pro feature: `feature_required`); `connection_profile` `security`, `tinfoilhat`, `streaming`, `censorship`, `custom` (it becomes `custom` on its own when you change a setting without passing one); `tcp_fingerprint` `auto`, `ios`, `macos`, `windows`, `linux`, `android`, `freebsd`, `openbsd`, `solaris`, `zos`, `os2warp`, `random`. The manifest lists `stealth`/`obfuscated` and `speed`: the handler rejects them. `ipv4_public_enabled=1` can answer `dedicated_ip_limit` (see Errors); `=0` detaches the profile and swaps to a private IPv4. There is no settings-lock check here (no 423). Fields it does not know are skipped without an error ("No changes to save"): read the options back after a write.


## Cloud servers (group `vps`)

A cloud server is a KVM virtual machine in a doxx.net data centre with its own public IPv4 (/32) and IPv6 (/64), on the account's mesh, with a host-side firewall. Creating one needs the entitlements feature `vps` (the VPS add-on, sold on every plan with no Pro requirement, or an admin grant) and room in `limits.vps`, `vps_ram_gib`, `vps_vcpu`, `vps_disk_10gb` (the last three count each server's extras above the base shape). `vps_catalog`, `vps_regions`, `vps_quote`, `vps_list`, `vps_get`, `vps_bookings` and `vps_rdns` `get` accept any token role; `vps_buy_capacity` needs **admin**, and so do `vps_term` `change` and `pay`; all other calls need **net-admin**. Three calls charge the card: `vps_create` with `buy=1`, `vps_buy_capacity` and `vps_term` `action=pay` (and `vps_term` `action=change` commits the next term to a higher price). They exist for the portal and the apps; the skills never call them (see "Errors": never buy on the user's behalf) and read the price with `vps_quote` only. `vps_create`, `vps_list` and `vps_get` answers contain the server's `tunnel_token`: a credential, filter it out before display.

**Super VPS** (since Dec 2026): a cloud server with whole NVIDIA GPU cards passed through, from one card up to every card of its host: since Dec 15 2026 every count the host's CPU sockets can seat is on sale (one socket when it fits, else split as evenly as possible across two), so on a host of ten cards that is 1 to 10. Read the counts from `vps_catalog` `gpu.sizes` and the largest from `gpu.max_per_server`; never assume 1, 2, 4 and 8. The cards set the whole size (per card a bundle: Standard 16 vCPU, 96 GiB, 500 GB; Fat and Huge add one and two steps of 48 GiB, 8 vCPU and 250 GB), and it is billed per server by the term (a week, or a month at the price of four weeks), prepaid, on its own invoices, outside the monthly plan and the four `vps*` limits. There is no card quota: an account may hold every card there is (`gpu.account_max` is null), unless staff set a ceiling on that one account (then `account_max` is that number, `gpu.limit_line` says it, and a request above it answers 409 `vps_gpu_limit`). It sits behind a feature flag that is **off by default**: when it is off, or on for staff accounts and a named list only, an account without it gets no `gpu` block, no `fork`, no `gpu` keys on regions, and 409 `vps_gpu_not_offered` for every request with `gpus`; servers that already exist keep their `gpu` and `term` blocks. Two settings say what can be booked: by default only the Standard bundle is on sale (Fat and Huge answer 409 `vps_bundle_not_offered` until the setting adds them), and both terms, the week and the month, are on sale (a term taken off sale answers 409 `vps_term_not_offered`). There is no cap on month cards either: every card of a host may be on a month term. Accounts marked internal (doxx.net staff) book at no charge through the same calls. The order of a purchase is: every free refusal, then the cards are held, then the term is charged, then the build; a paid booking not built within 7 days expires (`expired_unbuilt`), the cards are released and **the money is kept: this API never refunds** (refunds are made by hand by support). A server with no cards is called a Server in the API's words.

### vps_catalog
**Role:** any. Regions, images and pricing. Read prices from here at runtime; do not hardcode them.
```
doxx -d "vps_catalog=1"
```
Returns: `regions[]` (`id`, `name`, `country` (ISO-2), `country_name`, `continent` (`NA`, `SA`, `EU`, `AS`, `OC`, `AF`), `available`, `reason` (empty, `full` or `maintenance`); live doxx.net data centres only, up to five minutes old: `vps_regions` asks fresh), `images[]` (`id`, `name`, `codename`, `arch`, `sha256`, `default`, `os_family`, `min_disk_gb`, `eol`, `retired` and more), `pricing` (`base` with `vcpus`, `memory_gib`, `disk_gb`, `monthly_usd`, `includes`; `increments` with `memory_gib`, `vcpu`, `disk_10gb` monthly prices; `caps` with `vcpus`, `memory_gib`, `disk_gb`, `disk_step_gb`; `presets[]` with `id` (`s`, `m`, `l`), `label`, `vcpus`, `memory_gib`, `disk_gb`, `monthly_usd`, `annual_usd`; `annual_multiplier`; `currency`; `requires_pro` (false: any plan); `firewall_rules_per_server` (per-server firewall rule cap by plan id: `free`, `basic`, `pro`, `proplus`)). Where Super VPS is offered to the account (the flag above) and a location has it, also `gpu` and `fork`, and the regions carry the `gpu` keys of `vps_regions`. `gpu` holds the card (`name`, `vendor`, `model`, `vram_gb`), `sizes[]` (one row per card count on sale, `id` `g<count>`: `g1` up to the card count of the largest host; `gpus`, `label`, `vcpus`, `memory_gib`, `disk_gb`, `vram_gb`, `price_week_cents`, `transfer_gb`), `max_per_server` (the largest count in `sizes`), `price_week_cents` (one card, one week), `term_days`, `hold_days` (3: an unpaid renewal keeps its cards and disk this long), `unbuilt_hold_days` (7), `account_max` (null: no ceiling, the default; a number only when staff set one on the account), `account_used`, `locations`, `bundles`, `terms`, `default_bundle`, `default_term`, `ram_step_gib`, `ram_step_price_week_cents`, `images` (GPU builds of stock images, each naming its stock image in `twin_of`), `byo_images` (stock Linux images: bring your own driver), `default_image`, `transfer_gb_per_card` (each card adds 5 TB a month to the account's transfer pool), and sentences to print as sent (`caption`, `term_line`, `limit_line` (empty when there is no ceiling), `pay_line` and more). `fork` is the two rows of the portal's first "Add a server" panel. No `gpu` key: Super VPS is not offered to this account.

### vps_regions
**Role:** any. The locations a server can be built in, asked fresh every time (`vps_catalog` carries the same list from a five minute cache).
```
doxx -d "vps_regions=1&size=s"
```
Optional shape: `size` (`s`, `m`, `l`) or `vcpus` / `memory_gib` / `disk_gb`; `available` then answers for that shape (without one, for the smallest server). Returns `regions[]` (`id`, `name`, `country`, `country_name`, `continent`, `available`, `reason`: `full` or `maintenance` when not available). Only live locations are listed. Pass a region's `id` as `site` to `vps_create`: there is no default location. 503 `vps_locations_unavailable` when the list cannot be loaded.
Super VPS (only where it is offered to the account): with `gpus` (a count from `vps_catalog` `gpu.sizes`), optionally `bundle` (`standard`, `fat`, `huge`) and `term` (`week`, `month`), only the locations with Super VPS are listed and `available` answers for that size. Each row then also has `gpu`, `gpu_cards_free`, `gpu_sizes_free` (the card counts one server can get now), `gpu_reason` (empty, `full` or `maintenance`), `gpu_note` (print as sent) and the per-bundle and month keys (`gpu_bundles_free`, `gpu_bundle_sizes_free`, `gpu_bundle_notes`, `gpu_month_free`, `gpu_month_sizes_free`, `gpu_month_note`; with no month cap the month keys repeat `gpu_cards_free` and `gpu_sizes_free`, and `gpu_month_note` is empty); the answer has `gpu_account` (`max`: null unless staff set a ceiling on the account, `used`). Errors with `gpus`: 409 `vps_gpu_not_offered`, 400 `vps_gpu_size_unknown`.

### vps_quote
**Role:** any. What one more server of this shape costs this account today. Read-only: nothing is charged, nothing is written (it previews the invoice at Stripe).
```
doxx -d "vps_quote=1&size=s"
```
Params: `size` or `vcpus` / `memory_gib` / `disk_gb` (default: the base shape); `payer=internal` is for doxx.net staff accounts only. Returns `shortfall` (`vps`, `vpsram`, `vpsvcpu`, `vpsdisk`: the add-on units the plan lacks; all zero means the plan has room, call `vps_create`), `due_today_cents` (what a purchase would charge now: the rest of the billing period, and on a trial the plan itself too, see `ends_trial` and `plan_charge_cents`), `recurring_cents` (what the plan goes up by per `cycle`), `cycle` (`monthly`, `annual`), `renews_at`, `ends_trial`, `plan_charge_cents`, `payment` (`ready`, `no_subscription`, `no_card`, `past_due`, `paused`, or `internal` for staff), `quote_id`, `proration_date`, `quote_expires_at` (15 minutes), `shape`, `monthly_usd`. Errors: 409 `vps_limit` (an admin grant's server count is used up), 409 `plan_inactive`, 409 `not_purchasable` (servers cannot be bought on this account yet). The skills use it to show the price and the shortfall, never to buy.
Super VPS (only where it is offered to the account): `gpus` (a count from `vps_catalog` `gpu.sizes`) instead of a shape, with `bundle` (`standard` default, `fat`, `huge`), `term` (`week` default, `month`: 30 days at 4 times the week) and optional `site`. It is quoted by the term: `cycle` `weekly`, `shortfall.vpsgpu`, `price_week_cents`, `price_term_cents`, `term_starts_at`, `term_ends_at`, `bundle`, `lines[]` (`label`, `amount_cents`, `kind`), `total_cents`, and the words `title`, `line`, `sentence`, `button` (print as sent; `button_url`, `pay_button`, `pay_done` for the portal's pay page). Its first term is its own charge and the plan is not touched. `payment` is `ready`, `no_card` or `past_due`, or `internal` for an account doxx.net does not charge (`due_today_cents` 0). `payer=internal` is for Servers only. A bundle or term off sale answers 409 `vps_bundle_not_offered` / `vps_term_not_offered`.

### vps_buy_capacity
**Role:** admin. Adds what the plan is short of for a quoted server and charges the card, and stops there: no server is created. It exists for the portal's app hand-off page (the person pays on the web, the app then builds with `vps_create`). **Charges money: the skills never call it.** Params: `quote_id` (required, from `vps_quote`, within 15 minutes), `idempotency_key` (required, 8 to 64 characters, one per purchase attempt), `confirm_trial_end=1` (when the quote says `ends_trial`), `payer=internal` (staff only), optional shape (must match the quote). Returns `charged_cents` (0 when the plan already had room), `shortfall`, `recurring_cents`, `cycle`, `renews_at`, `ends_trial`, `payment`, `quote_id`, `replayed`, `access` (the holdings after the purchase). Errors: 409 `quote_changed` (a fresh quote inside), `ends_trial_unconfirmed`, `billing_busy` (with `retry_after_seconds`: the one 409 where the SAME request is sent again with the SAME `idempotency_key`), `vps_limit`, `plan_inactive`, `not_purchasable`, `purchase_conflict` (the key was used for a different purchase); 402 `card_required` with `reason` (`no_subscription`, `no_card`, `past_due`, `paused`), 402 `payment_failed` (`decline_code`), 402 `authentication_required`; 400 `quote_required`, `idempotency_key_required`; 5xx is an outage only (`billing_error`, `billing_unavailable`, `vps_buy_unavailable`). Repeating an `idempotency_key` never charges twice. Side effects: takes the account's billing lock, adds the units to the Stripe subscription (or opens an add-on-only one), charges the card, records the purchase, notifies the account's devices.
With a Super VPS quote (`gpus`; only where Super VPS is offered to the account): optional `site` and `image`. It charges the first term and HOLDS the cards; nothing is built. The term starts when `vps_create` with the same `gpus` builds it. A booking not built in 7 days expires (`expired_unbuilt`): the cards are released and the money is kept (nothing is refunded by the API). Also returns `booking` (`id`, `gpus`, `region`, `region_name`, `state`, `held_until`, `expires_at`, `price_week_cents`) and `shortfall.vpsgpu`. Extra errors: 409 `vps_gpu_limit` (only under a ceiling staff set on the account), `vps_no_gpu_capacity`, `vps_gpu_not_offered`, `vps_bundle_no_room`, `vps_month_sold_out` (only passed on from the card host, as on `vps_create`).

### vps_create
**Role:** net-admin.
```
doxx -d "vps_create=1&name=web1&size=s&site=SITE" --data-urlencode "ssh_keys@$HOME/.ssh/id_ed25519.pub"
```
Required: `name` (DNS label: lowercase letters, digits, hyphens, 1 to 63 characters, unique among the account's servers), `site` (alias `region`: a region `id` from `vps_regions`; there is no default location), `ssh_keys` (OpenSSH public key lines, JSON array or newline-separated; password SSH is off). Shape: `size` (`s`, `m`, `l`) and/or `vcpus`, `memory_gib`, `disk_gb` (explicit values override the preset; default is the base shape). Optional: `image` (default Debian 13), `domain` (one of `list_domains`: names the server `<name>.<domain>`). Buying (portal and apps only, never the skills): `buy=1` (admin role) charges the plan's shortfall first and then creates, with `quote_id` (from `vps_quote`), `idempotency_key` (8 to 64 characters, required with `buy=1`), `confirm_trial_end=1`, `payer=internal` (staff only).
Returns: `vps_id`, `device_hash` (`vps_<id>`), `tunnel_token`, `name`, `state` (`pending`), `rev`, `region` (the location id), `region_name`, `country`, `host`, `public_ipv4`, `public_ipv6`, `public_ipv6_prefix`, `shape`, `monthly_usd`, `image`, `mesh_mode` (`mine`), `mesh_open`, `domain`, `fqdn`, `message`; with `buy=1` also `buy` (`charged_cents`, `shortfall`, `recurring_cents`, `cycle`, `renews_at`, `ends_trial`, `payment`, `quote_id`). Side effects: a device row (no seat), a virtual tunnel row of type `vps` carrying the public addresses, and two ICMP-only internet firewall rules (IPv4 and IPv6); with `buy=1` also the billing lock, the Stripe change and charge, and the purchase record. Poll `vps_get` until `state` is `running` (about a minute).
Errors without `buy`: 400 `vps_location_required` (no `site`), 400 `vps_location_unknown` (an id `vps_regions` does not list), 409 `vps_limit` (`component` servers/memory/cores/storage, `available`, `needed`, `monthly_usd`, `fix`, `upgrade_url` as a portal path; `components` lists every short component), 409 duplicate name (`vps_name_taken`), 409 `vps_no_capacity` (the location is full), 409 `vps_host_busy` with `retry_after_seconds` (every host there is still building: send the same request again in a minute), 503 hosts unreachable or address allocation failed, 403 domain not yours, 400 bad name/shape/image/keys. With `buy=1` also the errors of `vps_buy_capacity`, plus 409 `vps_paid_not_built` (the card was charged and the plan holds the units, but the server could not be built: send `vps_create` again and nothing more is charged). Name, keys, image and room in the location are checked before any charge. Image errors: 400 `vps_image_retired`, 400 `vps_image_disk` (the disk is too small for it), 409 `vps_image_not_ready` (the image is being prepared; it was a 503 before Dec 11 2026).
Super VPS (only where it is offered to the account): `gpus` (a count from `vps_catalog` `gpu.sizes`) with `bundle` (`standard`, `fat`, `huge`) and `term` (`week`, `month`); the cards and the bundle set the whole size, so a `vcpus`, `memory_gib` or `disk_gb` that differs from it is refused (400 `vps_gpu_shape_fixed`; 400 `vps_bundle_unknown`, `vps_term_unknown` for a word not listed), and `image` defaults to the first of `vps_catalog` `gpu.images`. With `buy=1` it holds the cards, charges the first term, then builds, with a quote made for the same `gpus`. Without `buy=1` the account must hold a paid booking of that size (from `vps_buy_capacity`, or one an internal account booked at no charge), else 409 `vps_limit` with `component` `gpus`; the build starts the term. A paid booking whose build fails (409 `vps_paid_not_built`) keeps its cards on its own bundle and term (fixed Dec 14 2026: before, a month or Fat/Huge booking fell back to a Standard week hold and the retry was refused), so sending `vps_create` again builds it. Extra errors: 409 `vps_gpu_not_offered`, 400 `vps_gpu_size_unknown`, 400 `vps_image_no_gpu` (FreeBSD and OpenBSD take no cards), 400 `vps_image_gpu_only` (a GPU image on a server with no cards), 409 `vps_gpu_limit` (only on an account staff set a card ceiling on; there is none by default), 409 `vps_no_gpu_capacity`, 409 `vps_bundle_no_room`, 409 `vps_month_sold_out` (never from the API's own count, which has no month cap: only passed on when the card host itself still refuses a month, and the week can be booked), 409 `vps_bundle_not_offered`, 409 `vps_term_not_offered`.

### vps_list
**Role:** any.
```
doxx -d "vps_list=1"
```
Returns: `count`, `servers[]` (`vps_id`, `device_hash`, `tunnel_token`, `name`, `domain`, `fqdn`, `region`, `region_name`, `host`, `public_ipv4`, `public_ipv6`, `public_ipv6_prefix`, `size`, `vcpus`, `memory_mb`, `disk_gb`, `image`, `state`, `detail`, `progress`, `rev`, `applied_rev`, `firewall_applied_at`, `created_at`, `started_at`, `rdns_v4`, `rdns_v6`, `ssh_command` (`ssh root@<public_ipv4>`), `monthly_usd`, `firewall_enabled`, `firewall_rules_used`, `firewall_rules_max` (`-1`: no cap), `mesh_mode`, `mesh_open`, `password_applied`, `keys_applied`, `bw_month_gb`, `bw_month_mb`, `bw_mesh_month_gb`, `throttled`, `egress_cap_mbps`, `gpus` (0 for a server with no cards), `state_label` (the state as words: print as sent), `shape_label`, `price_week_cents`, `billing` (`month` or `week`), `ready_secs`, `caps` (what this server can do: `reinstall` when its host rebuilds disks, `term` when it has a paid term), `allowed_images` (the image ids it may be reinstalled on); a Super VPS also has `gpu` (`model`, `model_short`, `vram_gb`, `count`, `cards[]`, `driver`, `note` and more), `term` (as in `vps_term`) and `price_term_cents`, and its `monthly_usd` is 0), `bandwidth_pool`. States: `pending`, `provisioning`, `starting`, `booting`, `running`, `stopping`, `stopped`, `restarting`, `reinstalling`, `suspended`, `destroying`, `error`. A Super VPS whose renewal was not paid is `suspended` with `term.payment` `failed` until `term.hold_until`.

### vps_get
One server by `vps_id`, the same object `vps_list` returns per server. **Role:** any.
```
doxx -d "vps_get=1&vps_id=VPS_ID"
```
Returns: `vps` (one `servers[]` entry with `bandwidth_pool` nested inside it, at `.vps.bandwidth_pool`; `vps_list` has it at the top level). 404 if not found. Poll it after `vps_create` until `state` is `running`, and after `vps_keys` or `vps_root_password` until `keys_applied` or `password_applied` turns true.

### vps_power
**Role:** net-admin.
```
doxx -d "vps_power=1&vps_id=VPS_ID&action=restart"
```
`action`: `start`, `stop` (clean shutdown, forced by the host if it does not finish), `restart`. Returns: `vps_id`, `state` (`starting`, `stopping`, `restarting`). 409 while the server is `pending`, `provisioning`, `destroying` or `suspended`.

### vps_mesh
**Role:** net-admin.
```
doxx -d "vps_mesh=1&vps_id=VPS_ID&mode=mine"
```
`mode`: `mine` (default at create: every connection from the account's own tunnels, seated guests, dedicated addresses and other servers), `full` (every doxx.net tunnel, dedicated address pool and cloud server pool), `off` (only firewall rules apply). Legacy `enabled=1` means `full`, `enabled=0` means `off`. Applied on the host ahead of the firewall rules; the internet always sees only the rules. Returns: `mesh_mode`, `mesh_open`, `mesh_prefixes` (`ipv4`, `ipv6`), `note`. Reaches the host within a minute.

### vps_dns
**Role:** net-admin.
```
doxx -d "vps_dns=1&vps_id=VPS_ID&domain=example.com"
```
Writes A and AAAA for `<name>.<domain>` and matching PTRs; a new domain moves them; `domain=` (empty) removes them. Returns: `vps_id`, `domain`, `fqdn`, `records` (`A`, `AAAA`, `PTR`). 403 if the domain is not the account's.

### vps_rdns
**Role:** any for `get`, net-admin for `set` and `clear`.
```
doxx -d "vps_rdns=1&vps_id=VPS_ID&sub_action=set&family=v4&name=mail.example.com"
```
`sub_action`: `get` (default, any role: returns `v4` and `v6`, each `address` and `ptr`, plus `note`), `set` (net-admin: `family` `v4`/`v6`, default `v4`, and `name` = a fully qualified host name), `clear` (net-admin: `family`). PTRs are removed when the server is deleted.

### vps_root_password
**Role:** net-admin.
```
doxx -d "vps_root_password=1&vps_id=VPS_ID&sub_action=get"
```
`sub_action`: `get` (default) or `reset`. Returns: `vps_id`, `user` (`root`), `password`, `applied` (`reset` also `note`). The password is for the console and recovery; SSH is key-only. After a reset the host applies it within a minute (`password_applied` on `vps_get`). `get` answers 404 for servers created before Nov 9 2026 (no password on file): reset to set one. Each call is audited. Agents: write the password to a 0600 file, never into the conversation.

### vps_keys
**Role:** net-admin.
```
doxx -d "vps_keys=1&vps_id=VPS_ID&sub_action=set" --data-urlencode "keys@$HOME/.ssh/id_ed25519.pub"
```
Replaces root's authorized keys (`keys`: same format as `ssh_keys`). The list is not stored by doxx.net; there is no `list`. Returns: `vps_id`, `user`, `count`, `applied` (false), `note`. `keys_applied` on `vps_get` turns true once the host writes them; a stopped server gets them when it starts.

### vps_delete
**Role:** net-admin.
```
doxx -d "vps_delete=1&vps_id=VPS_ID&confirm=web1"
```
`confirm` must equal the server's name exactly (400 otherwise). Irreversible: the host removes the VM and disk; firewall rules, DNS records, PTRs and the device row go; the addresses return to the pool after a 30 day quarantine; the add-on capacity frees when the host finishes. Returns: `vps_id`, `state` (`destroying`), `message`. 409 if already being deleted. A Super VPS may be deleted at any time in its term; the cards are released and the paid term is not refunded.

### vps_reinstall
**Role:** net-admin. Rebuilds a server's disk from an image. **Everything on the disk is erased.** Kept: the public addresses, the name and its DNS records, the firewall rules, the mesh mode, and for a Super VPS its cards and its paid term. Nothing is charged.
```
doxx -d "vps_reinstall=1&vps_id=VPS_ID&confirm=web1&image=IMAGE_ID"
```
Params: `vps_id` (required), `confirm` (required: the server's exact name, 400 otherwise), `image` (an image id from `allowed_images` on `vps_get`; default: the image it runs now), `ssh_keys` (optional, same format as on `vps_create`; default: the keys the server already has). Returns `vps_id`, `state` (`reinstalling`), `state_label`, `image`, `ready_secs`, `host_key_changed` (true), `message`. A new root password is generated (read it with `vps_root_password`), and the server gets new SSH host keys: the old entry in `known_hosts` must be removed before the next SSH connection. The state reads `reinstalling`, then `booting` and `running` as after a new build: poll `vps_get`. Errors: 400 bad `confirm`, 400 unknown image, 400 `vps_image_no_gpu` (FreeBSD or OpenBSD on a Super VPS), 400 `vps_image_gpu_only` (a GPU image on a server with no cards), 400 `vps_image_retired`, 400 `vps_image_disk`, 409 `vps_image_not_ready`, 409 `vps_reinstall_state` (the server is still being built, is suspended or is being deleted; it works from `running`, `booting`, `starting`, `stopped`, `stopping`, `restarting`, `error` and `reinstalling`), 409 `vps_reinstall_unavailable` (the host in that location does not rebuild disks yet: `caps` on `vps_get` lacks `reinstall`). Side effects: audited; the host powers the server off, builds a fresh disk, applies the keys and password and starts it.

### vps_term
**Role:** net-admin; `change` and `pay` need **admin**. The paid term of a Super VPS (a server with `gpus` above 0; only where Super VPS exists on the account). Its size is locked for the term; restart, reinstall and delete are always allowed. **`pay` charges the card and `change` commits the next term to a higher price: the skills never call `vps_term`.** The read-only view of the term is the `term` block on `vps_get`.
Params: `vps_id` (required), `action` (required): `stop_at_end` (alias `stop`: deletes the server and its disk at the end of the term and releases the cards), `resume` (undoes `stop_at_end`), `change` (alias `more`: stages more cards, a larger bundle or the other term for the next term, with `gpus`, `bundle`, `term`; never fewer cards or a smaller bundle), `cancel_change`, `ack_notice` (marks `term.notice` seen for the whole account), `pay` (alias `retry`: tries an unpaid renewal again now). Every action except `pay` only stages something for `term.ends_at`. Returns `vps_id`, `action`, `term` (`unit`, `number`, `starts_at`, `ends_at`, `price_cents`, `renews`, `renews_cents`, `locked`, `locked_until`, `stop_at_end`, `pending_change` (`gpus`, `renews_cents`, `applies_at`) or null, `payment` (`ok`, `failed`, `internal`), `hold_until`, `notice` (`id`, `kind`, `at`, `seen`, `title`, `body`, `action`, `action_url`) or null), `state_label`, `message`.
A declined renewal suspends the server (`term.payment` `failed`, `state` `suspended`) and keeps its cards and disk until `term.hold_until` (3 days for a week, 7 for a month); once paid it starts again and a full term runs from the payment; unpaid at the end of the hold, the server is deleted. If the extra cards of a staged change are not free when the term turns, it renews as it is with a `change_dropped` notice. Errors: 409 `vps_term_none` (a server with no cards has no term), 409 `vps_term_ended`, 409 `vps_term_locked` (fewer cards or a smaller bundle), 409 `vps_term_unpaid` (nothing can be staged while a payment is due), 409 `vps_term_paid` (`pay` with nothing due), 409 `vps_gpu_limit` (only under a ceiling staff set on the account), 409 `billing_busy`, 400 `vps_gpu_size_unknown`, 400 `vps_term_action_unknown`, and from `pay` 402 `payment_failed` or `card_required`.

### vps_bookings
**Role:** any. Read-only. The account's Super VPS bookings, as the portal's Add-ons page shows them: one row per Super VPS, and per booking that is paid and not built yet.
```
doxx -d "vps_bookings=1"
```
Returns `offered` (false when Super VPS is not offered to the account and it holds none: then only `bookings` (empty) comes with it), `title`, `period` (`week`), `card_price_week_cents`, `total_week_cents`, `total_month_cents`, `bookings[]` (`vps_id`, `name`, `fqdn`, `gpus`, `bundle`, `bundle_name`, `term_kind`, `shape_label`, `region`, `region_name`, `state`, `state_label`, `price_week_cents`, `price_term_cents`, `payment`, `built`, `open_url`, `term` (as on `vps_get`) or null, `held_until`, `expires_at` (a paid booking not built yet), `notice` (an `expired_unbuilt` booking, until it is acknowledged)), `line`, `add_label`, `add_url` (portal path). These are billed outside the monthly plan total. The memory, cores and storage of a Super VPS come with its cards and are never bought as add-on units.

### Billing, suspension, firewall
- When the plan lapses or the VPS add-on drops below what the servers use, the newest servers are suspended (stopped) until the rest fit; a suspended server is destroyed after a 14 day grace period, and resumes if the account pays again in time. The deadline is in `device_list_unified` `my_devices[].services.vps.detail.expires_at`.
- Internet ports are opened with `firewall_rule_add` / `firewall_rule_delete` / `firewall_rule_list` on the server's `tunnel_token`, with `public_ipv4` or `public_ipv6` as `dst_ip`. `list_tunnels` hides server tunnel rows unless `include_vps=1`. These rules work on every plan, need no `firewall_edit`, and do not count against the device `firewall_rules` quota; each server has its own cap (`firewall_rules_used` / `firewall_rules_max` on `vps_list` and `vps_get`, per plan in `vps_catalog` `pricing.firewall_rules_per_server`; the two default ICMP rules do not count). At the cap `firewall_rule_add` answers 409 `vps_firewall_limit` with `used`, `max`, `fix`, `upgrade_url`. Turning the server's firewall off (`update_tunnel` `firewall=0`) also needs no `firewall_edit`.
- Gauges: `/api/stats/vps` (see Stats API), keyed by `tunnel_token`; `latest` entries carry `vps_id`.

---

## Endpoints outside the manifest

The live manifest is the list of the API: an endpoint that is not in it is not part of the API, and the skills do not call it. Accounts and recovery codes are managed in the portal at https://app.doxx.net.

---

## Stats API

`POST https://secure-wss.doxx.net/api/stats/<endpoint>` (GET works too). Params go in the **query string**, for GET and POST alike; a POST body is ignored. Auth (except `global`): the account token in the `X-Auth-Token` header (preferred: it stays out of URLs and logs). The `auth_token` and `token` query params also work but leak into logs: do not use them. The header and the URL go to curl as a config on stdin (`-K -`), so neither the token nor a `tunnel_token` param is in the curl command line. Errors are plain text, not JSON: 401 (no or bad token), 403 (`tunnel_token` not yours), 400 (bad param), 405.

Stats answers are keyed by `tunnel_token`, a credential: a top-level `tunnel_tokens` list, a `tunnel_token` on each row, `by_tunnel` maps keyed by token. **Never print a Stats answer raw.** The `network-stats` skill carries the recipe that fetches tunnel names with `list_tunnels` and replaces every token with a name. A bare call looks like this (for orientation only: pipe the result through `jq` before you show anything):

```
printf 'header=X-Auth-Token: %s\nurl=%s\n' "${DOXX_TOKEN:-$(grep -m1 -s . ~/.config/doxx/token || printf %s "${DOXXNET_TOKEN:-$(grep -m1 -s . ~/.config/doxxnet/token)}")}" "https://secure-wss.doxx.net/api/stats/summary?days=7" | awk -v n=2 '{s = ""; for (i = 1; i <= length($0); i++) {c = substr($0, i, 1); s = s (c == "\\" || c == "\"" ? "\\" : "") c}; k = index(s, "="); o = o substr(s, 1, k - 1) " = \"" substr(s, k + 1) "\"\n"} END {if (NR == n) printf "%s", o}' | curl -s -K - -X POST
```

Times (`start`, `end`) are RFC3339 in UTC with a `Z` (`2026-11-17T08:00:00Z`): a `+00:00` offset breaks in a URL. Data lives in memory for at most 30 days. `bandwidth`, `alerts` and `summary` cover tunnels only; `/api/stats/vps` covers cloud servers only.

### /api/stats/bandwidth
Throughput over time, peak Mbps per time bucket. Example query: `bandwidth?start=2026-11-17T08:00:00Z&end=2026-11-17T09:00:00Z`.

Optional: `tunnel_token` (one tunnel; 403 if it is not yours), `start`, `end`. With no `start` it returns the last hour; **there is no `last` param.** Bucket size follows the range: 1s (up to 90 s), 1m (up to 2 h), 5m (up to 30 h), 1h (up to 8 days), 6h (longer). Returns `tunnel_tokens`, `requested` (`start`, `end`), `actual` (`start`, `end`: unix times of the first and last point, 0 when none), `granularity`, `data[]` (`tunnel_token`, `timestamp`, `peak_in`, `peak_out`, `samples`) and `aggregate[]` (the same summed across tunnels, with `tunnel_token` set to `aggregate`).

### /api/stats/alerts
Security alerts and DNS blocks. Example query: `alerts?last=1d`.

Optional: `last` (`1m`, `1h`, `1d` or `24h`, `7d`, `30d`, `session`), or `start` (with optional `end`) instead; `type` (an event type, for example `dns_block` or `security_event`); `tunnel_token`. With no time params it covers the last 24 hours. `last=session` **requires** `tunnel_token` (400 without) and counts from the start of the app's Live Activity session on that tunnel (iOS); with no session it gives zero counts. Put a `tunnel_token` in the URL only for this case (the URL lands in server logs): resolve it by name inside the shell and never print it. Returns `start`, `end`, `granularity`, `block_count`, `category_counts` (DNS block categories such as `ads`, `tracking`, `malware`, `other`; every security event rolls up into `security`), `totals` (count per event type), `data[]` sorted by count (`tunnel_token`, `prefix`, `type`, `action`, `value`, `note`, `category`, `timestamp`, `count`, `last_seen`) and `tunnel_tokens`; with `last=session` also `session_start` and `is_session`. For a security event, `value` says what it was (`dangerous_port`, `port_scan`, `dns_bypass`, `doh_bypass`).

### /api/stats/summary
Peak bandwidth and alert totals for a period. Example query: `summary?days=7`.

Optional: `days` (default 30; data older than 30 days is gone), `tunnel_token`. Returns `days`, `tunnel_tokens`, `bandwidth` (`total_peak_in`, `total_peak_out`: the highest single-tunnel peak in Mbps, not a sum; `total_samples`; `by_tunnel`: `peak_in`, `peak_out` keyed by `tunnel_token`) and `alerts` (count per event type).

### /api/stats/vps
Cloud server gauges (CPU, memory, disk, network). Example query: `vps?latest_only=1`.

Optional: `tunnel_token` (one server; omit for all), `start`, `end` (default: the last hour), `latest_only=1` (only the newest frame per server). Granularity: 5s up to 10 minutes, then 1m, 5m, 1h, 6h. Returns `status`, `now`, `tunnel_tokens`, `requested`, `actual`, `granularity`, `data` (per server and bucket: `metrics.<name>.{last,peak,min}` and `samples`) and `latest` (newest frame per server: `ts`, `age_s`, `vps_id`, `disk_src`, flat `metrics`). Metric names: `cpu`, `mem_used`, `mem_total`, `disk_used`, `disk_total`, `in`, `out`, `rd`, `wr`. A server with no frame in the retention window has no entry: that is "no data", not an error. Server liveness comes from `vps_get` `state`, not from `age_s`.

### /api/stats/global (no auth)
The global count of threats blocked across all doxx.net users.
```
curl -s "https://secure-wss.doxx.net/api/stats/global"
```
Returns `status`, `total`, `ts`.

---

## DNS infrastructure

| Layer | Address | Purpose |
|-------|---------|---------|
| Tunnel recursive | `10.10.10.10`, `fd53::` | Tunnel clients: personalized blocking, DNSSEC, resolves all doxx.net TLDs |
| Public recursive | `207.207.200.200`, `207.207.201.201` | Anyone: resolves the doxx.net TLDs and internet domains |
| Public recursive IPv6 | `2602:f5c1::` (Americas), `2a11:46c0::` (Europe) | Same, IPv6 |
| DoH | `https://doxx.net/dns-query` | DNS-over-HTTPS (public) |
| DoT | `doxx.net:853` | DNS-over-TLS (public) |
| Authoritative | `a.root-dx.net` / `.com` / `.org` | Nameservers for hosted domains |

Verify DNS: `dig A mysite.doxx @a.root-dx.net +short`. Resolve from anywhere: `dig A mysite.doxx @207.207.200.200 +short`.

## Known manifest errors

Where the live manifest (as of 2026-11-17) still disagrees with the handler code, this file follows the code:

- `create_tunnel`: the handler requires `type` (the manifest says it defaults to `wireguard`; only `create_tunnel_mobile` and `create_native_tunnel` default it) and returns only `message` and `tunnel_token`, not the full WireGuard configuration the manifest describes: fetch that with `wireguard`.
- `get_profile`: returns a `profile` object (`recovery_email`, `recovery_phone`, `email_notifications`, `sms_notifications`, `created_at`, `updated_at`) and `recovery_codes_count`, not the flat `email`, `phone` and notifications flag the manifest names.
- `update_proxy_config`: the params are `enabled`, `location`, `browser`, `hardware`, not `cloud_proxy_*`.
- `import_domain`: there is no `validation_code` param.
- `set_mobile_options` and `get_mobile_options`: `transport` is `normal`, `wss`, `sip`, `icmp`, `quic`, `cloudflare` or `https`, not `stealth` or `obfuscated`; `connection_profile` is `security`, `tinfoilhat`, `streaming`, `censorship` or `custom`, not `speed`; extra params `firewall`, `tcp_fingerprint`, `ipv4_public_enabled`; `get_mobile_options` nests its fields under `mobile_options`.
- `list_agents`: the manifest does not list `host_tunnel_name` and `host_tunnel_token`, which a hosted agent's entry carries. Treat `host_tunnel_token` as a credential when it is present.
- `device_list_unified`: an object (`my_devices`, `guest_accounts`, `subscription`), not an array.
- `vps_*` (Super VPS): the manifest does not list `caps`, `allowed_images` and `price_term_cents` on `vps_list` / `vps_get`, `host_key_changed` on `vps_reinstall`, or `total_month_cents`, `bundle`, `bundle_name`, `term_kind`, `price_term_cents`, `payment` and `fqdn` on `vps_bookings` rows. With `gpus`, `vps_create` and `vps_buy_capacity` can also answer 409 `vps_bundle_no_room`, 409 `vps_month_sold_out` and 400 `vps_bundle_unknown` / `vps_term_unknown`, which their entries leave out. `vps_create` refuses only a `vcpus`, `memory_gib` or `disk_gb` that differs from the size the cards imply (`vps_gpu_shape_fixed`), not every shape param. `vps_term` also answers 409 `billing_busy`, and an unpaid month renewal keeps its cards 7 days, not the 3 the entry names. The `gpus` param of `vps_create`, `vps_quote` and `vps_regions`, and the `vps_catalog` entry, still say 1, 2, 4 or 8 cards or every card of a host (as of 2026-12-16), but since Dec 15 2026 every count from 1 up to the host's cards that its sockets can seat is on sale: `vps_catalog` `gpu.sizes` is the list.
- `create_token` (`role=mail-manager`): the manifest's role text names every mail verb of setup.dx.email plus five calls at config.doxx.net (`auth`, `version_check`, `user_list_tokens`, `get_profile` and `tos_status`; the skills do not call `version_check` or `tos_status`, which are app calls); the handler also allows `current_build`, `macos_releases`, `servers` and `dns_get_options` there. The refusal's `allowed` list is that full set and the source of truth; its `message` names only the first four.

The mail verbs below follow the setup.dx.email manifest (version 1.0.0, Dec 16 2026) against the dn-dxemail handlers:

- `mail_destination_change`: when no inbox is live yet, the change applies at once and returns `live: true` and `message` only, with no 72 hour wait and no `change`.
- `mail_destination_change_cancel`: the account path (`change_id`) returns `change_id` and `cancelled`, not `message`.
- `mail_domain_list`: the top-level `verify_record` is the record label string `_dxmail-verify`, not a `{name, type, value}` object.
- `mail_status`: the `alias` object also carries `suspicious` and `suspicious_default`, and its `denied_tags` is a count; each `aliases[]` entry is the full alias object (`claimed` when claimed, `suspicious`, `suspicious_default`, `verified`), the dx.email name first.
- `mail_feedback`: the manifest says to send the token in the `X-Auth` header for a large message. That header must hold the token sealed the way the doxx.net apps seal it: a plain token there is refused (401), so a script sends the token in the form and the body cap stays 128 KB (413 over it).
- `mail_sender_allow`: the manifest lists `not_available`; the handler never answers it (the table exists from the start).
- `mail_address_claim`: the handler can also answer 409 `alias_limit` (proving a new address on the caller's own catch-all domain when its names are full), which the manifest does not list; and `link` in the first answer is a boolean (`true`), not a link.
