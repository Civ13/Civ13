# Remembered computers

A player signed in to BYOND can have their computer remembered. When BYOND's login later fails and
they arrive as a guest, that computer signs them in to their own key, with their own character. It
is opt-in: **OOC > Remembered Computers**, on each computer.

The code is `code/modules/accounts/device_login.dm`; the page is
`interface/device_login/device_login.html`.

## What a player sees

- **Remembering:** the window has Remember this computer, Forget this computer and Forget every
  computer.
- **BYOND's login is down:** a guest on a remembered computer is asked whether to continue as that
  account. They can also forget it there or stay a guest. Where guests are banned (`GUEST_BAN`),
  staying one ends in the usual refusal.
- **Going on to another region:** the link names the account, so the question is not asked again.
  The next region still asks the computer for its own proof.

## The proof

The page makes a random secret and keeps it in BYOND's `domainStorage`, which only pages from the
same server address can read. The server is given the end of a chain of 1000 SHA-256 hashes made
from it (S/KEY, RFC 2289). To sign in, the page shows the link before the last one shown; the server
hashes it, compares, and keeps the new link. So a link works once, the secret never crosses the
network, and the server's file can't be used to sign in.

Records are `../shared-devices/<first letter>/<ckey>.json` beside the region folders, or
`data/devices/` on a lone server.

## Limits

| Rule | Why |
| --- | --- |
| Only a real BYOND sign-in over a known address can remember a computer | A remembered session can't add more computers. BYOND does not check keys on connections from the host's own machine, so those don't count, and the relay's count only when the last region routed that key |
| Works for 30 days after the last real BYOND sign-in on that computer | A lost or sold computer stops working by itself |
| Only on the same `computer_id` | Copied storage alone is not enough |
| Never for staff (anyone in the admin list) or the host | A computer must not hand out ranks. Checked when remembering and again at sign-in |
| Not while the account plays in that world from another computer | It can't push the owner out |
| Bans apply | They are checked after the key is given back, by key, address and computer ID |
| Can't link a Discord account | **Verify Discord** needs BYOND's own login |

Remembering, forgetting, signing in and wrong proofs are written to the admin log.

`NO_DEVICE_LOGIN` in `config/config.txt` turns all of it off.

## In client/New

Dream Seeker opens no window until its client has a mob, so a guest is held on a
`/mob/device_wait` with no commands while the page is asked. Setting `client.key` moves the client
to any mob with that key at once, before the rest of `client/New` has run. The account's body
therefore gives its key up for that moment and gets it back in `device_login_body()`, where
`client/New` attaches a mob.
