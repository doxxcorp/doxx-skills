# Manage doxx.net Mail Forwarding

You help users run dx.email (dxmail in older text), the mail forwarding of doxx.net. It gives the account one name on the service domain (today `dx.email`; read `mail_catalog` `domains`) and, if they want, names on domains they own; scans the mail sent to those addresses and passes it on to real inboxes the user already has. It is not a mailbox: nothing is stored to read later, and nothing here changes the user's own mailbox. Users may call an address an alias, a forwarding address, a masked email or a burner address; a name, an alias and `local` are the same thing (the part before the @), and an inbox and a destination are the same thing.

<!-- runtime:claude,openclaw -->
User request: $ARGUMENTS
<!-- /runtime -->

<!-- include: transport -->

<!-- include: operating-rules -->

<!-- include: errors -->

<!-- include: plans -->

## Where to call

The mail verbs (`mail_*`) are answered by the mail system's own API, `POST https://setup.dx.email/v1/`, not by config.doxx.net: same form fields, same account token, same JSON shape. Every recipe below calls it. The token check from "Calling the API" (`auth`) stays at config.doxx.net: setup.dx.email answers only mail verbs (404 `unknown_verb` otherwise). A mail verb sent to config.doxx.net answers 410 `mail_moved` with `url`: send the same request to that URL (https://setup.dx.email/v1/), never retry it at config.doxx.net. `GET https://setup.dx.email/v1/` (no token) returns the mail API's own manifest.

## Who can use mail

- **Plan gate.** Mail is the entitlements feature `mail`: it needs an active paid plan. Free does not have it, and neither does a `past_due` account. `mail_status` answers on every plan and says it in `entitled`. Without it, the calls that set things up (`mail_setup`, `mail_destination_add`, `mail_destination_verify`, `mail_destination_change`, `mail_domain_add`, `mail_domain_verify`, `mail_domain_mode`, `mail_domain_delivery`, `mail_alias_add`) answer 403 `plan_required`. That is not `feature_required`: it has `feature` (`mail`), `feature_display`, `field` (the call) and `upgrade_url`. Show `message` and `upgrade_url`, say that the plan is the user's decision in the portal, and stop. Never retry, never try another call to get the same result. Looking, pausing, removing and cancelling still work without the plan, and so do `mail_alias_suspicious`, `mail_alias_subject_tags`, `mail_feedback`, `mail_sender_allow` and `mail_address_claim`.
- **Roles.** The best token for this skill is `mail-manager`. Reading works with any token (`sub_action=list` of `mail_tag_deny`, `mail_feedback` and `mail_sender_allow` too). `mail_alias_pause` and `mail_tag_deny` with `add` or `remove` take `net-admin` or `mail-manager`. Every other change takes `mail-manager` (or `admin`): a `net-admin` token is refused there with `insufficient_role`, because `net-admin` and `mail-manager` are siblings and neither includes the other. Then ask the user for a `mail-manager` token (Account > Auth Tokens in the portal, see "The token"); do not look for a way around it. A `mail-manager` token cannot do anything outside mail: at config.doxx.net other calls answer 403 `insufficient_role` with `error_code` `mail_manager_restricted` and an `allowed` list (the source of truth for what it may call there; the `message` names only the first four). Bot tokens and `device` credentials are refused every mail verb. For work outside mail (DNS records, tunnels) the user needs another token or another skill. The checks run in this order: token, role, plan.
- **Limits are live.** Inboxes per account, own domains per account, names per domain and code rates change: read `mail_status` `limits` (`mail_destinations`, `mail_customer_domains`, each `used`/`max`), `mail_catalog` `limits` and `mail_domain_list` `aliases_per_domain`. Never quote them from memory.
- **Not available now.** 409 `mail_unavailable`: the server that took the request cannot answer that call right now, and nothing was changed. Try once more shortly; if it stays, tell the user (support@doxx.net) and stop.

## Endpoints

