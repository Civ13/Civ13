# Standing requests

Part 2 of [the industrial bridge](1903-to-1943-industrial-bridge.md): make
producing and trading worthwhile before 1943 without an NPC economy.

Code: `code/modules/naval/standing_requests.dm`. Probe:
`tests/naval_carrier/standing_requests_probe.dm`.

## At a freight depot

Click a freight depot and choose **Standing requests**.

- **Post a request**: pick a good (gasoline, diesel, steel sheets, rubber
  sheets, brass ingots or cloth) and a quantity (1 to 5000). Hold one stack in
  your hand (coins or anything stackable) to put it up as pay; with nothing
  stackable in hand the request is unpaid. A fuel request is posted holding
  the empty container the fuel goes into (the pay in the other hand), and asks
  no more than that container holds.
- **Fill a request**: hold the goods (a stack, or a container with the fuel)
  and pick the request. The depot takes up to what is still wanted, moves it
  into the request's store and pays the matching share of the pay. Partial
  deliveries are fine; shares round down and the last delivery gets the rest,
  so the shares add up to the whole stack.
- **Collect deliveries**: the poster's party takes what was handed in. A fuel
  container stays while its request is open; a filled fuel request hands it
  back with the fuel.
- **Withdraw a request**: the poster's party takes the request down and gets
  what was handed in and the pay left.

A depot holds 12 requests, 3 per party. A depot's owners can keep postings to
their own party, as with freight. Anyone may fill a request: there is no
faction or membership check.

## What it never does

A request creates no goods and no money and needs no buyer online. The only
pay is what the poster put in. Goods move as real items into the store, and the
request shrinks by exactly what was accepted. The request, its store and its pay
are objects inside the depot, so the world save keeps them; a destroyed depot
leaves the goods and the pay left on the ground.
