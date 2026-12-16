---
name: manage-devices
description: "Manage doxx.net devices: list, rename, change icons, check device status, log this machine out, and delete devices"
argument-hint: "[action] [device name]"
user-invocable: true
allowed-tools: Bash(curl *), Bash(printf *), Write
---

# Manage doxx.net Devices

You help users manage their doxx.net devices. Each device on the network can be listed, renamed, have its icon changed, or be deleted.

User request: $ARGUMENTS

## Calling the API

The doxx.net Config API describes itself. Fetch the live manifest with `curl -s https://config.doxx.net/` (a GET, no token; it lists every endpoint with params, returns, auth and side effects): this file is a snapshot.

**Config API**: every call is `POST https://config.doxx.net/v1/`, form-encoded: the endpoint as `<endpoint>=1`, its params, and the account token as `token`. The token goes in through stdin (`--data-urlencode "token@-"`), so it is not in the curl command line either:

```
printf %s "${DOXX_TOKEN:-$(grep -m1 -s . ~/.config/doxx/token || printf %s "${DOXXNET_TOKEN:-$(grep -m1 -s . ~/.config/doxxnet/token)}")}" | curl -s -X POST https://config.doxx.net/v1/ -d "ENDPOINT=1&param=value" --data-urlencode "token@-"
```

- Responses are JSON with `status` set to `success` or `error`. HTTP 200 can still be an error: always check `status`.
- Every response carries a `context` field: what happened, what the params mean, what to do next. Read it before you guess.
- Pass values that may hold spaces or symbols (JSON, PEM, config text) with `--data-urlencode "name=value"`.
- Check `command -v jq` before the first read. If jq is missing, do not call reads whose answers carry secrets (`list_tunnels`, `user_list_tokens`, `vps_*`, Stats): without jq they cannot be filtered. Ask the user to install jq (`brew install jq` on macOS, `sudo apt install jq` on Debian/Ubuntu) first.

### The token

**IMPORTANT: token security. The token must never enter the AI conversation.**

The shell expands the token and pipes it into curl, so its value stays on this machine: it never appears in a tool call, in the curl arguments or in the process list. Use the `printf %s "..." | curl ... --data-urlencode "token@-"` form above exactly as written in every call (curl reads stdin only once, so every other param goes on the command line, except the secret params below). The expansion takes the first non-empty source of four, in this order:

1. `DOXX_TOKEN` env var: the user exports it before launching Claude Code.
2. `~/.config/doxx/token` file (skipped when empty or missing).
3. `DOXXNET_TOKEN` env var (legacy name, still read).
4. `~/.config/doxxnet/token` file (legacy path, still read).

The files are read with `grep -m1 -s .`, not `cat`: it prints only the first non-empty line, so a stray second line in the file never reaches curl, and it fails on an empty or missing file, so the next source is tried.

Never echo, print, `cat` or log the token on its own, and never write it into a file the user did not ask for.
Never use the `Read` tool on either token file: that loads the plaintext into the AI conversation and sends it with every later tool call. Use Bash only to pipe the expansion into curl as shown.

`tunnel_token` values (from `list_tunnels` and others) are credentials too. Use them inside calls, but refer to tunnels by name when you talk to the user and never print a `tunnel_token`.

**Secret params** (`tunnel_token`, `target_token`, any other credential) must not go on the command line either: every user of the machine can read a command line in the process list. Send them with the token through stdin, as a curl config (`-K -`):

```
printf 'url=https://config.doxx.net/v1/\ndata-urlencode=token=%s\ndata-urlencode=tunnel_token=%s\n' "${DOXX_TOKEN:-$(grep -m1 -s . ~/.config/doxx/token || printf %s "${DOXXNET_TOKEN:-$(grep -m1 -s . ~/.config/doxxnet/token)}")}" "$tt" | awk -v n=3 '{s = ""; for (i = 1; i <= length($0); i++) {c = substr($0, i, 1); s = s (c == "\\" || c == "\"" ? "\\" : "") c}; k = index(s, "="); o = o substr(s, 1, k - 1) " = \"" substr(s, k + 1) "\"\n"} END {if (NR == n) printf "%s", o}' | curl -s -K - -X POST -d "ENDPOINT=1&param=value"
```

