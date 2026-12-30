# MilkSuite Phone

A small Windows program that shows the MilkSuite mini screen (bags, gold and the gold graph, minimap) on a phone,
over the home Wi-Fi. It's its own download (`MilkSuite-Phone-<version>.zip`), not part of the MilkSuite zip.
How to use it: [README.txt](README.txt). Design: `docs/superpowers/specs/2026-12-30-phone-design.md`.

- `src/` — the program: `PhoneServer` (the small web server, GET only, private code), `Qr` (QR code maker),
  `PhoneForm` (the window), `WowFiles` (finds the gold history next to the running WoW), `PhoneSettings`.
- `ui/` — the phone page; it reuses `app/ui/mini/mini.js` and `mini.css` unchanged.
- It compiles the MilkSuite Log app's strip reader (`app/src/MiniStrip.cs`, `MiniScreen.cs`, …) in, so both read
  the game the same way.

Build: `dotnet build -c Release -o build`. Tests: `"MilkSuite Phone.exe" --test <empty folder>`,
`node dev/ui-tests/phone.test.js`, `node dev/ui-tests/phone-live.test.js "<exe>"`; all run in `dev/run-tests.sh`.
