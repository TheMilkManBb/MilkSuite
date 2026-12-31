# Price Check: auction house prices on every tooltip

## Intent
The user wants to turn off BootyBayBroker (and TSM's price tooltips) and have MilkSuite tell them, on any
item's tooltip anywhere, what it sells for on the auction house, so they know whether to vendor or auction it.
BootyBayBroker "crowds my stuff up", needs its own desktop app and their Battle.net login.

## Agreed
- Size A with a little of C: prices only, plus a "usual" price from recent scans.
- One full, long scan from a **Scan** button at the auction house; it stores the results; every item's
  tooltip (consumables, armor, weapons, anything) shows the price; scanning again updates it.
- Tooltip: `AH: 1g 20s usual (2 h ago, 14 listed)` and `Vendor: 35s -> Auction it`; "not on the AH" when the
  last scan didn't see it.
- Its own part (Price Check), switchable on its own; Consumables uses its prices.
- Anti-goals: no clutter (one short price block on tooltips; nothing on the auction house but the Scan
  button and its progress), no desktop app needed, never a login or password: only what the game shows.

## Approaches (picked: 1 when the game allows it, else 2, chosen by the addon)
1. The newer auction house's "copy everything" request (every listing, seconds, about once per 15 minutes).
2. Paging through the whole browse list (cheapest price and quantity per item, a few minutes).
3. Item-by-item searches: too slow for everything; ruled out.

## Builder's calls (mine, stated to the user)
- Prices per realm and faction. "Usual" is the middle of the last 5 scans within two weeks; older than that,
  the last price shows with its age. Each item keeps at most 5 scans; items are never deleted (safeguard).
- The vendor hint compares the usual price less the 5% auction house cut with the vendor price; "Auction it"
  only when that is clearly more (by a fifth). Soulbound items get no auction line.
- The scan runs a few hundred listings per frame so the game doesn't freeze; it stops if the AH closes.
- The Scan button sits in the auction house window's top bar, away from the tab row other addons crowd.
- Not in this round: a Stream Dock page key for it.
