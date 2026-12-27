MilkTable 0.1.0
===============
Board, dice and card games to play with friends in WoW:
  Four in a Row   2 players   drop pieces; four in a line, any way, wins
  Tic-tac-toe     2 players   three in a line wins
  Five Dice       1-4 players roll up to three times, keep what you like,
                              fill one box; 13 rounds; highest total wins
  Wild Cards      2-4 players match the colour or the number; skips,
                              reverses, draw twos and wilds; first to empty
                              their hand wins

Everyone who plays needs MilkTable installed. It doesn't need MilkSuite.

INSTALL
  Put the MilkTable folder in World of Warcraft\_forever_\Interface\AddOns\
  and restart WoW (or /reload).

PLAYING
  Click the dice button (drag it to move it) or type /table.
  Pick a game. Then either type a friend's name and press Invite, or press
  "Invite my group" for your party or raid. They get a pop-up: Join or
  No thanks. When everyone's in, press Start.
  Whoever opened the table is the host: their copy checks every move, so
  nobody's game falls out of step. If the host leaves, the game ends.
  When a game ends the host can press Rematch.
  Wins and losses for each game show on the games list.

  Inviting by name works for players on your realm and faction (the game
  only lets addons talk to them). Your own group always works.

  If a player leaves, the game ends. If someone goes quiet for a minute
  (logged off, crashed), the game ends too.

COMPUTER PLAYERS (FOR TESTING)
  Tick "Computer players (for testing)" on the games list. A table then
  gets a "+ Computer (testing)" button, and if someone leaves or goes quiet
  a computer takes their seat instead of the game ending. They play simply.

HOUSE RULES
  Wild Cards: one round; draw cards don't stack; no challenging a wild draw
  four; no "last card" call. After drawing you may play the drawn card or
  pass. With two players, a reverse works like a skip.
  Five Dice: 35 bonus when the top six boxes reach 63. Full house is three
  of one and two of another (25), small straight 30, large straight 40,
  five of a kind 50. No extra bonus for a second five of a kind.

COMMANDS
  /table or /milktable   open the games
  /table hide            hide the button (/table show brings it back)