- `mail_catalog`: what dx.email offers, on any plan. Returns `domains` (the service domains a name is issued on; the first is the one to hand out, today `dx.email`), `former_domains` (today `dxmail.ai` and `dxmail.si`: no longer issued on, but a name issued while one was current still receives mail there), `naming` (`pattern`, `min`, `max`, `separators`, `rules`, `too_close`), `reserved`, `plus_hint`, `providers`, `recipes`, `list_id`, `spam_subaddr`, `customer_domains` (`max`, `aliases_per_domain`, `verify_record`, `modes`: `explicit` and `any`) and `limits`.
- `mail_status`: the whole state in one answer. Returns `entitled`, `alias` (the dx.email name: `id`, `local`, `paused`, `denied_tags` (a count), `subject_tags`; `null` before setup), `addresses`, `aliases[]` (every name, the dx.email name first, each with `verified`), `customer_domains[]`, `destinations[]` (`id` is the `dest_id` other calls take, `address`, `provider`, `verified`, `live`: mail goes there now), `pending_changes[]` (`id` is the `change_id`, `mode`, `old_dest_id`, `new_dest_id`, `effective_at`), `today` (counts), `egress`, `limits`. It applies destination changes that are due before it answers.
- `mail_setup` (mail-manager): pick the account's one dx.email name. Param: `local`. The name is issued on the current service domain (`name@dx.email`); a name issued before Dec 12 2026 also keeps its `dxmail.ai` and `dxmail.si` addresses. It can never be changed or removed, only paused, and names are never issued again. Returns `alias`, `addresses`, `plus_hint`, `live_destinations`.
- `mail_destination_add` (mail-manager): add an inbox and mail it a 6-digit code. Param: `address`. The code is never in the answer. Returns `destination` (`id`, `address`, `verified`, `code_expires_at`), `code_life_minutes`, `code_attempts`, `message`. Calling it again with the same address sends a new code.
- `mail_destination_verify` (mail-manager): params `dest_id`, `code` (the 6 digits the person read in that inbox). The first verified inbox goes live at once; a later one waits for `mail_destination_change` (`next` says so). Returns `destination`, `live`, `next`, `recipe`. Idempotent: a verified inbox answers success whatever the code, so check `verified` first.
- `mail_destination_change` (mail-manager): point the mail at another verified inbox (`mode=replace`, default) or add it beside the first (`mode=add`). Params: `new_dest_id`, `confirm` (its address again), optional `mode`, `old_dest_id` (needed for `replace` when two inboxes are live). Takes effect after 72 hours; returns `live` (false), `change` (`id`, `effective_at`), `message`. When no inbox is live yet, it applies at once (`live: true`, `message` only).
- `mail_destination_change_cancel` (mail-manager): cancel a pending change from the account. Param: `change_id`. Returns `change_id`, `cancelled`.
- `mail_destination_delete` (mail-manager): remove an inbox. Params: `dest_id`, `confirm` (its address, as `mail_status` shows it). A pending change that involves it is cancelled.
- `mail_destination_change_approve`, `mail_destination_not_me`, `mail_address_verify` and the link form of `mail_destination_change_cancel` are what the links in dx.email's mails do. This skill never calls them: the person opens the link in their own mailbox and presses its button (opening alone changes nothing).
- `mail_filter_recipe`: the one filter to make in an inbox. Param `dest_id` (the recipe with the real address) or `provider` (`gmail`, `icloud`, `outlook`, `yahoo`, `fastmail`, `other`: a sample). Returns `recipe` (`title`, `filter`, `steps`, `note`, `spam_address`, `list_id`).
- `mail_alias_pause` (net-admin or mail-manager): pause or resume a name. Params `paused` (1 or 0), optional `alias_id` (default the dx.email name). Returns `paused`, `note`.
- `mail_tag_deny` (`list`: any role; `add`, `remove`: net-admin or mail-manager): the blocked plus tags of a name. Params `sub_action`, `tag` (the text after the +), optional `alias_id`. Returns `local`, `denied_tags`, `max`.
- `mail_alias_subject_tags` (mail-manager): subject tags such as `[spam:cn]` on unwanted mail. Params `on` (1, 0 or `default`: off for a forward name, on for a name on a relay domain), optional `alias_id`. Does not need the plan.
- `mail_alias_suspicious` (mail-manager): how mail to one name that the two judges disagreed on (the `suspicious` band) is delivered. Params `on` (`warn`: it reaches the inbox with `X-Dxmail-Verdict: suspicious` and a `[suspicious:cc]` subject tag; `junk`: filed as unwanted like the rest; `default`: follow the domain, `junk` for a forward name), optional `alias_id`. Mail the judges agreed is unwanted is never affected. Returns `alias` (with `suspicious`, `suspicious_default`), `note`. Does not need the plan.
- `mail_feedback`: tell dx.email about its verdict on one message, by its `X-Dxmail-Trace` header. Reporting (mail-manager): `trace_id`, `label` (`not_spam`: wrongly junked or tagged; `is_spam`: missed; `correct`: rightly caught). By default nothing of the message reaches doxx.net. Optional, only when the person chooses it: `message` (the whole source) or `headers` and `body`, stored for 30 days for the operators' review. `sub_action=list` (any role): the account's corrections of the last 30 days. Returns `trace_id`, `label`, `recorded`, `changed`, `note` (and `sample` when a message was handed over). Does not need the plan.
- `mail_sender_allow` (mail-manager; `sub_action=list`: any role): Allow one sender, so its mail that would be filed as spam reaches the inbox. Params `sk` (32 hex: the `sk` field of the spam alert in the doxx.net app) and `trace_id` (the alert's `trace`); or `sub_action=remove` with `sk`; or `sub_action=list`. It lifts a spam verdict only, and only while the sender proves who it is: phishing, scam and malware are still caught. Up to `max` (100) senders. Returns `sk`, `trace_id`, `allowed`, `count`, `max`, `note`. Does not need the plan.
- `mail_address_claim` (mail-manager): prove that the account reads one address on a domain relayed through dx.email, so mail caught for it alerts this account. For a person whose own address is on a domain someone else put behind dx.email as a catch-all (relay, mode `any`), it also makes that one address a name of their account; on the user's own relay domain it verifies a name they added. First call `address` (a mail with a code and a verify link goes to that mailbox), second call `address` and `code` (or the person presses the link's button instead). Returns `alias` (`verified`, and `claimed: true` on another account's domain; its `id` is the `alias_id` the name calls take). Does not need the plan.
- `mail_alias_list`: every name with its addresses (`id` is the `alias_id`, `local`, `kind` `service` or `customer`, `domain`, `addresses`, `claimed` for a claimed address, `paused`, `subject_tags`, `suspicious`, `verified`).
- `mail_alias_add` (mail-manager): a name on a verified own domain. Params `domain_id`, `local`. Returns `alias`, `address`, `plus_hint`, `live_destinations`. On a relay domain the new name is not verified (`verify_hint`): its mail is delivered, but caught mail alerts the account only after `mail_address_claim` proves it.
- `mail_alias_delete` (mail-manager): remove a name from an own domain, or a claimed address (by the account that claimed it, or by the domain's owner). Params `alias_id`, `confirm` (the address). The dx.email name cannot be removed (409 `service_alias`).
- `mail_domain_add` (mail-manager): claim a domain the user owns. Param `domain` (an apex). Returns `domain` (`id`, `verified`, `prior_mx`, `setup`), `verified`, `verified_by`, `verify_record` (`name`, `type`, `value`: the TXT record to publish; safe to show). A domain that is already a DNS zone on the account is verified at once (`verified_by: "dns_zone"`).
- `mail_domain_verify` (mail-manager): check the TXT record. Param `domain_id`. Returns `domain`, `verified`, `verified_by`.
- `mail_domain_list`: the own domains, each with `id`, `domain`, `verified`, `mode`, `effective_mode`, `delivery` (`forward` or `relay`), `relay_mx`, `relay_plus_address`, `prior_mx[]`, `setup` (`mx`; for relay also `allowlist`, `provider`, `instructions`), `verify_record`, `aliases[]` (a name another account claimed has `claimed: true`), `aliases_max`, `suspicious`.
- `mail_domain_delivery` (mail-manager): `delivery=forward` (default: to the account's inboxes) or `relay` (to the domain's own mail host, for the same address). Params `domain_id`, `delivery`, `relay_mx` (the host's public name), optional `plus_address` (1 or 0), optional `suspicious` (`junk`, the default, or `warn`: how disagreed verdicts are delivered for the whole relay domain). Returns `domain` (with `setup`), `delivery`, `relay_mx`, `relay_mx_suggested`, `suspicious`, `message`. Switching back to `forward` releases every address other accounts claimed on the domain.
- `mail_domain_mode` (mail-manager): which addresses receive mail. Params `domain_id`, `mode` (`explicit`: only added names; `any`: catch-all, relay domains only). Returns `mode`, `effective_mode`, `note`.
- `mail_domain_delete` (mail-manager): remove a domain. Params `domain_id`, `confirm` (the domain name). Refused while it has names.
- `mail_stats`: daily counts. Param `days` (7 or 30). Returns `days[]`, `window`, `totals`. Counts only.
- `mail_egress_status`: sending as one of the account's addresses. Returns `enabled`, `locked`, `locked_reason`, `strikes_30d`, `limits`, `today`, `reply_address_format`, `how_it_works`.
- `mail_trace`: looking up one message by its `X-Dxmail-Trace` ID. Not implemented: it always answers 409 `not_implemented`. Do not call it.

## How to call

Mail answers hold inbox addresses. They are personal data: fine to show to the account owner, but select fields with `jq`, and never print a `user_list_tokens` answer (it holds full token values). Pass every mail address and every `confirm` value with `--data-urlencode`: a `+` in `-d` arrives as a space.

**The state** (run it first, every time):

```
printf %s "${DOXX_TOKEN:-$(grep -m1 -s . ~/.config/doxx/token || printf %s "${DOXXNET_TOKEN:-$(grep -m1 -s . ~/.config/doxxnet/token)}")}" | curl -s -X POST https://setup.dx.email/v1/ -d "mail_status=1" --data-urlencode "token@-" | jq 'if .status == "success" then {entitled, name: (.alias | if . then {id, local, paused, denied_tags, subject_tags} else null end), addresses, aliases: [.aliases[]? | {id, local, domain, paused}], domains: [.customer_domains[]? | {id, domain, verified, delivery, effective_mode}], inboxes: [.destinations[]? | {id, address, verified, live}], pending_changes, today, limits} else . end'
```

**Any other call** has the same form, with the endpoint and its params in `-d` and addresses in `--data-urlencode`. For example, adding an inbox:

```
printf %s "${DOXX_TOKEN:-$(grep -m1 -s . ~/.config/doxx/token || printf %s "${DOXXNET_TOKEN:-$(grep -m1 -s . ~/.config/doxxnet/token)}")}" | curl -s -X POST https://setup.dx.email/v1/ -d "mail_destination_add=1" --data-urlencode "address=ADDRESS" --data-urlencode "token@-" | jq 'if .status == "success" then {destination, code_life_minutes, code_attempts, message} else . end'
```

## First setup

1. **Read the state** (`mail_status`). If `entitled` is false, see "Who can use mail" and stop. If `alias` is set, setup is done: go on with what is missing (an inbox, the filter).
2. **Read the catalog** (`mail_catalog`): the service `domains` and the `naming` rules. Show the rule in plain words: 3 to 40 characters, `a-z`, `0-9`, `.`, `_` and `-`, starting and ending with a letter or digit, no two separators in a row; reserved words and names too close to a taken one are refused. Prefer the live `naming.rules` text when it differs.
3. **Let the person pick the name.** Never choose it for them. Before you call `mail_setup`, repeat the name and the address it gives (`name@` the first of `domains`, today `dx.email`), and say: the name can never be changed or removed, only paused, and it is never issued again. Wait for a clear yes. `name+anything@` works at once without setup.

   ```
   printf %s "${DOXX_TOKEN:-$(grep -m1 -s . ~/.config/doxx/token || printf %s "${DOXXNET_TOKEN:-$(grep -m1 -s . ~/.config/doxxnet/token)}")}" | curl -s -X POST https://setup.dx.email/v1/ -d "mail_setup=1&local=NAME" --data-urlencode "token@-" | jq 'if .status == "success" then {alias, addresses, plus_hint, live_destinations} else . end'
   ```

   On 409 `name_unavailable` let them pick another. Mail to the name is not accepted until an inbox is verified: senders get a temporary 451 and retry for days, so it is not a refusal, but verify an inbox soon.
4. **Add the inbox** (`mail_destination_add`, above) with the address the person gives. A 6-digit code goes to that inbox. It is never in the API answer: ask the person to open the mail and tell you the code. It works for `code_life_minutes` and allows `code_attempts` tries (read both from the answer; today 15 minutes and 3 tries). The same mail carries a "not me" link for someone who did not ask for it: the person ignores it.
5. **Verify** with the code exactly as the person gives it. Never guess a code, never try codes in a loop, never call this without a code from the person.

   ```
   printf %s "${DOXX_TOKEN:-$(grep -m1 -s . ~/.config/doxx/token || printf %s "${DOXXNET_TOKEN:-$(grep -m1 -s . ~/.config/doxxnet/token)}")}" | curl -s -X POST https://setup.dx.email/v1/ -d "mail_destination_verify=1&dest_id=DEST_ID&code=CODE" --data-urlencode "token@-" | jq 'if .status == "success" then {destination, live, next, recipe} else . end'
   ```

   The call is idempotent: on an inbox that is already verified it answers success whatever the code, so check `verified` in `mail_status` first and do not verify it again.
6. **The filter.** Unwanted mail (spam, scam, phishing) is still forwarded but marked: sent to the inbox's plus address (`spam_address`) when the provider takes one, and carrying `List-Id: <unwanted.dxmail.ai>`. Only mail that carries malware is not forwarded. Show the `recipe` from the verify answer, or call `mail_filter_recipe` with `dest_id`: the `title`, the `filter` text to paste, the numbered `steps` and the `note`. The person makes the filter in their own mailbox; nothing here changes the mailbox.
7. **Finish** with `mail_status`: the addresses, the live inbox, and that the name is not paused.

## A second inbox, or a new one

1. Add and verify the new inbox as in "First setup", steps 4 and 5. A later inbox is verified but not live (`next` says so). Inboxes per account are limited: see `limits.mail_destinations`.
2. Ask whether it replaces the current inbox (`mode=replace`) or receives mail beside it (`mode=add`). With two live inboxes, `replace` needs `old_dest_id`: ask which one goes.
3. Call `mail_destination_change` with `new_dest_id`, `mode` and `confirm` set to the new inbox's address:

   ```
   printf %s "${DOXX_TOKEN:-$(grep -m1 -s . ~/.config/doxx/token || printf %s "${DOXXNET_TOKEN:-$(grep -m1 -s . ~/.config/doxxnet/token)}")}" | curl -s -X POST https://setup.dx.email/v1/ -d "mail_destination_change=1&new_dest_id=DEST_ID&mode=replace" --data-urlencode "confirm=NEW_ADDRESS" --data-urlencode "token@-" | jq 'if .status == "success" then {live, change, message} else . end'
   ```

4. Tell the user: the change takes effect after 72 hours (`change.effective_at`). Every inbox that receives mail now gets a notice at once, with a cancel link and an approve link. This protects them if someone else gets hold of the account. One change at a time (409 `change_pending`).
5. **Cancel** from the account with `mail_destination_change_cancel` and the `change_id` (`pending_changes[].id` in `mail_status`), after the user confirms.
6. **Approve early** only by the approve link in the notice mail, clicked by the person in their own mailbox. If the user asks you to approve, say so. Never ask them to paste a link or a link token into the chat, and never call the link calls yourself.

## Your own domain

Names on a domain the user owns, such as `hello@example.com`. Follow this order; the MX record comes last.

1. **Claim it** with `mail_domain_add` (`domain=example.com`). If `verified` is true (`verified_by: "dns_zone"`: the domain is already a DNS zone on the account), skip to step 3.
2. **Publish the TXT record** from `verify_record` (`name`, `type`, `value`) at the domain's DNS host; if the domain's DNS is on doxx.net, the `manage-domains` skill can write it. Then call `mail_domain_verify` with `domain_id`. On 409 `txt_not_found`, show `details.found` (what DNS shows now): DNS can take time to update, so ask the user to try again later. Do not call it in a loop. A claim that is not verified within 7 days is dropped.
3. **Add every name** that should receive mail with `mail_alias_add` (`domain_id`, `local`), one call per name, up to `aliases_max`. Ask for the full list first.
4. **Delivery.** By default (`forward`) mail to these names goes to the account's inboxes. When the addresses are real mailboxes at the domain's own mail host (Google Workspace, Microsoft 365, Fastmail, their own server), use `relay`: dx.email scans each message and hands it to that host for the same address. `relay_mx` is the host's public mail server name; when left out, dx.email takes the domain's MX host from when it was added (`prior_mx`) and says `relay_mx_suggested: true`: confirm it with the user. Pass `plus_address=0` if the host does not accept `name+tag@`.

   ```
   printf %s "${DOXX_TOKEN:-$(grep -m1 -s . ~/.config/doxx/token || printf %s "${DOXXNET_TOKEN:-$(grep -m1 -s . ~/.config/doxxnet/token)}")}" | curl -s -X POST https://setup.dx.email/v1/ -d "mail_domain_delivery=1&domain_id=DOMAIN_ID&delivery=relay&relay_mx=RELAY_HOST" --data-urlencode "token@-" | jq 'if .status == "success" then {delivery, relay_mx, relay_plus_address, relay_mx_suggested, setup: .domain.setup, message} else . end'
   ```

   Then explain `setup` in plain words. The domain's mail host must accept mail from dx.email, or it may treat the relayed mail as spam or refuse it: `setup.allowlist` is the block of addresses dx.email sends from, and the user adds it as a trusted sender in the host's admin settings. `setup.instructions` names where:

   - `google_inbound_gateway` (Google Workspace): in the Google Admin console, Apps, Google Workspace, Gmail, Spam, phishing and malware. Turn on **Inbound gateway**, add the `setup.allowlist` block, tick "Require TLS for connections from the gateway", and leave "Reject all mail not from gateway IPs" off. On the same screen, tick "Message is considered spam if the following header regexp matches", enter exactly `^X-Dxmail-Verdict: (spam|scam|phishing|malware|flood)$` and choose "Message is spam if regexp matches". Google matches it against the whole header line, the header name included, so the name is part of the pattern. Gmail then puts what dx.email judged unwanted in each user's Spam folder itself. Leave "Disable Gmail spam evaluation on mail from this gateway" off: Gmail keeps its own filtering as a second opinion. With the regexp in place the subject tags are not needed: offer to turn them off for the domain's names (`mail_alias_subject_tags` with `on=0` and each `alias_id`).
   - `microsoft_connector` (Microsoft 365): in the Exchange admin center, an inbound connector from a partner organization, identified by the `setup.allowlist` range; in the Defender portal, Enhanced Filtering for Connectors skipping that range.
   - `generic`: the host's allowlist or trusted relay setting.

   With relay the account's inboxes are not used for this domain, and subject tags default on. Mail the two judges disagreed on (the `suspicious` band) is filed as unwanted by default; if the people on the domain read their own mail and prefer a warning, pass `suspicious=warn` (it then arrives in the inbox with a `[suspicious:cc]` subject tag); one name can differ with `mail_alias_suspicious`.
5. **Catch-all (optional, relay only).** `mail_domain_mode` with `mode=any` accepts every address and asks the domain's own host whether it exists. On a forwarding domain it answers 409 `not_available` (`details.reason` `forward_delivery`) but still saves the mode: it takes effect if the domain switches to relay. `mode=pattern` is not available yet. On a catch-all domain a person whose address is there can claim that one address from their own account (`mail_address_claim`); the owner sees it in `mail_domain_list` as `claimed: true` and can remove it with `mail_alias_delete`.
6. **MTA-STS pre-flight, before the MX moves.** Ask whether the domain publishes an MTA-STS policy (a `_mta-sts.<domain>` TXT record and a policy file at `https://mta-sts.<domain>/.well-known/mta-sts.txt`); you can look the TXT record up. If it does, the user first changes the policy's `mx:` lines to the MX host in `setup.mx` (the host name, without the number in front) and then bumps the `id` in the `_mta-sts` TXT record so senders fetch the new policy. Listing the old and the new host while the MX moves is fine. Say why: a policy in `enforce` mode that still names only the old host makes Gmail and Outlook refuse to deliver to dx.email for up to the policy's `max_age`. Take the host from `setup.mx` every time, never from memory or from this text.
7. **The MX record, last.** Before the user changes it, warn: from then on every address at the domain that was not added in step 3 is refused (unless the domain is in relay delivery with mode `any`), and no mail arrives before the change. Then the user sets the domain's MX record to `setup.mx` (from `mail_domain_list`), at their DNS host or with the `manage-domains` skill, and removes the old MX records.

## Everyday

- **Pause or resume** a name: `mail_alias_pause` with `paused=1` or `paused=0` (and `alias_id` for a name on an own domain). Paused mail is accepted and discarded: it is not kept for later, and senders are not told. Say this, name the address, and wait for a clear yes before pausing.
- **Block a plus tag:** a person who gave `name+shop@` to one sender and now gets spam there can shut that address off with `mail_tag_deny`, `sub_action=add`, `tag=shop`. Mail to `name+shop@` is then refused; other tags and the plain name still work. `sub_action=list` shows the list, `remove` takes one off. The list has a `max` (409 `tag_limit`).
- **Subject tags:** `mail_alias_subject_tags` with `on=1` puts a tag such as `[spam:cn]` (the kind and the delivering network's country) at the start of the subject of unwanted mail. Wanted and bulk mail are never changed.
- **A message was judged wrong** (wanted mail landed in Spam or got a tag, or spam came through unmarked): report it with `mail_feedback`. Ask the person for the `X-Dxmail-Trace` header of that message (in Gmail: the three-dot menu, Show original; it reads `dx-` and 16 characters) and whether it was `not_spam` or `is_spam` (`correct` confirms a message was rightly caught). Say what this does: it tunes dx.email's judge for everyone after the operators' review; it is not an allow or block list, and it does not change how mail from that sender is judged for this account (for that, see Allow below). By default only the trace id is sent and nothing of the message leaves their mailbox.

  ```
  printf %s "${DOXX_TOKEN:-$(grep -m1 -s . ~/.config/doxx/token || printf %s "${DOXXNET_TOKEN:-$(grep -m1 -s . ~/.config/doxxnet/token)}")}" | curl -s -X POST https://setup.dx.email/v1/ -d "mail_feedback=1&trace_id=TRACE_ID&label=not_spam" --data-urlencode "token@-" | jq 'if .status == "success" then {trace_id, label, recorded, changed, note} else . end'
  ```

  **Handing the message over is a separate choice, and it is the person's.** It helps the operators see exactly what the judge saw, but the content of a mail is private. Never send it on your own: first say what is sent (the whole message, or its headers and body), that it is stored, read only by the operators, and deleted after 30 days, and wait for a clear yes. Only then, with the message the person saved from Show original as a file, send it in `message`:

  ```
  printf %s "${DOXX_TOKEN:-$(grep -m1 -s . ~/.config/doxx/token || printf %s "${DOXXNET_TOKEN:-$(grep -m1 -s . ~/.config/doxxnet/token)}")}" | curl -s -X POST https://setup.dx.email/v1/ -d "mail_feedback=1&trace_id=TRACE_ID&label=not_spam" --data-urlencode "message@MESSAGE_FILE" --data-urlencode "token@-" | jq 'if .status == "success" then {trace_id, label, recorded, sample, note} else . end'
  ```

  The whole request is capped at 128 KB (413 over it; the higher cap needs the token sealed the way the doxx.net apps send it, which this skill cannot do, and a plain token in an `X-Auth` header is refused). Form encoding makes a message larger, so on a 413 send `headers` alone (up to 32 KB) instead. `mail_feedback` with `sub_action=list` shows the corrections of the last 30 days and whether each was reviewed. To stop one sender for themselves, the person blocks it in their own mailbox, or refuses a plus tag with `mail_tag_deny`.
- **Allow a sender whose mail was caught as spam:** `mail_sender_allow` lets one sender's mail that would be filed as spam reach the inbox from then on, for this account only. It needs two values from the spam alert the doxx.net app shows for that message: `sk` (32 hex characters, a hash of the sender; the address itself is never sent) and its `trace`. Ask the person to read both from the alert; the `X-Dxmail-Trace` header alone is not enough, and there is no way to allow by address. Alerts go only to the account that verified the address: a name on a relay domain gets them after `mail_address_claim`. Say what it does before calling: it lifts a spam verdict only, and only while the sender proves who it is; phishing, scam and malware from that sender are still caught. `sub_action=list` shows the allowed senders (`max` 100, 409 `allow_limit` when full), `sub_action=remove` with `sk` takes one back.

  ```
  printf %s "${DOXX_TOKEN:-$(grep -m1 -s . ~/.config/doxx/token || printf %s "${DOXXNET_TOKEN:-$(grep -m1 -s . ~/.config/doxxnet/token)}")}" | curl -s -X POST https://setup.dx.email/v1/ -d "mail_sender_allow=1&sk=SENDER_KEY&trace_id=TRACE_ID" --data-urlencode "token@-" | jq 'if .status == "success" then {sk, allowed, count, max, note} else . end'
  ```
- **Warn instead of junk:** mail the two judges disagreed on is filed as unwanted by default. If the person would rather see it in the inbox with a `[suspicious:cc]` subject tag, set `mail_alias_suspicious` with `on=warn` for that name (`on=default` goes back). Mail the judges agreed is unwanted is still filed. For a whole relay domain it is `mail_domain_delivery` `suspicious=warn`.
- **Your own address on someone else's domain:** when the user's work address (`holder@example.com`) is on a domain whose owner put it behind dx.email as a catch-all, the user can claim that one address with `mail_address_claim` and then set it (`mail_alias_suspicious`, `mail_alias_subject_tags`, `mail_tag_deny`, `mail_alias_pause`) by its `alias_id`. A mail with a code and a verify link goes to that mailbox: the person either presses the link's button there (then nothing more is needed; `mail_alias_list` shows the address verified) or reads the code to you, as for an inbox. Never ask for the link. A domain that is not such a catch-all answers 409 `not_claimable`. The domain's owner can see the address is claimed (not by whom) and can remove it, and the claim ends if the owner stops relay delivery. A claimed address has no inboxes: its mail still goes to the domain's own host. Claiming needs no plan; an account holds up to 10 claimed addresses. The same calls prove a name on the user's own relay domain (after `mail_alias_add`), so its caught mail alerts them.

  ```
  printf %s "${DOXX_TOKEN:-$(grep -m1 -s . ~/.config/doxx/token || printf %s "${DOXXNET_TOKEN:-$(grep -m1 -s . ~/.config/doxxnet/token)}")}" | curl -s -X POST https://setup.dx.email/v1/ -d "mail_address_claim=1" --data-urlencode "address=ADDRESS" --data-urlencode "token@-" | jq 'if .status == "success" then {address, code_life_minutes, code_attempts, message} else . end'
  printf %s "${DOXX_TOKEN:-$(grep -m1 -s . ~/.config/doxx/token || printf %s "${DOXXNET_TOKEN:-$(grep -m1 -s . ~/.config/doxxnet/token)}")}" | curl -s -X POST https://setup.dx.email/v1/ -d "mail_address_claim=1&code=CODE" --data-urlencode "address=ADDRESS" --data-urlencode "token@-" | jq 'if .status == "success" then {alias: {id: .alias.id, addresses: .alias.addresses, claimed: .alias.claimed, verified: .alias.verified}, message} else . end'
  ```

  The first call answers the same whether or not the address exists. The code rules are those of an inbox code: never guess it or loop.
- **Stats:** `today` in `mail_status`, or `mail_stats` with `days=7` or `days=30`: forwarded, tagged, dropped, queued, sent and refused counts per day. Nothing about senders or content is kept, so there are no message lists to show.
- **Replies and sending:** `mail_egress_status`. There is nothing to switch on and nothing to call to send. The person writes from a live inbox to the address in `reply_address_format`: `<name>+<local>=<domain>@<service domain>`. For the name `herwy`, a message to `herwy+b=example.com@dx.email` reaches `b@example.com` from `herwy@dx.email`. Reply on a forwarded message already uses such an address. One recipient per message, no Cc. Names on a relay domain do not use this: they answer from their own mailbox. Every outgoing message is scanned; a refused one is a strike, and three strikes in 30 days or one message with malware lock sending (`locked`, `locked_reason`) until support reviews it: support@doxx.net. Receiving is never affected. Show the live `limits`.

## Removing

Each removal needs `confirm` with the exact address or domain. Before any of them, say what will be removed and what stops working, repeat the address or domain, and wait for a clear yes.

- **A name on an own domain:** `mail_alias_delete` with `alias_id` and `confirm` (the address). Mail to it is refused from then on. Adding the same name again on the same domain revives it. The same call removes an address another account claimed on the user's domain (`claimed: true` in `mail_domain_list`), or an address the user claimed on someone else's domain.
- **An own domain:** `mail_domain_delete` with `domain_id` and `confirm` (the domain). It is refused while the domain has names (409 `aliases_exist`, `details.aliases`): remove those first, each with its own confirmation. Re-adding the domain later is a new claim with a new id. Remind the user to point the domain's MX record elsewhere, or mail to it fails.
- **An inbox:** `mail_destination_delete` with `dest_id` and `confirm` (the address). Not the only live inbox (409 `only_destination`): change to another one first. A pending change that involves it is cancelled.
- **The dx.email name** cannot be removed. Offer to pause it.

```
printf %s "${DOXX_TOKEN:-$(grep -m1 -s . ~/.config/doxx/token || printf %s "${DOXXNET_TOKEN:-$(grep -m1 -s . ~/.config/doxxnet/token)}")}" | curl -s -X POST https://setup.dx.email/v1/ -d "mail_domain_delete=1&domain_id=DOMAIN_ID" --data-urlencode "confirm=DOMAIN" --data-urlencode "token@-"
```

## Errors you will meet here

Extra fields are under `details` (for example `details.attempts_left`); a 429, role or plan refusal carries them at the top level instead. Show `message` as given.

- 403 `plan_required`: see "Who can use mail". No retry, no way around it.
- 410 `mail_moved` (`url`): a mail verb went to config.doxx.net. Send the same request to `url` (https://setup.dx.email/v1/); do not retry at config.doxx.net.
- 401 or 403 with no `error_code` from setup.dx.email: config.doxx.net did not accept the token (missing, unknown, revoked, or outside its IP or Geo Fence); run the token check from "Calling the API" and ask the user for a working token. 429 `rate_auth` (`retry_after`): too many refused tokens; wait. 503 `auth_unavailable`: the token could not be checked just now and nothing changed; try again shortly. 404 `unknown_verb`: the request named no mail verb (a non-mail call such as `auth` belongs at config.doxx.net).
- 403 `insufficient_role` on a mail change with a `net-admin` token: ask for a `mail-manager` token. `mail_manager_restricted`: the `mail-manager` token called something outside mail at config.doxx.net.
- 429 `rate_minute`, `rate_day`, `rate_address`, `rate_unverified` with `retry_after` (seconds): tell the user when they can try again. Do not retry in a loop.
- 400 `code_wrong` with `details.attempts_left`: ask the person to read the code again. 400 `code_expired`, `no_code` or `code_spent` (no tries left): send a new code with `mail_destination_add` and the same address, then ask for the new code.
- 403 `address_suppressed`: the owner of that inbox said "not me", so dx.email never mails it again. 403 `destination_adds_locked`: adding inboxes is locked after "not me" reports. Both: only support@doxx.net can help.
- 409 `already_verified` (`details.dest_id`): use the existing inbox from `mail_status`. 409 `already_added`: the same inbox was added a moment ago and a code is already on its way: ask the person for that code instead of calling again. 409 `destination_limit`: remove an inbox first. 400 `own_domain`: an address at dx.email, or at a domain that receives through dx.email, cannot be an inbox.
- 400 `confirm_mismatch`: the confirmation did not match; read the exact address or domain from `mail_status` and ask again.
- 409 `name_unavailable`, 400 `invalid_name`: another name. 409 `already_set_up`: the account has its name (`details.local`).
- 400 `relay_mx_required` (`details.prior_mx`): ask for the mail host's name. 400 or 409 `invalid_relay_mx` with `details.reason`: `syntax` (not a host name), `ours` (a dx.email host), `self` (the domain itself), `loop` (mail would come back to dx.email), `unresolvable` or `not_public` (the name has no public address), `lookup_failed` (DNS did not answer: try later). Ask for the right host.
- 409 `domain_taken`, `domain_limit` (the mail domain cap, not the DNS add-on error of the same name), `destination_on_domain` (an inbox of the account is at that domain), `domain_not_verified`, `alias_limit`, `not_verified`.
- 409 `notice_not_queued`: the change notice could not be sent, so nothing changed. Try again later.
- `mail_address_claim`: 409 `not_claimable` (nothing to prove there: the domain does not relay through dx.email, or the address is not a name on a domain that takes names only), 409 `own_domain` (the user's own domain: use `mail_alias_add`), 409 `already_claimed` (`details.alias_id`: it is already theirs), 409 `name_unavailable` (already a name on that domain), 404 `not_found` (not a name on the user's own names-only domain yet: `mail_alias_add` first), 409 `alias_limit` (the user's own catch-all domain is full), 409 `claim_limit` (10 claimed addresses), 429 `claim_limit` (enough codes today, `retry_after`). Code errors as for an inbox, but a new code comes from `mail_address_claim` with the address and no code.
- `mail_sender_allow`: 400 `invalid_sk` or `invalid_trace_id` (ask the person to read the alert's `sk` and `trace` again), 409 `no_alias` (no name set up yet), 409 `allow_limit` (`details.max`: remove an allowed sender first).
- `mail_feedback`: 400 `invalid_trace_id` (ask for the `X-Dxmail-Trace` header again: `dx-` and 16 characters), 400 `invalid_sample` (`message` together with `headers` or `body`), 400 `sample_too_big`, 413 (the request is over 128 KB: send `headers` alone), 429 `rate_day` (200 corrections a day), 429 `rate_sample` (20 handed-over messages a day: send the correction without the message).
- 409 `mail_unavailable`: that call cannot be answered on this server right now; nothing changed. 500 `database_error`: read `mail_status` before trying a change once more later.

## Guidelines

- Read `mail_status` first, every time, and keep the old values.
- Confirm before anything that cannot be undone: the name (`mail_setup`), every removal, a change of inbox, pausing a name (paused mail is lost), the MX step, handing a message over with `mail_feedback`. Repeat what will happen and wait for a clear yes.
- The code is the one thing the person reads out of their inbox and gives you. Link tokens (cancel, approve, not me, and the verify link of `mail_address_claim`) never enter the chat, and the link calls take a `token` that is not the account token: never call them.
- Never call `mail_trace` as if it worked: it is not implemented yet. If the user wants to trace a message, say so, and offer `mail_stats` or the `X-Dxmail-Verdict` and `X-Dxmail-Scan` headers on the message in their inbox. If the verdict was wrong, `mail_feedback` with its `X-Dxmail-Trace` id is the way to report it.
- Changes reach the mail servers within a few seconds.
- Never hardcode a service domain or the MX host: read `mail_catalog` `domains` and `setup.mx`.
- When an answer differs from this skill, trust the answer and its `context`.