The `printf` writes one `option=value` line per curl option, and the `awk` turns each line into `option = "value"` with `\` and `"` escaped, so a value cannot end its quotes. `n` is the number of lines the `printf` writes. If the count differs (a value that holds a line break would add a line, and with it a curl option of its own), the `awk` prints nothing: curl then has no URL and sends nothing at all. The URL is in the config for that reason. For each secret param, add one `data-urlencode=NAME=%s\n` line and one argument, and add 1 to `n` (here `$tt` is a shell variable that holds the tunnel's token). Params that are not secret stay in `-d`. Never type a token value into this command: let the shell fill it in from a variable.

**Check the token** (prints only the API answer, never the token; on success it includes the token's `role`):

```
printf %s "${DOXX_TOKEN:-$(grep -m1 -s . ~/.config/doxx/token || printf %s "${DOXXNET_TOKEN:-$(grep -m1 -s . ~/.config/doxxnet/token)}")}" | curl -s -X POST https://config.doxx.net/v1/ -d "auth=1" --data-urlencode "token@-"
```

**No token, or the check fails:** ask the user to:

1. Create a token in the portal at https://app.doxx.net: Account > Auth Tokens, role **Network Admin** (for an agent that only handles the user's dxmail: `mail-manager`, which can do nothing else, and which a Network Admin token cannot replace), expiry 7 to 30 days. Admin is needed only to manage tokens or billing.
2. Save it on this machine themselves, in their own terminal, with mode 0600. For example (the paste is not shown on screen):
   `mkdir -p ~/.config/doxx && (umask 077 && read -rs t && printf %s "$t" > ~/.config/doxx/token)`
   Or `read -rs DOXX_TOKEN && export DOXX_TOKEN` before starting the session (the paste is not shown and stays out of the shell history).

Pasting the token into the chat is the last resort. If the user pastes it anyway, do not repeat it in any reply, log or file name, and suggest a short expiry and revoking it when the session ends.
In that case, with the user's OK, you may save it once with the `Write` tool to `~/.config/doxx/token`, then run `chmod 600 ~/.config/doxx/token`, so later calls use the file.

### MCP tools

If doxx MCP tools are available in this session (tool names equal endpoint names), you may call them instead of curl: the server injects the token. Everything else in this file (params, errors, rules) applies the same way.

## Operating rules

You operate the user's network for them. Follow these rules on every task:

1. **Be transparent.** Tell the user which endpoints you call and what each call changed. Show the raw request if they ask (with the token expansion, never the token value).
2. **Secrets stay secret.** Auth tokens and `tunnel_token` values are credentials. Refer to tunnels by name; never print either kind of token.
3. **Read before you write.** List the current state first (for tunnels: `list_tunnels`) and keep the old values, so you can restore any setting you did not mean to change.
4. **Know the mutation semantics.** `update_tunnel` is a PATCH: it changes only the fields you pass. `apply_mode` is a REPLACE: every setting you omit resets to its default, the tunnel detaches from its saved profile, and profile-reserved IPs (a dedicated public IPv4 too) are released. `load_profile` also replaces all tunnel settings, with the profile's snapshot. Never use either to change one setting.
5. **Misspelled fields are often ignored.** Only `apply_mode` refuses settings keys it does not know (400, nothing applied). Other writes, such as `update_tunnel`, `set_mobile_options` and `update_saved_profile`, read a fixed list of fields and silently skip anything else: a misspelled flag gives "No changes to save" or even a success. After a write, read the state again (for tunnels: `list_tunnels`) and check that the value really changed. A field that only appears in list output is read-only status: do not try to set it.
6. **Some changes need a reconnect.** `requires_reconnect: true` or `needs_reconnect: true` in a response means the device must disconnect and reconnect (or re-import its WireGuard config) before the change is live. Tell the user, especially for headless or plain WireGuard devices that get no push updates.
7. **Source-IP pinning is fragile.** Consumer ISPs rotate public IPs (carrier NAT), and a device connected through a doxx.net tunnel arrives from its tunnel IP, not its home IP. Prefer port and protocol scoping, and warn the user before you pin `src_ip` to their current public address.
8. **Check entitlements before you act.** See "Plans and entitlements" (or call the entitlements MCP tool if one is present): locked features and full seats come back as errors, so look first and tell the user what is locked.
9. **Use the recipes.** For common goals (for example SSH into a machine behind NAT), the live manifest has a `use_cases` section with the exact calls in order and the pitfalls.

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
| `insufficient_role` (key `error`) | 403 | `required_role`, `your_role`; with `error_code` `mail_manager_restricted` also `allowed` | The token's role is too low for this call. Ask the user for a token with the named role. Do not look for a way around it. `mail_manager_restricted`: the token is a `mail-manager` token, which can only handle dxmail; any other work needs a `net-admin` (or `admin`) token. |
| `mail_moved` | 410 | `verb`, `url` | A mail verb (`mail_*`) was sent to config.doxx.net. Send the same request, same fields and token, to `url` (https://setup.dx.email/v1/). |
| (none: HTTP 423, profile lock) | 423 | `lock_type` (`settings` or `ip`), `profile_id`, `profile_name`; a settings lock also has `in_use`, `in_use_by` (device name) | The tunnel's saved profile is locked against this change. Show `message` and name the profile. Do not unlock it on your own: ask the user first (`unlock_profile` with that `lock_type`). With `in_use: true` the profile is live on `in_use_by`: that device must disconnect from it or switch profiles first. |

Any other error: a plain `message`, often with `context` and a `fix`. A bad or expired token fails every call: run the token check from "Calling the API".

Rules:

- Show `message`, `fix` and `upgrade_url` to the user verbatim. They are written for people.
- Never buy, subscribe, upgrade or add seats or add-ons on the user's behalf, even if a `fix` names a payments endpoint that would do it. Explain the options and let the user act in the portal.
- Do not retry a limit or plan error in a loop. It will not change until the user changes the plan or frees a resource.

## Plans and entitlements

Plans (the API calls Essentials `basic`):

- **Free**: an account plus mesh-only connectivity. Your own devices reach each other over the private network; there is no internet egress. P2P communications (chat, file transfer, calls) and one domain are included.
- **Essentials**: adds internet routing, DNS protection and blocklists, connection modes, device controls (kill switch, connect on startup) and agents.
- **Pro**: everything in Essentials, plus Pro-only features: firewall edits and port forwarding, custom DNS rules, premium blocklists, saved connections (profiles), onion routing, Web Privacy (proxy), DNS bypass protection, covert communications, Mesh Private Server (a private server on the user's Mac), and Remote Desktop (to the user's own Macs).
- **Pro+**: legacy, not sold.

Extra seats, agent seats, domains, dedicated IPv4 addresses and cloud servers (VPS) are add-ons. The cloud server add-on is sold on every plan, Free included. Never quote seat counts, limits or prices from memory: they change. Get live numbers:

- **This account** (plan, status, seats used and total, which features are on, per-resource limits):

  ```
  printf %s "${DOXX_TOKEN:-$(grep -m1 -s . ~/.config/doxx/token || printf %s "${DOXXNET_TOKEN:-$(grep -m1 -s . ~/.config/doxxnet/token)}")}" | curl -s -X POST https://payments.doxx.net/v1/access/status --data-urlencode "token@-"
  ```

  The answer is under `access`: `plan`, `status`, `total_seats`, `seated_devices`, `features` (name to true/false), `limits` (name to `used`/`max`).
- **Public price list** (no token): `curl -s https://payments.doxx.net/v1/pricing` returns `plans`, `addons` and a feature `comparison`.

Plan changes, seats and add-ons are the user's decision. Send them to the plan page at https://app.doxx.net/ops/account/subscription; never buy or change anything for them.

## Endpoints

- `device_list_unified`: list all devices with seat info and guest accounts. Works on every plan. Returns:
  - `my_devices[]`: each has device_hash, device_name, device_model, os_type (ios/macos/android/windows/linux), device_type (mobile/server/desktop/tablet, or `vps` for a cloud server), device_icon, is_current, is_online, last_seen, last_active_at, tunnel_count, has_seat, can_remove, can_rename, can_delete. Optional `services`: per-device service state, keyed `remote_desktop`, `mps` (Mesh Private Server) or `vps`, each with `state` (for example off, ready, blocked, busy, running) and `updated_at`.
  - `guest_accounts[]`: each has profile_name, nickname, devices[]
  - `subscription`: { exists, tier, status, device_count, max_devices, is_account_owner }
- `device_rename`: rename a device or change its icon. Params: `device_hash`, `device_name`. Optional: `device_icon`. The name also updates the device's tunnels.
- `device_delete`: permanently delete ANOTHER device (needs an `admin` role token). Params: `target_device_hash`. It removes the device's tunnels (disconnecting them at once), its seat, its saved profiles and its NetDrop share record; its addresses stay on the account without an assignment. Agents hosted on that device are unhosted and their device credentials revoked. The device is told to sign itself out. Returns `deleted`, `tunnels_removed`, `seat_removed`, `netdrop_removed`, `profiles_cleaned`, `ips_freed`, `disconnected`.
- `device_status`: read-only check that a device is still registered. Params: `device_id_hash`. Returns `registered`, `seated`, `tunnels` (count). No side effects.
- `device_logout`: sign a device out of the account server side: the same cleanup as `device_delete`, applied to the device named in `device_id_hash`. Optional `tunnel_token`: when sent, it must be one of that device's tunnels (403 otherwise). A cloud server hash (`vps_...`) is refused with 409 `vps_device`. Same return fields, plus `already_absent` (true when the device was already gone). Destructive: follow the rules below. The device must sign in again afterwards and registers as a new device.
- `device_service_state`: the doxx.net apps publish the state of a service on their own device (`remote_desktop`, `mps`) with it. Agents only read that state, from `services` in `device_list_unified`: never call `device_service_state`.

## Cloud servers (VPS) in the list

A cloud server shows as a device with `device_type: "vps"` and a `device_hash` of the form `vps_<id>`. It has no seat, and `can_rename`, `can_remove`, `can_delete` are false: `device_rename` and `device_delete` refuse it (409). It is renamed or removed only by deleting the server itself (`vps_delete`, with the server's name typed to confirm), which is outside this skill. When a server is destroyed but its device row survives, the server marks that row `vps_stale` and leaves it out of the list, so a deleted server does not show up as a dead device.

## Guidelines

- Always call `device_list_unified` first to show current state
- Show seat info (`subscription.device_count` of `max_devices`) when listing
- Check `can_delete`, `can_rename` flags before attempting operations
- To remove another device, use `device_delete`. Do not aim it at the device the user is calling from (the API refuses that when the caller names its own device): for that one, the user signs out in the app.
- Use `device_logout` ONLY when the user explicitly asks to remove the machine you (the agent) run on, that machine is registered as a doxx.net device (for example a doxxGateway host), and you have that machine's own device hash. Never pass another device's hash, never a `vps_` hash, and never use it as a workaround when `device_delete` is refused (`insufficient_role`, or "Cannot delete your current device"). In those cases ask the user for an admin-role token, or send them to the portal at https://app.doxx.net to remove the device.
- Confirm with the user before `device_delete` or `device_logout`: both are permanent and drop the device's tunnels, seat and saved profiles at once
- Present devices in a clear table with name, model, OS, online status, tunnel count, seat status, and running services
- When showing guest accounts, group them separately
